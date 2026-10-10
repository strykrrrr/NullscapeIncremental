-- PlotState: the shared runtime data behind every plot: the plot and per-player runtime types, the registry of who plays
-- on which plot, and small helpers every plot service needs (round sync, teleport to the hub, the tile under a position).
-- It owns no game rules and starts nothing; it never requires another plot service.
-- Called by PlotService, RoundService, GiftService and HazardService.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local ContactMath = require(Shared.ContactMath)
local RoundLogic = require(Shared.RoundLogic)
local SurgeMath = require(Shared.SurgeMath)
local TileGeometry = require(Shared.TileGeometry)

local StateSync = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("StateSync") :: RemoteEvent

local STAND_HEIGHT = 3 -- root height above the feet (CharacterController Stand)
local STEP_UP_REACH = 1.5 -- a surface this far above your feet still counts as underfoot (slopes, steps)

export type Gift = { Part: BasePart, Golden: boolean }
export type State = {
	Player: Player,
	Slot: number,
	Origin: CFrame,
	Model: Model?,
	Plot: any, -- TileGen.Plot
	TileParts: { [string]: Part },
	Gifts: { [number]: Gift },
	NextGiftId: number,
	Round: RoundLogic.Round,
	GenerationId: number, -- bumps on every new round so stale delayed work stops
	RoundStart: number,
	Beacon: BasePart?,
	BeaconColumn: Part?,
	BeaconArmedAt: number, -- os.clock() from which touching the beacon banks (math.huge while it is hidden)
	RoundGifts: any, -- BigNum earned this round (summary)
	PendingGold: any, -- BigNum of Gold at risk this collapse
}

-- Per-player runtime that is not saved.
export type Runtime = {
	Trail: ContactMath.Trail, -- server-side positions over the last Config.Contact.LagWindow (touch checks)
	LastPos: Vector3?,
	Surge: SurgeMath.State, -- gift pickups kick top speed up; the speed sanity check allows for it
	Sliding: boolean, -- client-reported, only widens pickup reach (bounded)
	SlideGraceUntil: number,
	NoCollectUntil: number, -- after an unexplained jump in position
	ExpectJumpUntil: number, -- the server itself moved the player (respawn): the jump is fine
	Respawning: boolean,
}

local PlotState = {}

local runtimes: { [Player]: Runtime } = {}

local function rt(player: Player): Runtime
	local r = runtimes[player]
	if not r then
		r = {
			Trail = {},
			LastPos = nil,
			Surge = SurgeMath.new(),
			Sliding = false,
			SlideGraceUntil = 0,
			NoCollectUntil = 0,
			ExpectJumpUntil = 0,
			Respawning = false,
		}
		runtimes[player] = r
	end
	return r
end

local plots: { [Player]: State } = {}
local plotsFolder = Instance.new("Folder")
plotsFolder.Name = "Plots"
plotsFolder.Parent = Workspace

-- Sends the round's public state to its player.
local function syncRound(state: State)
	local round = state.Round
	StateSync:FireClient(state.Player, "Round", {
		Phase = round.Phase,
		Depth = round.Depth,
		Total = round.Total,
		Quota = round.Quota,
		Collected = round.Collected,
		GoldenTotal = round.GoldenTotal,
		GoldenCollected = round.GoldenCollected,
		PendingGold = BigNum.toString(state.PendingGold),
	})
end

-- Where a player (re)appears on the hub: off to one side of the beacon, never inside its touch radius, so a respawn can
-- never bank (play-test 2026-10-09: dying during the collapse banked for free).
local function spawnCFrame(state: State): CFrame
	local hub = state.Plot.Hub
	local offset = Config.Round.SpawnClearance
	return state.Origin * CFrame.new(hub.X + offset, hub.TopA + 4, hub.Z + offset) * CFrame.Angles(0, math.rad(45), 0)
end

local function teleportToSpawn(state: State)
	local character = state.Player.Character
	if not character then
		return
	end
	rt(state.Player).ExpectJumpUntil = os.clock() + 1
	table.clear(rt(state.Player).Trail)
	character:PivotTo(spawnCFrame(state))
end

-- The tile Part under a position, its type, and the world height of its surface there (nil if nothing is under you).
-- Tiles are rectangles with a surface height, so this is a lookup in the layout, not a physics query.
local function tileUnder(state: State, position: Vector3): (Part?, string?, number?)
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

function PlotState.Forget(player: Player)
	runtimes[player] = nil
end

PlotState.Runtime = rt
PlotState.Plots = plots
PlotState.Folder = plotsFolder
PlotState.SyncRound = syncRound
PlotState.SpawnCFrame = spawnCFrame
PlotState.TeleportToSpawn = teleportToSpawn
PlotState.TileUnder = tileUnder

return PlotState
