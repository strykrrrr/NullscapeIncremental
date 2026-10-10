-- GiftService: gifts on a plot: spawning (normal, golden, variants, the waiting cap), validating and paying
-- CollectGift requests, sprite collection, Golden Rush drops and the Chain Idol. It never starts a collapse or banks:
-- when a pickup fills the quota it calls the handler the round owner registers.
-- Called by PlotService (round start, collapse, the spawn tick, wiring).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local ContactMath = require(Shared.ContactMath)
local CurseMath = require(Shared.CurseMath)
local GiftMath = require(Shared.GiftMath)
local GiftPattern = require(Shared.GiftPattern)
local ItemMath = require(Shared.ItemMath)
local Momentum = require(Shared.Momentum)
local RoundLogic = require(Shared.RoundLogic)
local SurgeMath = require(Shared.SurgeMath)
local PlotState = require(script.Parent.PlotState)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local ClassService = require(script.Parent.ClassService)
local PrestigeService = require(script.Parent.PrestigeService)
local DailyService = require(script.Parent.DailyService)
local EventService = require(script.Parent.EventService)
local PropBuilder = require(script.Parent.PropBuilder)
local PlotBuilder = require(script.Parent.PlotBuilder)
local VFXService = require(script.Parent.VFXService)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent

type PlotState = PlotState.State

local GiftService = {}

local rt = PlotState.Runtime
local plots = PlotState.Plots
local syncRound = PlotState.SyncRound
local tileUnder = PlotState.TileUnder

-- The round owner registers what happens when the quota fills (collapse, or bank with Auto-Bank).
local onQuotaReached: (PlotState) -> () = function(_state: PlotState) end

function GiftService.SetQuotaHandler(handler: (PlotState) -> ())
	onQuotaReached = handler
end

local function clearGifts(state: PlotState)
	for _, gift in state.Gifts do
		gift.Part:Destroy()
	end
	table.clear(state.Gifts)
end

-- Instant (rare / rush) golden gifts currently lying on the plot.
local function countLooseGolden(state: PlotState): number
	local n = 0
	for _, gift in state.Gifts do
		if gift.Golden and gift.Instant then
			n += 1
		end
	end
	return n
end

export type Placement = { Tile: BasePart, U: number, V: number } -- a pattern spot (GiftPattern)

-- `golden`: place a golden gift. `instant`: it pays Gold on pickup (rare spawns and Golden Rush) instead of
-- being held at risk until banking like collapse golden gifts. `at`: a pattern spot; without it the tile and spot are
-- random (refills of lost gifts, golden gifts).
local function spawnGift(state: PlotState, golden: boolean, instant: boolean?, at: Placement?)
	local solid, weights = {}, {}
	for _, part in state.TileParts do
		if part.Parent and part:GetAttribute("Solid") and part:GetAttribute("GiftSpot") then
			table.insert(solid, part)
			-- Bigger tiles hold proportionally more gifts.
			local area = part.Size.X * part.Size.Z / (Config.TileGen.PadMin * Config.TileGen.PadMin)
			table.insert(weights, GiftMath.TileWeight(part:GetAttribute("TileType"), golden and state.Round.Phase == "Collapsing") * area)
		end
	end
	if #solid == 0 then
		return
	end
	local tile = if at then at.Tile else solid[GiftMath.Pick(weights, math.random())]
	-- Golden gifts do not appear among the normal gifts unless an Altar of Passage is open this round (otherwise they
	-- only come once the beacon opens). With the passage open a share of spawns turn golden, up to a few waiting at once.
	if not golden and state.Mods.Passage and countLooseGolden(state) < Config.Gifts.MaxLooseGolden then
		local data = DataService.GetProfile(state.Player).Data
		local chance = GiftMath.RareGoldenChance(PrestigeService.GetEffects(state.Player).GoldenChanceMult, data.Stats.Ignites)
			* Config.AltarRules.PassageChanceMult
		if math.random() < chance then
			golden, instant = true, true
		end
	end
	-- Variants: Prism and Void need their Shard nodes; Cracked comes from the Shattered Wrapping curse.
	local variant: string? = nil
	if not golden then
		local shard = PrestigeService.GetShardEffects(state.Player)
		variant = GiftMath.Variant(math.random(), shard.PrismGifts, shard.VoidGifts)
		local curses = DataService.GetProfile(state.Player).Data.Curses.Active
		if not variant and CurseMath.Has(curses, "ShatteredWrapping") and math.random() < Config.GiftVariants.Cracked.Chance then
			variant = "Cracked"
		end
	end
	local id = state.NextGiftId
	state.NextGiftId += 1

	local mult = 1
	for _, def in Config.TileTypes do
		if def.Id == tile:GetAttribute("TileType") then
			mult = def.GiftMult
		end
	end

	-- Gifts are 3-part models, which is more than the plot part budget allows when hundreds are waiting: beyond
	-- Config.Props.Gift.DetailLimit they spawn as a plain cube, and only the first LightLimit golden gifts carry a light.
	local waiting, lit = 0, 0
	for _, other in state.Gifts do
		waiting += 1
		if other.Golden and other.Part:FindFirstChildOfClass("PointLight") then
			lit += 1
		end
	end
	local position = if at
		then PlotBuilder.GiftSpot(tile, at.U, at.V)
		else PlotBuilder.GiftSpot(tile, math.random() - 0.5, math.random() - 0.5)
	local kind = if golden then "Golden" else variant or "Normal"
	local part = PropBuilder.Gift(kind, position, waiting < Config.Props.Gift.DetailLimit, golden and lit < Config.Props.Gift.LightLimit)
	part.Name = "Gift" .. id
	part:SetAttribute("GiftId", id)
	part:SetAttribute("Golden", golden)
	part:SetAttribute("Instant", instant == true) -- the client applies the same collectable rule (ContactMath)
	part:SetAttribute("Variant", variant)
	part.Parent = state.Model
	if variant == "Prism" then
		mult *= Config.GiftVariants.Prism.ValueMult
	elseif variant == "Cracked" then
		mult *= Config.GiftVariants.Cracked.ValueMult
	end
	state.Gifts[id] = { Part = part, Golden = golden, Mult = if golden then 1 else mult, Instant = instant, Variant = variant }

	-- Shattered Wrapping: normal gifts break if not collected within 4 s.
	if not golden and CurseMath.Has(DataService.GetProfile(state.Player).Data.Curses.Active, "ShatteredWrapping") then
		task.delay(4, function()
			local gift = state.Gifts[id]
			if gift then
				state.Gifts[id] = nil
				gift.Part:Destroy()
			end
		end)
	end
end

-- The plot never holds more normal gifts than the round still needs: quota minus what you have already collected. So
-- standing around does not stockpile gifts to sweep up later; waiting just means waiting.
local function countNormal(state: PlotState): number
	local n = 0
	for _, gift in state.Gifts do
		if not gift.Golden then
			n += 1
		end
	end
	return n
end

-- Places every gift of the round at once, in each tile's pattern (GiftPattern), and returns how many. Tiles are taken in
-- a stable order (by key) so the same plot always gets the same layout.
local function placePatterns(state: PlotState, density: number): number
	local tiles, descriptors = {}, {}
	for key, part in state.TileParts do
		if part.Parent and part:GetAttribute("Solid") and part:GetAttribute("GiftSpot") then
			table.insert(tiles, { Key = key, Part = part })
		end
	end
	table.sort(tiles, function(a, b)
		return a.Key < b.Key
	end)
	for i, tile in tiles do
		descriptors[i] = { SizeX = tile.Part.Size.X, SizeZ = tile.Part.Size.Z, Type = tile.Part:GetAttribute("TileType") }
	end
	local plan, total = GiftPattern.Plan(descriptors, density, Config.Balance.MaxGiftsPerPlot)
	for i, spots in plan do
		for _, spot in spots do
			spawnGift(state, false, false, { Tile = tiles[i].Part, U = spot.U, V = spot.V })
		end
	end
	return total
end

local function spawnNormal(state: PlotState): boolean
	if countNormal(state) >= state.Round.Quota - state.Round.Collected then
		-- Normal gifts are capped, but an open passage still lets gold turn up (it does not count against the cap).
		if state.Mods.Passage and state.Round.Phase == "Gathering" and countLooseGolden(state) < Config.Gifts.MaxLooseGolden then
			local data = DataService.GetProfile(state.Player).Data
			local chance = GiftMath.RareGoldenChance(PrestigeService.GetEffects(state.Player).GoldenChanceMult, data.Stats.Ignites)
				* Config.AltarRules.PassageChanceMult
			if math.random() < chance then
				spawnGift(state, true, true)
			end
		end
		return false
	end
	spawnGift(state, false)
	return true
end

local function collect(player: Player, giftId)
	local state = plots[player] -- party guests collect on the host's plot
	if not state or type(giftId) ~= "number" then
		return
	end
	local gift = state.Gifts[giftId] -- plot membership: only gifts on the player's own plot exist here
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not gift or not gift.Part.Parent or not root then
		return
	end
	-- Lag: the client asks the moment it touches the gift, but the position the server holds may be a few frames behind
	-- or ahead, so the touch is checked against the path the player took over the last Config.Contact.LagWindow.
	local giftAt, at = gift.Part.Position, root.Position
	local distance = ContactMath.PathDistance(rt(player).Trail, { 0, at.X, at.Y, at.Z }, giftAt.X, giftAt.Y, giftAt.Z)
	local data = DataService.GetProfile(player).Data
	-- Characters use our own controller, so "airborne" is read from height above the tiles, not Humanoid.FloorMaterial.
	local _, _, surface = tileUnder(state, root.Position)
	local floorTop = surface or state.Origin.Position.Y + state.Plot.Hub.TopA
	local airborne = root.Position.Y > floorTop + 4
	local radius = ItemMath.CollectRadius(data.Items, airborne, Config.Classes[data.Classes.Equipped].Passive)
	local runtime = rt(player)
	local nowClock = os.clock()
	if runtime.Falling or nowClock < runtime.DeadUntil then
		return -- knocked out: no collecting until you respawn
	end
	if runtime.Sliding then
		radius += Config.Slide.CollectBonus -- sliding scoops gifts from a wider reach
	end
	if nowClock < runtime.RadiusUntil then
		radius += runtime.RadiusBonus -- Hookshot: gifts near the hook point are easier to grab
	end
	if nowClock < runtime.GhostUntil then
		radius = math.max(radius, Config.Classes.Phantom.Ability.Tether) -- Phantom: the ghost reaches out to the tether
	end
	if not RoundLogic.CanCollect(true, distance, radius) then
		return
	end

	-- Golden gifts held at risk only count while collapsing; leave stray ones on the ground otherwise.
	if not ContactMath.GiftCollectable(gift.Golden, gift.Instant == true, state.Round.Phase) then
		return
	end

	local quotaReached = false
	local giftPosition = gift.Part.Position
	state.Gifts[giftId] = nil
	gift.Part:Destroy()
	if gift.Golden then
		local goldValue = BigNum.mul(EconomyService.GoldenValue(player), state.Mods.GoldMult)
		if gift.Instant then
			-- Rare spawns and Golden Rush pay straight away; nothing is at risk.
			DataService.AddCurrency(player, "Gold", goldValue)
		else
			state.GoldenCollected += 1
			local r = rt(player)
			r.PendingGold = BigNum.add(r.PendingGold, goldValue)
		end
		DailyService.Progress(player, "Golden", 1)
		StateSync:FireClient(player, "Pickup", {
			Id = giftId,
			Pos = giftPosition,
			Value = BigNum.toString(goldValue),
			Golden = true,
			Gold = true,
			AtRisk = not gift.Instant,
			Combo = 0,
		})
		VFXService.Play("GoldenPickup", giftPosition, nil, player) -- the collector plays it on touch or from the Pickup event
	else
		-- Skill multipliers: combo (pickups in a row) and Momentum (smooth fast routes), both server-computed.
		local meters = rt(player).Meters
		Momentum.Pickup(meters, os.clock())
		local combo = Momentum.ComboMultiplier(meters, PrestigeService.GetEffects(player).ComboCap)
		local skill = combo * Momentum.Multiplier(meters)
		local earned = EconomyService.GrantGifts(player, 1, gift.Mult * skill)
		SurgeMath.Add(runtime.Surge, os.clock())
		runtime.RoundGifts = BigNum.add(runtime.RoundGifts, earned)
		StateSync:FireClient(player, "Pickup", {
			Id = giftId,
			Pos = giftPosition,
			Value = BigNum.toString(earned),
			Golden = false,
			Variant = gift.Variant,
			Combo = meters.Combo,
		})
		VFXService.Play("GiftPickup", giftPosition, nil, player) -- the collector plays it on touch or from the Pickup event
		if gift.Variant == "Void" then
			-- Void gift: raises gift gain to ^1.01 for 30 s.
			EconomyService.AddTimedPow(player, "VoidGift", Config.GiftVariants.Void.Pow, Config.GiftVariants.Void.PowSeconds)
		end
		ClassService.AddMasteryXp(player, 1)
		quotaReached = RoundLogic.AddCollected(state.Round, 1)
		EventService.AddGifts(1)
		DailyService.Progress(player, "Collect", 1)

		-- Chain Idol: a small chance to auto-collect the nearest neighbouring gift.
		if math.random() < ItemMath.ChainChance(data.Items) then
			local nearestId, nearestDist = nil, 20
			for id, other in state.Gifts do
				local d = (other.Part.Position - gift.Part.Position).Magnitude
				if not other.Golden and d < nearestDist then
					nearestId, nearestDist = id, d
				end
			end
			if nearestId then
				GiftService.SpriteCollect(state, nearestId)
			end
		end
	end
	syncRound(state)
	if quotaReached then
		onQuotaReached(state)
	end
end

-- Sprites collect at half value with no combo or Momentum, and never touch golden gifts.
function GiftService.SpriteCollect(state: PlotState, giftId: number)
	local gift = state.Gifts[giftId]
	if not gift then
		return
	end
	if gift.Golden then
		-- Safe Collapse: sprites gather golden gifts at 25% of active Gold, with no risk.
		if not PrestigeService.GetShardEffects(state.Player).SafeCollapse or state.Round.Phase ~= "Collapsing" then
			return
		end
		state.Gifts[giftId] = nil
		gift.Part:Destroy()
		DataService.AddCurrency(state.Player, "Gold", BigNum.mul(EconomyService.GoldenValue(state.Player), 0.25))
		return
	end
	state.Gifts[giftId] = nil
	gift.Part:Destroy()
	EconomyService.GrantGifts(state.Player, 1, gift.Mult * PrestigeService.GetShardEffects(state.Player).SpriteValue)
	local quotaReached = RoundLogic.AddCollected(state.Round, 1)
	syncRound(state)
	if quotaReached then
		onQuotaReached(state)
	end
end

-- Golden Rush: a golden gift drops on a plot (paid instantly) while the rush is on.
-- Like every golden gift, they only appear once the beacon is open (never while still gathering), and only a few at a time.
function GiftService.SpawnRushGift(state: PlotState)
	if
		state.Plot
		and (state.Round.Phase == "BeaconLit" or state.Round.Phase == "Collapsing")
		and countLooseGolden(state) < Config.Gifts.MaxRushGolden
	then
		spawnGift(state, true, true)
	end
end

GiftService.ClearGifts = clearGifts
GiftService.SpawnGift = spawnGift
GiftService.SpawnNormal = spawnNormal
GiftService.PlacePatterns = placePatterns
GiftService.Collect = collect

return GiftService
