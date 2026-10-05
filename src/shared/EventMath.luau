-- EventMath: server-wide clocks and the daily systems. Pure, driven by os.time() values passed in.

local Config = require(script.Parent.Config)

local EventMath = {}

local E = Config.Events

-- Golden Rush: every 15 minutes for 60 seconds, aligned to the clock so every server agrees.
function EventMath.RushActive(now: number): boolean
	return now % E.RushPeriod < E.RushLength
end

function EventMath.SecondsToNextRush(now: number): number
	local into = now % E.RushPeriod
	return if into < E.RushLength then 0 else E.RushPeriod - into
end

function EventMath.RushSecondsLeft(now: number): number
	return if EventMath.RushActive(now) then E.RushLength - now % E.RushPeriod else 0
end

-- Community goal n (1-based) target in gifts collected by the server.
function EventMath.GoalTarget(n: number): number
	return E.GoalBase * E.GoalScale ^ (n - 1)
end

-- Goals completed by a running total, and progress toward the next one (0..1).
function EventMath.GoalState(total: number): (number, number)
	local n = 0
	local acc = 0
	while total >= acc + EventMath.GoalTarget(n + 1) do
		acc += EventMath.GoalTarget(n + 1)
		n += 1
	end
	return n, (total - acc) / EventMath.GoalTarget(n + 1)
end

-- UTC day number (whole days since the epoch).
function EventMath.DayNumber(now: number): number
	return now // 86400
end

-- Daily reward: the next streak day (1-7) if claimable today, else nil.
-- Claiming the day after the last claim continues the streak; a missed day restarts it.
function EventMath.NextDailyDay(lastClaimDay: number, streak: number, today: number): number?
	if lastClaimDay == today then
		return nil
	end
	if lastClaimDay == today - 1 then
		return streak % #Config.Daily.Rewards + 1
	end
	return 1
end

-- Three quests per day, the same for every player on a given day.
local QUEST_TYPES = {
	{ Id = "Collect", Text = "Collect %d gifts", Targets = { 50, 100, 200 }, Reward = { Currency = "Tokens", Amount = 5 } },
	{ Id = "Bank", Text = "Bank %d rounds", Targets = { 3, 5, 8 }, Reward = { Currency = "Tokens", Amount = 8 } },
	{ Id = "Collapse", Text = "Bank %d collapses", Targets = { 1, 2, 3 }, Reward = { Currency = "Embers", Amount = 1 } },
	{ Id = "Golden", Text = "Collect %d golden gifts", Targets = { 5, 10, 20 }, Reward = { Currency = "Tokens", Amount = 6 } },
}

function EventMath.DailyQuests(day: number): { any }
	local out = {}
	local used = {}
	for i = 1, Config.Daily.QuestsPerDay do
		local index = (day * 7 + i * 3) % #QUEST_TYPES + 1
		while used[index] do
			index = index % #QUEST_TYPES + 1
		end
		used[index] = true
		local q = QUEST_TYPES[index]
		local target = q.Targets[(day + i) % #q.Targets + 1]
		table.insert(out, {
			Id = q.Id,
			Text = string.format(q.Text, target),
			Target = target,
			Progress = 0,
			Done = false,
			Reward = q.Reward,
		})
	end
	return out
end

return EventMath
