-- PlotState: the shared runtime data behind every plot: the plot and per-player runtime types, the registries of
-- who plays on which plot, and small helpers every plot service needs (round sync, member count, teleport to the hub,
-- the tile under a position). It owns no game rules and starts nothing; it never requires another plot service.
-- Called by PlotService and the services split out of it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local ContactMath = require(Shared.ContactMath)
local Momentum = require(Shared.Momentum)
local RoundLogic = require(Shared.RoundLogic)
local SurgeMath = require(Shared.SurgeMath)
local TileGeometry = require(Shared.TileGeometry)

local StateSync = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("StateSync") :: RemoteEvent

local STAND_HEIGHT = 3 -- root height above the feet (CharacterController Stand)
local STEP_UP_REACH = 1.5 -- a surface this far above your feet still counts as underfoot (slopes, steps)

-- A gift is data only (no Instance; clients draw it). Kind: "Normal", "Golden" or a variant. Instant: rare/rush gold paid on pickup.
-- Slot: its spot in GiftSlots.
export type Gift = { Position: Vector3, Slot: any, Kind: string, Golden: boolean, Mult: number, Instant: boolean?, Variant: string? }
export type State = {
	Player: Player,
	Slot: number,
	Origin: CFrame,
	Model: Model,
	Plot: any,
	TileParts: { [string]: Part },
	Gifts: { [number]: Gift },
	Slots: any, -- GiftSlots.Set: the plot's gift spots (rebuilt with every plot)
	Round: RoundLogic.Round,
	Members: { [Player]: boolean }, -- the host plus any party guests playing on this plot
	Markers: { { Part: Part, Owner: Player, Gold: any, At: number } }, -- revive markers
	Decoys: { Part }, -- False Beacons curse decoys
	Mods: { GoldMult: number, EnemySpeed: number, Passage: boolean }, -- round modifiers from altars (Passage: golden gifts may appear while gathering)
	RoundStart: number, -- os.clock() when this round began
	WardenLeft: number, -- seconds left to survive in a Warden round
	WardenFailed: boolean,
	AltarUsed: boolean,
	GenerationId: number, -- bumps on regenerate so stale collapse threads stop
	NextGiftId: number,
	NormalGifts: number, -- normal gifts on the plot (GiftService keeps it current)
	LooseGolden: number, -- instant golden gifts on the plot
	GoldenCollected: number,
	Beacon: Part?, -- the pillar at the spawn hub; hidden until it rises (collapse start / Warden win)
	BeaconColumn: Part?, -- the beacon's light beam holder (PropBuilder.BeaconBeam): visible from anywhere on the plot
	BeaconArmedAt: number, -- os.clock() from which touching the beacon banks (math.huge while it is still hidden)
}

-- Per-player combat/skill state. Kept apart from the plot so party guests have their own meters,
-- shields and Gold at risk while sharing the host's plot.
export type Runtime = {
	Meters: Momentum.State,
	LastPos: Vector3?,
	MetersSentAt: number,
	Falling: boolean,
	InvulnUntil: number,
	Shields: number,
	AnchorUsed: boolean,
	PendingGold: any, -- BigNum at risk during a collapse
	SpeedAllowance: number?, -- raised briefly by movement abilities (dash, sprint)
	RadiusBonus: number, -- extra collect radius (Hookshot after a grapple)
	RadiusUntil: number,
	GhostUntil: number, -- Phantom ghost form: collect radius widens to the tether
	Surge: SurgeMath.State, -- gift pickups kick your top speed up (see SurgeMath)
	SlideGraceUntil: number, -- speed above top speed is still legitimate for a couple of seconds after a slide
	Sliding: boolean, -- client-reported; only grants Momentum gain and collect reach, both bounded
	SlideSeenAt: number, -- os.clock() the server last knew you were sliding (gift reach grace)
	AirborneSeenAt: number, -- os.clock() the server last saw you more than a jump above the tiles (gift reach grace)
	DeathStreak: number, -- deaths in a row; lengthens the respawn lockout
	LastDeathAt: number,
	DeadUntil: number,
	Trail: ContactMath.Trail, -- server-side positions over the last Config.Contact.LagWindow (touch checks)
	Deaths: number, -- deaths this round (shown in the summary)
	RoundGifts: any, -- BigNum of Gifts earned this round (shown in the summary)
}
type PlotState = State

local PlotState = {}

local runtimes: { [Player]: Runtime } = {}

local function rt(player: Player): Runtime
	local r = runtimes[player]
	if not r then
		r = {
			Meters = Momentum.new(),
			LastPos = nil,
			MetersSentAt = 0,
			Falling = false,
			InvulnUntil = 0,
			Shields = 0,
			AnchorUsed = false,
			PendingGold = BigNum.Zero,
			SpeedAllowance = nil,
			RadiusBonus = 0,
			RadiusUntil = 0,
			GhostUntil = 0,
			Surge = SurgeMath.new(),
			Sliding = false,
			SlideSeenAt = -math.huge,
			AirborneSeenAt = -math.huge,
			SlideGraceUntil = 0,
			DeathStreak = 0,
			LastDeathAt = -math.huge,
			DeadUntil = 0,
			Deaths = 0,
			Trail = {},
			RoundGifts = BigNum.Zero,
		}
		runtimes[player] = r
	end
	return r
end

-- plots[player] is the state the player is currently playing on: their own plot, or the host's while in a party.
local plots: { [Player]: PlotState } = {}
local ownPlots: { [Player]: PlotState } = {} -- every player's own plot, kept while they guest elsewhere
local plotsFolder = Instance.new("Folder")
plotsFolder.Name = "Plots"
plotsFolder.Parent = Workspace

-- Plots that are actually being played: a guest's own plot pauses (no enemies, rush gifts or sprites)
-- while they are on someone else's.
local function runningStates(): { [Player]: PlotState }
	local out = {}
	for player, state in ownPlots do
		if plots[player] == state then
			out[player] = state
		end
	end
	return out
end

local function syncRound(state: PlotState)
	local round = state.Round
	for member in state.Members do
		StateSync:FireClient(member, "Round", {
			Phase = round.Phase,
			Depth = round.Depth,
			Quota = round.Quota,
			Collected = round.Collected,
			PendingGold = BigNum.toString(rt(member).PendingGold),
			Timer = math.ceil(state.WardenLeft),
		})
	end
end

local function memberCount(state: PlotState): number
	local n = 0
	for _ in state.Members do
		n += 1
	end
	return n
end

-- Puts one player (default: the host) on the spawn hub.
local function teleportToSpawn(state: PlotState, player: Player?)
	local who = player or state.Player
	local character = who.Character
	if not character then
		return
	end
	character:PivotTo(state.Origin * CFrame.new(state.Plot.Hub.X, state.Plot.Hub.TopA + 4, state.Plot.Hub.Z))
end

local function teleportAll(state: PlotState)
	for member in state.Members do
		teleportToSpawn(state, member)
	end
end

-- Returns the tile Part under a position, its type, and the world height of its surface there (or nil if nothing is
-- under you). Tiles are rectangles with a surface height, so this is a lookup in the layout, not a physics query.
local function tileUnder(state: PlotState, position: Vector3): (Part?, string?, number?)
	local origin = state.Origin.Position
	local feet = position.Y - origin.Y - STAND_HEIGHT
	local piece, surface = TileGeometry.PieceAt(
		state.Plot,
		position.X - origin.X,
		position.Z - origin.Z,
		feet + STEP_UP_REACH,
		function(candidate)
			local part = state.TileParts[candidate.Key]
			return part ~= nil and part.Parent ~= nil and part:GetAttribute("Solid") == true
		end
	)
	if not piece then
		return nil, nil, nil
	end
	return state.TileParts[piece.Key], piece.Type, origin.Y + (surface :: number)
end

-- Drops a player's runtime when they leave.
function PlotState.Forget(player: Player)
	runtimes[player] = nil
end

PlotState.Runtime = rt
PlotState.Plots = plots
PlotState.OwnPlots = ownPlots
PlotState.Folder = plotsFolder
PlotState.RunningStates = runningStates
PlotState.SyncRound = syncRound
PlotState.MemberCount = memberCount
PlotState.TeleportToSpawn = teleportToSpawn
PlotState.TeleportAll = teleportAll
PlotState.TileUnder = tileUnder

return PlotState
