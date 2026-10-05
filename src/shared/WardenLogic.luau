-- WardenLogic: boss round rules. Pure. A Warden round replaces the normal gather loop every 100 Depth.

local Config = require(script.Parent.Config)

local WardenLogic = {}

local W = Config.Warden

function WardenLogic.IsWardenDepth(depth: number): boolean
	return depth > 0 and depth % W.EveryDepth == 0
end

-- Each failed attempt slows its attacks by 10%, up to 50%, until it is beaten.
function WardenLogic.PityReduction(fails: number): number
	return math.min(W.PityMax, W.PityPerFail * fails)
end

-- Seconds between attacks after pity.
function WardenLogic.AttackInterval(fails: number): number
	return W.AttackInterval / (1 - WardenLogic.PityReduction(fails))
end

-- Result of a Warden round: nil while running, "Won" once the player survived long enough, "Lost" on any respawn.
function WardenLogic.Outcome(elapsed: number, anyRespawn: boolean): string?
	if anyRespawn then
		return "Lost"
	end
	if elapsed >= W.SurviveSeconds then
		return "Won"
	end
	return nil
end

return WardenLogic
