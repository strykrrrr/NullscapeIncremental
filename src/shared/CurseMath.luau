-- CurseMath: Curse Weight, reward multipliers and the permanent Weight bonus. Pure.

local Config = require(script.Parent.Config)
local BigNum = require(script.Parent.BigNum)

local CurseMath = {}

function CurseMath.TotalWeight(active: { string }): number
	local total = 0
	for _, id in active do
		total += Config.Curses[id].Weight
	end
	return total
end

-- Combined reward multipliers of the active curses: { Gifts, Gold }. "All" applies to both.
function CurseMath.Multipliers(active: { string }): { Gifts: number, Gold: number }
	local gifts, gold = 1, 1
	for _, id in active do
		local r = Config.Curses[id].Reward
		gifts *= (r.Gifts or 1) * (r.All or 1)
		gold *= (r.Gold or 1) * (r.All or 1)
	end
	return { Gifts = gifts, Gold = gold }
end

-- Permanent bonus from the highest total Weight ever reached: 1.1 ^ weight.
function CurseMath.WeightBonus(highestWeight: number)
	return BigNum.fromLog10(highestWeight * math.log10(Config.CurseBonusBase))
end

-- Greater Curse effects.
function CurseMath.GatherTilesFall(active: { string }): boolean
	return CurseMath.Has(active, "CrumblingGround")
end

function CurseMath.OneHitKills(active: { string }): boolean
	return CurseMath.Has(active, "GlassSoul")
end

-- Spawn interval multiplier (Starved Void: gifts spawn 60% slower, i.e. interval x2.5).
function CurseMath.SpawnIntervalMult(active: { string }): number
	return if CurseMath.Has(active, "StarvedVoid") then 2.5 else 1
end

function CurseMath.Has(active: { string }, id: string): boolean
	return table.find(active, id) ~= nil
end

-- Collapse length multiplier from curses (Quick Rot -40% time, Encore +25% time as "slower collapse").
function CurseMath.CollapseTimeMult(active: { string }): number
	local m = 1
	if CurseMath.Has(active, "QuickRot") then
		m *= 0.6
	end
	if CurseMath.Has(active, "Encore") then
		m *= 1.25
	end
	return m
end

function CurseMath.EnemyCountMult(active: { string }): number
	return if CurseMath.Has(active, "HungryVoid") then 1.5 else 1
end

-- Fraction of golden gifts that must be collected before the beacon opens (Encore).
function CurseMath.GoldenRequirement(active: { string }): number
	return if CurseMath.Has(active, "Encore") then 0.4 else 0
end

-- Share of tiles that carry a mine (Minefield).
function CurseMath.MineShare(active: { string }): number
	return if CurseMath.Has(active, "Minefield") then 0.2 else 0
end

return CurseMath
