-- EventService: server-wide events. Golden Rush (clock-aligned, every 15 min) and the community goal
-- (gifts collected by the whole server; each goal gives everyone online x2 for 10 minutes).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local EventMath = require(Shared.EventMath)
local EconomyService = require(script.Parent.EconomyService)

local StateSync = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("StateSync") :: RemoteEvent

local EventService = {}

local E = Config.Events
local serverGifts = 0
local goalsDone = 0
local boostUntil = 0
local rushHandler: ((any) -> ())? = nil

-- Server-wide x2 while a community goal boost is running.
EconomyService.RegisterMultProvider(function()
	if os.time() < boostUntil then
		return { Community = E.GoalBoostMult }
	end
	return {}
end)

local function broadcast()
	local now = os.time()
	local n, progress = EventMath.GoalState(serverGifts)
	StateSync:FireAllClients("Event", {
		RushLeft = EventMath.RushSecondsLeft(now),
		NextRush = EventMath.SecondsToNextRush(now),
		GoalsDone = n,
		GoalProgress = progress,
		GoalTarget = EventMath.GoalTarget(n + 1),
		BoostLeft = math.max(0, boostUntil - now),
	})
end

-- PlotService registers how a rush spawns a golden gift on one plot.
function EventService.SetRushHandler(handler: (any) -> ())
	rushHandler = handler
end

-- Counts gifts collected by anyone on this server toward the community goal.
function EventService.AddGifts(count: number)
	serverGifts += count
	local n = EventMath.GoalState(serverGifts)
	if n > goalsDone then
		goalsDone = n
		boostUntil = os.time() + E.GoalBoostSeconds
		for _, player in Players:GetPlayers() do
			EconomyService.Refresh(player)
		end
		-- Re-roll the pipelines again when the boost ends.
		task.delay(E.GoalBoostSeconds + 1, function()
			for _, player in Players:GetPlayers() do
				EconomyService.Refresh(player)
			end
		end)
	end
end

function EventService.RushActive(): boolean
	return EventMath.RushActive(os.time())
end

local started = false

function EventService.Start(getStates: () -> { [Player]: any })
	if started then
		return
	end
	started = true

	task.spawn(function()
		local sinceBroadcast, sinceSpawn = 0, 0
		while true do
			local dt = task.wait(0.25)
			sinceBroadcast += dt
			sinceSpawn += dt
			if sinceBroadcast >= 1 then
				sinceBroadcast = 0
				broadcast()
			end
			-- Gold rains on every plot for the 60 s of a rush.
			if EventService.RushActive() and sinceSpawn >= E.RushSpawnInterval and rushHandler then
				sinceSpawn = 0
				for _, state in getStates() do
					rushHandler(state)
				end
			end
		end
	end)
end

return EventService
