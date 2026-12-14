describe("Simple mode gear tools", function()
	local originalSimpleMode, originalSave, originalTourDone

	local ringRaw = "Rarity: RARE\nTest Loop\nRuby Ring\nImplicits: 1\n+20% to Fire Resistance\n+40 to maximum Life"

	before_each(function()
		originalSimpleMode = main.simpleMode
		originalTourDone = main.simpleTourDone
		originalSave = main.SaveSettings
		main.SaveSettings = function() end
		main.simpleMode = true
		newBuild()
		build.skillsTab:PasteSocketGroup("Fireball 20/0  1")
		runCallback("OnFrame")
		-- headless runs have no Builds folder, so a temp-save error popup can appear; it isn't part of these tests
		while main.popups[1] do
			main:ClosePopup()
		end
	end)

	after_each(function()
		main.simpleMode = originalSimpleMode
		main.simpleTourDone = originalTourDone
		main.SaveSettings = originalSave
		main.onFrameFuncs["SimpleUpgradeFinder"] = nil
		while main.popups[1] do
			main:ClosePopup()
		end
	end)

	local function equipRing()
		build.itemsTab:CreateDisplayItemFromRaw(ringRaw)
		build.itemsTab:AddDisplayItem()
		runCallback("OnFrame")
	end

	describe("verdict helpers", function()
		it("counts lines PoB can't calculate", function()
			local item = new("Item"):Item("Rarity: RARE\nOdd Loop\nRuby Ring\n+40 to maximum Life\nThis line is not a real modifier")
			assert.are.equal(1, SimpleVerdict.CountUnsupported(item))
		end)

		it("gives trade weights for every goal", function()
			for _, goal in ipairs(SimpleVerdict.goals) do
				local weights = SimpleVerdict.TradeWeights(goal.id)
				assert.truthy(#weights >= 2)
				for _, w in ipairs(weights) do
					assert.truthy(w.stat and w.weightMult > 0)
				end
			end
		end)

		it("suggests fixing uncapped resistances first", function()
			local tips = SimpleVerdict.WhatToLookFor({ FireResist = 40, FireResistMax = 75, ColdResist = 75, ColdResistMax = 75, LightningResist = 75, LightningResistMax = 75, Life = 100, EnergyShield = 0 }, "Helmet")
			assert.matches("Fire Resistance", tips[1], nil, true)
			assert.matches("Maximum Life", tips[2], nil, true)
		end)

		it("reports a typical price band in the most common currency", function()
			local results = {
				{ currency = "exalted", amount = 2 }, { currency = "exalted", amount = 4 },
				{ currency = "exalted", amount = 6 }, { currency = "exalted", amount = 8 },
				{ currency = "divine", amount = 1 },
			}
			local low, high, currency = SimpleVerdict.PriceBand(results)
			assert.are.equal("exalted", currency)
			assert.are.equal(4, low)
			assert.are.equal(6, high)
			assert.matches("Typical asking price: 4-6 exalted", SimpleVerdict.FormatPriceBand(results), nil, true)
		end)

		it("warns when gear was imported days ago", function()
			equipRing()
			build.importTab.lastItemsImport = os.time() - 3 * 86400
			build.itemsTab:CreateDisplayItemFromRaw("Rarity: RARE\nOther Loop\nRuby Ring\n+60 to maximum Life")
			local tooltip = new("Tooltip"):Tooltip()
			build.itemsTab:AddItemTooltip(tooltip, build.itemsTab.displayItem)
			local found = false
			for _, line in ipairs(tooltip.lines) do
				if line.text and line.text:find("imported 3 days ago", 1, true) then
					found = true
				end
			end
			assert.is_true(found)
			assert.is_true(build.simpleProgress.checkedItem)
		end)
	end)

	describe("slot health", function()
		it("flags empty slots and picks one to shop first", function()
			equipRing()
			local state = SimpleGear.Complete(build.itemsTab)
			assert.is_true(state.done)
			assert.are.equal("EMPTY", state.results["Boots"].status)
			assert.are.equal("OK", state.results["Ring 1"].status)
			assert.truthy(state.results["Ring 1"].survivalPct > 0)
			assert.are.equal("Weapon 1", SimpleGear.GetShopFirst(build.itemsTab))
		end)

		it("starts over when the build changes", function()
			equipRing()
			SimpleGear.Complete(build.itemsTab)
			build.buildFlag = true
			runCallback("OnFrame")
			assert.is_nil(SimpleGear.GetShopFirst(build.itemsTab))
		end)

		it("explains a slot in plain words", function()
			equipRing()
			SimpleGear.Complete(build.itemsTab)
			local text = { }
			for _, line in ipairs(SimpleGear.SlotLines(build.itemsTab, "Boots")) do
				table.insert(text, line.text)
			end
			text = table.concat(text, "\n")
			assert.matches("This slot is empty", text, nil, true)
			assert.matches("Movement Speed", text, nil, true)
		end)

		it("works the slots out a little each frame on the Gear tab", function()
			equipRing()
			build.viewMode = "ITEMS"
			for _ = 1, 15 do
				runCallback("OnFrame")
			end
			assert.is_not_nil(SimpleGear.GetShopFirst(build.itemsTab))
		end)
	end)

	describe("find me an upgrade", function()
		it("opens a popup with the slot pre-selected", function()
			equipRing()
			build.itemsTab.simpleFinder:Open("Ring 1")
			assert.are.equal("Find me an upgrade", main.popups[1].title)
		end)

		it("runs the existing trader search with the chosen budget and goal, skipping its options popup", function()
			equipRing()
			local finder = build.itemsTab.simpleFinder
			local tradeQuery = build.itemsTab.tradeQuery
			assert.is_true(finder:Run("Ring 1", "TANKY", 7, finder.currencies[2]))
			assert.is_true(build.simpleProgress.searched)
			assert.are.equal(1.0, tradeQuery.statSortSelectionList[2].weightMult)
			local started
			tradeQuery.tradeQueryGenerator.StartQuery = function(_, slot, options)
				started = { slot = slot, options = options }
			end
			tradeQuery.pbLeague = "Standard"
			main.onFrameFuncs["SimpleUpgradeFinder"]()
			assert.is_not_nil(started)
			assert.are.equal("Ring 1", started.slot.slotName)
			assert.are.equal(7, started.options.maxPrice)
			assert.are.equal("divine", started.options.maxPriceType)
			assert.is_nil(main.onFrameFuncs["SimpleUpgradeFinder"])
			-- only the Trader popup is open; the query options popup was skipped
			assert.are.equal("Trader", main.popups[1].title)
		end)
	end)

	describe("find me an upgrade: must-have stats", function()
		it("lists the most useful totals first", function()
			local list = build.itemsTab.simpleFinder:GetRequiredStatList("Ring 1")
			assert.is_nil(list[1].tradeId)
			assert.matches("maximum Life", list[2].label, nil, true)
			assert.is_true(#list > 50)
		end)

		it("passes the stats the user picked to the trade search", function()
			equipRing()
			local finder = build.itemsTab.simpleFinder
			local tradeQuery = build.itemsTab.tradeQuery
			finder:Open("Ring 1")
			local controls = main.popups[1].controls
			assert.is_false(controls.required2:IsShown())
			controls.required1:SetSel(2)
			assert.is_true(controls.required2:IsShown())
			controls.requiredMin1:SetText("60")
			controls.search.onClick()
			local started
			tradeQuery.tradeQueryGenerator.StartQuery = function(_, slot, options)
				started = { slot = slot, options = options }
			end
			tradeQuery.pbLeague = "Standard"
			main.onFrameFuncs["SimpleUpgradeFinder"]()
			assert.is_not_nil(started)
			assert.are.equal(1, #started.options.requiredMods)
			assert.are.equal(60, started.options.requiredMods[1].value)
			assert.matches("life", started.options.requiredMods[1].tradeId)
		end)
	end)

	describe("tour and checklist", function()
		it("shows the tour once on the Gear tab and remembers when it's done", function()
			main.simpleTourDone = false
			build.viewMode = "ITEMS"
			runCallback("OnFrame")
			assert.is_true(build.itemsTab:IsSimpleTourActive())
			for _ = 1, #build.itemsTab.simpleTourSteps do
				build.itemsTab.controls.simpleTourNext.onClick()
			end
			assert.is_true(main.simpleTourDone)
			assert.is_false(build.itemsTab:IsSimpleTourActive())
			build.itemsTab:StartSimpleTour()
			assert.is_true(build.itemsTab:IsSimpleTourActive())
		end)

		it("ticks checklist steps as the user does them", function()
			local list = build.simpleChecklist
			assert.is_false(not not list[2].done(build))
			build.controls.simpleFight.selFunc(2, build.controls.simpleFight.list[2])
			assert.is_true(list[2].done(build))
			list[5].go(build)
			assert.is_true(list[5].done(build))
			assert.are.equal("IMPORT", build.viewMode)
		end)

		it("draws everything in Simple mode without errors", function()
			main.simpleTourDone = false
			equipRing()
			for _, mode in ipairs({ "ITEMS", "TREE", "SKILLS", "IMPORT" }) do
				build.viewMode = mode
				runCallback("OnFrame")
			end
		end)
	end)
end)
