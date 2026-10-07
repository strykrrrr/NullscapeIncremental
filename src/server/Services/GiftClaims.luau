-- GiftClaims: decides whether a player's CollectGift claim is good. It checks the claim against the path the server saw
-- the player take (ContactMath.PathDistance) and their reach (items, class, slide, airborne, Hookshot, Phantom; slide and
-- airborne count if seen within Config.Contact.StateGrace). A claim that is only too far is held and re-checked every
-- frame for Config.Contact.PendingWindow (the server's copy of the position may still be catching up), then refused; any
-- other failure is refused at once. In Studio every refusal (except "gone") is logged with its reason. It never pays: an accepted claim
-- goes to the handler GiftService registers. Called by GiftService (Request, SetAcceptHandler) and PlotService (Sample).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local ContactMath = require(Shared.ContactMath)
local ItemMath = require(Shared.ItemMath)
local RoundLogic = require(Shared.RoundLogic)
local DataService = require(script.Parent.DataService)
local PlotState = require(script.Parent.PlotState)

type PlotState = PlotState.State

local GiftClaims = {}

local AIRBORNE_HEIGHT = 4 -- studs above the tile surface that count as in the air (our controller, not FloorMaterial)
local IS_STUDIO = RunService:IsStudio()

local rt = PlotState.Runtime
local plots = PlotState.Plots

local onAccept: (Player, PlotState, number) -> () = function() end
local pending: { [Player]: { [number]: number } } = {} -- player -> giftId -> os.clock() of the first request
local heartbeat: RBXScriptConnection? = nil

function GiftClaims.SetAcceptHandler(handler: (Player, PlotState, number) -> ())
	onAccept = handler
end

local function rootOf(player: Player): BasePart?
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- More than a jump above the tiles right now (our controller has no FloorMaterial).
local function airborneNow(state: PlotState, root: BasePart): boolean
	local _, _, surface = PlotState.TileUnder(state, root.Position)
	local floorTop = surface or state.Origin.Position.Y + state.Plot.Hub.TopA
	return root.Position.Y > floorTop + AIRBORNE_HEIGHT
end

-- Records when the player was last airborne (called on the plot tick, and once per frame while claims are checked).
function GiftClaims.Sample(state: PlotState, player: Player, root: BasePart)
	if state.Plot and airborneNow(state, root) then
		rt(player).AirborneSeenAt = os.clock()
	end
end

-- The server's collect reach for `player` right now, with the state grace and Config.Contact.ReachMargin.
local function reach(player: Player, now: number): number
	local r = rt(player)
	local data = DataService.GetProfile(player).Data
	local airborne = ContactMath.Recently(false, r.AirborneSeenAt, now)
	local radius = ItemMath.CollectRadius(data.Items, airborne, Config.Classes[data.Classes.Equipped].Passive)
	if ContactMath.Recently(r.Sliding, r.SlideSeenAt, now) then
		radius += Config.Slide.CollectBonus -- sliding scoops gifts from a wider reach
	end
	if now < r.RadiusUntil then
		radius += r.RadiusBonus -- Hookshot: gifts near the hook point are easier to grab
	end
	if now < r.GhostUntil then
		radius = math.max(radius, Config.Classes.Phantom.Ability.Tether) -- Phantom: the ghost reaches out to the tether
	end
	return radius + Config.Contact.ReachMargin
end

-- Where the player is and how far they reach this frame, worked out once for all their claims; `Blocked` is set when no
-- claim can succeed right now (no character, knocked out).
type Mover = { Blocked: string?, At: { number }, Trail: ContactMath.Trail, Reach: number }

local function moverOf(player: Player, state: PlotState, now: number): Mover
	local root = rootOf(player)
	local r = rt(player)
	if not root or not state.Plot then
		return { Blocked = "no character", At = {}, Trail = r.Trail, Reach = 0 }
	elseif r.Falling or now < r.DeadUntil then
		return { Blocked = "knocked out", At = {}, Trail = r.Trail, Reach = 0 }
	end
	GiftClaims.Sample(state, player, root)
	local at = root.Position
	return { Blocked = nil, At = { now, at.X, at.Y, at.Z }, Trail = r.Trail, Reach = reach(player, now) }
end

-- One claim: "ok", or the reason it failed ("distance" is the only one worth waiting on), with the path distance and the
-- effective reach (CollectSlack included).
local function check(state: PlotState, giftId: number, mover: Mover): (string, number, number)
	local gift = state.Gifts[giftId]
	if not gift then
		return "gone", 0, 0
	elseif mover.Blocked then
		return mover.Blocked :: string, 0, 0
	elseif not ContactMath.GiftCollectable(gift.Golden, gift.Instant == true, state.Round.Phase) then
		return "not collectable now", 0, 0
	end
	local g = gift.Position
	local distance = ContactMath.PathDistance(mover.Trail, mover.At, g.X, g.Y, g.Z)
	local reason = if RoundLogic.CanCollect(true, distance, mover.Reach) then "ok" else "distance"
	return reason, distance, mover.Reach + Config.Balance.CollectSlack
end

-- Studio only: why a claim failed. "gone" is not logged: the gift was already taken (a Sprite, the Chain Idol) and its
-- removal is on its way to the client.
local function refuse(player: Player, giftId: number, reason: string, distance: number, radius: number)
	if IS_STUDIO and reason ~= "gone" then
		print(
			string.format(
				"[GiftClaims] refused gift %d for %s: %s (path %.2f studs, reach %.2f)",
				giftId,
				player.Name,
				reason,
				distance,
				radius
			)
		)
	end
end

local function stepPending()
	local now = os.clock()
	for player, claims in pending do
		local state = plots[player]
		local mover = if state then moverOf(player, state, now) else nil
		for giftId, firstAt in claims do
			local reason, distance, radius = "left the plot", 0, 0
			if state and mover then
				reason, distance, radius = check(state, giftId, mover)
			end
			local verdict = if reason == "ok" or reason == "distance"
				then ContactMath.ClaimVerdict(reason == "ok", firstAt, now)
				else "refuse"
			if verdict ~= "wait" then
				claims[giftId] = nil
				if verdict == "accept" then
					onAccept(player, state :: PlotState, giftId)
				else
					refuse(player, giftId, reason, distance, radius)
				end
			end
		end
		if next(claims) == nil or not player.Parent then
			pending[player] = nil
		end
	end
	if next(pending) == nil and heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
end

local function hold(player: Player, giftId: number, now: number): boolean
	local claims = pending[player]
	if not claims then
		claims = {}
		pending[player] = claims
	end
	if claims[giftId] then
		return true -- already held: the first request's clock keeps running
	end
	local count = 0
	for _ in claims do
		count += 1
	end
	if count >= Config.Contact.MaxPendingClaims then
		return false
	end
	claims[giftId] = now
	if not heartbeat then
		heartbeat = RunService.Heartbeat:Connect(stepPending)
	end
	return true
end

-- A CollectGift request (types already checked). Accepted now, held for re-checks, or refused.
function GiftClaims.Request(player: Player, giftId: number)
	local state = plots[player] -- party guests collect on the host's plot
	if not state then
		return
	end
	local now = os.clock()
	local reason, distance, radius = check(state, giftId, moverOf(player, state, now))
	if reason == "ok" then
		onAccept(player, state, giftId)
	elseif reason ~= "distance" then
		refuse(player, giftId, reason, distance, radius)
	elseif not hold(player, giftId, now) then
		refuse(player, giftId, "too many held claims", distance, radius)
	end
end

return GiftClaims
