-- Path of Building
--
-- Class: Simple Upgrade Finder
-- Simple mode: "Find me an upgrade". Asks for slot, goal and budget, then drives the existing
-- PoB Trader (weighted search, rate limiter and result scoring are all reused untouched).
--
local t_insert = table.insert
local s_format = string.format

---@class SimpleUpgradeFinder
local SimpleUpgradeFinderClass = newClass("SimpleUpgradeFinder")

-- Slots that make sense for a beginner shopping trip
SimpleUpgradeFinderClass.shopSlots = {
	"Weapon 1", "Weapon 2", "Helmet", "Body Armour", "Gloves", "Boots",
	"Amulet", "Ring 1", "Ring 2", "Belt",
}

-- Budget currencies, as named in TradeQueryGenerator's max price list
SimpleUpgradeFinderClass.currencies = {
	{ label = "Exalted Orbs", name = "Exalted Orb Equivalent", id = nil },
	{ label = "Divine Orbs", name = "Divine Orb", id = "divine" },
	{ label = "Chaos Orbs", name = "Chaos Orb", id = "chaos" },
}

function SimpleUpgradeFinderClass:SimpleUpgradeFinder(itemsTab)
	self.itemsTab = itemsTab
	self.lastBudget = 5
	self.lastCurrency = 1
	self.lastGoal = main.simpleGoal or "BALANCED"
	return self
end

function SimpleUpgradeFinderClass:GetSlotList()
	local list = { }
	for _, slotName in ipairs(self.shopSlots) do
		local slot = self.itemsTab.slots[slotName]
		if slot and slot:IsShown() then
			local item = self.itemsTab.items[slot.selItemId]
			t_insert(list, { label = slotName .. (item and "" or "  (empty)"), slotName = slotName })
		end
	end
	return list
end

-- How many "must have" stat rows the popup offers
SimpleUpgradeFinderClass.maxRequired = 3

local tradeHelpers = LoadModule("Classes/TradeHelpers")
-- Pseudo stats that are clearly not about gear
local ignoredPseudo = { "^pseudo.lake", "^pseudo.pseudo_lake", "^pseudo.pseudo_logbook", "^pseudo.pseudo_temple", "^pseudo.pseudo_map", "^pseudo.pseudo_ritual" }

local pseudoPriority = {
	"maximum Life", "maximum Energy Shield", "Elemental Resistance", "Fire Resistance", "Cold Resistance",
	"Lightning Resistance", "Chaos Resistance", "all Attributes", "Strength", "Dexterity", "Intelligence",
	"Movement Speed", "maximum Mana", "Spirit",
}
local function pseudoRank(text)
	for index, phrase in ipairs(pseudoPriority) do
		if text:find(phrase, 1, true) then
			return index
		end
	end
	return #pseudoPriority + 1
end

-- Stats the user can require for a slot: totals first (e.g. "+# total maximum Life"), then the item's own mods
function SimpleUpgradeFinderClass:GetRequiredStatList(slotName)
	local list = { { label = "^7(none)" } }
	if not slotName then
		return list
	end
	local slot = self.itemsTab.slots[slotName]
	local _, itemCategory = tradeHelpers.getTradeCategory(slotName, slot and self.itemsTab.items[slot.selItemId])
	local seen = { }
	local pseudo = { }
	for _, cat in ipairs(tradeHelpers.getTradeStats() or { }) do
		if cat.id == "pseudo" then
			for _, entry in ipairs(cat.entries or { }) do
				local skip = false
				for _, pattern in ipairs(ignoredPseudo) do
					if entry.id:find(pattern) then
						skip = true
					end
				end
				if not skip and not seen[entry.id] then
					seen[entry.id] = true
					table.insert(pseudo, { label = colorCodes.MEMORY .. entry.text .. " ^7(total)", tradeId = entry.id, rank = pseudoRank(entry.text), sortText = entry.text })
				end
			end
		end
	end
	-- Most useful totals first (life, resistances, attributes), then the rest alphabetically
	table.sort(pseudo, function(a, b)
		if a.rank ~= b.rank then
			return a.rank < b.rank
		end
		return a.sortText < b.sortText
	end)
	for _, entry in ipairs(pseudo) do
		table.insert(list, entry)
	end
		self.modData = self.modData or LoadModule("Data/QueryMods.lua")
	for _, modType in ipairs({ "Explicit", "Implicit" }) do
		local mods = { }
		for _, modData in pairs(self.modData[modType] or { }) do
			if itemCategory and modData[itemCategory] ~= nil and modData.tradeMod and not seen[modData.tradeMod.id] then
				seen[modData.tradeMod.id] = true
				table.insert(mods, { label = colorCodes.MAGIC .. modData.tradeMod.text .. (modType == "Implicit" and " ^x989654(implicit)" or ""), tradeId = modData.tradeMod.id, sortText = modData.tradeMod.text })
			end
		end
		table.sort(mods, function(a, b) return a.sortText < b.sortText end)
		for _, mod in ipairs(mods) do
			table.insert(list, mod)
		end
	end
	return list
end

function SimpleUpgradeFinderClass:Open(slotName)
	local controls = { }
	local slotList = self:GetSlotList()
	local goalList = { }
	for _, goal in ipairs(SimpleVerdict.goals) do
		t_insert(goalList, { label = goal.label, id = goal.id })
	end

	controls.intro = new("LabelControl"):LabelControl(nil, { 0, 30, 0, 16 }, "^7Tell us what to shop for. We'll search the official trade site for you.")
	controls.slotLabel = new("LabelControl"):LabelControl({ "TOPRIGHT", nil, "TOPLEFT" }, { 150, 62, 0, 16 }, "^7Slot:")
	controls.slot = new("DropDownControl"):DropDownControl({ "TOPLEFT", nil, "TOPLEFT" }, { 160, 60, 220, 20 }, slotList)
	if slotName then
		controls.slot:SelByValue(slotName, "slotName")
	end
	controls.goalLabel = new("LabelControl"):LabelControl({ "TOPRIGHT", nil, "TOPLEFT" }, { 150, 92, 0, 16 }, "^7I want:")
	controls.goal = new("DropDownControl"):DropDownControl({ "TOPLEFT", nil, "TOPLEFT" }, { 160, 90, 220, 20 }, goalList)
	controls.goal:SelByValue(self.lastGoal, "id")
	controls.goal.tooltipText = "Balanced: damage and survivability count equally.\nMore damage / Tankier: lean one way.\nFix resists: favour items that close resistance gaps."
	controls.budgetLabel = new("LabelControl"):LabelControl({ "TOPRIGHT", nil, "TOPLEFT" }, { 150, 122, 0, 16 }, "^7Budget up to:")
	controls.budget = new("EditControl"):EditControl({ "TOPLEFT", nil, "TOPLEFT" }, { 160, 120, 70, 20 }, tostring(self.lastBudget), nil, "%D")
	controls.currency = new("DropDownControl"):DropDownControl({ "LEFT", controls.budget, "RIGHT" }, { 6, 0, 144, 20 }, self.currencies)
	controls.currency.selIndex = self.lastCurrency
	-- "Must have": stats the user insists on, each with an optional minimum
	controls.requiredLabel = new("LabelControl"):LabelControl({ "TOPRIGHT", nil, "TOPLEFT" }, { 150, 154, 0, 16 }, "^7Must have:")
	controls.requiredHint = new("LabelControl"):LabelControl({ "TOPLEFT", nil, "TOPLEFT" }, { 160, 154, 0, 14 }, SimpleTheme.colors.textDim .. "(optional) type to search, e.g. \"life\" or \"resistance\"")
	local requiredStats = { }
	local function refreshRequiredLists()
		local slot = controls.slot:GetSelValue()
		local statList = self:GetRequiredStatList(slot and slot.slotName)
		for i = 1, self.maxRequired do
			controls["required" .. i]:SetList(statList)
			controls["required" .. i].selIndex = 1
			controls["requiredMin" .. i]:SetText("")
			requiredStats[i] = nil
		end
	end
	for i = 1, self.maxRequired do
		local rowY = 152 + i * 26
		controls["required" .. i] = new("DropDownControl"):DropDownControl({ "TOPLEFT", nil, "TOPLEFT" }, { 30, rowY, 380, 20 }, { }, function(index, value)
			requiredStats[i] = value.tradeId and { label = value.label, tradeId = value.tradeId } or nil
		end, nil, true)
		controls["required" .. i].shown = function()
			return i == 1 or requiredStats[i - 1] ~= nil
		end
		controls["requiredMin" .. i] = new("EditControl"):EditControl({ "LEFT", controls["required" .. i], "RIGHT" }, { 6, 0, 70, 20 }, "", nil, "%D")
		controls["requiredMin" .. i]:SetPlaceholder("min")
		controls["requiredMin" .. i].shown = function()
			return requiredStats[i] ~= nil
		end
		controls["requiredMin" .. i].tooltipText = "Lowest value you'll accept (leave empty for any)."
	end
	controls.slot.selFunc = function()
		refreshRequiredLists()
	end
	refreshRequiredLists()
	local notesY = 152 + (self.maxRequired + 1) * 26 + 4
	controls.note = new("LabelControl"):LabelControl(nil, { 0, notesY, 0, 14 }, colorCodes.TIP .. "Results open in the Trader, best value first. Sign in under Import to see them here;")
	controls.note2 = new("LabelControl"):LabelControl(nil, { 0, notesY + 16, 0, 14 }, colorCodes.TIP .. "otherwise you get a trade-site link. Only instant-buyout listings are shown.")
	controls.search = new("ButtonControl"):ButtonControl({ "BOTTOM", nil, "BOTTOM" }, { -50, -10, 90, 20 }, "Search", function()
		local slot = controls.slot:GetSelValue()
		local goal = controls.goal:GetSelValue()
		local budget = tonumber(controls.budget.buf)
		self.lastGoal = goal.id
		self.lastBudget = budget or self.lastBudget
		self.lastCurrency = controls.currency.selIndex
		local required = { }
		for i = 1, self.maxRequired do
			if requiredStats[i] then
				table.insert(required, { label = requiredStats[i].label, tradeId = requiredStats[i].tradeId, value = tonumber(controls["requiredMin" .. i].buf) })
			end
		end
		main:ClosePopup()
		self:Run(slot.slotName, goal.id, budget, self.currencies[controls.currency.selIndex], required)
	end)
	controls.search.enabled = function()
		return controls.slot:GetSelValue() ~= nil
	end
	controls.cancel = new("ButtonControl"):ButtonControl({ "BOTTOM", nil, "BOTTOM" }, { 50, -10, 90, 20 }, "Cancel", function()
		main:ClosePopup()
	end)
	return main:OpenPopup(520, notesY + 70, "Find me an upgrade", controls, "search")
end

-- Runs the search through the existing Trader. Returns false when the slot isn't available.
function SimpleUpgradeFinderClass:Run(slotName, goalId, budget, currency, requiredMods)
	local tradeQuery = self.itemsTab.tradeQuery
	if self.itemsTab.build.simpleProgress then
		self.itemsTab.build.simpleProgress.searched = true
	end
	tradeQuery.statSortSelectionList = SimpleVerdict.TradeWeights(goalId)
	-- "Stat Value / Price": best value for money first
	tradeQuery.pbItemSortSelectionIndex = 2
	-- Instant buyout: no whispering or waiting for sellers
	tradeQuery.tradeTypeIndex = 1
	tradeQuery:PriceItem()

	local rowIdx
	for idx, slotTbl in pairs(tradeQuery.slotTables) do
		if slotTbl.slotName == slotName then
			rowIdx = idx
			break
		end
	end
	if not rowIdx then
		tradeQuery:SetNotice(tradeQuery.controls.pbNotice, "^7The Trader has no row for " .. slotName .. ". Use 'Find best' on the row you want.")
		return false
	end

	self.pending = {
		rowIdx = rowIdx,
		frames = 0,
		options = {
			maxPrice = budget,
			maxPriceType = currency and currency.id,
			includeCorrupted = true,
			includeMirrored = false,
			statWeights = tradeQuery.statSortSelectionList,
			requiredMods = requiredMods and #requiredMods > 0 and requiredMods or nil,
		},
	}
	tradeQuery:SetNotice(tradeQuery.controls.pbNotice, "^7Finding upgrades for your " .. slotName .. "...")
	main.onFrameFuncs["SimpleUpgradeFinder"] = function()
		self:Poll()
	end
	return true
end

-- Waits for the Trader to have a league, then presses "Find best" for the chosen row
function SimpleUpgradeFinderClass:Poll()
	local pending = self.pending
	local tradeQuery = self.itemsTab.tradeQuery
	if not pending then
		main.onFrameFuncs["SimpleUpgradeFinder"] = nil
		return
	end
	pending.frames = pending.frames + 1
	if not tradeQuery.pbLeague then
		if pending.frames > 1800 then
			tradeQuery:SetNotice(tradeQuery.controls.pbNotice, "Error: couldn't load the league list from pathofexile.com")
			self.pending = nil
		end
		return
	end
	-- Match the league of the imported character, if we know it
	local wantLeague = self.itemsTab.build.importTab.lastLeague
	if wantLeague and tradeQuery.pbLeague ~= wantLeague then
		for index, league in ipairs(tradeQuery.itemsTab.leagueDropList) do
			if league == wantLeague then
				tradeQuery.controls.league:SetSel(index)
				break
			end
		end
	end
	local button = tradeQuery.controls["bestButton" .. pending.rowIdx]
	self.pending = nil
	main.onFrameFuncs["SimpleUpgradeFinder"] = nil
	if button and tradeQuery.tradeQueryGenerator then
		tradeQuery.tradeQueryGenerator.simpleOptions = pending.options
		button.onClick()
	end
end
