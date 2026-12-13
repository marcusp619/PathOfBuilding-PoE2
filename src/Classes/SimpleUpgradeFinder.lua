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
	controls.note = new("LabelControl"):LabelControl(nil, { 0, 156, 0, 14 }, colorCodes.TIP .. "Results open in the Trader, best value first. Sign in under Import to see them here;")
	controls.note2 = new("LabelControl"):LabelControl(nil, { 0, 172, 0, 14 }, colorCodes.TIP .. "otherwise you get a trade-site link. Only instant-buyout listings are shown.")
	controls.search = new("ButtonControl"):ButtonControl({ "BOTTOM", nil, "BOTTOM" }, { -50, -10, 90, 20 }, "Search", function()
		local slot = controls.slot:GetSelValue()
		local goal = controls.goal:GetSelValue()
		local budget = tonumber(controls.budget.buf)
		self.lastGoal = goal.id
		self.lastBudget = budget or self.lastBudget
		self.lastCurrency = controls.currency.selIndex
		main:ClosePopup()
		self:Run(slot.slotName, goal.id, budget, self.currencies[controls.currency.selIndex])
	end)
	controls.search.enabled = function()
		return controls.slot:GetSelValue() ~= nil
	end
	controls.cancel = new("ButtonControl"):ButtonControl({ "BOTTOM", nil, "BOTTOM" }, { 50, -10, 90, 20 }, "Cancel", function()
		main:ClosePopup()
	end)
	return main:OpenPopup(520, 230, "Find me an upgrade", controls, "search")
end

-- Runs the search through the existing Trader. Returns false when the slot isn't available.
function SimpleUpgradeFinderClass:Run(slotName, goalId, budget, currency)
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
