-- GiftService: gifts on a plot: spawning (normal, golden, variants, the waiting cap), paying the CollectGift claims
-- GiftClaims accepts, sprite collection, Golden Rush drops and the Chain Idol. A gift on the server is only an id, a
-- position and its value data: no Instance. Every add and removal goes through addGift / removeGift, which keep the
-- counts and tell GiftReplicator (each client draws its own gifts). It never starts a collapse or banks: when a pickup
-- fills the quota it calls the handler the round owner registers.
-- Called by PlotService (round start, collapse, the spawn tick, wiring).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local CurseMath = require(Shared.CurseMath)
local GiftMath = require(Shared.GiftMath)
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
local GiftClaims = require(script.Parent.GiftClaims)
local GiftReplicator = require(script.Parent.GiftReplicator)
local GiftSlots = require(script.Parent.GiftSlots)
local VFXService = require(script.Parent.VFXService)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent

type PlotState = PlotState.State

local GiftService = {}

local rt = PlotState.Runtime
local plots = PlotState.Plots
local syncRound = PlotState.SyncRound

-- The round owner registers what happens when the quota fills (collapse, or bank with Auto-Bank).
local onQuotaReached: (PlotState) -> () = function(_state: PlotState) end

function GiftService.SetQuotaHandler(handler: (PlotState) -> ())
	onQuotaReached = handler
end

-- The counts every spawn checks, kept up to date here instead of scanning thousands of gifts.
local function adjustCounts(state: PlotState, gift: PlotState.Gift, delta: number)
	if not gift.Golden then
		state.NormalGifts += delta
	elseif gift.Instant then
		state.LooseGolden += delta -- instant (rare / rush) golden gifts lying on the plot
	end
end

local function addGift(state: PlotState, id: number, gift: PlotState.Gift)
	state.Gifts[id] = gift
	adjustCounts(state, gift, 1)
	GiftReplicator.Added(state, id, gift)
end

-- Takes a gift off the plot; returns it, or nil if it was already gone.
local function removeGift(state: PlotState, id: number): PlotState.Gift?
	local gift = state.Gifts[id]
	if not gift then
		return nil
	end
	state.Gifts[id] = nil
	adjustCounts(state, gift, -1)
	GiftSlots.Release(gift.Slot, os.clock())
	GiftReplicator.Removed(state, id)
	return gift
end

local function clearGifts(state: PlotState)
	table.clear(state.Gifts)
	state.NormalGifts, state.LooseGolden = 0, 0
	GiftSlots.Reset(state.Slots)
	GiftReplicator.Reset(state)
end

-- A new plot was built: lay out its gift spots (every tile's fixed pattern).
function GiftService.OnPlotBuilt(state: PlotState)
	state.Slots = GiftSlots.Build(state.Plot.Seed, state.TileParts)
end

local function countLooseGolden(state: PlotState): number
	return state.LooseGolden
end

-- `golden`: place a golden gift. `instant`: it pays Gold on pickup (rare spawns and Golden Rush) instead of
-- being held at risk until banking like collapse golden gifts. `slot`: a given free spot (the round's starting fill);
-- otherwise a free spot is picked, weighted by tile. Returns false when no spot is free.
local function spawnGift(state: PlotState, golden: boolean, instant: boolean?, slot: GiftSlots.Slot?): boolean
	local spot = slot or GiftSlots.Pick(state.Slots, golden and state.Round.Phase == "Collapsing", os.clock(), math.random())
	if not spot then
		return false
	end
	local tile = spot.Tile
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
	if variant == "Prism" then
		mult *= Config.GiftVariants.Prism.ValueMult
	elseif variant == "Cracked" then
		mult *= Config.GiftVariants.Cracked.ValueMult
	end
	local gift = {
		Position = spot.Position,
		Slot = spot,
		Kind = if golden then "Golden" else variant or "Normal",
		Golden = golden,
		Mult = if golden then 1 else mult,
		Instant = instant,
		Variant = variant,
	}
	GiftSlots.Take(spot, id)
	addGift(state, id, gift)

	-- Shattered Wrapping: normal gifts break if not collected within 4 s.
	if not golden and CurseMath.Has(DataService.GetProfile(state.Player).Data.Curses.Active, "ShatteredWrapping") then
		task.delay(4, function()
			if state.Gifts[id] == gift then
				removeGift(state, id)
			end
		end)
	end
	return true
end

-- The plot never holds more normal gifts than the round still needs: quota minus what you have already collected. So
-- standing around does not stockpile gifts to sweep up later; waiting just means waiting.
local function countNormal(state: PlotState): number
	return state.NormalGifts
end

-- Spawns one normal gift (on `slot` if given) unless the cap is reached or no spot is free; returns whether it did.
local function spawnNormal(state: PlotState, slot: GiftSlots.Slot?): boolean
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
	return spawnGift(state, false, nil, slot)
end

-- A round's starting gifts: `count` of them, filling whole tiles in a shuffled order so each tile's pattern is complete.
function GiftService.SpawnStart(state: PlotState, count: number)
	local placed = 0
	for _, slot in GiftSlots.StartOrder(state.Slots, Random.new(state.Plot.Seed)) do
		if placed >= count then
			break
		end
		if GiftSlots.Usable(slot, os.clock()) and spawnNormal(state, slot) then
			placed += 1
		end
	end
end

-- Pays an accepted claim (GiftClaims has checked the path, reach, phase and knock-out).
local function pay(player: Player, state: PlotState, giftId: number)
	local gift = state.Gifts[giftId]
	if not gift then
		return
	end
	local data = DataService.GetProfile(player).Data
	local runtime = rt(player)
	local quotaReached = false
	local giftPosition = gift.Position
	removeGift(state, giftId)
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
				local d = (other.Position - giftPosition).Magnitude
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
		removeGift(state, giftId)
		DataService.AddCurrency(state.Player, "Gold", BigNum.mul(EconomyService.GoldenValue(state.Player), 0.25))
		return
	end
	removeGift(state, giftId)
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
-- CollectGift: the client touched a gift. Only the type is checked here; GiftClaims decides, and pays through `pay`.
function GiftService.Collect(player: Player, giftId: any)
	if type(giftId) == "number" then
		GiftClaims.Request(player, giftId)
	end
end

GiftClaims.SetAcceptHandler(pay)

return GiftService
