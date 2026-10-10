-- GiftService: gifts on a plot. Places every gift of a round at once (GiftLayout), places the golden gifts at the collapse,
-- and validates and pays CollectGift requests. It never starts a collapse or banks: when a pickup fills the quota it calls
-- the handler RoundService registers.
--
-- Lag: the client hides a gift the frame it touches it, but the server's copy of the player runs a few frames behind
-- (about 0.35 s at full run, measured in Studio). A request that is out of reach now is kept and re-checked as new
-- positions arrive, for Config.Collect.ConfirmWindow. It still only pays if the path the server itself saw comes within
-- reach, so waiting never loosens the check. (Before this, most pickups at speed were refused and popped back.)
-- Called by RoundService (place, golden, clear), PlotService (the remote, the retry tick) and HazardService (reach).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local ContactMath = require(Shared.ContactMath)
local EconomyMath = require(Shared.EconomyMath)
local GiftLayout = require(Shared.GiftLayout)
local RoundLogic = require(Shared.RoundLogic)
local SurgeMath = require(Shared.SurgeMath)
local PlotState = require(script.Parent.PlotState)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local PlotBuilder = require(script.Parent.PlotBuilder)
local PropBuilder = require(script.Parent.PropBuilder)
local VFXService = require(script.Parent.VFXService)

local StateSync = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("StateSync") :: RemoteEvent

type State = PlotState.State

local GiftService = {}

local rt = PlotState.Runtime
local plots = PlotState.Plots
local syncRound = PlotState.SyncRound

local onQuotaReached: (State) -> () = function(_state: State) end

function GiftService.SetQuotaHandler(handler: (State) -> ())
	onQuotaReached = handler
end

function GiftService.Clear(state: State)
	for _, gift in state.Gifts do
		gift.Part:Destroy()
	end
	table.clear(state.Gifts)
end

local function addGift(state: State, position: Vector3, golden: boolean, detailed: boolean)
	local id = state.NextGiftId
	state.NextGiftId += 1
	local part = PropBuilder.Gift(if golden then "Golden" else "Normal", position, detailed, golden)
	part.Name = "Gift" .. id
	part:SetAttribute("GiftId", id)
	part:SetAttribute("Golden", golden)
	part.Parent = state.Model
	state.Gifts[id] = { Part = part, Golden = golden }
end

-- Tiles that may carry gifts, in a stable order (by key) so the same plot always gets the same layout.
local function giftTiles(state: State): { Part }
	local tiles = {}
	for _, part in state.TileParts do
		if part.Parent and part:GetAttribute("Solid") and part:GetAttribute("GiftSpot") and not part:GetAttribute("Protected") then
			table.insert(tiles, part)
		end
	end
	table.sort(tiles, function(a, b)
		return a.Name < b.Name
	end)
	return tiles
end

-- Places the round's gifts and returns how many went down.
function GiftService.Place(state: State, count: number): number
	local tiles = giftTiles(state)
	local descriptors = {}
	for i, tile in tiles do
		descriptors[i] = { SizeX = tile.Size.X, SizeZ = tile.Size.Z }
	end
	local plan = GiftLayout.Plan(descriptors, count)
	local detailLimit = Config.Props.Gift.DetailLimit
	for i, spot in plan do
		addGift(state, PlotBuilder.GiftSpot(tiles[spot.Tile], spot.U, spot.V), false, i <= detailLimit)
	end
	return #plan
end

-- Golden gifts at the collapse: one at the middle of each tile RoundLogic.GoldenSlots picks from the collapse order.
function GiftService.PlaceGolden(state: State, order: { { Key: string } }, count: number): number
	local placed = 0
	for _, index in RoundLogic.GoldenSlots(#order, count) do
		local tile = state.TileParts[order[index].Key]
		if tile and tile:GetAttribute("GiftSpot") then
			addGift(state, PlotBuilder.GiftSpot(tile, 0, 0), true, true)
			placed += 1
		end
	end
	return placed
end

-- A tile fell: every gift standing on it goes with it (nothing is left floating over the void).
function GiftService.RemoveOver(state: State, tile: BasePart)
	local half = tile.Size / 2
	for id, gift in state.Gifts do
		local offset = tile.CFrame:PointToObjectSpace(gift.Part.Position)
		if math.abs(offset.X) <= half.X and math.abs(offset.Z) <= half.Z and offset.Y > 0 then
			state.Gifts[id] = nil
			gift.Part:Destroy()
		end
	end
end

-- Pickup reach for this player right now: Magnet, plus the slide bonus.
function GiftService.Reach(player: Player): number
	local profile = DataService.GetProfile(player)
	local radius = EconomyMath.CollectRadius(if profile then profile.Data.Upgrades else nil)
	if rt(player).Sliding then
		radius += Config.Slide.CollectBonus
	end
	return radius
end

local function pay(state: State, player: Player, giftId: number, gift: PlotState.Gift)
	local position = gift.Part.Position
	state.Gifts[giftId] = nil
	gift.Part:Destroy()
	if gift.Golden then
		RoundLogic.AddGolden(state.Round)
		local gold = EconomyMath.GoldPerGolden(state.Round.Depth)
		state.PendingGold = BigNum.add(state.PendingGold, gold)
		StateSync:FireClient(player, "Pickup", { Id = giftId, Pos = position, Value = BigNum.toString(BigNum.new(gold)), Golden = true })
		VFXService.Play("GoldenPickup", position, { [player] = true }, player)
		syncRound(state)
		return
	end
	local earned = EconomyService.GrantGifts(player, state.Round.Depth, 1)
	state.RoundGifts = BigNum.add(state.RoundGifts, earned)
	SurgeMath.Add(rt(player).Surge, os.clock())
	StateSync:FireClient(player, "Pickup", { Id = giftId, Pos = position, Value = BigNum.toString(earned), Golden = false })
	VFXService.Play("GiftPickup", position, { [player] = true }, player)
	local quotaReached = RoundLogic.AddCollected(state.Round, 1)
	syncRound(state)
	if quotaReached then
		onQuotaReached(state)
	end
end

-- Checks one request. Returns "taken", "far" (not reached yet as far as the server has seen) or nil (refused for good).
local function tryCollect(player: Player, giftId: number): string?
	local state = plots[player]
	local gift = state and state.Gifts[giftId]
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not state or not gift or not gift.Part.Parent or not root then
		return nil
	end
	local r = rt(player)
	if r.Respawning or os.clock() < r.NoCollectUntil then
		return nil
	end
	if not ContactMath.GiftCollectable(gift.Golden, state.Round.Phase) then
		return nil
	end
	local at, giftAt = root.Position, gift.Part.Position
	local distance = ContactMath.PathDistance(r.Trail, { 0, at.X, at.Y, at.Z }, giftAt.X, giftAt.Y, giftAt.Z)
	if not ContactMath.WithinReach(distance, GiftService.Reach(player)) then
		return "far"
	end
	pay(state, player, giftId, gift)
	return "taken"
end

-- player -> giftId -> os.clock() to give up at.
local pending: { [Player]: { [number]: number } } = {}

-- The CollectGift remote.
function GiftService.Collect(player: Player, giftId: unknown)
	if type(giftId) ~= "number" or giftId ~= giftId then
		return
	end
	if tryCollect(player, giftId) ~= "far" then
		return
	end
	local mine = pending[player]
	if not mine then
		mine = {}
		pending[player] = mine
	end
	local held = 0
	for _ in mine do
		held += 1
	end
	if held < Config.Collect.MaxPending then
		mine[giftId] = os.clock() + Config.Collect.ConfirmWindow
	end
end

-- Re-checks this player's unconfirmed touches against their newest position (PlotService, after each sample).
function GiftService.RetryPending(player: Player)
	local mine = pending[player]
	if not mine then
		return
	end
	local now = os.clock()
	for giftId, giveUpAt in mine do
		if now > giveUpAt or tryCollect(player, giftId) ~= "far" then
			mine[giftId] = nil
		end
	end
	if next(mine) == nil then
		pending[player] = nil
	end
end

function GiftService.Forget(player: Player)
	pending[player] = nil
end

return GiftService
