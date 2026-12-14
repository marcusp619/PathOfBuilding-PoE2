-- Path of Building
--
-- Class: Simple Checklist Control
-- Simple mode: the "Getting started" list in the side bar. Each row ticks itself off and
-- jumps to the right screen when clicked. Steps are defined in Build.lua (buildMode.simpleChecklist).
--
local m_floor = math.floor

---@class SimpleChecklistControl: Control
local SimpleChecklistClass = newClass("SimpleChecklistControl", "Control")

local HEADER_HEIGHT = 22
local ROW_HEIGHT = 20

function SimpleChecklistClass:SimpleChecklistControl(anchor, rect, build)
	self:Control(anchor, rect)
	self.build = build
	self.shown = function()
		return main.simpleMode
	end
	self.height = function()
		return HEADER_HEIGHT + #build.simpleChecklist * ROW_HEIGHT + 4
	end
	return self
end

function SimpleChecklistClass:IsMouseOver()
	return self:IsShown() and self:IsMouseInBounds()
end

function SimpleChecklistClass:CountDone()
	local done = 0
	for _, step in ipairs(self.build.simpleChecklist) do
		if step.done(self.build) then
			done = done + 1
		end
	end
	return done
end

-- What the mouse is over: "TOUR", a step index, or nil
function SimpleChecklistClass:GetHover()
	if not self:IsMouseOver() then
		return nil
	end
	local x, y = self:GetPos()
	local width = self:GetSize()
	local cursorX, cursorY = GetCursorPos()
	if cursorY < y + HEADER_HEIGHT then
		if cursorX > x + width - 110 then
			return "TOUR"
		end
		return nil
	end
	local index = m_floor((cursorY - y - HEADER_HEIGHT) / ROW_HEIGHT) + 1
	if self.build.simpleChecklist[index] then
		return index
	end
end

function SimpleChecklistClass:Draw(viewPort)
	local x, y = self:GetPos()
	local width, height = self:GetSize()
	local steps = self.build.simpleChecklist
	local hover = self:GetHover()

	-- Panel
	SetDrawColor(0.25, 0.25, 0.25)
	DrawImage(nil, x, y, width, height)
	SetDrawColor(0.06, 0.06, 0.06)
	DrawImage(nil, x + 1, y + 1, width - 2, height - 2)

	-- Header: title, progress, and the tour link
	local done = self:CountDone()
	DrawString(x + 8, y + 4, "LEFT", 16, "VAR BOLD", "^7Getting started")
	DrawString(x + 128, y + 5, "LEFT", 14, "VAR", SimpleTheme.colors.textDim .. string.format("%d of %d done", done, #steps))
	local tourColor = hover == "TOUR" and "^xFFFFFF" or SimpleTheme.colors.textGold
	DrawString(x + width - 8, y + 5, "RIGHT_X", 14, "VAR", tourColor .. "Show me around")
	-- Progress bar under the header
	SetDrawColor(0.2, 0.2, 0.2)
	DrawImage(nil, x + 8, y + HEADER_HEIGHT - 2, width - 16, 2)
	local gold = SimpleTheme.colors.gold
	SetDrawColor(gold[1], gold[2], gold[3] + 0.0001)
	DrawImage(nil, x + 8, y + HEADER_HEIGHT - 2, m_floor((width - 16) * done / #steps), 2)

	for index, step in ipairs(steps) do
		local rowY = y + HEADER_HEIGHT + (index - 1) * ROW_HEIGHT + 2
		local isDone = step.done(self.build)
		if hover == index then
			SetDrawColor(0.16, 0.16, 0.16)
			DrawImage(nil, x + 2, rowY, width - 4, ROW_HEIGHT)
		end
		-- Tick box
		if isDone then
			SetDrawColor(0.2, 1, 0.47)
			DrawImage(nil, x + 9, rowY + 5, 10, 10)
			SetDrawColor(0.06, 0.06, 0.06)
			DrawImage(nil, x + 12, rowY + 8, 4, 4)
		else
			SetDrawColor(0.6, 0.6, 0.6)
			DrawImage(nil, x + 9, rowY + 5, 10, 10)
			SetDrawColor(0.06, 0.06, 0.06)
			DrawImage(nil, x + 10, rowY + 6, 8, 8)
		end
		local textColor = isDone and "^x808080" or (hover == index and "^xFFFFFF" or "^xDDDDDD")
		DrawString(x + 26, rowY + 2, "LEFT", 16, "VAR", textColor .. step.label)
		if hover == index and not isDone then
			DrawString(x + width - 8, rowY + 3, "RIGHT_X", 14, "VAR", SimpleTheme.colors.textGold .. "go")
		end
	end
	SetDrawColor(1, 1, 1)

	-- Hover help for the row under the mouse
	if type(hover) == "number" and steps[hover].tip and not main.popups[1] then
		local tooltip = self.tooltip or new("Tooltip"):Tooltip()
		self.tooltip = tooltip
		if tooltip:CheckForUpdate(hover) then
			tooltip:AddLine(14, "^7" .. steps[hover].tip)
		end
		SetDrawLayer(nil, 100)
		tooltip:Draw(x, y + HEADER_HEIGHT + (hover - 1) * ROW_HEIGHT + 2, width, ROW_HEIGHT, viewPort)
		SetDrawLayer(nil, 0)
	end
end

function SimpleChecklistClass:OnKeyDown(key)
	if key ~= "LEFTBUTTON" then
		return
	end
	local hover = self:GetHover()
	if hover == "TOUR" then
		self.build.viewMode = "ITEMS"
		self.build.itemsTab:StartSimpleTour()
	elseif type(hover) == "number" then
		self.build.simpleChecklist[hover].go(self.build)
	end
end
