-- PlotService: the plot lifecycle. Claims a slot on the ring for each player's plot, creates and removes plot state,
-- runs the 0.1 s plot tick (HazardService, then the gift confirm retry) and wires the gameplay remotes.
-- Rounds live in RoundService, gifts in GiftService, falls and the beacon in HazardService.
-- Called by Main (Start) and DebugService (Restart).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local RoundLogic = require(Shared.RoundLogic)
local PlotState = require(script.Parent.PlotState)
local RoundService = require(script.Parent.RoundService)
local GiftService = require(script.Parent.GiftService)
local HazardService = require(script.Parent.HazardService)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local CollectGift = Remotes:WaitForChild("CollectGift") :: RemoteEvent
local SlideState = Remotes:WaitForChild("SlideState") :: RemoteEvent

local SLOTS = 8
local TICK = 0.1

type State = PlotState.State

local PlotService = {}

local plots = PlotState.Plots
local usedSlots: { [number]: boolean } = {}

local function claimSlot(): number?
	for slot = 1, SLOTS do
		if not usedSlots[slot] then
			usedSlots[slot] = true
			return slot
		end
	end
	return nil
end

local function slotOrigin(slot: number): CFrame
	local angle = (slot - 1) / SLOTS * math.pi * 2
	local radius = Config.TileGen.PlotRingRadius
	return CFrame.new(math.cos(angle) * radius, 50, math.sin(angle) * radius)
end

local function onProfileLoaded(player: Player)
	local slot = claimSlot()
	if not slot then
		warn("[PlotService] No free plot for", player.Name)
		return
	end
	local state: State = {
		Player = player,
		Slot = slot,
		Origin = slotOrigin(slot),
		Model = nil,
		Plot = nil,
		TileParts = {},
		Gifts = {},
		NextGiftId = 1,
		Round = RoundLogic.NewRound(1, 0),
		GenerationId = 0,
		RoundStart = os.clock(),
		Beacon = nil,
		BeaconColumn = nil,
		BeaconArmedAt = math.huge,
		RoundGifts = BigNum.Zero,
		PendingGold = BigNum.Zero,
	}
	plots[player] = state
	RoundService.Begin(state)
	player.CharacterAdded:Connect(function()
		task.wait(0.2)
		local current = plots[player]
		if current and current.Plot then
			PlotState.TeleportToSpawn(current)
		end
	end)
end

local function onPlayerRemoving(player: Player)
	local state = plots[player]
	PlotState.Forget(player)
	GiftService.Forget(player)
	if not state then
		return
	end
	plots[player] = nil
	usedSlots[state.Slot] = nil
	state.GenerationId += 1
	if state.Model then
		state.Model:Destroy()
	end
end

-- Starts the player's run over from their saved Depth (after an Ignite, or from the debug panel).
function PlotService.Restart(player: Player)
	local state = plots[player]
	if state then
		RoundService.Begin(state)
	end
end

local started = false

function PlotService.Start()
	if started then
		return
	end
	started = true
	RoundService.Start()
	EconomyService.SetIgniteHandler(PlotService.Restart)
	DataService.ProfileLoaded:Connect(onProfileLoaded)
	for _, player in Players:GetPlayers() do
		if DataService.GetProfile(player) and not plots[player] then
			task.spawn(onProfileLoaded, player)
		end
	end
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	DataService.ClientReady:Connect(function(player)
		local state = plots[player]
		if state and state.Plot then
			PlotState.SyncRound(state)
		end
	end)
	CollectGift.OnServerEvent:Connect(GiftService.Collect)
	SlideState.OnServerEvent:Connect(HazardService.SetSliding)

	task.spawn(function()
		while true do
			local dt = task.wait(TICK)
			for player, state in plots do
				if state.Plot then
					HazardService.Tick(state, dt)
					GiftService.RetryPending(player)
				end
			end
		end
	end)
end

return PlotService
