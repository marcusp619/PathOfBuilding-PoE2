describe("Simple mode verdict", function()
	local function output(overrides)
		local o = {
			FullDPS = 1000, CombinedDPS = 900, TotalEHP = 5000,
			FireResist = 75, FireResistMax = 75,
			ColdResist = 75, ColdResistMax = 75,
			LightningResist = 75, LightningResistMax = 75,
			ReqStr = 50, Str = 60, ReqDex = 0, Dex = 20, ReqInt = 0, Int = 20,
			SpiritUnreserved = 10,
		}
		for k, v in pairs(overrides or { }) do
			o[k] = v
		end
		return o
	end

	it("calls a clear gain an upgrade", function()
		local r = SimpleVerdict.Evaluate(output(), output({ FullDPS = 1200 }))
		assert.are.equal("UPGRADE", r.verdict)
		assert.are.near(20, r.damagePct, 0.001)
		assert.are.near(0, r.survivalPct, 0.001)
		assert.is_false(r.hasWarnings)
	end)

	it("calls a small mixed change a sidegrade", function()
		local r = SimpleVerdict.Evaluate(output(), output({ FullDPS = 1040, TotalEHP = 4900 }))
		assert.are.equal("SIDEGRADE", r.verdict)
	end)

	it("calls a clear loss a downgrade", function()
		local r = SimpleVerdict.Evaluate(output(), output({ FullDPS = 800, TotalEHP = 4500 }))
		assert.are.equal("DOWNGRADE", r.verdict)
	end)

	it("weights damage and survivability by goal", function()
		local base, new = output(), output({ FullDPS = 1100, TotalEHP = 4600 }) -- +10% dmg, -8% ehp
		assert.are.equal("UPGRADE", SimpleVerdict.Evaluate(base, new, "DAMAGE").verdict)
		assert.are.equal("DOWNGRADE", SimpleVerdict.Evaluate(base, new, "TANKY").verdict)
		assert.are.equal("SIDEGRADE", SimpleVerdict.Evaluate(base, new, "BALANCED").verdict)
	end)

	it("treats any gain into an empty slot as an upgrade", function()
		local base, new = output(), output({ TotalEHP = 5100 }) -- +2% ehp only
		assert.are.equal("SIDEGRADE", SimpleVerdict.Evaluate(base, new).verdict)
		assert.are.equal("UPGRADE", SimpleVerdict.Evaluate(base, new, nil, true).verdict)
	end)

	it("falls back to combined DPS when full DPS is missing", function()
		local r = SimpleVerdict.Evaluate(output({ FullDPS = 0 }), output({ FullDPS = 0, CombinedDPS = 1080 }))
		assert.are.near(20, r.damagePct, 0.001)
	end)

	it("judges on survivability alone when damage can't be calculated", function()
		local r = SimpleVerdict.Evaluate(output({ FullDPS = 0, CombinedDPS = 0 }), output({ FullDPS = 0, CombinedDPS = 0, TotalEHP = 5500 }))
		assert.is_false(r.damageKnown)
		assert.are.equal("UPGRADE", r.verdict)
	end)

	it("warns when a capped resistance drops below its maximum", function()
		local r = SimpleVerdict.Evaluate(output(), output({ FullDPS = 1500, FireResist = 60 }))
		assert.are.equal("UPGRADE", r.verdict)
		assert.is_true(r.hasWarnings)
		assert.matches("Fire resistance drops to 60%", r.warnings[1], nil, true)
	end)

	it("does not warn when an over-capped resistance stays capped", function()
		local r = SimpleVerdict.Evaluate(output(), output({ ColdResist = 75 }))
		assert.is_false(r.hasWarnings)
	end)

	it("warns about a newly unmet attribute requirement", function()
		local r = SimpleVerdict.Evaluate(output(), output({ ReqStr = 80 }))
		assert.is_true(r.hasWarnings)
		assert.matches("Strength requirement", r.warnings[1], nil, true)
	end)

	it("warns when Spirit runs out", function()
		local r = SimpleVerdict.Evaluate(output(), output({ SpiritUnreserved = -15 }))
		assert.matches("15 short", r.warnings[1], nil, true)
	end)

	it("formats an upgrade with a warning as 'Upgrade, but...'", function()
		local r = SimpleVerdict.Evaluate(output(), output({ FullDPS = 1500, FireResist = 60 }))
		local lines = SimpleVerdict.FormatLines(r, "Ring 1")
		assert.matches("Upgrade, but...", lines[1].text, nil, true)
		assert.matches("Ring 1", lines[1].text, nil, true)
	end)

	it("works on a real build calculation", function()
		newBuild()
		build.skillsTab:PasteSocketGroup("Fireball 20/0  1")
		runCallback("OnFrame")
		local calcFunc, calcBase = build.calcsTab:GetMiscCalculator()
		local item = new("Item"):Item("Rarity: RARE\nTest Loop\nRuby Ring\nImplicits: 1\n+20% to Fire Resistance\n+40 to maximum Life")
		local newOutput = calcFunc({ repSlotName = "Ring 1", repItem = item })
		local r = SimpleVerdict.Evaluate(calcBase, newOutput)
		assert.are.equal("UPGRADE", r.verdict)
		assert.truthy(r.survivalPct > 0)
	end)

	describe("item tooltip", function()
		local originalSimpleMode

		before_each(function()
			originalSimpleMode = main.simpleMode
			newBuild()
			build.skillsTab:PasteSocketGroup("Fireball 20/0  1")
			runCallback("OnFrame")
			build.itemsTab:CreateDisplayItemFromRaw("Rarity: RARE\nTest Loop\nRuby Ring\nImplicits: 1\n+20% to Fire Resistance\n+40 to maximum Life")
		end)

		after_each(function()
			main.simpleMode = originalSimpleMode
		end)

		local function tooltipText()
			local tooltip = new("Tooltip"):Tooltip()
			build.itemsTab:AddItemTooltip(tooltip, build.itemsTab.displayItem)
			local text = { }
			for _, line in ipairs(tooltip.lines) do
				table.insert(text, line.text or "")
			end
			return table.concat(text, "\n")
		end

		it("shows the verdict in Simple mode", function()
			main.simpleMode = true
			local text = tooltipText()
			assert.matches("[+] Upgrade", text, nil, true)
			assert.matches("Survivability:", text, nil, true)
			assert.matches("Equipping this item in", text, nil, true)
		end)

		it("leaves the tooltip unchanged in Advanced mode", function()
			main.simpleMode = false
			local text = tooltipText()
			assert.is_nil(text:find("Upgrade", 1, true))
			assert.matches("Equipping this item in", text, nil, true)
		end)
	end)
end)
