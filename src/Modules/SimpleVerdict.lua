-- Path of Building
--
-- Module: Simple Verdict
-- Simple mode: turns a before/after calculation into a plain-language
-- "is this item better?" verdict. Pure logic, no UI, so it can be tested headless.
--
local m_abs = math.abs
local s_format = string.format
local t_insert = table.insert

SimpleVerdict = { }

-- Net score (weighted % change) needed before we call something an upgrade or downgrade.
SimpleVerdict.threshold = 3

-- How much damage vs survivability counts for each goal.
SimpleVerdict.goals = {
	{ id = "BALANCED", label = "Balanced", damage = 0.5, survival = 0.5 },
	{ id = "DAMAGE", label = "More damage", damage = 0.8, survival = 0.2 },
	{ id = "TANKY", label = "Tankier", damage = 0.2, survival = 0.8 },
}
local goalById = { }
for _, goal in ipairs(SimpleVerdict.goals) do
	goalById[goal.id] = goal
end

local elements = {
	{ stat = "Fire", label = "Fire" },
	{ stat = "Cold", label = "Cold" },
	{ stat = "Lightning", label = "Lightning" },
}
local attributes = {
	{ req = "ReqStr", have = "Str", label = "Strength" },
	{ req = "ReqDex", have = "Dex", label = "Dexterity" },
	{ req = "ReqInt", have = "Int", label = "Intelligence" },
}

-- The damage number Simple mode uses: full DPS when PoB has it, otherwise combined DPS.
function SimpleVerdict.DamageOf(output)
	if not output then
		return 0
	end
	if (output.FullDPS or 0) > 0 then
		return output.FullDPS
	end
	return output.CombinedDPS or 0
end

function SimpleVerdict.SurvivalOf(output)
	return output and output.TotalEHP or 0
end

-- Percent change from base to new. Returns nil when there is nothing to compare against.
local function percentChange(base, new)
	if base > 0 then
		return (new - base) / base * 100
	elseif new > 0 then
		-- From nothing to something: count it as a large gain without inventing a huge number.
		return 100
	end
	return nil
end

local function isMet(output, attr)
	return (output[attr.req] or 0) <= (output[attr.have] or 0)
end

-- Problems a beginner must not miss, whatever the damage number says.
function SimpleVerdict.Warnings(baseOutput, newOutput)
	local warnings = { }
	for _, elem in ipairs(elements) do
		local key = elem.stat .. "Resist"
		local maxKey = elem.stat .. "ResistMax"
		local baseRes = baseOutput[key]
		local newRes = newOutput[key]
		local newMax = newOutput[maxKey] or baseOutput[maxKey]
		if baseRes and newRes and newMax and newRes < baseRes and newRes < newMax then
			t_insert(warnings, s_format("%s resistance drops to %d%% (max %d%%)", elem.label, newRes, newMax))
		end
	end
	for _, attr in ipairs(attributes) do
		if isMet(baseOutput, attr) and not isMet(newOutput, attr) then
			t_insert(warnings, s_format("You won't meet a %s requirement (%d needed, %d have)", attr.label, newOutput[attr.req] or 0, newOutput[attr.have] or 0))
		end
	end
	local baseSpirit = baseOutput.SpiritUnreserved
	local newSpirit = newOutput.SpiritUnreserved
	if baseSpirit and newSpirit and baseSpirit >= 0 and newSpirit < 0 then
		t_insert(warnings, s_format("Not enough Spirit for your skills (%d short)", -newSpirit))
	end
	return warnings
end

-- Compare two calculation outputs.
-- Returns a table: verdict ("UPGRADE", "SIDEGRADE", "DOWNGRADE"), hasWarnings, damagePct, survivalPct,
-- score, warnings, damageKnown.
-- Filling an empty slot with anything that helps counts as an upgrade (emptySlot = true).
function SimpleVerdict.Evaluate(baseOutput, newOutput, goalId, emptySlot)
	local goal = goalById[goalId or "BALANCED"] or goalById.BALANCED
	local result = { }
	result.damagePct = percentChange(SimpleVerdict.DamageOf(baseOutput), SimpleVerdict.DamageOf(newOutput))
	result.survivalPct = percentChange(SimpleVerdict.SurvivalOf(baseOutput), SimpleVerdict.SurvivalOf(newOutput))
	result.damageKnown = result.damagePct ~= nil

	if result.damagePct and result.survivalPct then
		result.score = result.damagePct * goal.damage + result.survivalPct * goal.survival
	else
		result.score = result.damagePct or result.survivalPct or 0
	end

	local threshold = emptySlot and 0 or SimpleVerdict.threshold
	if result.score > threshold then
		result.verdict = "UPGRADE"
	elseif result.score < -threshold then
		result.verdict = "DOWNGRADE"
	else
		result.verdict = "SIDEGRADE"
	end

	result.warnings = SimpleVerdict.Warnings(baseOutput, newOutput)
	result.hasWarnings = #result.warnings > 0
	return result
end

-- Tooltip-ready lines for a result. Colours use PoB's existing colour codes.
local function formatPct(pct)
	if not pct then
		return colorCodes.DISABLED .. "n/a"
	end
	if m_abs(pct) < 0.05 then
		return "^7no change"
	end
	local color = pct > 0 and colorCodes.POSITIVE or colorCodes.NEGATIVE
	return s_format("%s%+.1f%%", color, pct)
end

local verdictText = {
	UPGRADE = { "[+] Upgrade", "POSITIVE" },
	SIDEGRADE = { "[=] Sidegrade", "TIP" },
	DOWNGRADE = { "[-] Downgrade", "NEGATIVE" },
}

function SimpleVerdict.FormatLines(result, slotLabel)
	local lines = { }
	local text, color = unpack(verdictText[result.verdict])
	if result.hasWarnings and result.verdict ~= "DOWNGRADE" then
		text = text .. ", but..."
		color = "WARNING"
	end
	if slotLabel then
		text = text .. "^7  (vs " .. slotLabel .. ")"
	end
	t_insert(lines, { size = 20, text = colorCodes[color] .. text })
	if result.damageKnown then
		t_insert(lines, { size = 16, text = "^7Damage: " .. formatPct(result.damagePct) })
	else
		t_insert(lines, { size = 16, text = colorCodes.DISABLED .. "Damage: PoB can't fully calculate this build's damage" })
	end
	t_insert(lines, { size = 16, text = "^7Survivability: " .. formatPct(result.survivalPct) })
	if result.hasWarnings then
		for _, warning in ipairs(result.warnings) do
			t_insert(lines, { size = 16, text = colorCodes.WARNING .. "! " .. warning })
		end
	else
		t_insert(lines, { size = 16, text = "^7Resists & requirements: " .. colorCodes.POSITIVE .. "OK" })
	end
	return lines
end

return SimpleVerdict
