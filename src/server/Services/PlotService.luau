-- PlotService: owns every player's plot. Builds tiles from TileGen, spawns gifts with ids,
-- validates collect requests, runs the beacon / collapse / bank flow and advances Depth.
-- Plots sit in a ring around the origin (lobby island comes later); one plot per player.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local EconomyMath = require(Shared.EconomyMath)
local Momentum = require(Shared.Momentum)
local RoundLogic = require(Shared.RoundLogic)
local TileGen = require(Shared.TileGen)
local VisualStyle = require(Shared.VisualStyle)
local ItemMath = require(Shared.ItemMath)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local ClassService = require(script.Parent.ClassService)
local EnemyService = require(script.Parent.EnemyService)
local OfferService = require(script.Parent.OfferService)
local PrestigeService = require(script.Parent.PrestigeService)
local BadgeService = require(script.Parent.BadgeService)
local DailyService = require(script.Parent.DailyService)
local EventService = require(script.Parent.EventService)
local LeaderboardService = require(script.Parent.LeaderboardService)
local AnalyticsLog = require(script.Parent.AnalyticsLog)
local GiftMath = require(Shared.GiftMath)
local SpriteService = require(script.Parent.SpriteService)
local CurseMath = require(Shared.CurseMath)
local EnemyLogic = require(Shared.EnemyLogic)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent
local CollectGift = Remotes:WaitForChild("CollectGift") :: RemoteEvent
local RoundAction = Remotes:WaitForChild("RoundAction") :: RemoteEvent

local SLOTS = 8
local RING_RADIUS = 240
local TILE_HEIGHT = 2
local VOID_Y = -60 -- relative to the plot; below this a player has fallen
local GIFT_SIZE = Vector3.new(2, 2, 2)

type Gift = { Part: Part, Golden: boolean, Mult: number, Instant: boolean? } -- Instant: rare/rush gold paid on pickup
type PlotState = {
	Player: Player,
	Slot: number,
	Origin: CFrame,
	Model: Model,
	Plot: any,
	TileParts: { [string]: Part },
	Gifts: { [number]: Gift },
	Round: RoundLogic.Round,
	PendingGold: any, -- BigNum at risk during a collapse
	GenerationId: number, -- bumps on regenerate so stale collapse threads stop
	NextGiftId: number,
	Falling: boolean,
	Shields: number,
	AnchorUsed: boolean?,
	InvulnUntil: number,
	GoldenCollected: number,
	SpeedAllowance: number?, -- raised briefly by movement abilities (dash, sprint)
	Meters: Momentum.State,
	LastPos: Vector3?,
	MetersSentAt: number,
	Beacon: Part?,
	CollapsePrompt: ProximityPrompt?,
	BankPrompt: ProximityPrompt?,
}

local PlotService = {}

local plots: { [Player]: PlotState } = {}
local usedSlots: { [number]: boolean } = {}
local plotsFolder = Instance.new("Folder")
plotsFolder.Name = "Plots"
plotsFolder.Parent = Workspace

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

local function tileKey(x: number, z: number): string
	return x .. "," .. z
end

local function tileWorldCFrame(state: PlotState, x: number, z: number): CFrame
	local ox, oz = TileGen.TileOffset(state.Plot, x, z)
	return state.Origin * CFrame.new(ox, 0, oz)
end

local function syncRound(state: PlotState)
	local round = state.Round
	StateSync:FireClient(state.Player, "Round", {
		Phase = round.Phase,
		Depth = round.Depth,
		Quota = round.Quota,
		Collected = round.Collected,
		PendingGold = BigNum.toString(state.PendingGold),
	})
end

local function teleportToSpawn(state: PlotState)
	local character = state.Player.Character
	if not character then
		return
	end
	local ox, oz = TileGen.TileOffset(state.Plot, state.Plot.Spawn.X, state.Plot.Spawn.Z)
	character:PivotTo(state.Origin * CFrame.new(ox, TILE_HEIGHT + 4, oz))
end

local function clearGifts(state: PlotState)
	for _, gift in state.Gifts do
		gift.Part:Destroy()
	end
	table.clear(state.Gifts)
end

-- `golden`: place a golden gift. `instant`: it pays Gold on pickup (rare spawns and Golden Rush) instead of
-- being held at risk until banking like collapse golden gifts.
local function spawnGift(state: PlotState, golden: boolean, instant: boolean?)
	local solid, weights = {}, {}
	for key, part in state.TileParts do
		if part.Parent and part:GetAttribute("Solid") then
			table.insert(solid, part)
			table.insert(weights, GiftMath.TileWeight(part:GetAttribute("TileType"), golden and state.Round.Phase == "Collapsing"))
		end
	end
	if #solid == 0 then
		return
	end
	local tile = solid[GiftMath.Pick(weights, math.random())]
	-- Rare golden: a small share of normal spawns turn golden (Golden Touch and Ignites raise it).
	if not golden then
		local data = DataService.GetProfile(state.Player).Data
		local chance = GiftMath.RareGoldenChance(PrestigeService.GetEffects(state.Player).GoldenChanceMult, data.Stats.Ignites)
		if math.random() < chance then
			golden, instant = true, true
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

	local part = Instance.new("Part")
	part.Name = "Gift" .. id
	part.Size = GIFT_SIZE
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.Color = if golden then VisualStyle.Palette.Gold else VisualStyle.Palette.GiftCream
	part.Material = VisualStyle.Materials.Painted
	part.Position = tile.Position + Vector3.new((math.random() - 0.5) * 10, TILE_HEIGHT / 2 + 2, (math.random() - 0.5) * 10)
	part:SetAttribute("GiftId", id)
	part.Parent = state.Model
	state.Gifts[id] = { Part = part, Golden = golden, Mult = if golden then 1 else mult, Instant = instant }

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

local function giftCap(state: PlotState): number
	local levels = DataService.GetProfile(state.Player).Data.GiftUpgrades
	local solid = 0
	for _, part in state.TileParts do
		if part:GetAttribute("Solid") then
			solid += 1
		end
	end
	return EconomyMath.MaxGiftsPerTile(levels) * solid
end

local buildPlot -- forward declaration

local function beginRound(state: PlotState)
	local profile = DataService.GetProfile(state.Player)
	state.GenerationId += 1
	clearGifts(state)
	state.PendingGold = BigNum.Zero
	state.GoldenCollected = 0
	state.AnchorUsed = false
	state.Round = RoundLogic.NewRound(profile.Data.Stats.Depth)
	state.Shields = ItemMath.StartShields(profile.Data.Items)
	buildPlot(state)
	teleportToSpawn(state)
	EnemyService.OnRoundStart(state)
	SpriteService.OnRoundStart(state, PrestigeService.GetEffects(state.Player).Sprites)
	PlotService.SpawnFalseBeacons(state)
	syncRound(state)
end

local function bank(state: PlotState)
	local profile = DataService.GetProfile(state.Player)
	-- Encore: while collapsing, the beacon needs a share of the golden gifts collected first.
	if state.Round.Phase == "Collapsing" then
		local needed = math.ceil(CurseMath.GoldenRequirement(profile.Data.Curses.Active) * state.Round.GoldenSpawned)
		if state.GoldenCollected < needed then
			return
		end
	end
	local wasCollapse = state.Round.Phase == "Collapsing"
	local nextDepth = RoundLogic.Bank(state.Round)
	if not nextDepth then
		return
	end
	local stats = profile.Data.Stats
	stats.Banked += 1
	DailyService.Progress(state.Player, "Bank", 1)
	if wasCollapse then
		stats.CollapseStreak += 1
		stats.BestCollapseStreak = math.max(stats.BestCollapseStreak, stats.CollapseStreak)
		if state.Round.GoldenSpawned > 0 and state.GoldenCollected >= state.Round.GoldenSpawned then
			stats.PerfectCollapse = true
		end
		DailyService.Progress(state.Player, "Collapse", 1)
		AnalyticsLog.First(state.Player, "Collapse")
	end
	AnalyticsLog.First(state.Player, "Bank")
	local payout = state.PendingGold
	-- Wage Slip: flat Gold every banked round (one golden gift's worth per stack).
	local slips = ItemMath.WageSlipGoldens(profile.Data.Items)
	if slips > 0 then
		payout = BigNum.add(payout, BigNum.mul(EconomyService.GoldenValue(state.Player), slips))
	end
	if BigNum.sign(payout) > 0 then
		DataService.AddCurrency(state.Player, "Gold", payout)
	end
	EnemyService.OnRoundEnd(state)
	SpriteService.OnRoundEnd(state)
	profile.Data.Stats.Depth = nextDepth
	profile.Data.Stats.HighestDepth = math.max(profile.Data.Stats.HighestDepth, nextDepth)
	EconomyService.Refresh(state.Player)
	OfferService.CheckOffers(state.Player, nextDepth)
	BadgeService.Check(state.Player)
	LeaderboardService.Update(state.Player)
	AnalyticsLog.Event(state.Player, "DepthReached", nextDepth)
	task.delay(1.5, function()
		if plots[state.Player] == state then
			beginRound(state)
		end
	end)
end

local function startCollapse(state: PlotState)
	if not RoundLogic.StartCollapse(state.Round) then
		return
	end
	local generation = state.GenerationId
	syncRound(state)

	for _ = 1, state.Round.GoldenSpawned do
		spawnGift(state, true)
	end

	-- Every solid tile except the spawn and beacon tiles falls, edges first.
	local solid = {}
	local rng = Random.new(state.Plot.Seed)
	for key, part in state.TileParts do
		if part:GetAttribute("Solid") and not part:GetAttribute("Protected") then
			solid[key] = true
		end
	end
	local order = RoundLogic.CollapseOrder(state.Plot.Width, solid, function()
		return rng:NextNumber()
	end)
	local interval = RoundLogic.DropInterval(state.Round.Depth, #order)
		* CurseMath.CollapseTimeMult(DataService.GetProfile(state.Player).Data.Curses.Active)
	task.spawn(function()
		for _, cell in order do
			task.wait(interval)
			if state.GenerationId ~= generation or plots[state.Player] ~= state then
				return
			end
			local part = state.TileParts[tileKey(cell.X, cell.Z)]
			if part and part.Parent then
				part:SetAttribute("Solid", false)
				part.Anchored = false
				task.delay(4, function()
					part:Destroy()
				end)
			end
		end
	end)
end

local function onFall(state: PlotState)
	if state.Falling then
		return
	end
	state.Falling = true
	-- A shield absorbs one fall: no lost Gold, no lost combo, just a respawn.
	if state.Shields > 0 then
		state.Shields -= 1
		task.delay(Config.Balance.RespawnDelay, function()
			state.Falling = false
			if plots[state.Player] == state then
				teleportToSpawn(state)
			end
		end)
		return
	end
	-- Void Anchor: once per round a fall teleports you back instead of costing anything.
	local items = DataService.GetProfile(state.Player).Data.Items
	if ItemMath.HasVoidAnchor(items) and not state.AnchorUsed then
		state.AnchorUsed = true
		state.Falling = false
		teleportToSpawn(state)
		return
	end
	-- Falling loses this collapse's Gold only, never Gifts.
	Momentum.Reset(state.Meters)
	Momentum.BreakCombo(state.Meters)
	DataService.GetProfile(state.Player).Data.Stats.CollapseStreak = 0
	AnalyticsLog.Event(state.Player, "Fall", 1, { Phase = state.Round.Phase })
	if state.Round.Phase == "Collapsing" then
		state.PendingGold = BigNum.Zero
		syncRound(state)
	end
	task.delay(Config.Balance.RespawnDelay, function()
		state.Falling = false
		if plots[state.Player] == state then
			teleportToSpawn(state)
		end
	end)
end

-- Bounce pads launch the player; brittle tiles drop shortly after being stepped on (and respawn next round).
function PlotService.HookTileEffects(state: PlotState, part: Part, tileType: string)
	if tileType ~= "Bounce" and tileType ~= "Brittle" then
		return
	end
	local triggered = false
	part.Touched:Connect(function(hit)
		if Players:GetPlayerFromCharacter(hit.Parent) ~= state.Player then
			return
		end
		if tileType == "Bounce" then
			StateSync:FireClient(state.Player, "Launch", Config.Gifts.BounceVelocity)
		elseif not triggered and not part:GetAttribute("Protected") then
			triggered = true
			task.delay(Config.Gifts.BrittleDropDelay, function()
				if part.Parent then
					part:SetAttribute("Solid", false)
					part.Anchored = false
					task.delay(4, function()
						part:Destroy()
					end)
				end
			end)
		end
	end)
end

function buildPlot(state: PlotState)
	if state.Model then
		state.Model:Destroy()
	end
	local profile = DataService.GetProfile(state.Player)
	local levels = profile.Data.GiftUpgrades
	local width = EconomyMath.PlotWidth(levels)
	local seed = os.time() + state.Slot * 7919 + state.GenerationId
	state.Plot = TileGen.Generate(seed, width, state.Round.Depth, EconomyMath.RareTileBonus(levels))

	local model = Instance.new("Model")
	model.Name = state.Player.Name .. "_Plot"
	model.Parent = plotsFolder
	state.Model = model
	state.TileParts = {}
	state.Gifts = {}

	local size = Config.TileGen.TileSize
	for x = 1, width do
		for z = 1, width do
			local tile = state.Plot.Tiles[x][z]
			if not tile.Void then
				local part = Instance.new("Part")
				part.Name = "Tile_" .. tileKey(x, z)
				part.Size = Vector3.new(size - 0.5, TILE_HEIGHT, size - 0.5)
				part.Anchored = true
				part.Color = VisualStyle.TileColors[tile.Type] or VisualStyle.Palette.StoneBase
				part.Material = VisualStyle.Materials.Stone
				part.CFrame = tileWorldCFrame(state, x, z)
				part:SetAttribute("Solid", true)
				part:SetAttribute("TileType", tile.Type)
				local isBeacon = x == state.Plot.Beacon.X and z == state.Plot.Beacon.Z
				local isSpawn = x == state.Plot.Spawn.X and z == state.Plot.Spawn.Z
				part:SetAttribute("Protected", isBeacon or isSpawn)
				part.Parent = model
				state.TileParts[tileKey(x, z)] = part
				PlotService.HookTileEffects(state, part, tile.Type)
			end
		end
	end

	-- Beacon: an emissive pillar on the farthest tile. Prompts only work once the quota fills.
	local beaconTile = state.TileParts[tileKey(state.Plot.Beacon.X, state.Plot.Beacon.Z)]
	local beacon = Instance.new("Part")
	beacon.Name = "Beacon"
	beacon.Size = Vector3.new(4, 10, 4)
	beacon.Anchored = true
	beacon.CanCollide = false
	beacon.Color = VisualStyle.Palette.StoneLight
	beacon.Material = VisualStyle.Materials.Emissive
	beacon.Position = beaconTile.Position + Vector3.new(0, TILE_HEIGHT / 2 + 5, 0)
	beacon.Parent = model

	local collapsePrompt = Instance.new("ProximityPrompt")
	collapsePrompt.ActionText = "Collapse for gold"
	collapsePrompt.KeyboardKeyCode = Enum.KeyCode.F
	collapsePrompt.HoldDuration = 0.4
	collapsePrompt.RequiresLineOfSight = false
	collapsePrompt.Enabled = false
	collapsePrompt.Parent = beacon
	collapsePrompt.Triggered:Connect(function(who)
		if who == state.Player then
			startCollapse(state)
		end
	end)

	local bankPrompt = Instance.new("ProximityPrompt")
	bankPrompt.ActionText = "Bank"
	bankPrompt.KeyboardKeyCode = Enum.KeyCode.R
	bankPrompt.UIOffset = Vector2.new(0, 70)
	bankPrompt.RequiresLineOfSight = false
	bankPrompt.Enabled = false
	bankPrompt.Parent = beacon
	bankPrompt.Triggered:Connect(function(who)
		if who == state.Player then
			bank(state)
		end
	end)

	-- Touching the beacon during a collapse banks (the greedy path from the design doc).
	beacon.CanTouch = true
	beacon.Touched:Connect(function(hit)
		local touching = Players:GetPlayerFromCharacter(hit.Parent)
		if touching == state.Player and state.Round.Phase == "Collapsing" then
			bank(state)
		end
	end)

	state.Beacon = beacon
	state.CollapsePrompt = collapsePrompt
	state.BankPrompt = bankPrompt
end

local function refreshBeacon(state: PlotState)
	local phase = state.Round.Phase
	if state.Beacon and state.CollapsePrompt and state.BankPrompt then
		state.Beacon.Color = if phase == "Gathering" then VisualStyle.Palette.StoneLight else VisualStyle.Palette.FrostTeal
		state.CollapsePrompt.Enabled = phase == "BeaconLit"
		state.BankPrompt.Enabled = phase == "BeaconLit" or phase == "Collapsing"
	end
end

local function collect(player: Player, giftId)
	local state = plots[player]
	if not state or type(giftId) ~= "number" then
		return
	end
	local gift = state.Gifts[giftId] -- plot membership: only gifts on the player's own plot exist here
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not gift or not gift.Part.Parent or not root then
		return
	end
	local distance = (root.Position - gift.Part.Position).Magnitude
	local data = DataService.GetProfile(player).Data
	local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
	local airborne = humanoid ~= nil and humanoid.FloorMaterial == Enum.Material.Air
	local radius = ItemMath.CollectRadius(data.Items, airborne, Config.Classes[data.Classes.Equipped].Passive)
	if not RoundLogic.CanCollect(true, distance, radius) then
		return
	end

	-- Golden gifts held at risk only count while collapsing; leave stray ones on the ground otherwise.
	if gift.Golden and not gift.Instant and state.Round.Phase ~= "Collapsing" then
		return
	end

	state.Gifts[giftId] = nil
	gift.Part:Destroy()
	if gift.Golden then
		if gift.Instant then
			-- Rare spawns and Golden Rush pay straight away; nothing is at risk.
			DataService.AddCurrency(player, "Gold", EconomyService.GoldenValue(player))
		else
			state.GoldenCollected += 1
			state.PendingGold = BigNum.add(state.PendingGold, EconomyService.GoldenValue(player))
		end
		DailyService.Progress(player, "Golden", 1)
	else
		-- Skill multipliers: combo (pickups in a row) and Momentum (smooth fast routes), both server-computed.
		Momentum.Pickup(state.Meters, os.clock())
		local combo = Momentum.ComboMultiplier(state.Meters, PrestigeService.GetEffects(player).ComboCap)
		local skill = combo * Momentum.Multiplier(state.Meters)
		EconomyService.GrantGifts(player, 1, gift.Mult * skill)
		ClassService.AddMasteryXp(player, 1)
		RoundLogic.AddCollected(state.Round, 1)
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
				PlotService.SpriteCollect(state, nearestId)
			end
		end
	end
	refreshBeacon(state)
	syncRound(state)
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
		Round = RoundLogic.NewRound(profile.Data.Stats.Depth),
		PendingGold = BigNum.Zero,
		GenerationId = 0,
		NextGiftId = 1,
		Falling = false,
		Shields = 0,
		InvulnUntil = 0,
		GoldenCollected = 0,
		Meters = Momentum.new(),
		LastPos = nil,
		MetersSentAt = 0,
	}
	plots[player] = state
	beginRound(state)
	player.CharacterAdded:Connect(function()
		task.wait(0.2)
		if plots[player] == state then
			teleportToSpawn(state)
		end
	end)
end

local function onPlayerRemoving(player: Player)
	local state = plots[player]
	if not state then
		return
	end
	plots[player] = nil
	usedSlots[state.Slot] = nil
	state.Model:Destroy()
end

-- Sprites collect at half value with no combo or Momentum, and never touch golden gifts.
function PlotService.SpriteCollect(state: PlotState, giftId: number)
	local gift = state.Gifts[giftId]
	if not gift or gift.Golden then
		return
	end
	state.Gifts[giftId] = nil
	gift.Part:Destroy()
	EconomyService.GrantGifts(state.Player, 1, gift.Mult * Config.Sprites.ValueMult)
	RoundLogic.AddCollected(state.Round, 1)
	refreshBeacon(state)
	syncRound(state)
end

-- Golden Rush: a golden gift drops on a plot (paid instantly) while the rush is on.
function PlotService.SpawnRushGift(state: PlotState)
	if state.Plot and (state.Round.Phase == "Gathering" or state.Round.Phase == "BeaconLit") then
		spawnGift(state, true, true)
	end
end

-- Rebuilds a player's plot from their saved Depth (used after Ignite).
function PlotService.Restart(player: Player)
	local state = plots[player]
	if state then
		beginRound(state)
	end
end

-- Applies an enemy hit: invulnerability and shields first, then the penalty table.
function PlotService.ApplyHit(state: PlotState, enemyId: string, away: Vector3)
	local now = os.clock()
	if now < state.InvulnUntil or state.Falling then
		return
	end
	if state.Shields > 0 then
		state.Shields -= 1
		state.InvulnUntil = now + 1
		StateSync:FireClient(state.Player, "Shield", state.Shields)
		return
	end
	local collapsing = state.Round.Phase == "Collapsing"
	local outcome = EnemyLogic.Hit(enemyId, collapsing)
	AnalyticsLog.Event(state.Player, "EnemyHit", 1, { Enemy = enemyId })
	if outcome.Respawn then
		DataService.GetProfile(state.Player).Data.Stats.CollapseStreak = 0
	end
	if outcome.Combo then
		Momentum.BreakCombo(state.Meters)
	end
	if outcome.Knockback then
		StateSync:FireClient(state.Player, "Knockback", away)
	end
	if outcome.LoseCollapseGold then
		state.PendingGold = BigNum.Zero
		syncRound(state)
	end
	if outcome.Respawn then
		state.InvulnUntil = now + Config.Balance.RespawnDelay + 1
		Momentum.Reset(state.Meters)
		state.Falling = true
		task.delay(Config.Balance.RespawnDelay, function()
			state.Falling = false
			if plots[state.Player] == state then
				teleportToSpawn(state)
			end
		end)
	end
end

-- False Beacons curse: two decoys that stun on touch.
function PlotService.SpawnFalseBeacons(state: PlotState)
	local data = DataService.GetProfile(state.Player).Data
	if not CurseMath.Has(data.Curses.Active, "FalseBeacons") then
		return
	end
	local candidates = {}
	for _, tile in state.TileParts do
		if tile:GetAttribute("Solid") and not tile:GetAttribute("Protected") then
			table.insert(candidates, tile)
		end
	end
	for _ = 1, math.min(2, #candidates) do
		local tile = table.remove(candidates, math.random(#candidates))
		local decoy = Instance.new("Part")
		decoy.Name = "FalseBeacon"
		decoy.Size = Vector3.new(4, 10, 4)
		decoy.Anchored = true
		decoy.CanCollide = false
		decoy.Color = VisualStyle.Palette.FrostTeal
		decoy.Material = VisualStyle.Materials.Emissive
		decoy.Position = tile.Position + Vector3.new(0, TILE_HEIGHT / 2 + 5, 0)
		decoy.Parent = state.Model
		decoy.Touched:Connect(function(hit)
			if Players:GetPlayerFromCharacter(hit.Parent) == state.Player and os.clock() > state.InvulnUntil then
				state.InvulnUntil = os.clock() + 2
				StateSync:FireClient(state.Player, "Stun", 1.5)
			end
		end)
	end
end

-- Called by ClassService after a validated ability use: widens the speed allowance for a moment.
function PlotService.OnAbility(player: Player, ability)
	local state = plots[player]
	if not state then
		return
	end
	local boost = (ability.SpeedMult or 1) * (if ability.Kind == "Dash" then 4 else 1) + 1
	state.SpeedAllowance = boost
	if ability.Momentum then
		state.Meters.Value = math.min(100, state.Meters.Value + ability.Momentum) -- Runner: sprint fills Momentum
	end
	task.delay((ability.Duration or 0.5) + 1, function()
		if state.SpeedAllowance == boost then
			state.SpeedAllowance = nil
		end
	end)
end

-- Samples the player's horizontal speed from server-side positions (never client-reported).
function PlotService.SampleMeters(state: PlotState, dt: number)
	local root = state.Player.Character and state.Player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local m = Config.Movement
	local pos = Vector3.new(root.Position.X, 0, root.Position.Z)
	if state.LastPos and not state.Falling then
		local speed = (pos - state.LastPos).Magnitude / dt
		local possibleMax = m.MaxSpeed * m.IceSpeed
		if not Momentum.CheckSpeed(state.Meters, speed, possibleMax * (state.SpeedAllowance or 1)) then
			Momentum.Update(state.Meters, dt, speed, m.MaxSpeed)
		end
	end
	state.LastPos = pos
	local now = os.clock()
	Momentum.Tick(state.Meters, now)
	if now - state.MetersSentAt >= 0.2 then
		state.MetersSentAt = now
		StateSync:FireClient(state.Player, "Meters", {
			Combo = state.Meters.Combo,
			Momentum = math.floor(state.Meters.Value),
		})
	end
end

local started = false

function PlotService.Start()
	if started then
		return
	end
	started = true
	EnemyService.SetHitHandler(PlotService.ApplyHit)
	SpriteService.SetCollectHandler(PlotService.SpriteCollect)
	EventService.SetRushHandler(PlotService.SpawnRushGift)
	EventService.Start(function()
		return plots
	end)
	PrestigeService.SetRestartHandler(PlotService.Restart)
	EnemyService.Start(function()
		return plots
	end)

	DataService.ProfileLoaded:Connect(onProfileLoaded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	CollectGift.OnServerEvent:Connect(collect)
	-- Reserved for UI buttons; prompts already drive these actions in world.
	RoundAction.OnServerEvent:Connect(function(player, action)
		local state = plots[player]
		if not state then
			return
		end
		if action == "Collapse" then
			startCollapse(state)
		elseif action == "Bank" then
			bank(state)
		end
	end)

	-- Gift spawning, beacon visuals and fall detection run on one 0.1 s server tick.
	local accumulators: { [Player]: number } = {}
	task.spawn(function()
		while true do
			local dt = task.wait(0.1)
			for player, state in plots do
				local profile = DataService.GetProfile(player)
				if profile and state.Plot then
					if state.Round.Phase == "Gathering" then
						accumulators[player] = (accumulators[player] or 0) + dt
						local interval = EconomyMath.SpawnInterval(profile.Data.GiftUpgrades)
						while accumulators[player] >= interval do
							accumulators[player] -= interval
							local normal = 0
							for _, gift in state.Gifts do
								if not gift.Golden then
									normal += 1
								end
							end
							if normal < giftCap(state) then
								spawnGift(state, false)
							end
						end
					end
					refreshBeacon(state)
					SpriteService.Tick(state, dt)
					-- Auto-Bank: with the node and the toggle on, the beacon banks itself (skips collapse Gold).
					if state.Round.Phase == "BeaconLit" and profile.Data.Settings.AutoBank and PrestigeService.GetEffects(player).AutoBank then
						bank(state)
					end
					PlotService.SampleMeters(state, dt)
					local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if root and root.Position.Y < state.Origin.Position.Y + VOID_Y then
						root.AssemblyLinearVelocity = Vector3.zero
						onFall(state)
					end
				end
			end
		end
	end)
end

return PlotService
