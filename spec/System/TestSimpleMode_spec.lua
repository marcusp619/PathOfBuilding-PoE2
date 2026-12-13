describe("Simple mode", function()
	local originalSimpleMode, originalSave

	before_each(function()
		originalSimpleMode = main.simpleMode
		originalSave = main.SaveSettings
		main.SaveSettings = function() end
		newBuild()
	end)

	after_each(function()
		main.simpleMode = originalSimpleMode
		main.SaveSettings = originalSave
		main.simpleStartAction = nil
	end)

	it("hides expert tabs and shows the fight picker", function()
		build:SetSimpleMode(true)
		runCallback("OnFrame")
		assert.is_false(build.controls.modeConfig:IsShown())
		assert.is_false(build.controls.modeCalcs:IsShown())
		assert.is_true(build.controls.simpleFight:IsShown())
		assert.are.equal("Gear", build.controls.modeItems:GetProperty("label"))
	end)

	it("restores every tab in Advanced view", function()
		build:SetSimpleMode(false)
		runCallback("OnFrame")
		assert.is_true(build.controls.modeConfig:IsShown())
		assert.is_true(build.controls.modeCompare:IsShown())
		assert.is_false(build.controls.simpleFight:IsShown())
		assert.are.equal("Items", build.controls.modeItems:GetProperty("label"))
	end)

	it("moves off a hidden tab when switching to Simple", function()
		build:SetSimpleMode(false)
		build.viewMode = "CALCS"
		build:SetSimpleMode(true)
		assert.are.equal("ITEMS", build.viewMode)
	end)

	it("sets the boss configuration from the fight picker", function()
		build:SetSimpleMode(true)
		build:SetSimpleFight("None")
		runCallback("OnFrame")
		assert.are.equal("None", build.configTab.input.enemyIsBoss)
		assert.are.equal("Fighting: Maps", build.controls.simpleFight:GetSelValueByKey("label"))
		build:SetSimpleFight("Boss")
		runCallback("OnFrame")
		assert.are.equal("Boss", build.configTab.input.enemyIsBoss)
	end)

	it("opens Import from the start screen buttons", function()
		build:SetSimpleMode(true)
		main.simpleStartAction = "PASTE"
		runCallback("OnFrame")
		assert.are.equal("IMPORT", build.viewMode)
		assert.is_nil(main.simpleStartAction)
	end)

	it("draws the build screen in both modes without errors", function()
		for _, state in ipairs({ true, false }) do
			build:SetSimpleMode(state)
			for _, mode in ipairs({ "ITEMS", "TREE", "SKILLS", "IMPORT" }) do
				build.viewMode = mode
				runCallback("OnFrame")
			end
		end
	end)

	it("draws the build list with the start buttons", function()
		main.simpleMode = true
		main:SetMode("LIST")
		runCallback("OnFrame")
		runCallback("OnFrame")
		local list = main.modes["LIST"]
		assert.is_true(list.controls.startCharacter:IsShown())
		main.simpleMode = false
		runCallback("OnFrame")
		assert.is_false(list.controls.startCharacter:IsShown())
	end)
end)
