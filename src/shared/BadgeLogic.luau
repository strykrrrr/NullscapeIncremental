-- BadgeLogic: which badges a player has earned, derived entirely from saved data. Pure.
-- Call Evaluate after anything that could earn one; it returns only badges not yet owned.

local BigNum = require(script.Parent.BigNum)
local Config = require(script.Parent.Config)

local BadgeLogic = {}

local function highestMastery(data): number
	local best = 0
	for _, entry in data.Classes.Mastery do
		best = math.max(best, entry.Level)
	end
	return best
end

local function totalGiftsLog(data): number
	local total = BigNum.fromString(data.Stats.TotalGifts)
	-- TotalGifts resets on Ignite, so use the lifetime high-water mark when we have one.
	local peak = data.Stats.PeakGiftsLog or 0
	return math.max(peak, if BigNum.sign(total) > 0 then BigNum.log10(total) else 0)
end

local checks: { [string]: (any) -> boolean } = {
	FirstLight = function(d)
		return d.Stats.Banked >= 1
	end,
	Greedy = function(d)
		return d.Stats.PerfectCollapse == true
	end,
	Deep25 = function(d)
		return d.Stats.HighestDepth >= 25
	end,
	Deep50 = function(d)
		return d.Stats.HighestDepth >= 50
	end,
	Deep100 = function(d)
		return d.Stats.HighestDepth >= 100
	end,
	Deep250 = function(d)
		return d.Stats.HighestDepth >= 250
	end,
	Kindled = function(d)
		return d.Stats.Ignites >= 1
	end,
	Cursed10 = function(d)
		return d.Stats.HighestCurseWeight >= 10
	end,
	Cursed25 = function(d)
		return d.Stats.HighestCurseWeight >= 25
	end,
	Cursed50 = function(d)
		return d.Stats.HighestCurseWeight >= 50
	end,
	PerfectRun = function(d)
		return d.Stats.BestCollapseStreak >= 10
	end,
	Lifesaver = function(d)
		return d.Stats.Revives >= 25
	end,
	Collector100 = function(d)
		return totalGiftsLog(d) >= 100
	end,
	-- "e1e3" is 10^(10^3); "e1e6" is 10^(10^6). Compared on the exponent of the exponent.
	Collector1e3 = function(d)
		return totalGiftsLog(d) >= 1e3
	end,
	Collector1e6 = function(d)
		return totalGiftsLog(d) >= 1e6
	end,
	MasterOfOne = function(d)
		return highestMastery(d) >= 50
	end,
	Exile = function(d)
		return d.Stats.HighestDepth >= 100 and #d.Curses.Active >= 5
	end,
}

-- Badges now satisfied but not yet recorded in data.Badges.
function BadgeLogic.Evaluate(data): { any }
	local earned = {}
	for _, badge in Config.Badges do
		if not data.Badges[badge.Id] and checks[badge.Id](data) then
			table.insert(earned, badge)
		end
	end
	return earned
end

-- Records the new badges and returns the Tokens they pay.
function BadgeLogic.Award(data, earned: { any }): number
	local tokens = 0
	for _, badge in earned do
		data.Badges[badge.Id] = true
		tokens += badge.Tokens
	end
	return tokens
end

return BadgeLogic
