-- TrialService: Trials. A trial is a sandbox run (see TrialMath): your real progress is snapshotted, you play a clean run under
-- fixed curses until you reach the target Depth, then everything is restored and you keep the permanent reward.
-- If you leave mid-trial, the next login quietly abandons it, so progress is never stuck inside a trial.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local TrialMath = require(Shared.TrialMath)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent
local StartTrial = Remotes:WaitForChild("StartTrial") :: RemoteEvent
local AbandonTrial = Remotes:WaitForChild("AbandonTrial") :: RemoteEvent
local RequestWeekly = Remotes:WaitForChild("RequestWeekly") :: RemoteEvent

local TrialService = {}

local restartRound: ((Player) -> ())? = nil
local memberCount: ((Player) -> number)? = nil

-- PlotService registers how to rebuild a plot and how many players share it (no trials inside a party).
function TrialService.SetPlotHandlers(restart: (Player) -> (), members: (Player) -> number)
	restartRound, memberCount = restart, members
end

function TrialService.IsActive(player: Player): boolean
	local profile = DataService.GetProfile(player)
	return profile ~= nil and TrialMath.IsActive(profile.Data)
end

-- ===== Weekly leaderboard (OrderedDataStore, one store per week) =====

local boardCache: { [number]: { At: number, Rows: { { Name: string, Score: number } } } } = {}
local BOARD_CACHE_SECONDS = 30

local function weeklyStore(week: number)
	local ok, store = pcall(function()
		return DataStoreService:GetOrderedDataStore("WeeklyTrial_" .. week)
	end)
	return if ok then store else nil
end

-- Records a score if it beats the player's stored one for that week.
local function submitScore(player: Player, week: number, score: number)
	local store = weeklyStore(week)
	if not store or score <= 0 then
		return
	end
	pcall(function()
		local key = tostring(player.UserId)
		local existing = store:GetAsync(key)
		if not existing or score > existing then
			store:SetAsync(key, score)
		end
	end)
	boardCache[week] = nil
end

local function topBoard(week: number)
	local cached = boardCache[week]
	if cached and os.clock() - cached.At < BOARD_CACHE_SECONDS then
		return cached.Rows
	end
	local rows = {}
	local store = weeklyStore(week)
	if store then
		pcall(function()
			local pages = store:GetSortedAsync(false, Config.WeeklyTrial.BoardSize)
			for _, entry in pages:GetCurrentPage() do
				local name = "Player " .. tostring(entry.key)
				local ok, result = pcall(function()
					return Players:GetNameFromUserIdAsync(tonumber(entry.key) :: number)
				end)
				if ok then
					name = result
				end
				table.insert(rows, { Name = name, Score = entry.value })
			end
		end)
	end
	boardCache[week] = { At = os.clock(), Rows = rows }
	return rows
end

local function sendWeekly(player: Player)
	local profile = DataService.GetProfile(player)
	if not profile then
		return
	end
	local week = TrialMath.WeekNumber(os.time())
	local best = profile.Data.Trials.WeeklyBest
	StateSync:FireClient(player, "Weekly", {
		Week = week,
		Name = TrialMath.WeeklyName(week),
		Curses = TrialMath.WeeklyCurses(week),
		Board = topBoard(week),
		Best = if best.Week == week then best.Score else 0,
	})
end

local function sync(player: Player)
	local profile = DataService.GetProfile(player)
	if not profile then
		return
	end
	local trials = profile.Data.Trials
	StateSync:FireClient(player, "Trial", { Done = trials.Done, ActiveId = if trials.Active then trials.Active.Id else nil })
end

-- Permanent trial bonuses reach gift value as an exponent source, like every other late-game power.
EconomyService.RegisterPowProvider(function(_, data)
	local fx = TrialMath.Effects(data.Trials.Done)
	if fx.GiftPow ~= 1 then
		return { Trials = fx.GiftPow }
	end
	return {}
end)

function TrialService.Start(player: Player, id: string): boolean
	local profile = DataService.GetProfile(player)
	if not profile then
		return false
	end
	local weekly = id == "Weekly"
	local ok, reason = TrialMath.CanStart(profile.Data, if weekly then "Trial1" else id) -- same rules; only the contents differ
	if not ok then
		StateSync:FireClient(player, "Toast", reason or "Cannot start that trial")
		return false
	end
	if memberCount and memberCount(player) > 1 then
		StateSync:FireClient(player, "Toast", "Leave your party before starting a trial")
		return false
	end
	if weekly then
		TrialMath.StartWeekly(profile.Data, TrialMath.WeekNumber(os.time()))
	else
		TrialMath.Start(profile.Data, id)
	end
	EconomyService.Refresh(player)
	DataService.Resync(player)
	sync(player)
	StateSync:FireClient(player, "Hazards", { Curses = profile.Data.Curses, Enemies = profile.Data.Enemies })
	if restartRound then
		restartRound(player)
	end
	return true
end

-- Ends a weekly run: restore progress, submit the score, pay Tokens. Returns the score.
local function finishWeekly(player: Player, profile): number
	local score, week, improved = TrialMath.FinishWeekly(profile.Data)
	if score > 0 then
		DataService.AddCurrency(player, "Tokens", BigNum.new(TrialMath.WeeklyTokens(score)))
		submitScore(player, week, score)
	end
	StateSync:FireClient(
		player,
		"Toast",
		string.format(
			"Weekly Trial over: cleared Depth %d%s  (+%d Tokens)",
			score,
			if improved then " - new personal best!" else "",
			TrialMath.WeeklyTokens(score)
		)
	)
	return score
end

function TrialService.Abandon(player: Player, quiet: boolean?): boolean
	local profile = DataService.GetProfile(player)
	if not profile or not TrialMath.IsActive(profile.Data) then
		return false
	end
	if TrialMath.IsWeekly(profile.Data) then
		finishWeekly(player, profile)
		quiet = true -- the weekly toast already said it
		if restartRound then
			restartRound(player)
		end
	else
		TrialMath.Abandon(profile.Data)
	end
	EconomyService.Refresh(player)
	DataService.Resync(player)
	sync(player)
	StateSync:FireClient(player, "Hazards", { Curses = profile.Data.Curses, Enemies = profile.Data.Enemies })
	if not quiet then
		StateSync:FireClient(player, "Toast", "Trial abandoned. Your progress is back.")
		if restartRound then
			restartRound(player)
		end
	end
	return true
end

-- Called after the player banks into `depth`. Returns true if that finished the trial.
function TrialService.OnDepth(player: Player, depth: number): boolean
	local profile = DataService.GetProfile(player)
	if not profile or not TrialMath.IsActive(profile.Data) then
		return false
	end
	if TrialMath.IsWeekly(profile.Data) then
		TrialMath.RecordWeekly(profile.Data, depth)
		StateSync:FireClient(player, "Toast", string.format("Weekly Trial: Depth %d cleared", depth - 1))
		return false -- the weekly run has no target: it ends when you stop
	end
	if not TrialMath.IsComplete(profile.Data.Trials.Active.Id, depth) then
		return false
	end
	local trial, first = TrialMath.Complete(profile.Data)
	EconomyService.Refresh(player)
	DataService.Resync(player)
	sync(player)
	StateSync:FireClient(player, "Hazards", { Curses = profile.Data.Curses, Enemies = profile.Data.Enemies })
	StateSync:FireClient(
		player,
		"Toast",
		string.format(
			"TRIAL COMPLETE: %s! %s",
			trial.Name,
			if first then "Reward: " .. TrialMath.RewardText(trial.Reward) else "(reward already earned)"
		)
	)
	return true
end

local started = false

function TrialService.Begin()
	if started then
		return
	end
	started = true
	DataService.ProfileLoaded:Connect(function(player, profile)
		-- Left mid-trial last time: put the real progress back.
		if TrialMath.IsActive(profile.Data) then
			if TrialMath.IsWeekly(profile.Data) then
				finishWeekly(player, profile) -- a run that was interrupted still counts
			else
				TrialMath.Abandon(profile.Data)
			end
			EconomyService.Refresh(player)
			DataService.Resync(player)
		end
		sync(player)
	end)
	DataService.ClientReady:Connect(sync)
	StartTrial.OnServerEvent:Connect(function(player, id)
		if type(id) == "string" then
			TrialService.Start(player, id)
		end
	end)
	RequestWeekly.OnServerEvent:Connect(sendWeekly)
	AbandonTrial.OnServerEvent:Connect(function(player)
		TrialService.Abandon(player)
	end)
end

return TrialService
