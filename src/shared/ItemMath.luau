-- ItemMath: effects of Gold item upgrades. Pure; takes the saved Items table ({ [id] = stacks }).

local Config = require(script.Parent.Config)

local ItemMath = {}

local function stacks(items, id: string): number
	return items[id] or 0
end

function ItemMath.IsUnlocked(def, highestDepth: number): boolean
	return highestDepth >= def.UnlockDepth
end

-- Stride Band: +10% walk speed per stack. Momentum Gem: +1% speed per recent gift (passed in).
function ItemMath.SpeedMult(items, gemStacks: number?): number
	return 1 + 0.1 * stacks(items, "StrideBand") + 0.01 * (gemStacks or 0) * stacks(items, "MomentumGem")
end

-- Merchant Seal: +25% Gold gain per stack.
function ItemMath.GoldMult(items): number
	return 1 + 0.25 * stacks(items, "MerchantSeal")
end

-- Wage Slip: one flat golden gift's worth of Gold per stack, every banked round.
function ItemMath.WageSlipGoldens(items): number
	return stacks(items, "WageSlip")
end

-- Lodestone: +2 studs collect radius per stack.
function ItemMath.CollectRadius(items, airborne: boolean?, classPassive: any?): number
	local radius = Config.Balance.CollectRadius + 2 * stacks(items, "Lodestone")
	if airborne and classPassive and classPassive.AirborneRadiusMult then
		radius *= classPassive.AirborneRadiusMult
	end
	return radius
end

-- Ward Charm: start each round with this many shields.
function ItemMath.StartShields(items): number
	return stacks(items, "WardCharm")
end

-- Chain Idol: each collected gift has this chance to auto-collect a neighbour.
function ItemMath.ChainChance(items): number
	return if stacks(items, "ChainIdol") > 0 then 0.01 else 0
end

function ItemMath.AirControl(items): number
	return if stacks(items, "FeatherCloak") > 0 then 0.6 else Config.Movement.AirControl
end

function ItemMath.HasDoubleJump(items): boolean
	return stacks(items, "SpringBoots") > 0
end

function ItemMath.HasVoidAnchor(items): boolean
	return stacks(items, "VoidAnchor") > 0
end

return ItemMath
