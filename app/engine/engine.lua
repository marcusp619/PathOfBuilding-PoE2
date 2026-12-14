-- PoB2 Simple: calculation engine bridge
--
-- Runs Path of Building's own Lua calculations headless and answers JSON requests,
-- one per line on stdin:  {"id":1,"method":"getState","params":{}}
-- Replies one per line on stdout: {"id":1,"result":{...}} or {"id":1,"error":"..."}
-- An unsolicited {"event":"ready"} line is written once the engine has started.
--
-- Run with the working directory set to PoB's src folder, e.g.
--   cd src && luajit ../app/engine/engine.lua
-- Build codes (base64 + zlib) are encoded/decoded by the app shell; this side only sees XML.

local protocolOut = io.stdout
-- PoB prints progress and debug text; keep stdout for the protocol only
function print(...)
	local parts = { }
	for i = 1, select("#", ...) do
		parts[i] = tostring(select(i, ...))
	end
	io.stderr:write(table.concat(parts, "\t"), "\n")
end

-- PoB source files start with a "#@" line that plain LuaJIT rejects
local function readStripped(path)
	local f, err = io.open(path, "rb")
	if not f then
		return nil, err
	end
	local src = f:read("*a"):gsub("^#[^\n]*", "")
	f:close()
	return src
end
function loadfile(path)
	local src, err = readStripped(path)
	if not src then
		return nil, err
	end
	return loadstring(src, "@" .. path)
end
function dofile(path)
	return assert(loadfile(path))()
end

dofile("HeadlessWrapper.lua")
ConPrintf = function(fmt, ...)
	io.stderr:write(string.format(fmt, ...), "\n")
end

local dkjson = require("dkjson")
local main = __mainObject__.main
main.simpleMode = true
main.simpleTourDone = true
main.SaveSettings = function() end

local engine = { }
local methods = { }

local function frame(count)
	for _ = 1, count or 1 do
		runCallback("OnFrame")
	end
end

local function closePopups()
	while main.popups[1] do
		main:ClosePopup()
	end
end

local function stripColors(text)
	return (tostring(text or ""):gsub("%^x%x%x%x%x%x%x", ""):gsub("%^%d", ""))
end

local function currentBuild()
	return main.modes["BUILD"]
end

-- Item summary the UI can show
local function describeItem(item)
	if not item then
		return nil
	end
	local function lines(list, kind)
		local out = { }
		for _, modLine in ipairs(list or { }) do
			if modLine.line and modLine.line ~= "" then
				table.insert(out, {
					text = stripColors(modLine.line),
					kind = kind,
					unsupported = (modLine.extra ~= nil) or nil,
					crafted = modLine.crafted or nil,
				})
			end
		end
		return out
	end
	local mods = { }
	for _, group in ipairs({
		{ item.enchantModLines, "enchant" },
		{ item.runeModLines, "rune" },
		{ item.implicitModLines, "implicit" },
		{ item.explicitModLines, "explicit" },
	}) do
		for _, line in ipairs(lines(group[1], group[2])) do
			table.insert(mods, line)
		end
	end
	return {
		id = item.id,
		title = item.title or item.name,
		base = item.baseName,
		name = item.name,
		rarity = item.rarity,
		type = item.type,
		corrupted = item.corrupted or nil,
		levelReq = item.requirements and item.requirements.level or nil,
		mods = mods,
		unsupported = SimpleVerdict.CountUnsupported(item),
		raw = item:BuildRaw(),
	}
end

local statDefs = {
	{ key = "damage", label = "Damage per second", get = function(o) return SimpleVerdict.DamageOf(o) end, fmt = "int", group = "offence" },
	{ key = "speed", label = "Attacks/casts per second", get = function(o) return o.Speed end, fmt = "2f", group = "offence" },
	{ key = "crit", label = "Crit chance", get = function(o) return o.PreEffectiveCritChance end, fmt = "pct1", group = "offence" },
	{ key = "ehp", label = "Effective health", get = function(o) return o.TotalEHP end, fmt = "int", group = "defence" },
	{ key = "life", label = "Life", get = function(o) return o.Life end, fmt = "int", group = "defence", color = "life" },
	{ key = "es", label = "Energy shield", get = function(o) return o.EnergyShield end, fmt = "int", group = "defence", color = "es" },
	{ key = "mana", label = "Mana", get = function(o) return o.Mana end, fmt = "int", group = "defence", color = "mana" },
	{ key = "spirit", label = "Spirit left", get = function(o) return o.SpiritUnreserved end, fmt = "int", group = "defence", warn = function(v) return v < 0 end },
	{ key = "move", label = "Movement speed", get = function(o) return o.EffectiveMovementSpeedMod and (o.EffectiveMovementSpeedMod - 1) * 100 end, fmt = "pctSigned", group = "defence" },
}

-- Where a resistance comes from: gear, passives, quest rewards, the act penalty, other
local function resistSources(elem)
	local env = currentBuild().calcsTab.mainEnv
	local modDB = env and env.player and env.player.modDB
	local parts = { gear = 0, tree = 0, quest = 0, penalty = 0, other = 0 }
	if not modDB then
		return parts
	end
	local names = elem == "Chaos" and { "ChaosResist" } or { elem .. "Resist", "ElementalResist" }
	for _, name in ipairs(names) do
		for _, entry in ipairs(modDB:Tabulate("BASE", nil, name)) do
			local source = tostring(entry.mod.source or "")
			local value = entry.value or 0
			if source:match("^Item") then
				parts.gear = parts.gear + value
			elseif source:match("^Tree") then
				parts.tree = parts.tree + value
			elseif source:match("^Quest") then
				parts.quest = parts.quest + value
			elseif source == "Base" and value < 0 then
				parts.penalty = parts.penalty + value
			else
				parts.other = parts.other + value
			end
		end
	end
	return parts
end

local function resistances(output)
	local list = { }
	for _, elem in ipairs({ "Fire", "Cold", "Lightning", "Chaos" }) do
		local value = output[elem .. "Resist"] or 0
		local max = output[elem .. "ResistMax"] or 75
		local total = output[elem .. "ResistTotal"]
		table.insert(list, {
			key = elem:lower(),
			label = elem,
			value = value,
			max = max,
			total = total,
			capped = value >= max,
			negative = value < 0,
			sources = resistSources(elem),
		})
	end
	return list
end

-- Campaign progress sets PoB's elemental resistance penalty
local progressList = {
	{ id = "0", label = "Act 1", penalty = 0 },
	{ id = "-10", label = "Act 2", penalty = -10 },
	{ id = "-20", label = "Act 3", penalty = -20 },
	{ id = "-30", label = "Act 4", penalty = -30 },
	{ id = "-40", label = "Interlude (area level 54-59)", penalty = -40 },
	{ id = "-50", label = "Interlude (area level 60-64)", penalty = -50 },
	{ id = "-60", label = "Endgame (maps)", penalty = -60 },
}

local function currentProgress(build)
	local value = build.configTab.input.resistancePenalty
	return tostring(value == nil and -60 or value)
end

-- Quest rewards that give resistances (PoB counts them all by default)
local function resistQuests()
	local list = { }
	for _, quest in ipairs(data.questRewards or { }) do
		if quest.useConfig ~= false and quest.Stat and quest.Stat:match("Resistance") then
			table.insert(list, { key = "quest" .. quest.Description .. quest.Area .. quest.Info, act = quest.Act or 1 })
		end
	end
	return list
end

local function questResistsOn(build)
	return build.configTab.input.simpleQuestResists ~= false
end

-- Count resistance quest rewards up to the act the player has reached
local progressAct = { ["0"] = 1, ["-10"] = 2, ["-20"] = 3, ["-30"] = 4, ["-40"] = 5, ["-50"] = 6, ["-60"] = 99 }
local function applyQuestResists(build)
	local on = questResistsOn(build)
	local act = progressAct[currentProgress(build)] or 99
	for _, quest in ipairs(resistQuests()) do
		build.configTab.input[quest.key] = on and quest.act <= act
	end
end

local function attributes(output)
	local list = { }
	for _, attr in ipairs({ { "Str", "Strength" }, { "Dex", "Dexterity" }, { "Int", "Intelligence" } }) do
		local have = output[attr[1]] or 0
		local need = output["Req" .. attr[1]] or 0
		table.insert(list, { key = attr[1]:lower(), label = attr[2], value = have, required = need, unmet = need > have })
	end
	return list
end

local function statList(output)
	local list = { }
	for _, def in ipairs(statDefs) do
		local value = def.get(output)
		if value and (value ~= 0 or def.key == "damage" or def.key == "ehp") then
			table.insert(list, {
				key = def.key,
				label = def.label,
				value = value,
				fmt = def.fmt,
				group = def.group,
				color = def.color,
				warn = def.warn and def.warn(value) or nil,
			})
		end
	end
	return list
end

local function slotHint(itemsTab, slotName)
	local tips = SimpleVerdict.WhatToLookFor(itemsTab.build.calcsTab.mainOutput or { }, slotName)
	return tips
end

local function fightList()
	local list = { }
	for _, entry in ipairs(currentBuild().simpleFightList) do
		table.insert(list, { id = entry.val, label = entry.label:gsub("^Fighting: ", "") })
	end
	return list
end

local function currentFight(build)
	local control = build.configTab.varControls["enemyIsBoss"]
	local value = control and control:GetSelValue()
	return value and value.val or "None"
end

local function skillList(build)
	local list = { }
	local control = build.controls.mainSocketGroup
	for index, entry in ipairs(control and control.list or { }) do
		local label = stripColors(type(entry) == "table" and entry.label or entry)
		if not label:match("^<") then
			table.insert(list, { index = index, label = label })
		end
	end
	return list, control and control.selIndex or 1
end

local function gearSlots(build)
	local itemsTab = build.itemsTab
	SimpleGear.Complete(itemsTab)
	local slots = { }
	for _, slotName in ipairs(SimpleGear.slots) do
		local slot = itemsTab.slots[slotName]
		if SimpleGear.IsSlotUsable(itemsTab, slotName) then
			local item = itemsTab.items[slot.selItemId]
			local result = SimpleGear.GetResult(itemsTab, slotName) or { }
			table.insert(slots, {
				slot = slotName,
				item = describeItem(item),
				status = result.status or (item and "OK" or "EMPTY"),
				damagePct = result.damagePct,
				survivalPct = result.survivalPct,
				tips = slotHint(itemsTab, slotName),
			})
		end
	end
	-- Charms and flasks: shown, but not scored
	local extras = { }
	for _, slotName in ipairs({ "Flask 1", "Flask 2", "Charm 1", "Charm 2", "Charm 3" }) do
		local slot = itemsTab.slots[slotName]
		if slot and slot:IsShown() then
			table.insert(extras, { slot = slotName, item = describeItem(itemsTab.items[slot.selItemId]) })
		end
	end
	return slots, extras, SimpleGear.GetShopFirst(itemsTab)
end

function engine.state()
	local build = currentBuild()
	local output = build.calcsTab.mainOutput or { }
	local spec = build.spec
	local slots, extras, shopFirst = gearSlots(build)
	local skills, mainSkill = skillList(build)
	local warnings = { }
	for _, res in ipairs(resistances(output)) do
		if res.key ~= "chaos" and res.value < res.max then
			table.insert(warnings, string.format("%s resistance is %d%% (max %d%%)", res.label, res.value, res.max))
		end
	end
	for _, attr in ipairs(attributes(output)) do
		if attr.unmet then
			table.insert(warnings, string.format("Not enough %s (%d needed, %d have)", attr.label, attr.required, attr.value))
		end
	end
	if (output.SpiritUnreserved or 0) < 0 then
		table.insert(warnings, "Not enough Spirit for your skills")
	end
	-- Explain a zero damage number instead of just showing 0
	local damageHint
	local hasSkills = false
	for _, group in ipairs(build.skillsTab.socketGroupList or { }) do
		if group.gemList and #group.gemList > 0 then
			hasSkills = true
			break
		end
	end
	if not hasSkills then
		damageHint = "No skills yet, so damage is just a bare-handed hit. Bring in a build code that includes your skills to see your real damage."
	elseif SimpleVerdict.DamageOf(output) < 1 then
		damageHint = "Your main skill doesn't deal damage itself (for example an aura, buff or minion skill). Pick your attack or spell under the class name."
	end
	local classes = { }
	for _, class in pairs(spec and spec.tree.classes or { }) do
		table.insert(classes, class.name)
	end
	table.sort(classes)
	return {
		name = build.buildName,
		classes = classes,
		className = spec and spec.curClassName,
		ascendancy = spec and spec.curAscendClassName ~= "None" and spec.curAscendClassName or nil,
		level = build.characterLevel,
		skills = skills,
		mainSkill = mainSkill,
		fight = currentFight(build),
		fights = fightList(),
		goal = main.simpleGoal or "BALANCED",
		goals = SimpleVerdict.goals,
		stats = statList(output),
		damageHint = damageHint,
		progress = currentProgress(build),
		progressList = progressList,
		questResists = questResistsOn(build),
		resistances = resistances(output),
		attributes = attributes(output),
		warnings = warnings,
		slots = slots,
		extras = extras,
		shopFirst = shopFirst,
		league = build.importTab and build.importTab.lastLeague or nil,
	}
end

-- Evaluate an item against every slot it fits, best first
function engine.checkItem(raw, goalId)
	local build = currentBuild()
	local itemsTab = build.itemsTab
	local item = new("Item"):Item(raw)
	if not item.base then
		error("That doesn't look like a Path of Exile 2 item. In game, hover the item and press Ctrl+C, then paste it here.")
	end
	item:NormaliseQuality()
	item:BuildModList()
	local calcFunc, calcBase = build.calcsTab:GetMiscCalculator()
	local results = { }
	for _, slotName in ipairs(SimpleGear.slots) do
		local slot = itemsTab.slots[slotName]
		if slot and slot:IsShown() and itemsTab:IsItemValidForSlot(item, slotName) then
			local current = itemsTab.items[slot.selItemId]
			local output = calcFunc({ repSlotName = slotName, repItem = item })
			local result = SimpleVerdict.Evaluate(calcBase, output, goalId or main.simpleGoal, current == nil)
			table.insert(results, {
				slot = slotName,
				replaces = current and (current.title or current.name) or nil,
				verdict = result.verdict,
				score = result.score,
				damagePct = result.damagePct,
				survivalPct = result.survivalPct,
				warnings = result.warnings,
			})
		end
	end
	table.sort(results, function(a, b)
		return a.score > b.score
	end)
	local best = results[1]
	local current, why
	if best then
		current = describeItem(itemsTab.items[itemsTab.slots[best.slot].selItemId])
		why = engine.lineImpact(item, best.slot, calcFunc, calcBase, goalId)
	end
	return {
		item = describeItem(item),
		results = results,
		best = best,
		current = current,
		why = why,
	}
end

-- How much each line of an item adds in a slot: test the item with that one line removed.
-- Returns lines sorted by impact, biggest first.
function engine.lineImpact(item, slotName, calcFunc, calcBase, goalId)
	local goal = goalId or main.simpleGoal
	local full = SimpleVerdict.Evaluate(calcBase, calcFunc({ repSlotName = slotName, repItem = item }), goal, true)
	local raw = item:BuildRaw()
	local lines = { }
	for _, group in ipairs({ { "enchantModLines", "enchant" }, { "implicitModLines", "implicit" }, { "explicitModLines", "explicit" } }) do
		for index, modLine in ipairs(item[group[1]] or { }) do
			if modLine.line and modLine.line ~= "" then
				local copy = new("Item"):Item(raw)
				local list = copy[group[1]]
				if list and list[index] then
					table.remove(list, index)
					copy:BuildModList()
					local without = SimpleVerdict.Evaluate(calcBase, calcFunc({ repSlotName = slotName, repItem = copy }), goal, true)
					local function delta(a, b)
						if a == nil or b == nil then
							return nil
						end
						return a - b
					end
					table.insert(lines, {
						text = stripColors(modLine.line),
						kind = group[2],
						unsupported = (modLine.extra ~= nil) or nil,
						damage = delta(full.damagePct, without.damagePct),
						survival = delta(full.survivalPct, without.survivalPct),
						score = full.score - without.score,
					})
				end
			end
		end
	end
	table.sort(lines, function(a, b)
		return math.abs(a.score) > math.abs(b.score)
	end)
	return lines
end

-- Requests -------------------------------------------------------------------

function methods.ping()
	return { ok = true }
end

function methods.newBuild(params)
	newBuild()
	closePopups()
	if params and params.className then
		local build = currentBuild()
		for classId, class in pairs(build.spec.tree.classes) do
			if class.name == params.className then
				build.spec:SelectClass(classId)
				build.spec:AddUndoState()
				build.buildFlag = true
				break
			end
		end
	end
	frame(2)
	return engine.state()
end

function methods.loadXml(params)
	loadBuildFromXML(params.xml, params.name or "Imported build")
	closePopups()
	frame(2)
	return engine.state()
end

-- A ready-made character so people can try everything without a build code
function methods.loadExample()
	local file = assert(io.open("../app/engine/example.xml", "rb"), "The example build is missing.")
	local xml = file:read("*a")
	file:close()
	loadBuildFromXML(xml, "Example: Spark Sorceress")
	closePopups()
	frame(2)
	return engine.state()
end

function methods.loadCharacter(params)
	local build = currentBuild()
	newBuild()
	closePopups()
	build = currentBuild()
	build.importTab:ImportItemsAndSkills(params.character)
	build.importTab:ImportPassiveTreeAndJewels(params.character)
	if params.league then
		build.importTab.lastLeague = params.league
	end
	build.buildName = params.character.name or build.buildName
	frame(3)
	closePopups()
	return engine.state()
end

function methods.getState()
	return engine.state()
end

function methods.checkItem(params)
	return engine.checkItem(params.raw, params.goal)
end

function methods.equipItem(params)
	local build = currentBuild()
	local itemsTab = build.itemsTab
	local item = new("Item"):Item(params.raw)
	if not item.base then
		error("Couldn't read that item.")
	end
	item:NormaliseQuality()
	itemsTab:AddItem(item, true)
	local slot = itemsTab.slots[params.slot]
	if not slot then
		error("Unknown slot " .. tostring(params.slot))
	end
	slot:SetSelItemId(item.id)
	itemsTab:PopulateSlots()
	itemsTab:AddUndoState()
	build.buildFlag = true
	frame(2)
	return engine.state()
end

function methods.unequip(params)
	local build = currentBuild()
	local slot = build.itemsTab.slots[params.slot]
	if slot then
		slot:SetSelItemId(0)
		build.itemsTab:AddUndoState()
		build.buildFlag = true
		frame(2)
	end
	return engine.state()
end

function methods.setFight(params)
	local build = currentBuild()
	build:SetSimpleFight(params.fight)
	build.simpleProgress = build.simpleProgress or { }
	build.simpleProgress.fightPicked = true
	frame(2)
	return engine.state()
end

local function setConfig(build, key, value)
	build.configTab.input[key] = value
	build.configTab:BuildModList()
	build.buildFlag = true
	frame(2)
end

function methods.setProgress(params)
	local build = currentBuild()
	build.configTab.input.resistancePenalty = tonumber(params.progress) or -60
	applyQuestResists(build)
	setConfig(build, "resistancePenalty", tonumber(params.progress) or -60)
	local control = build.configTab.varControls["resistancePenalty"]
	if control then
		for index, entry in ipairs(control.list) do
			if tostring(entry.val) == tostring(params.progress) then
				control.selIndex = index
			end
		end
	end
	return engine.state()
end

function methods.setQuestResists(params)
	local build = currentBuild()
	build.configTab.input.simpleQuestResists = params.on and true or false
	applyQuestResists(build)
	setConfig(build, "resistancePenalty", build.configTab.input.resistancePenalty)
	return engine.state()
end

function methods.setGoal(params)
	main.simpleGoal = params.goal
	return engine.state()
end

function methods.setMainSkill(params)
	local build = currentBuild()
	local control = build.controls.mainSocketGroup
	if control and control.list[params.index] then
		control:SetSel(params.index)
		frame(2)
	end
	return engine.state()
end

function methods.exportXml()
	return { xml = currentBuild():SaveDB("code") }
end

function methods.requiredStats(params)
	local build = currentBuild()
	local finder = build.itemsTab.simpleFinder
	local list = { }
	for _, entry in ipairs(finder:GetRequiredStatList(params.slot)) do
		if entry.tradeId then
			table.insert(list, { id = entry.tradeId, label = stripColors(entry.label) })
		end
	end
	return list
end

-- Build the weighted trade-site query for a slot. The shell sends it to the trade API.
function methods.tradeQuery(params)
	local build = currentBuild()
	local itemsTab = build.itemsTab
	local slot = itemsTab.slots[params.slot]
	if not slot then
		error("Unknown slot " .. tostring(params.slot))
	end
	local tradeQuery = itemsTab.tradeQuery or new("TradeQuery"):TradeQuery(itemsTab)
	itemsTab.tradeQuery = tradeQuery
	local generator = tradeQuery.tradeQueryGenerator or new("TradeQueryGenerator"):TradeQueryGenerator(tradeQuery)
	tradeQuery.tradeQueryGenerator = generator
	local weights = SimpleVerdict.TradeWeights(params.goal or main.simpleGoal)
	local requiredMods
	if params.required and #params.required > 0 then
		requiredMods = { }
		for _, entry in ipairs(params.required) do
			table.insert(requiredMods, { label = entry.label or entry.id, tradeId = entry.id, value = tonumber(entry.min) })
		end
	end
	generator.simpleOptions = {
		maxPrice = tonumber(params.budget),
		-- "" means "Exalted Orb equivalent": any currency, converted by the trade site
		maxPriceType = params.currency ~= "" and params.currency or nil,
		includeCorrupted = true,
		includeMirrored = false,
		statWeights = weights,
		requiredMods = requiredMods,
	}
	generator.lastMaxPrice = nil
	generator.lastMaxPriceTypeIndex = nil
	local done, query, errMsg
	-- Instant buyout only (trade type 1); the context mimics a trader row
	local context = { controls = { tradeTypeSelection = { selIndex = 1 } }, slotTbl = { slotName = params.slot } }
	generator:RequestQuery(slot, context, weights, function(_, queryTable, err)
		done, query, errMsg = true, queryTable, err
	end)
	local guard = 0
	while not done and guard < 100000 do
		guard = guard + 1
		generator:OnFrame()
	end
	closePopups()
	if errMsg then
		error(errMsg)
	end
	if not query then
		error("Couldn't build a search for that slot.")
	end
	return { query = query, simpleQueries = engine.simpleQueries(query) }
end

-- The trade API only allows weighted searches when signed in. Without signing in we search more simply,
-- cheapest first, and rate the results here. Strictest first; the app moves down the list when a search
-- finds too little:
--   1. at least 2 of the 6 most valuable stats (plus must-haves)
--   2. at least 1 of the 8 most valuable stats (plus must-haves)
--   3. just the must-haves (or just the slot, if there are none)
function engine.simpleQueries(query)
	local weighted, others = nil, { }
	for _, group in ipairs(query.stats or { }) do
		if group.type == "weight" or group.type == "weight2" then
			weighted = group
		elseif group.filters and #group.filters > 0 then
			table.insert(others, group)
		end
	end
	local sorted = { }
	for _, filter in ipairs(weighted and weighted.filters or { }) do
		table.insert(sorted, filter)
	end
	table.sort(sorted, function(a, b)
		return (a.value and a.value.weight or 0) > (b.value and b.value.weight or 0)
	end)
	local function topStats(count, min)
		local filters = { }
		for i = 1, math.min(count, #sorted) do
			table.insert(filters, { id = sorted[i].id })
		end
		local stats = { }
		if #filters > 0 then
			table.insert(stats, { type = "count", value = { min = math.min(min, #filters) }, filters = filters })
		end
		for _, group in ipairs(others) do
			table.insert(stats, group)
		end
		return { filters = query.filters, status = query.status, stats = stats }
	end
	return {
		topStats(6, 2),
		topStats(8, 1),
		{ filters = query.filters, status = query.status, stats = others },
	}
end

-- Turn trade API fetch results into items with verdicts
function methods.rateTradeResults(params)
	local requests = new("TradeQueryRequests"):TradeQueryRequests()
	local parsed
	requests:FetchResultBlock("local", function(items, err)
		if err then
			error(err)
		end
		parsed = items
	end)
	local entry = table.remove(requests.requestQueue["fetch"])
	entry.callback(params.json)
	local icons = { }
	local decoded = dkjson.decode(params.json)
	for _, result in ipairs(decoded and decoded.result or { }) do
		if result.id and result.item and type(result.item.icon) == "string" then
			icons[result.id] = result.item.icon
		end
	end
	local out = { }
	for index, result in ipairs(parsed or { }) do
		local ok, checked = pcall(engine.checkItem, result.item_string, params.goal)
		local rated = { index = index, price = { amount = result.amount, currency = result.currency }, whisper = result.whisper, id = result.id, icon = icons[result.id], seller = result.trader }
		if ok then
			rated.item = checked.item
			local slotResult
			for _, r in ipairs(checked.results) do
				if r.slot == params.slot then
					slotResult = r
				end
			end
			rated.result = slotResult or checked.best
		else
			rated.error = tostring(checked)
		end
		table.insert(out, rated)
	end
	return { items = out }
end

-- Main loop --------------------------------------------------------------------

local function reply(message)
	protocolOut:write(dkjson.encode(message), "\n")
	protocolOut:flush()
end

closePopups()
reply({ event = "ready" })

for line in io.stdin:lines() do
	if line:match("%S") then
		local request = dkjson.decode(line)
		if type(request) ~= "table" then
			reply({ error = "Bad request" })
		else
			local handler = methods[request.method]
			if not handler then
				reply({ id = request.id, error = "Unknown method " .. tostring(request.method) })
			else
				local ok, result = xpcall(function()
					return handler(request.params or { })
				end, function(err)
					io.stderr:write(debug.traceback(tostring(err)), "\n")
					return err
				end)
				if ok then
					reply({ id = request.id, result = result })
				else
					reply({ id = request.id, error = stripColors(tostring(result):gsub("^.-:%d+: ", "")) })
				end
			end
		end
	end
end
