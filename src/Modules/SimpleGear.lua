-- Path of Building
--
-- Module: Simple Gear
-- Simple mode: how much each equipped item contributes, which slots are weak or empty,
-- and which slot to shop for first. Worked out one slot per frame so the UI never stalls.
--
local t_insert = table.insert
local t_remove = table.remove

SimpleGear = { }

SimpleGear.slots = {
	"Weapon 1", "Weapon 2", "Helmet", "Body Armour", "Gloves", "Boots",
	"Amulet", "Ring 1", "Ring 2", "Ring 3", "Belt",
}
-- How many of the lowest-contributing items get flagged as weak
SimpleGear.weakCount = 2

SimpleGear.colors = {
	EMPTY = { 0.87, 0.0, 0.13 },
	WEAK = { 1.0, 0.6, 0.13 },
	OK = { 0.2, 1.0, 0.47 },
}

-- Can anything go in the off-hand with the current main-hand weapon? (Not with most two-handers.)
function SimpleGear.OffhandUsable(itemsTab)
	local weapon = itemsTab.slots["Weapon 1"] and itemsTab.items[itemsTab.slots["Weapon 1"].selItemId]
	local base = weapon and weapon.base
	if not base then
		return true
	end
	local modDB = itemsTab.build.calcsTab and itemsTab.build.calcsTab.mainEnv and itemsTab.build.calcsTab.mainEnv.modDB
	local function flag(name)
		return modDB and modDB:Flag(nil, name)
	end
	if base.type == "Bow" or (base.tags and base.tags.onehand) then
		return true
	end
	if base.type == "Staff" then
		return flag("InstrumentsOfPower")
	end
	if base.type == "Talisman" then
		return flag("LordOfTheWilds")
	end
	return flag("GiantsBlood") and base.tags and (base.tags.axe or base.tags.mace or base.tags.sword) or false
end

-- Slots Simple mode shows and scores: shown in PoB, and usable with the current weapon
function SimpleGear.IsSlotUsable(itemsTab, slotName)
	local slot = itemsTab.slots[slotName]
	if not slot or not slot:IsShown() then
		return false
	end
	if slotName == "Weapon 2" and slot.selItemId == 0 and not SimpleGear.OffhandUsable(itemsTab) then
		return false
	end
	return true
end

local function shownSlotNames(itemsTab)
	local names = { }
	for _, slotName in ipairs(SimpleGear.slots) do
		if SimpleGear.IsSlotUsable(itemsTab, slotName) then
			t_insert(names, slotName)
		end
	end
	return names
end

-- Restart the work whenever the build's output changes
local function getState(itemsTab)
	local revision = itemsTab.build.outputRevision
	local state = itemsTab.simpleGear
	if not state or state.revision ~= revision then
		state = { revision = revision, queue = shownSlotNames(itemsTab), results = { }, done = false }
		itemsTab.simpleGear = state
	end
	return state
end

local function contribution(base, without)
	local function pct(get)
		local b = get(base)
		if b <= 0 then
			return nil
		end
		return (b - get(without)) / b * 100
	end
	return pct(SimpleVerdict.DamageOf), pct(SimpleVerdict.SurvivalOf)
end

-- Work out one slot. Returns true when every slot is done.
function SimpleGear.Step(itemsTab)
	local state = getState(itemsTab)
	if state.done then
		return true
	end
	local slotName = t_remove(state.queue, 1)
	if not slotName then
		SimpleGear.Finish(itemsTab, state)
		return true
	end
	local slot = itemsTab.slots[slotName]
	local item = slot and itemsTab.items[slot.selItemId]
	if not item then
		state.results[slotName] = { empty = true }
		return false
	end
	local calcFunc, calcBase = itemsTab.build.calcsTab:GetMiscCalculator()
	local without = calcFunc({ repSlotName = slotName, repItem = nil })
	local damagePct, survivalPct = contribution(calcBase, without)
	local goal
	for _, g in ipairs(SimpleVerdict.goals) do
		if g.id == (main.simpleGoal or "BALANCED") then
			goal = g
		end
	end
	goal = goal or SimpleVerdict.goals[1]
	local score = (damagePct or 0) * goal.damage + (survivalPct or 0) * goal.survival
	state.results[slotName] = { damagePct = damagePct, survivalPct = survivalPct, score = score }
	return false
end

-- Run every remaining step now (used by tests and when the answer is needed immediately)
function SimpleGear.Complete(itemsTab)
	local guard = 0
	while not SimpleGear.Step(itemsTab) and guard < 50 do
		guard = guard + 1
	end
	return itemsTab.simpleGear
end

function SimpleGear.Finish(itemsTab, state)
	local equipped = { }
	for slotName, result in pairs(state.results) do
		if result.empty then
			result.status = "EMPTY"
		else
			t_insert(equipped, { slotName = slotName, score = result.score })
		end
	end
	table.sort(equipped, function(a, b)
		if a.score == b.score then
			return a.slotName < b.slotName
		end
		return a.score < b.score
	end)
	for index, entry in ipairs(equipped) do
		local result = state.results[entry.slotName]
		-- Only call something weak when there's enough gear to compare against
		result.status = (index <= SimpleGear.weakCount and #equipped > SimpleGear.weakCount + 1) and "WEAK" or "OK"
	end
	-- Shop first: the first empty slot in slot order, otherwise the weakest item
	for _, slotName in ipairs(SimpleGear.slots) do
		local result = state.results[slotName]
		if result and result.empty then
			state.shopFirst = slotName
			break
		end
	end
	state.shopFirst = state.shopFirst or (equipped[1] and equipped[1].slotName)
	state.done = true
end

function SimpleGear.GetResult(itemsTab, slotName)
	local state = itemsTab.simpleGear
	if state and state.revision == itemsTab.build.outputRevision then
		return state.results[slotName], state
	end
end

function SimpleGear.GetShopFirst(itemsTab)
	local state = itemsTab.simpleGear
	if state and state.done and state.revision == itemsTab.build.outputRevision then
		return state.shopFirst
	end
end

local statusText = {
	EMPTY = "This slot is empty. Filling it is one of the cheapest ways to get stronger.",
	WEAK = "One of your weakest items right now. A good place to upgrade.",
	OK = "Pulling its weight compared to your other gear.",
}

-- Tooltip lines for a gear slot (equipped or empty)
function SimpleGear.SlotLines(itemsTab, slotName)
	local lines = { }
	local result = SimpleGear.GetResult(itemsTab, slotName)
	if result and result.status then
		local color = result.status == "EMPTY" and colorCodes.NEGATIVE or result.status == "WEAK" and colorCodes.WARNING or colorCodes.POSITIVE
		t_insert(lines, { size = 16, text = color .. statusText[result.status] })
		if not result.empty then
			local function fmt(label, value)
				return value and string.format("^7%s %s%.0f%%", label, colorCodes.POSITIVE, value) or ("^7" .. label .. colorCodes.DISABLED .. " n/a")
			end
			t_insert(lines, { size = 14, text = "^7This item gives you: " .. fmt("Damage", result.damagePct) .. "^7, " .. fmt("Survivability", result.survivalPct) })
		end
	end
	local tips = SimpleVerdict.WhatToLookFor(itemsTab.build.calcsTab.mainOutput or { }, slotName)
	if #tips > 0 then
		t_insert(lines, { size = 14, text = "^7What to look for:" })
		for _, tip in ipairs(tips) do
			t_insert(lines, { size = 14, text = colorCodes.MAGIC .. "  - " .. tip })
		end
	end
	if SimpleGear.GetShopFirst(itemsTab) == slotName then
		t_insert(lines, { size = 14, text = colorCodes.WARNING .. "Shop this slot first. Click 'Find me an upgrade'." })
	end
	return lines
end

return SimpleGear
