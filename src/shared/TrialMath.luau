-- TrialMath: Trials are sandbox runs with a fixed curse set and a target Depth. Winning one grants a permanent reward.
-- Pure functions over the saved data table, so starting, winning and abandoning (snapshot / restore) are unit-tested.

local Config = require(script.Parent.Config)

local TrialMath = {}

-- Fields a Trial may change while it runs. They are copied on start and put back on finish, win or lose.
-- A Depth no trial will reach, so no offers appear mid-trial. (Finite: DataStores cannot save infinity.)
local NO_OFFERS = 1e9

local SNAPSHOT_STATS = { "Depth", "TotalGifts", "HighestCurseWeight", "WardenFails", "CollapseStreak" }

local function deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[key] = deepCopy(item)
	end
	return copy
end

-- ===== Weekly Trial =====

function TrialMath.WeekNumber(now: number): number
	return now // Config.WeeklyTrial.SecondsPerWeek
end

-- The week's curse set: CurseCount distinct normal curses chosen by a seeded shuffle, the same for every player.
function TrialMath.WeeklyCurses(week: number): { string }
	local pool = table.clone(Config.CurseOrder)
	local state = (week * 2654435761 + 12345) % 4294967296
	local function nextInt(n: number): number
		state = (state * 1664525 + 1013904223) % 4294967296
		return state % n + 1
	end
	local out = {}
	for _ = 1, math.min(Config.WeeklyTrial.CurseCount, #pool) do
		table.insert(out, table.remove(pool, nextInt(#pool)))
	end
	return out
end

function TrialMath.WeeklyName(week: number): string
	return "Weekly Trial #" .. week
end

function TrialMath.IsWeekly(data): boolean
	return data.Trials ~= nil and data.Trials.Active ~= nil and data.Trials.Active.Id == "Weekly"
end

function TrialMath.StartWeekly(data, week: number)
	data.Trials.Active = { Id = "Weekly", Week = week, Best = 0, Snapshot = TrialMath.Snapshot(data) }
	data.Currencies.Gifts = "0;0"
	data.Currencies.Gold = "0;0"
	data.GiftUpgrades = {}
	data.Items = {}
	data.Curses = { Active = TrialMath.WeeklyCurses(week), NextOfferDepth = NO_OFFERS, NextGreaterDepth = NO_OFFERS, LastAltar = "" }
	data.Enemies = { Active = {}, NextOfferDepth = NO_OFFERS }
	data.Stats.Depth = 1
	data.Stats.WardenFails = 0
end

-- You banked into `depth`: the score is the deepest Depth you have cleared.
function TrialMath.RecordWeekly(data, depth: number)
	local active = data.Trials.Active
	if active and active.Id == "Weekly" then
		active.Best = math.max(active.Best or 0, depth - 1)
	end
end

-- Ends a weekly run: restores progress and returns (score, week, newPersonalBest).
function TrialMath.FinishWeekly(data): (number, number, boolean)
	local active = data.Trials.Active
	local score, week = active.Best or 0, active.Week
	TrialMath.Restore(data, active.Snapshot)
	local best = data.Trials.WeeklyBest
	local improved = score > 0 and (best.Week ~= week or score > best.Score)
	if improved then
		data.Trials.WeeklyBest = { Week = week, Score = score }
	end
	return score, week, improved
end

function TrialMath.WeeklyTokens(score: number): number
	return score * Config.WeeklyTrial.TokensPerDepth
end

function TrialMath.IsActive(data): boolean
	return data.Trials ~= nil and data.Trials.Active ~= nil
end

function TrialMath.Get(id: string)
	return Config.TrialsById[id]
end

-- Can this player start trial `id` right now? Returns (ok, reason).
function TrialMath.CanStart(data, id: string): (boolean, string?)
	if not Config.TrialsById[id] then
		return false, "Unknown trial"
	end
	if not data.Trees.Shards.Trialbound then
		return false, "Needs the Trialbound Void Shard node"
	end
	if TrialMath.IsActive(data) then
		return false, "A trial is already running"
	end
	return true
end

-- Copies everything a trial will overwrite.
function TrialMath.Snapshot(data)
	local snap = {
		Gifts = data.Currencies.Gifts,
		Gold = data.Currencies.Gold,
		GiftUpgrades = deepCopy(data.GiftUpgrades),
		Items = deepCopy(data.Items),
		Curses = deepCopy(data.Curses),
		Enemies = deepCopy(data.Enemies),
		Stats = {},
	}
	for _, key in SNAPSHOT_STATS do
		snap.Stats[key] = data.Stats[key]
	end
	return snap
end

function TrialMath.Restore(data, snap)
	data.Currencies.Gifts = snap.Gifts
	data.Currencies.Gold = snap.Gold
	data.GiftUpgrades = deepCopy(snap.GiftUpgrades)
	data.Items = deepCopy(snap.Items)
	data.Curses = deepCopy(snap.Curses)
	data.Enemies = deepCopy(snap.Enemies)
	for _, key in SNAPSHOT_STATS do
		data.Stats[key] = snap.Stats[key]
	end
	data.Trials.Active = nil
end

-- Starts the trial: snapshot, then a clean run (Depth 1, no upgrades or items) under the trial's fixed curses.
function TrialMath.Start(data, id: string)
	local trial = Config.TrialsById[id]
	data.Trials.Active = { Id = id, Snapshot = TrialMath.Snapshot(data) }
	data.Currencies.Gifts = "0;0"
	data.Currencies.Gold = "0;0"
	data.GiftUpgrades = {}
	data.Items = {}
	data.Curses = { Active = table.clone(trial.Curses), NextOfferDepth = NO_OFFERS, NextGreaterDepth = NO_OFFERS, LastAltar = "" }
	data.Enemies = { Active = {}, NextOfferDepth = NO_OFFERS }
	data.Stats.Depth = 1
	data.Stats.WardenFails = 0
end

-- Reached the target? (`depth` is the Depth the player has just banked into.)
function TrialMath.IsComplete(id: string, depth: number): boolean
	local trial = Config.TrialsById[id]
	return trial ~= nil and depth >= trial.Target
end

-- Finishes a won trial: restore progress and record the reward. Returns the trial and whether this was the first win.
function TrialMath.Complete(data)
	local active = data.Trials.Active
	local id = active.Id
	local first = not data.Trials.Done[id]
	TrialMath.Restore(data, active.Snapshot)
	data.Trials.Done[id] = true
	return Config.TrialsById[id], first
end

function TrialMath.Abandon(data)
	if data.Trials.Active then
		TrialMath.Restore(data, data.Trials.Active.Snapshot)
	end
end

export type Effects = { GiftPow: number, ItemCap: number, CurseOptions: number }

-- The permanent bonuses from every trial won.
function TrialMath.Effects(done: { [string]: boolean }): Effects
	local fx: Effects = { GiftPow = 1, ItemCap = 0, CurseOptions = 0 }
	for _, trial in Config.Trials do
		if done[trial.Id] then
			local r = trial.Reward
			if r.Kind == "GiftPow" then
				fx.GiftPow *= r.Value
			elseif r.Kind == "ItemCap" then
				fx.ItemCap += r.Value
			elseif r.Kind == "CurseOption" then
				fx.CurseOptions += r.Value
			end
		end
	end
	return fx
end

-- An item definition with trial rewards applied: every stackable item (max stacks above 1) gets +ItemCap stacks.
function TrialMath.ItemDef(def, fx: Effects)
	if fx.ItemCap > 0 and def.MaxLevel and def.MaxLevel > 1 then
		local copy = table.clone(def)
		copy.MaxLevel = def.MaxLevel + fx.ItemCap
		return copy
	end
	return def
end

-- Human text for a reward ("Gift gain ^1.02").
function TrialMath.RewardText(reward): string
	if reward.Kind == "GiftPow" then
		return string.format("Gift gain ^%.2f", reward.Value)
	elseif reward.Kind == "ItemCap" then
		return string.format("+%d stack on every stackable item", reward.Value)
	end
	return string.format("+%d option in every curse offer", reward.Value)
end

function TrialMath.TotalWeight(id: string): number
	local total = 0
	for _, curse in Config.TrialsById[id].Curses do
		total += Config.Curses[curse].Weight
	end
	return total
end

return TrialMath
