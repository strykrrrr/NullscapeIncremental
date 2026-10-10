-- EconomyMath: what a gift is worth and what upgrades do. Pure, unit-tested.
--   gift value  = round(GiftValuePerDepth^Depth x GiftValueMult^level x (1 + Gold x GoldBonusPerGold)
--                       x (1 + Embers x EmberBonus)), never below 1 - whole numbers only, never "1.08 gifts"
--   golden gift = GoldPerGolden + floor(Depth / GoldDepthStep) Gold
-- Called by EconomyService (server) and the shop and HUD (client, display only).

local BigNum = require(script.Parent.BigNum)
local Config = require(script.Parent.Config)

local EconomyMath = {}

local econ = Config.Economy
local effects = Config.UpgradeEffects

export type Levels = { [string]: number }

local function level(levels: Levels?, id: string): number
	return if levels then levels[id] or 0 else 0
end

-- `gold` and `embers` are BigNums (or numbers).
function EconomyMath.GiftValue(depth: number, levels: Levels?, gold, embers)
	local goldBonus = BigNum.add(1, BigNum.mul(gold or 0, econ.GoldBonusPerGold))
	local emberBonus = BigNum.add(1, BigNum.mul(embers or 0, Config.Ignite.EmberBonus))
	local lg = depth * math.log10(econ.GiftValuePerDepth)
		+ level(levels, "GiftValue") * math.log10(effects.GiftValueMult)
		+ BigNum.log10(goldBonus)
		+ BigNum.log10(emberBonus)
	if lg < 15 then
		return BigNum.new(math.max(1, math.floor(10 ^ lg + 0.5)))
	end
	return BigNum.round(BigNum.fromLog10(lg))
end

function EconomyMath.GoldPerGolden(depth: number): number
	return econ.GoldPerGolden + depth // econ.GoldDepthStep
end

-- Top speed multiplier from Stride.
function EconomyMath.SpeedMult(levels: Levels?): number
	return 1 + level(levels, "Stride") * effects.StridePerLevel
end

-- Pickup reach in studs, Magnet included.
function EconomyMath.CollectRadius(levels: Levels?): number
	return Config.Collect.Radius + level(levels, "Magnet") * effects.MagnetPerLevel
end

-- Embers an Ignite would pay for `runGifts` (BigNum) Gifts earned since the last one.
function EconomyMath.EmbersFor(runGifts): number
	if BigNum.sign(runGifts) <= 0 then
		return 0
	end
	local lg = (BigNum.log10(runGifts) - math.log10(Config.Ignite.EmberDivisor)) * Config.Ignite.EmberExponent
	if lg < 0 then
		return 0
	end
	return math.floor(10 ^ math.min(lg, 300))
end

return EconomyMath
