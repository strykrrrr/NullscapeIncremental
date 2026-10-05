-- TrialService: Trials. A trial is a sandbox run (see TrialMath): your real progress is snapshotted, you play a clean run under
-- fixed curses until you reach the target Depth, then everything is restored and you keep the permanent reward.
-- If you leave mid-trial, the next login quietly abandons it, so progress is never stuck inside a trial.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TrialMath = require(Shared.TrialMath)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent
local StartTrial = Remotes:WaitForChild("StartTrial") :: RemoteEvent
local AbandonTrial = Remotes:WaitForChild("AbandonTrial") :: RemoteEvent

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
	local ok, reason = TrialMath.CanStart(profile.Data, id)
	if not ok then
		StateSync:FireClient(player, "Toast", reason or "Cannot start that trial")
		return false
	end
	if memberCount and memberCount(player) > 1 then
		StateSync:FireClient(player, "Toast", "Leave your party before starting a trial")
		return false
	end
	TrialMath.Start(profile.Data, id)
	EconomyService.Refresh(player)
	DataService.Resync(player)
	sync(player)
	StateSync:FireClient(player, "Hazards", { Curses = profile.Data.Curses, Enemies = profile.Data.Enemies })
	if restartRound then
		restartRound(player)
	end
	return true
end

function TrialService.Abandon(player: Player, quiet: boolean?): boolean
	local profile = DataService.GetProfile(player)
	if not profile or not TrialMath.IsActive(profile.Data) then
		return false
	end
	TrialMath.Abandon(profile.Data)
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
		string.format("TRIAL COMPLETE: %s! %s", trial.Name, if first then "Reward: " .. TrialMath.RewardText(trial.Reward) else "(reward already earned)")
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
			TrialMath.Abandon(profile.Data)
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
	AbandonTrial.OnServerEvent:Connect(function(player)
		TrialService.Abandon(player)
	end)
end

return TrialService
