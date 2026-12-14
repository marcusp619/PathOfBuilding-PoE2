-- Path of Building
--
-- Module: Simple Verdict
-- Simple mode: turns a before/after calculation into a plain-language
-- "is this item better?" verdict. Pure logic, no UI, so it can be tested headless.
--
local m_abs = math.abs
local m_min = math.min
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
	{ id = "RESISTS", label = "Fix resists", damage = 0.2, survival = 0.8 },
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
			t_insert(warnings, s_format("You won't meet the %s requirement (%d needed, %d have)", attr.label, newOutput[attr.req] or 0, newOutput[attr.have] or 0))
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

-- extra (optional): { unsupported = number of item lines PoB can't calculate, staleDays = days since gear import }
function SimpleVerdict.FormatLines(result, slotLabel, extra)
	extra = extra or { }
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
	if extra.unsupported and extra.unsupported > 0 then
		t_insert(lines, { size = 14, text = colorCodes.TIP .. s_format("%d red line%s: PoB can't calculate %s yet, so %s not counted above. Red doesn't mean bad.",
			extra.unsupported, extra.unsupported == 1 and "" or "s", extra.unsupported == 1 and "it" or "them", extra.unsupported == 1 and "it's" or "they're") })
	end
	if extra.staleDays and extra.staleDays >= 1 then
		t_insert(lines, { size = 14, text = colorCodes.WARNING .. s_format("Your gear was imported %d day%s ago. Re-import it (Import tab) so this compares against what you wear now.",
			extra.staleDays, extra.staleDays == 1 and "" or "s") })
	end
	return lines
end

-- Number of lines on an item that PoB can't calculate (shown in red in the tooltip).
function SimpleVerdict.CountUnsupported(item)
	local count = 0
	if not item then
		return 0
	end
	for key, list in pairs(item) do
		if type(key) == "string" and key:match("ModLines$") and type(list) == "table" then
			for _, modLine in ipairs(list) do
				if type(modLine) == "table" and modLine.extra then
					count = count + 1
				end
			end
		end
	end
	return count
end

-- Trade search weights for each goal (used by "Find me an upgrade").
function SimpleVerdict.TradeWeights(goalId)
	local function stat(name, label, weight)
		return { stat = name, label = label, weightMult = weight }
	end
	if goalId == "DAMAGE" then
		return { stat("FullDPS", "Full DPS", 1.0), stat("TotalEHP", "Effective Hit Pool", 0.25) }
	elseif goalId == "TANKY" then
		return { stat("FullDPS", "Full DPS", 0.25), stat("TotalEHP", "Effective Hit Pool", 1.0) }
	elseif goalId == "RESISTS" then
		return {
			stat("TotalEHP", "Effective Hit Pool", 0.5),
			stat("FireMaximumHitTaken", "Fire Max Hit", 0.5),
			stat("ColdMaximumHitTaken", "Cold Max Hit", 0.5),
			stat("LightningMaximumHitTaken", "Lightning Max Hit", 0.5),
			stat("FullDPS", "Full DPS", 0.1),
		}
	end
	return { stat("FullDPS", "Full DPS", 1.0), stat("TotalEHP", "Effective Hit Pool", 1.0) }
end

-- Plain-language "what to look for" on gear, based on what the build is short of right now.
local weaponLike = { ["Weapon 1"] = true, ["Weapon 2"] = true, ["Ring 1"] = true, ["Ring 2"] = true, ["Ring 3"] = true, ["Amulet"] = true, ["Gloves"] = true }
function SimpleVerdict.WhatToLookFor(output, slotName)
	local tips = { }
	for _, elem in ipairs(elements) do
		local res, max = output[elem.stat .. "Resist"], output[elem.stat .. "ResistMax"]
		if res and max and res < max then
			t_insert(tips, s_format("%s Resistance (you're at %d%%, max %d%%)", elem.label, res, max))
		end
	end
	for _, attr in ipairs(attributes) do
		if not isMet(output, attr) then
			t_insert(tips, s_format("%s (you need %d more)", attr.label, (output[attr.req] or 0) - (output[attr.have] or 0)))
		end
	end
	if (output.EnergyShield or 0) > (output.Life or 0) then
		t_insert(tips, "Maximum Energy Shield")
	else
		t_insert(tips, "Maximum Life")
	end
	if slotName and slotName:match("^Weapon") then
		t_insert(tips, 1, "Damage for your main skill (weapons matter most for damage)")
	elseif slotName and weaponLike[slotName] then
		t_insert(tips, "Damage for your main skill")
	end
	if slotName == "Boots" then
		t_insert(tips, "Movement Speed")
	end
	local out = { }
	for i = 1, m_min(#tips, 3) do
		out[i] = tips[i]
	end
	return out
end

-- Typical asking price of a result list: middle half of listings in the most common currency
function SimpleVerdict.PriceBand(results)
	local byCurrency = { }
	for _, result in ipairs(results or { }) do
		if result.currency and result.amount then
			byCurrency[result.currency] = byCurrency[result.currency] or { }
			t_insert(byCurrency[result.currency], tonumber(result.amount))
		end
	end
	local bestCurrency, bestList
	for currency, list in pairs(byCurrency) do
		if not bestList or #list > #bestList then
			bestCurrency, bestList = currency, list
		end
	end
	if not bestList or #bestList == 0 then
		return nil
	end
	table.sort(bestList)
	local low = bestList[math.floor(#bestList * 0.25) + 1]
	local high = bestList[math.max(1, math.ceil(#bestList * 0.75))]
	return low, high, bestCurrency
end

function SimpleVerdict.FormatPriceBand(results)
	local low, high, currency = SimpleVerdict.PriceBand(results)
	if not low then
		return nil
	end
	local range = low == high and s_format("%g", low) or s_format("%g-%g", low, high)
	return s_format("^7Typical asking price: %s %s. Prices drop fast early in a league.", range, currency)
end

return SimpleVerdict
