-- Path of Building
--
-- Module: Simple Theme
-- Simple mode look: a dark navy palette with gold accents (inspired by mobalytics.gg).
-- PoB draws every box, border and fill as a plain rectangle in a few shades of grey. While
-- Simple mode is on, those grey rectangles are recoloured here, in one place. Textured images
-- (tree art, item icons) and text are never touched, so item and stat colours stay the same.
--
local realSetDrawColor = SetDrawColor
local realDrawImage = DrawImage
local realDrawImageQuad = DrawImageQuad

SimpleTheme = { }

local function hex(h, a)
	return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255, a }
end

SimpleTheme.colors = {
	page = hex("12121F"),
	card = hex("1A1A29"),
	cardRaised = hex("222236"),
	border = hex("34344F"),
	borderStrong = hex("44446A"),
	gold = hex("F2BF43"),
	textMuted = "^xA9A9B8",
	textDim = "^x7E7E8F",
	textGold = "^xF2BF43",
}

-- Grey level PoB asked for -> themed colour (untextured rectangles only)
local greyMap = {
	{ 0.00, hex("1A1A29") }, -- control fills, list backgrounds
	{ 0.05, hex("171726") }, -- stat list background
	{ 0.06, hex("1A1A29") }, -- Simple mode panels
	{ 0.10, hex("161624") }, -- side bar, popup background
	{ 0.15, hex("222236") }, -- raised rows
	{ 0.16, hex("26263C") }, -- hovered rows
	{ 0.20, hex("1D1D2E") }, -- top bar
	{ 0.25, hex("2E2E46") }, -- panel borders
	{ 0.33, hex("33334C") }, -- disabled borders, pressed fills
	{ 0.50, hex("3B3B58") }, -- normal borders
	{ 0.60, hex("4A4A68") }, -- light dividers
	{ 0.66, hex("2E2E46") }, -- stat list border
	{ 0.75, hex("4A4A68") },
	{ 0.80, hex("3B3B58") }, -- popup border
	{ 0.85, hex("2A2A40") }, -- separators between panes
	{ 1.00, hex("F2BF43") }, -- hover and active outlines become gold
}

local current = { 1, 1, 1, 1 }
local currentIsGrey = true

function SimpleTheme.IsActive()
	return main and main.simpleMode
end

local function themedFor(r, a)
	for _, entry in ipairs(greyMap) do
		if math.abs(entry[1] - r) < 0.005 then
			local c = entry[2]
			return c[1], c[2], c[3], a
		end
	end
end

function SetDrawColor(r, g, b, a)
	if type(r) == "number" then
		current[1], current[2], current[3], current[4] = r, g or r, b or r, a or 1
		currentIsGrey = current[1] == current[2] and current[2] == current[3]
	else
		currentIsGrey = false
	end
	return realSetDrawColor(r, g, b, a)
end

local function withTheme(drawFunc, handle, ...)
	if handle == nil and currentIsGrey and SimpleTheme.IsActive() then
		local r, g, b, a = themedFor(current[1], current[4])
		if r then
			realSetDrawColor(r, g, b, a)
			drawFunc(handle, ...)
			realSetDrawColor(current[1], current[2], current[3], current[4])
			return
		end
	end
	return drawFunc(handle, ...)
end

function DrawImage(handle, ...)
	return withTheme(realDrawImage, handle, ...)
end

function DrawImageQuad(handle, ...)
	return withTheme(realDrawImageQuad, handle, ...)
end

-- Draws a pill-style tab marker: gold underline under the active tab
function SimpleTheme.DrawActiveTab(x, y, width, height)
	local gold = SimpleTheme.colors.gold
	realSetDrawColor(gold[1], gold[2], gold[3])
	realDrawImage(nil, x + 2, y + height - 2, width - 4, 2)
	realSetDrawColor(current[1], current[2], current[3], current[4])
end

return SimpleTheme
