-- DeathLogic: what getting knocked out or falling costs. Pure. The cost is TIME and round progress, never saved progress.

local Config = require(script.Parent.Config)

local DeathLogic = {}

local D = Config.Death

-- Deaths in a row (within StreakResetSeconds of each other) count up; a quiet spell resets to 1.
function DeathLogic.NextStreak(previousStreak: number, secondsSinceLastDeath: number): number
	if previousStreak <= 0 or secondsSinceLastDeath > D.StreakResetSeconds then
		return 1
	end
	return previousStreak + 1
end

-- Seconds you are out. 3 s for the first, +1 s for each death in a row, capped at 8 s.
function DeathLogic.Lockout(streak: number): number
	return math.min(D.MaxSeconds, D.BaseSeconds + D.PerStreak * (math.max(1, streak) - 1))
end

-- Gifts of this round's progress you drop. Only while gathering; once the beacon is lit the quota is safe.
function DeathLogic.QuotaLoss(collected: number, gathering: boolean): number
	if not gathering or collected <= 0 then
		return 0
	end
	return math.max(1, math.floor(collected * D.QuotaLoss))
end

-- Speed multiplier while dazed after a respawn.
function DeathLogic.DazeMult(secondsSinceRespawn: number): number
	return if secondsSinceRespawn >= 0 and secondsSinceRespawn < D.DazeSeconds then D.DazeSpeed else 1
end

return DeathLogic
