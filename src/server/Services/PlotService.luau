-- PlotService: the plot lifecycle. Claims a slot on the ring for each player's plot, creates and removes plot state,
-- moves party guests between plots and runs the 0.1 s plot tick (gift spawning, sprites, revive markers, meters,
-- triggers, falls). Rounds, gifts, player hazards, altars and the Warden live in their own services.
-- Called by Main (Start, and the Restart / MemberCount / AddGuest / RemoveGuest / DebugMod handlers).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local CurseMath = require(Shared.CurseMath)
local EconomyMath = require(Shared.EconomyMath)
local GiftMath = require(Shared.GiftMath)
local PartyMath = require(Shared.PartyMath)
local RoundLogic = require(Shared.RoundLogic)
local PlotState = require(script.Parent.PlotState)
local RoundService = require(script.Parent.RoundService)
local GiftService = require(script.Parent.GiftService)
local GiftClaims = require(script.Parent.GiftClaims)
local GiftReplicator = require(script.Parent.GiftReplicator)
local GiftSlots = require(script.Parent.GiftSlots)
local PlayerHazardService = require(script.Parent.PlayerHazardService)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local EnemyService = require(script.Parent.EnemyService)
local PrestigeService = require(script.Parent.PrestigeService)
local EventService = require(script.Parent.EventService)
local SpriteService = require(script.Parent.SpriteService)
local UnlockAnnouncer = require(script.Parent.UnlockAnnouncer)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local CollectGift = Remotes:WaitForChild("CollectGift") :: RemoteEvent
local SlideState = Remotes:WaitForChild("SlideState") :: RemoteEvent
local EnemyContact = Remotes:WaitForChild("EnemyContact") :: RemoteEvent

local SLOTS = 8
local RING_RADIUS = Config.TileGen.PlotRingRadius
local VOID_Y = -60 -- relative to the plot; below this a player has fallen

type PlotState = PlotState.State

local PlotService = {}

local beginRound = RoundService.BeginRound
local spawnNormal = GiftService.SpawnNormal
local rt = PlotState.Runtime
local plots, ownPlots = PlotState.Plots, PlotState.OwnPlots
local runningStates, syncRound, memberCount = PlotState.RunningStates, PlotState.SyncRound, PlotState.MemberCount
local teleportToSpawn = PlotState.TeleportToSpawn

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
	local position = Vector3.new(math.cos(angle) * RING_RADIUS, 50, math.sin(angle) * RING_RADIUS)
	return CFrame.new(position)
end

local function onProfileLoaded(player: Player)
	local slot = claimSlot()
	if not slot then
		warn("[PlotService] No free plot for", player.Name)
		return
	end
	local profile = DataService.GetProfile(player)
	local state: PlotState = {
		Player = player,
		Slot = slot,
		Origin = slotOrigin(slot),
		Model = nil :: any,
		Plot = nil,
		TileParts = {},
		Gifts = {},
		Slots = GiftSlots.Empty(),
		Round = RoundLogic.NewRound(profile.Data.Stats.Depth, 1),
		Members = { [player] = true },
		Markers = {},
		Decoys = {},
		Mods = { GoldMult = 1, EnemySpeed = 1, Passage = false },
		AltarUsed = false,
		WardenLeft = 0,
		WardenFailed = false,
		RoundStart = os.clock(),
		GenerationId = 0,
		NextGiftId = 1,
		NormalGifts = 0,
		LooseGolden = 0,
		GoldenCollected = 0,
		BeaconArmedAt = math.huge,
	}
	plots[player] = state
	ownPlots[player] = state
	beginRound(state)
	player.CharacterAdded:Connect(function()
		task.wait(0.2)
		local current = plots[player]
		if current then
			teleportToSpawn(current, player)
		end
	end)
end

local function onPlayerRemoving(player: Player)
	local state = ownPlots[player]
	PlotState.Forget(player)
	UnlockAnnouncer.Forget(player)
	if not state then
		return
	end
	-- Guests of this plot are sent home first (PartyService normally disbands before this runs).
	for member in state.Members do
		if member ~= player then
			PlotService.RemoveGuest(member)
		end
	end
	plots[player] = nil
	ownPlots[player] = nil
	usedSlots[state.Slot] = nil
	state.Model:Destroy()
end

-- Studio debug: flip a round modifier ("Passage" opens golden gifts while gathering).
function PlotService.DebugMod(player: Player, mod: string)
	local state = plots[player]
	if state and mod == "Passage" then
		state.Mods.Passage = true
	end
end

-- Rebuilds a player's plot from their saved Depth (used after Ignite).
function PlotService.Restart(player: Player)
	local state = ownPlots[player]
	if state then
		beginRound(state)
	end
end

-- Party: `guest` plays on `host`'s plot (their own plot pauses). The round restarts so the plot,
-- quota and golden count fit the new party size.
function PlotService.AddGuest(host: Player, guest: Player): boolean
	local state = ownPlots[host]
	if not state or host == guest or plots[guest] ~= ownPlots[guest] then
		return false
	end
	if not PartyMath.CanJoin(memberCount(state)) then
		return false
	end
	state.Members[guest] = true
	plots[guest] = state
	EconomyService.Refresh(guest)
	beginRound(state)
	return true
end

-- Sends a guest back to their own plot (also used when a party is disbanded).
function PlotService.RemoveGuest(guest: Player)
	local own = ownPlots[guest]
	local state = plots[guest]
	if not own or not state or state == own then
		return
	end
	state.Members[guest] = nil
	plots[guest] = own
	EconomyService.Refresh(guest)
	if own.Plot then
		teleportToSpawn(own, guest)
	end
	beginRound(state) -- the party plot shrinks back
	local ownProfile = DataService.GetProfile(guest)
	if ownProfile then
		syncRound(own)
		GiftReplicator.Snapshot(own, guest)
	end
end

function PlotService.MemberCount(player: Player): number
	local state = plots[player]
	return if state then memberCount(state) else 1
end

local started = false

function PlotService.Start()
	if started then
		return
	end
	started = true
	EnemyService.SetHitHandler(PlayerHazardService.ApplyHit)
	RoundService.Start()
	SpriteService.SetCollectHandler(GiftService.SpriteCollect)
	EventService.SetRushHandler(GiftService.SpawnRushGift)
	EventService.Start(runningStates)
	PrestigeService.SetRestartHandler(PlotService.Restart)
	EnemyService.Start(runningStates)

	DataService.ProfileLoaded:Connect(onProfileLoaded)
	DataService.ClientReady:Connect(function(player)
		local state = plots[player]
		if state and state.Round then
			syncRound(state)
			GiftReplicator.Snapshot(state, player)
		end
	end)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	CollectGift.OnServerEvent:Connect(GiftService.Collect)
	EnemyContact.OnServerEvent:Connect(function(player, part)
		-- The client saw itself touch an enemy: it can only ever hurt the reporter, and EnemyService re-checks the touch.
		local state = plots[player]
		if state and typeof(part) == "Instance" then
			EnemyService.Contact(state, player, part, rt(player).Trail)
		end
	end)
	SlideState.OnServerEvent:Connect(function(player, on)
		-- Only a flag: it widens collect reach and speeds Momentum, both bounded; speed itself is still sampled.
		local r = rt(player)
		local was = r.Sliding
		r.Sliding = on == true and not r.Falling
		if was or r.Sliding then
			r.SlideSeenAt = os.clock() -- sliding until now (or from now): gift reach keeps the slide bonus a moment longer
		end
		if was and not r.Sliding then
			r.SlideGraceUntil = os.clock() + 3 -- carried speed from a slide-hop
		end
	end)
	-- Gift spawning, sprites, triggers and fall detection run on one 0.1 s server tick.
	local accumulators: { [Player]: number } = {}
	task.spawn(function()
		while true do
			local dt = task.wait(0.1)
			for player, state in plots do
				-- Party guests are aliases of the host's state; only tick each plot once, from its owner.
				local profile = DataService.GetProfile(player)
				if state.Player == player and profile and state.Plot then
					if state.Round.Phase == "Gathering" then
						accumulators[player] = (accumulators[player] or 0) + dt
						local interval = EconomyMath.SpawnInterval(profile.Data.GiftUpgrades)
							* CurseMath.SpawnIntervalMult(profile.Data.Curses.Active)
							/ GiftMath.SpawnRateScale(state.Round.Quota)
						while accumulators[player] >= interval do
							accumulators[player] -= interval
							spawnNormal(state)
						end
					end
					SpriteService.Tick(state, dt, PrestigeService.GetShardEffects(player).SafeCollapse)
					PlayerHazardService.TickMarkers(state)
					for member in state.Members do
						PlayerHazardService.SampleMeters(member, dt)
						local root = member.Character and member.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
						if root then
							PlayerHazardService.TickTriggers(state, member, root)
							GiftClaims.Sample(state, member, root)
						end
						if root and root.Position.Y < state.Origin.Position.Y + VOID_Y then
							root.AssemblyLinearVelocity = Vector3.zero
							PlayerHazardService.OnFall(state, member)
						end
					end
				end
			end
		end
	end)
end

return PlotService
