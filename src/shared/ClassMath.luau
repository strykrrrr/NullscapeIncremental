-- ClassMath: mastery progression and class passives. Pure functions over saved class data.

local BigNum = require(script.Parent.BigNum)
local Config = require(script.Parent.Config)

local ClassMath = {}

local M = Config.Mastery

function ClassMath.XpForNext(level: number): number
	return M.XpBase * M.XpScale ^ level
end

-- Adds XP and returns the new { Level, Xp }. Handles several level-ups from one grant.
function ClassMath.AddXp(entry: { Level: number, Xp: number }?, amount: number): { Level: number, Xp: number }
	local level, xp = if entry then entry.Level else 0, (if entry then entry.Xp else 0) + amount
	while xp >= ClassMath.XpForNext(level) do
		xp -= ClassMath.XpForNext(level)
		level += 1
	end
	return { Level = level, Xp = xp }
end

-- x1.05 per Mastery level on the equipped class.
function ClassMath.ClassMastery(entry: { Level: number }?)
	local level = if entry then entry.Level else 0
	return BigNum.fromLog10(level * math.log10(M.ClassMult))
end

-- +0.5% global gift value per level, summed over every class.
function ClassMath.GlobalMastery(classes): number
	local total = 0
	for _, entry in classes.Mastery do
		total += entry.Level
	end
	return 1 + M.GlobalPerLevel * total
end

function ClassMath.MilestonesReached(entry: { Level: number }?): number
	local level = if entry then entry.Level else 0
	local n = 0
	for _, m in M.Milestones do
		if level >= m then
			n += 1
		end
	end
	return n
end

-- Ability cooldown after Mastery milestones.
function ClassMath.Cooldown(className: string, entry): number
	local ability = Config.Classes[className].Ability
	if not ability then
		return math.huge
	end
	return ability.Cooldown * M.CooldownPerMilestone ^ ClassMath.MilestonesReached(entry)
end

-- Multipliers the equipped class contributes: { Gift = number, Gold = number, Speed = number }.
function ClassMath.Passives(className: string)
	local passive = Config.Classes[className].Passive
	return {
		Gift = passive.AllMult or 1,
		Gold = (passive.GoldMult or 1) * (passive.AllMult or 1),
		Speed = passive.SpeedMult or 1,
	}
end

-- True when the player meets a class's unlock requirement (Embers cost is paid separately).
function ClassMath.CanUnlock(className: string, data): (boolean, string?)
	local req = Config.Classes[className].Unlock
	if not req then
		return true
	end
	if req.Ascend then
		return (data.Stats.Ascensions or 0) >= req.Ascend, "Needs Ascend " .. req.Ascend
	end
	if req.Badge then
		return data.Badges[req.Badge] == true, "Needs the " .. req.Badge .. " badge"
	end
	return true
end

return ClassMath
