-- UpgradeMath: cost curves for upgrades, including softcap and closed-form bulk buying.
--   cost(L)        = base * scale^L
--   past softcap S = base * scale^L * scale^((L - S)^2 / 10)
--   cost(n levels) = base * scale^L * (scale^n - 1) / (scale - 1)   (below the softcap)
-- Level L is the number of levels already owned; cost(L) buys level L + 1.

local BigNum = require(script.Parent.BigNum)

local UpgradeMath = {}

export type Def = { BaseCost: number, Scale: number, Softcap: number?, MaxLevel: number? }

local MAX_LOOP = 100000 -- hard stop for the post-softcap loops

local function softcap(def: Def): number
	return def.Softcap or math.huge
end

-- log10 of the cost of buying level (level + 1)
local function costLog(def: Def, level: number): number
	local lg = math.log10(def.BaseCost) + level * math.log10(def.Scale)
	local s = softcap(def)
	if level > s then
		lg += (level - s) ^ 2 / 10 * math.log10(def.Scale)
	end
	return lg
end

function UpgradeMath.Cost(def: Def, level: number)
	local lg = costLog(def, level)
	if lg < 12 then
		-- Plain doubles are exact enough here; the nudge stops 11.4999999 from rounding down.
		return BigNum.new(math.floor(10 ^ lg + 0.5 + 1e-6))
	end
	return BigNum.round(BigNum.fromLog10(lg))
end

-- Levels still purchasable before MaxLevel.
function UpgradeMath.Remaining(def: Def, level: number): number
	return if def.MaxLevel then math.max(0, def.MaxLevel - level) else math.huge
end

-- Total cost of buying n levels starting from `level`.
function UpgradeMath.BulkCost(def: Def, level: number, n: number)
	n = math.min(n, UpgradeMath.Remaining(def, level))
	if n <= 0 then
		return BigNum.Zero
	end
	-- Levels level .. S use the geometric series; the rest are summed one by one.
	local geometric = math.clamp(softcap(def) - level + 1, 0, n)
	local total = BigNum.Zero
	if geometric > 0 then
		local first = BigNum.fromLog10(costLog(def, level))
		local ratio = (BigNum.fromLog10(geometric * math.log10(def.Scale)) - 1) / (def.Scale - 1)
		total = BigNum.round(first * ratio)
	end
	for i = geometric, n - 1 do
		total += UpgradeMath.Cost(def, level + i)
	end
	return total
end

-- Most levels `budget` can buy from `level` (at most `limit`, default unbounded).
function UpgradeMath.MaxAffordable(def: Def, level: number, budget, limit: number?): number
	local cap = math.min(limit or math.huge, UpgradeMath.Remaining(def, level))
	if cap <= 0 or not BigNum.atLeast(budget, UpgradeMath.Cost(def, level)) then
		return 0
	end
	local owned = 0
	local geometricLevels = math.clamp(softcap(def) - level + 1, 0, cap)
	if geometricLevels > 0 then
		local first = BigNum.fromLog10(costLog(def, level))
		local x = BigNum.log10(BigNum.add(BigNum.mul(budget, def.Scale - 1) / first, 1))
		owned = math.min(geometricLevels, math.floor(x / math.log10(def.Scale)))
		-- Correct float error at the boundary in both directions.
		while owned > 0 and not BigNum.atLeast(budget, UpgradeMath.BulkCost(def, level, owned)) do
			owned -= 1
		end
		while owned < geometricLevels and BigNum.atLeast(budget, UpgradeMath.BulkCost(def, level, owned + 1)) do
			owned += 1
		end
		if owned < geometricLevels then
			return owned
		end
	end
	local remaining = BigNum.sub(budget, UpgradeMath.BulkCost(def, level, owned))
	for _ = 1, MAX_LOOP do
		if owned >= cap then
			break
		end
		local cost = UpgradeMath.Cost(def, level + owned)
		if not BigNum.atLeast(remaining, cost) then
			break
		end
		remaining = BigNum.sub(remaining, cost)
		owned += 1
	end
	return owned
end

return UpgradeMath
