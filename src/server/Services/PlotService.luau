-- PlotService: owns every player's plot. Builds tiles from TileGen, spawns gifts with ids,
-- validates collect requests, runs the beacon / collapse / bank flow and advances Depth.
-- Plots sit in a ring around the origin (lobby island comes later); one plot per player.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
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
local PartyMath = require(Shared.PartyMath)
local AltarLogic = require(Shared.AltarLogic)
local WardenLogic = require(Shared.WardenLogic)
local TileCrumble = require(script.Parent.TileCrumble)
local PlotBuilder = require(script.Parent.PlotBuilder)
local TrialService = require(script.Parent.TrialService)
local TrialMath = require(Shared.TrialMath)
local DeathLogic = require(Shared.DeathLogic)
local SurgeMath = require(Shared.SurgeMath)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent
local CollectGift = Remotes:WaitForChild("CollectGift") :: RemoteEvent
local SlideState = Remotes:WaitForChild("SlideState") :: RemoteEvent

local SLOTS = 8
local RING_RADIUS = Config.TileGen.PlotRingRadius
local TILE_HEIGHT = Config.TileGen.Thickness
local VOID_Y = -60 -- relative to the plot; below this a player has fallen
local GIFT_SIZE = Vector3.new(2, 2, 2)
local GIFT_MARGIN = 4 -- gifts keep this far in from a tile edge
local STAND_HEIGHT = 3 -- root height above the feet (CharacterController Stand)
local STEP_UP_REACH = 1.5 -- a surface this far above your feet still counts as underfoot (slopes, steps)
local GROUNDED_REACH = 3.6 -- root height above a surface that still counts as standing on it

type Gift = { Part: Part, Golden: boolean, Mult: number, Instant: boolean?, Variant: string? } -- Instant: rare/rush gold paid on pickup
type PlotState = {
	Player: Player,
	Slot: number,
	Origin: CFrame,
	Model: Model,
	Plot: any,
	TileParts: { [string]: Part },
	Gifts: { [number]: Gift },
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
	GoldenCollected: number,
	Beacon: Part?, -- the pillar at the spawn hub; hidden until it rises (collapse start / Warden win)
	BeaconColumn: Part?, -- the tall light column that makes the beacon visible from anywhere on the plot
	BeaconArmedAt: number, -- os.clock() from which touching the beacon banks (math.huge while it is still hidden)
}

-- Per-player combat/skill state. Kept apart from the plot so party guests have their own meters,
-- shields and Gold at risk while sharing the host's plot.
type Runtime = {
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
	DeathStreak: number, -- deaths in a row; lengthens the respawn lockout
	LastDeathAt: number,
	DeadUntil: number,
	BounceReadyAt: number,
	Deaths: number, -- deaths this round (shown in the summary)
	RoundGifts: any, -- BigNum of Gifts earned this round (shown in the summary)
}

local PlotService = {}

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
			SlideGraceUntil = 0,
			DeathStreak = 0,
			LastDeathAt = -math.huge,
			DeadUntil = 0,
			Deaths = 0,
			BounceReadyAt = 0,
			RoundGifts = BigNum.Zero,
		}
		runtimes[player] = r
	end
	return r
end

-- Unlock messages already shown to each player (one line the first time a feature can appear on their plot).
local announced: { [Player]: { [number]: boolean } } = {}

local function announceUnlocks(state: PlotState)
	local host = state.Player
	if TrialMath.IsActive(DataService.GetProfile(host).Data) then
		return -- trial runs replay low Depths; their unlocks were already shown on the real run
	end
	local shown = announced[host]
	if not shown then
		shown = {}
		announced[host] = shown
	end
	for _, unlock in Config.UnlockMessages do
		if unlock.Depth == state.Round.Depth and not shown[unlock.Depth] then
			shown[unlock.Depth] = true
			for member in state.Members do
				StateSync:FireClient(member, "Toast", unlock.Text)
			end
		end
	end
end

-- plots[player] is the state the player is currently playing on: their own plot, or the host's while in a party.
local plots: { [Player]: PlotState } = {}
local ownPlots: { [Player]: PlotState } = {} -- every player's own plot, kept while they guest elsewhere
local usedSlots: { [number]: boolean } = {}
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

-- `golden`: place a golden gift. `instant`: it pays Gold on pickup (rare spawns and Golden Rush) instead of
-- being held at risk until banking like collapse golden gifts.
local function spawnGift(state: PlotState, golden: boolean, instant: boolean?)
	local solid, weights = {}, {}
	for _, part in state.TileParts do
		if part.Parent and part:GetAttribute("Solid") and part:GetAttribute("GiftSpot") then
			table.insert(solid, part)
			-- Bigger tiles hold proportionally more gifts.
			local area = part.Size.X * part.Size.Z / (Config.TileGen.PadNarrow * Config.TileGen.PadNarrow)
			table.insert(weights, GiftMath.TileWeight(part:GetAttribute("TileType"), golden and state.Round.Phase == "Collapsing") * area)
		end
	end
	if #solid == 0 then
		return
	end
	local tile = solid[GiftMath.Pick(weights, math.random())]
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

	local part = Instance.new("Part")
	part.Name = "Gift" .. id
	part.Size = GIFT_SIZE
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.Color = if golden
		then VisualStyle.Palette.Gold
		elseif variant then VisualStyle.VariantColors[variant]
		else VisualStyle.Palette.GiftCream
	part.Material = VisualStyle.Materials.Painted
	local room = Vector3.new(math.max(0, tile.Size.X - GIFT_MARGIN), 0, math.max(0, tile.Size.Z - GIFT_MARGIN))
	part.Position = tile.Position + Vector3.new((math.random() - 0.5) * room.X, TILE_HEIGHT / 2 + 2, (math.random() - 0.5) * room.Z)
	part:SetAttribute("GiftId", id)
	part:SetAttribute("Golden", golden)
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

local buildPlot -- forward declaration

local function beginRound(state: PlotState)
	local profile = DataService.GetProfile(state.Player)
	state.GenerationId += 1
	clearGifts(state)
	state.GoldenCollected = 0
	state.Mods = { GoldMult = 1, EnemySpeed = 1, Passage = false }
	state.AltarUsed = false
	for _, marker in state.Markers do
		marker.Part:Destroy()
	end
	table.clear(state.Markers)
	table.clear(state.Decoys)
	state.Round = RoundLogic.NewRound(profile.Data.Stats.Depth)
	-- Party plots: quota scales x1.6 per extra member.
	state.Round.Quota = math.ceil(state.Round.Quota * PartyMath.QuotaMult(memberCount(state)))
	state.WardenFailed = false
	state.WardenLeft = 0
	if WardenLogic.IsWardenDepth(state.Round.Depth) then
		-- Boss round: no gifts, survive the Warden's attacks to light the beacon.
		state.Round.Phase = "Warden"
		state.Round.Quota = 1
		state.WardenLeft = Config.Warden.SurviveSeconds
	end
	for member in state.Members do
		local r = rt(member)
		r.PendingGold = BigNum.Zero
		r.AnchorUsed = false
		r.Falling = false
		local memberData = DataService.GetProfile(member).Data
		r.Shields = ItemMath.StartShields(memberData.Items)
		-- Phantom's passive: the ghost survives one hit each round.
		if Config.Classes[memberData.Classes.Equipped].Passive.GhostShield then
			r.Shields += 1
		end
		r.RadiusBonus, r.RadiusUntil, r.GhostUntil = 0, 0, 0
		r.Deaths, r.RoundGifts = 0, BigNum.Zero
		SurgeMath.Reset(r.Surge)
	end
	buildPlot(state)
	teleportAll(state)
	EnemyService.OnRoundStart(state)
	SpriteService.OnRoundStart(state, PrestigeService.GetEffects(state.Player).Sprites)
	PlotService.SpawnFalseBeacons(state)
	PlotService.StartGatherFall(state)
	PlotService.SpawnAltar(state)
	PlotService.StartWarden(state)
	-- A few gifts are already waiting so the round starts moving immediately.
	if state.Round.Phase == "Gathering" then
		for _ = 1, EconomyMath.StartingGifts(DataService.GetProfile(state.Player).Data.GiftUpgrades) do
			spawnNormal(state)
		end
	end
	state.RoundStart = os.clock()
	announceUnlocks(state)
	for member in state.Members do
		StateSync:FireClient(member, "RoundIntro", {
			Depth = state.Round.Depth,
			Quota = state.Round.Quota,
			Warden = state.Round.Phase == "Warden",
			Party = memberCount(state),
		})
	end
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
	local hostDepth = state.Round.Depth

	-- Everyone on the plot banks together: each member keeps their own Gold, stats and Depth progress.
	for member in state.Members do
		local data = DataService.GetProfile(member).Data
		local r = rt(member)
		local stats = data.Stats
		stats.Banked += 1
		DailyService.Progress(member, "Bank", 1)
		if wasCollapse then
			stats.CollapseStreak += 1
			stats.BestCollapseStreak = math.max(stats.BestCollapseStreak, stats.CollapseStreak)
			if state.Round.GoldenSpawned > 0 and state.GoldenCollected >= state.Round.GoldenSpawned then
				stats.PerfectCollapse = true
			end
			DailyService.Progress(member, "Collapse", 1)
			AnalyticsLog.First(member, "Collapse")
		end
		AnalyticsLog.First(member, "Bank")

		local payout = r.PendingGold
		-- Wage Slip: flat Gold every banked round (one golden gift's worth per stack).
		local slips = ItemMath.WageSlipGoldens(data.Items)
		if slips > 0 then
			payout = BigNum.add(payout, BigNum.mul(EconomyService.GoldenValue(member), slips))
		end
		if BigNum.sign(payout) > 0 then
			DataService.AddCurrency(member, "Gold", payout)
		end
		r.PendingGold = BigNum.Zero
		StateSync:FireClient(member, "RoundSummary", {
			Depth = hostDepth,
			Gifts = BigNum.toString(r.RoundGifts),
			Gold = BigNum.toString(payout),
			Seconds = math.floor(os.clock() - state.RoundStart),
			Collapsed = wasCollapse,
			Perfect = wasCollapse and state.Round.GoldenSpawned > 0 and state.GoldenCollected >= state.Round.GoldenSpawned,
			Deaths = r.Deaths,
			Warden = WardenLogic.IsWardenDepth(hostDepth),
		})

		-- The host always advances; a guest only gains Depth on their own save if the host is within 10 of them.
		if member == state.Player or PartyMath.GuestGainsDepth(hostDepth, stats.Depth) then
			stats.Depth = if member == state.Player then nextDepth else stats.Depth + 1
			-- Trial runs start from Depth 1, so they must not count toward your real highest Depth.
			if not TrialMath.IsActive(data) then
				stats.HighestDepth = math.max(stats.HighestDepth, stats.Depth)
			end
		end
		EconomyService.Refresh(member)
		BadgeService.Check(member)
		LeaderboardService.Update(member)
		AnalyticsLog.Event(member, "DepthReached", stats.Depth)
	end
	EnemyService.OnRoundEnd(state)
	SpriteService.OnRoundEnd(state)
	OfferService.CheckOffers(state.Player, nextDepth) -- the host picks offers for the party
	TrialService.OnDepth(state.Player, nextDepth) -- may finish a trial and restore the real run
	task.delay(Config.Balance.BankDelay, function()
		if ownPlots[state.Player] == state then
			beginRound(state)
		end
	end)
end

-- The beacon rises out of the spawn hub with a light column. Touching it banks, but only once it has finished rising,
-- so standing on the hub when the quota fills cannot bank by accident.
local function raiseBeacon(state: PlotState)
	local beacon, column = state.Beacon, state.BeaconColumn
	if not beacon or not column then
		return
	end
	local cfg = Config.Beacon
	local hub = beacon:GetAttribute("HubTop") :: Vector3
	state.BeaconArmedAt = os.clock() + cfg.RiseSeconds
	beacon.Transparency, column.Transparency = 0, cfg.ColumnTransparency
	beacon.Position = hub - Vector3.new(0, cfg.PillarHeight / 2, 0)
	column.Size = Vector3.new(cfg.ColumnWidth, 1, cfg.ColumnWidth)
	column.Position = hub
	local info = TweenInfo.new(cfg.RiseSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(beacon, info, { Position = hub + Vector3.new(0, cfg.PillarHeight / 2, 0) }):Play()
	TweenService:Create(column, info, {
		Size = Vector3.new(cfg.ColumnWidth, cfg.ColumnHeight, cfg.ColumnWidth),
		Position = hub + Vector3.new(0, cfg.ColumnHeight / 2, 0),
	}):Play()
	local light = beacon:FindFirstChildOfClass("PointLight")
	if light then
		light.Enabled = true
	end
end

local function startCollapse(state: PlotState)
	if not RoundLogic.StartCollapse(state.Round) then
		return
	end
	local generation = state.GenerationId
	raiseBeacon(state)
	-- Team collapses are the best Gold: +50% golden gifts per extra member.
	state.Round.GoldenSpawned = math.ceil(state.Round.GoldenSpawned * PartyMath.GoldenMult(memberCount(state)))
	syncRound(state)

	for _ = 1, state.Round.GoldenSpawned do
		spawnGift(state, true)
	end

	-- Every solid tile piece except the hub falls, the furthest from the hub first.
	local falling = {}
	local rng = Random.new(state.Plot.Seed)
	for _, piece in state.Plot.Pieces do
		local part = state.TileParts[piece.Key]
		if part and part:GetAttribute("Solid") and not part:GetAttribute("Protected") then
			table.insert(falling, piece)
		end
	end
	local order = RoundLogic.CollapseOrder(falling, function()
		return rng:NextNumber()
	end)
	local interval = RoundLogic.DropInterval(state.Round.Depth, #order)
		* CurseMath.CollapseTimeMult(DataService.GetProfile(state.Player).Data.Curses.Active)
	for member in state.Members do
		StateSync:FireClient(member, "Collapse", { Seconds = interval * #order, Golden = state.Round.GoldenSpawned })
	end
	-- Every tile is warned Config.TileWarning.Lead seconds before it falls, so the next ones to go are always visible.
	local function stillOurs(): boolean
		return state.GenerationId == generation and ownPlots[state.Player] == state
	end
	for i, cell in order do
		local dropAt = i * interval
		local warnAt = math.max(0, dropAt - Config.TileWarning.Lead)
		task.delay(warnAt, function()
			local part = state.TileParts[cell.Key]
			if part and stillOurs() then
				TileCrumble.Crumble(part, dropAt - warnAt, stillOurs)
			end
		end)
	end
end

-- Auto-Bank (an Ember node plus the setting) lets idle players finish a round without touching anything.
local function autoBankOn(state: PlotState): boolean
	return DataService.GetProfile(state.Player).Data.Settings.AutoBank and PrestigeService.GetEffects(state.Player).AutoBank
end

-- The last normal gift of the quota was collected: the collapse starts by itself (golden gifts burst out, the beacon
-- rises, edge tiles start to crack). With Auto-Bank on the round banks straight away instead, skipping collapse Gold.
local function onQuotaReached(state: PlotState)
	if autoBankOn(state) then
		bank(state)
	else
		startCollapse(state)
	end
end

-- A fallen party member leaves a marker; a teammate touching it within 8 s restores their collapse Gold.
local function dropMarker(state: PlotState, player: Player, gold)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or memberCount(state) < 2 or BigNum.sign(gold) <= 0 then
		return
	end
	local part = Instance.new("Part")
	part.Name = "ReviveMarker"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(3, 3, 3)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.Color = VisualStyle.Palette.FrostTeal
	part.Material = VisualStyle.Materials.Emissive
	-- The player fell off the plot, so mark where they left it: the edge of the last tile they stood on.
	local height = state.Origin.Position.Y + TILE_HEIGHT + 3
	part.Position = Vector3.new(root.Position.X, height, root.Position.Z)
	part.Parent = state.Model
	table.insert(state.Markers, { Part = part, Owner = player, Gold = gold, At = os.clock() })
end

-- Knocked out or fell. The cost is TIME and round progress, never saved progress: you are out for a lockout that
-- grows with deaths in a row, you drop a slice of this round's gathering progress, lose your combo, Momentum and
-- Surge (and any collapse Gold at risk), and come back dazed.
local function die(state: PlotState, player: Player, reason: string)
	local r = rt(player)
	local now = os.clock()
	local data = DataService.GetProfile(player).Data
	r.DeathStreak = DeathLogic.NextStreak(r.DeathStreak, now - r.LastDeathAt)
	r.LastDeathAt = now
	r.Deaths += 1
	local lockout = DeathLogic.Lockout(r.DeathStreak)
	r.Falling = true
	r.DeadUntil = now + lockout
	r.Sliding = false
	Momentum.Reset(r.Meters)
	Momentum.BreakCombo(r.Meters)
	SurgeMath.Reset(r.Surge)
	data.Stats.CollapseStreak = 0
	if state.Round.Phase == "Warden" then
		state.WardenFailed = true
	end
	local lost = DeathLogic.QuotaLoss(state.Round.Collected, state.Round.Phase == "Gathering")
	state.Round.Collected -= lost
	local goldLost = false
	if state.Round.Phase == "Collapsing" then
		goldLost = BigNum.sign(r.PendingGold) > 0
		dropMarker(state, player, r.PendingGold)
		r.PendingGold = BigNum.Zero
	end
	AnalyticsLog.Event(player, "Death", 1, { Reason = reason, Phase = state.Round.Phase })
	StateSync:FireClient(
		player,
		"Death",
		{ Seconds = lockout, Reason = reason, Streak = r.DeathStreak, QuotaLost = lost, GoldLost = goldLost }
	)
	syncRound(state)
	task.delay(lockout, function()
		r.Falling = false
		if plots[player] == state then
			teleportToSpawn(state, player)
			r.InvulnUntil = os.clock() + Config.Death.RespawnInvuln
			StateSync:FireClient(player, "Daze", Config.Death.DazeSeconds)
		end
	end)
end

local function onFall(state: PlotState, player: Player)
	local r = rt(player)
	if r.Falling then
		return
	end
	local glass = CurseMath.OneHitKills(DataService.GetProfile(player).Data.Curses.Active)
	-- A shield absorbs one fall: no penalty, just a quick respawn (Glass Soul disables shields).
	if r.Shields > 0 and not glass then
		r.Shields -= 1
		r.Falling = true
		StateSync:FireClient(player, "Shield", r.Shields)
		task.delay(Config.Balance.RespawnDelay, function()
			r.Falling = false
			if plots[player] == state then
				teleportToSpawn(state, player)
			end
		end)
		return
	end
	-- Void Anchor: once per round a fall teleports you back instead of costing anything.
	local data = DataService.GetProfile(player).Data
	if ItemMath.HasVoidAnchor(data.Items) and not r.AnchorUsed and not glass then
		r.AnchorUsed = true
		teleportToSpawn(state, player)
		return
	end
	AnalyticsLog.Event(player, "Fall", 1, { Phase = state.Round.Phase })
	die(state, player, "Fell")
end

-- Warden boss round: telegraphed slams for 60 s. Surviving lights the beacon; a respawn fails the round with
-- no Depth gained, and each failure slows the Warden's attacks (pity) until it is beaten.
function PlotService.StartWarden(state: PlotState)
	if state.Round.Phase ~= "Warden" then
		return
	end
	local generation = state.GenerationId
	local host = DataService.GetProfile(state.Player).Data
	local interval = WardenLogic.AttackInterval(host.Stats.WardenFails)
	local cfg = Config.Warden

	local boss = Instance.new("Part")
	boss.Name = "Warden"
	boss.Shape = Enum.PartType.Ball
	boss.Size = Vector3.new(10, 10, 10)
	boss.Anchored = true
	boss.CanCollide = false
	boss.Color = VisualStyle.Palette.EnemyInk
	boss.Material = VisualStyle.Materials.Emissive
	boss.Position = state.Origin.Position + Vector3.new(0, 24, 0)
	boss.Parent = state.Model

	local function alive(): boolean
		return state.GenerationId == generation and ownPlots[state.Player] == state and state.Round.Phase == "Warden"
	end

	local function slam()
		local roots = {}
		for member in state.Members do
			local root = member.Character and member.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				table.insert(roots, root)
			end
		end
		if #roots == 0 then
			return
		end
		local at = roots[math.random(#roots)].Position
		local disc = Instance.new("Part")
		disc.Name = "WardenSlam"
		disc.Shape = Enum.PartType.Cylinder
		disc.Size = Vector3.new(0.5, cfg.Radius * 2, cfg.Radius * 2)
		disc.Orientation = Vector3.new(0, 0, 90)
		disc.Anchored = true
		disc.CanCollide = false
		disc.CanTouch = false
		disc.Transparency = 0.5
		disc.Color = VisualStyle.Palette.SignalRed
		disc.Material = VisualStyle.Materials.Emissive
		disc.Position = Vector3.new(at.X, state.Origin.Position.Y + state.Plot.Hub.TopA + 0.3, at.Z)
		disc.Parent = state.Model
		task.delay(cfg.Telegraph, function()
			if alive() then
				for member in state.Members do
					local root = member.Character and member.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if root then
						local dx, dz = root.Position.X - at.X, root.Position.Z - at.Z
						if EnemyLogic.InRange(dx, dz, cfg.Radius) and math.abs(root.Position.Y - disc.Position.Y) < 8 then
							PlotService.ApplyHit(state, "Warden", Vector3.new(dx, 0, dz), member)
						end
					end
				end
			end
			disc.Transparency = 0
			task.delay(0.2, function()
				disc:Destroy()
			end)
		end)
	end

	task.spawn(function()
		local elapsed, sinceAttack, sinceSync = 0, 0, 0
		while alive() do
			local dt = task.wait(0.25)
			elapsed += dt
			sinceAttack += dt
			sinceSync += dt
			state.WardenLeft = math.max(0, cfg.SurviveSeconds - elapsed)
			if sinceSync >= 1 then
				sinceSync = 0
				syncRound(state)
			end
			if sinceAttack >= interval then
				sinceAttack = 0
				slam()
			end
			local outcome = WardenLogic.Outcome(elapsed, state.WardenFailed)
			if outcome == "Won" and alive() then
				host.Stats.WardenFails = 0
				state.Round.Phase = "BeaconLit"
				boss:Destroy()
				syncRound(state)
				if autoBankOn(state) then
					bank(state)
				else
					raiseBeacon(state) -- no collapse after a boss: touch the beacon to bank
				end
				return
			elseif outcome == "Lost" and alive() then
				host.Stats.WardenFails += 1
				boss:Destroy()
				StateSync:FireClient(state.Player, "Toast", "The Warden holds. Its attacks slow a little - try again.")
				state.Round.Phase = "Banked" -- freezes the round while the plot rebuilds; no Depth is gained
				task.delay(2, function()
					if ownPlots[state.Player] == state and state.GenerationId == generation then
						beginRound(state)
					end
				end)
				return
			end
		end
		boss:Destroy()
	end)
end

-- Crumbling Ground (Greater Curse): tiles also fall while gathering, one every few seconds.
function PlotService.StartGatherFall(state: PlotState)
	if not CurseMath.GatherTilesFall(DataService.GetProfile(state.Player).Data.Curses.Active) then
		return
	end
	local generation = state.GenerationId
	task.spawn(function()
		while state.GenerationId == generation and ownPlots[state.Player] == state and state.Round.Phase == "Gathering" do
			task.wait(7)
			local candidates = {}
			for _, part in state.TileParts do
				if part.Parent and part:GetAttribute("Solid") and not part:GetAttribute("Protected") then
					table.insert(candidates, part)
				end
			end
			if state.GenerationId ~= generation or #candidates == 0 then
				return
			end
			local part = candidates[math.random(#candidates)]
			TileCrumble.Crumble(part, Config.TileWarning.Lead, function()
				return state.GenerationId == generation and ownPlots[state.Player] == state
			end)
		end
	end)
end

-- Shrine: from Depth 10 a round may hold one altar (25%). It is a choice; ignoring it costs nothing.
function PlotService.SpawnAltar(state: PlotState)
	local host = DataService.GetProfile(state.Player).Data
	local rng = Random.new(state.Plot.Seed + 31)
	local altar = AltarLogic.Roll(rng, state.Round.Depth, host.Curses.LastAltar or "")
	if not altar then
		return
	end
	local candidates = {}
	for _, part in state.TileParts do
		if part:GetAttribute("Solid") and part:GetAttribute("GiftSpot") then
			table.insert(candidates, part)
		end
	end
	if #candidates == 0 then
		return
	end
	local tile = candidates[rng:NextInteger(1, #candidates)]
	local shrine = Instance.new("Part")
	shrine.Name = "Altar"
	shrine.Size = Vector3.new(3, 6, 3)
	shrine.Anchored = true
	shrine.CanCollide = false
	shrine.Color = VisualStyle.Palette.HexPlum
	shrine.Material = VisualStyle.Materials.Emissive
	shrine.Position = tile.Position + Vector3.new(0, TILE_HEIGHT / 2 + 3, 0)
	shrine.Parent = state.Model
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = Config.Altars[altar].Name
	prompt.ObjectText = Config.Altars[altar].Desc
	prompt.KeyboardKeyCode = Enum.KeyCode.G
	prompt.HoldDuration = 0.5
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = 12
	prompt.Parent = shrine
	prompt.Triggered:Connect(function(who)
		if state.Members[who] and not state.AltarUsed then
			PlotService.UseAltar(state, who, altar, shrine)
		end
	end)
end

function PlotService.UseAltar(state: PlotState, player: Player, altar: string, shrine: Part)
	local data = DataService.GetProfile(player).Data
	local resolved = AltarLogic.Resolve(altar, data.Curses.LastAltar or "")
	if not resolved then
		return
	end
	local gold = DataService.GetCurrency(player, "Gold")
	local cost = AltarLogic.Cost(resolved, gold, EconomyService.GoldenValue(player), state.Round.Depth)
	if not BigNum.atLeast(gold, cost) then
		StateSync:FireClient(player, "Toast", "Not enough Gold for the " .. Config.Altars[resolved].Name)
		return
	end
	local r = rt(player)
	if resolved == "Cleansing" then
		local target = AltarLogic.CurseToCleanse(data.Curses.Active)
		if not target then
			StateSync:FireClient(player, "Toast", "No curse to cleanse")
			return
		end
		table.remove(data.Curses.Active, table.find(data.Curses.Active, target) :: number)
		StateSync:FireClient(player, "Hazards", { Curses = data.Curses, Enemies = data.Enemies })
		EconomyService.Refresh(player)
	elseif resolved == "Ward" then
		r.Shields += 1
		StateSync:FireClient(player, "Shield", r.Shields)
	elseif resolved == "Passage" then
		state.Mods.Passage = true
		StateSync:FireClient(player, "Toast", "The passage opens: golden gifts will now appear among the gifts this round")
	elseif resolved == "Greed" then
		state.Mods.GoldMult *= 3
		state.Mods.EnemySpeed *= 2
	elseif resolved == "Fortune" then
		local outcome = AltarLogic.FortuneOutcome(Random.new(os.clock() * 1000))
		if outcome == "DoubleGold" then
			state.Mods.GoldMult *= 2
		elseif outcome == "FreeShield" then
			r.Shields += 1
			StateSync:FireClient(player, "Shield", r.Shields)
		else
			EnemyService.AddEnemy(state)
		end
		StateSync:FireClient(player, "Toast", "Fortune: " .. outcome)
	end
	if BigNum.sign(cost) > 0 then
		DataService.SetCurrency(player, "Gold", BigNum.max(BigNum.sub(gold, cost), BigNum.Zero))
	end
	state.AltarUsed = true
	data.Curses.LastAltar = resolved
	shrine:Destroy()
end

-- Bounce pads launch the player; brittle tiles drop shortly after being stepped on (and respawn next round).
-- Triggers are read from the player's position each tick (not Touched), because our character controller moves the
-- body itself and non-colliding parts do not reliably fire Touched.
-- Returns the tile Part under a position, its type, and the world height of its surface there (or nil if nothing is
-- under you). Tiles are rectangles with a surface height, so this is a lookup in the layout, not a physics query.
local function tileUnder(state: PlotState, position: Vector3): (Part?, string?, number?)
	local origin = state.Origin.Position
	local feet = position.Y - origin.Y - STAND_HEIGHT
	local piece, surface = TileGen.PieceAt(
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

-- Runs every tick for each member standing on the plot: bounce pads, brittle tiles, banking by touching the beacon
-- during a collapse, and the False Beacons curse.
function PlotService.TickTriggers(state: PlotState, member: Player, root: BasePart)
	local r = rt(member)
	if r.Falling then
		return
	end
	local tile, tileType, surface = tileUnder(state, root.Position)
	local grounded = tile ~= nil and root.Position.Y <= (surface :: number) + GROUNDED_REACH
	if tile and grounded then
		if tileType == "Bounce" and os.clock() > r.BounceReadyAt then
			r.BounceReadyAt = os.clock() + 0.6
			StateSync:FireClient(member, "Launch", Config.Gifts.BounceVelocity)
		elseif tileType == "Lift" and os.clock() > r.BounceReadyAt then
			-- Lift pads (vertical plots) throw you up onto the next tier.
			r.BounceReadyAt = os.clock() + 0.6
			StateSync:FireClient(member, "Launch", Config.Vertical.PadVelocity)
		elseif tileType == "Brittle" and not tile:GetAttribute("Protected") and not tile:GetAttribute("Crumbling") then
			-- The whole 3 s fuse is the warning: the tile shakes and flashes from the moment you step on it.
			TileCrumble.Crumble(tile, Config.Gifts.BrittleDropDelay)
		end
	end
	-- Touching the risen beacon banks the round (after a collapse, or after a Warden fight).
	local phase = state.Round.Phase
	if (phase == "Collapsing" or phase == "BeaconLit") and state.Beacon and os.clock() >= state.BeaconArmedAt then
		local dx, dz = root.Position.X - state.Beacon.Position.X, root.Position.Z - state.Beacon.Position.Z
		if EnemyLogic.InRange(dx, dz, Config.Beacon.TouchRadius) then
			bank(state)
		end
	end
	-- False Beacons: standing on a decoy stuns you.
	for _, decoy in state.Decoys do
		if decoy.Parent then
			local dx, dz = root.Position.X - decoy.Position.X, root.Position.Z - decoy.Position.Z
			if EnemyLogic.InRange(dx, dz, 4) and os.clock() > r.InvulnUntil then
				r.InvulnUntil = os.clock() + 2
				StateSync:FireClient(member, "Stun", 1.5)
			end
		end
	end
end

function buildPlot(state: PlotState)
	if state.Model then
		state.Model:Destroy()
	end
	local profile = DataService.GetProfile(state.Player)
	local levels = profile.Data.GiftUpgrades
	-- Party plots grow by one tile of width per extra member (still capped at the 9x9 maximum).
	local width = math.min(Config.Balance.MaxPlotWidth, EconomyMath.PlotWidth(levels) + PartyMath.ExtraWidth(memberCount(state)))
	local warden = WardenLogic.IsWardenDepth(state.Round.Depth)
	local seed = os.time() + state.Slot * 7919 + state.GenerationId
	-- Each Rupture adds a vertical tier (never in a Warden fight, which happens on one flat arena).
	local tiers = if warden then 1 else EconomyMath.PlotTiers(profile.Data.Stats.Ruptures or 0, width)
	state.Plot = TileGen.Generate(seed, width, state.Round.Depth, EconomyMath.RareTileBonus(levels), tiers, warden)

	local model = Instance.new("Model")
	model.Name = state.Player.Name .. "_Plot"
	model:SetAttribute("Center", state.Origin.Position) -- lets clients find the plot they are standing on (PlotLocator)
	model.Parent = plotsFolder
	state.Model = model
	state.TileParts = PlotBuilder.Build(state.Plot, model, state.Origin)
	state.Gifts = {}

	-- Beacon: a pillar and a light column at the spawn hub, invisible until raiseBeacon lifts them out of the hub.
	local cfg = Config.Beacon
	local hubTop = state.Origin.Position + Vector3.new(state.Plot.Hub.X, state.Plot.Hub.TopA, state.Plot.Hub.Z)
	local beacon = Instance.new("Part")
	beacon.Name = "Beacon"
	beacon.Size = Vector3.new(cfg.PillarWidth, cfg.PillarHeight, cfg.PillarWidth)
	beacon.Anchored = true
	beacon.CanCollide = false
	beacon.CanTouch = false
	beacon.Transparency = 1
	beacon.Color = VisualStyle.Palette.FrostTeal
	beacon.Material = VisualStyle.Materials.Emissive
	beacon.Position = hubTop - Vector3.new(0, cfg.PillarHeight / 2, 0)
	beacon:SetAttribute("HubTop", hubTop)
	beacon.Parent = model

	local light = Instance.new("PointLight")
	light.Color = VisualStyle.Palette.FrostTeal
	light.Range = cfg.LightRange
	light.Brightness = cfg.LightBrightness
	light.Enabled = false
	light.Parent = beacon

	local column = Instance.new("Part")
	column.Name = "BeaconColumn"
	column.Size = Vector3.new(cfg.ColumnWidth, 1, cfg.ColumnWidth)
	column.Anchored = true
	column.CanCollide = false
	column.CanTouch = false
	column.CanQuery = false
	column.CastShadow = false
	column.Transparency = 1
	column.Color = VisualStyle.Palette.FrostTeal
	column.Material = VisualStyle.Materials.Emissive
	column.Position = hubTop
	column.Parent = model

	state.Beacon = beacon
	state.BeaconColumn = column
	state.BeaconArmedAt = math.huge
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
	local distance = (root.Position - gift.Part.Position).Magnitude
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
	if gift.Golden and not gift.Instant and state.Round.Phase ~= "Collapsing" then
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
		StateSync:FireClient(
			player,
			"Pickup",
			{ Pos = giftPosition, Value = BigNum.toString(goldValue), Golden = true, Gold = true, AtRisk = not gift.Instant, Combo = 0 }
		)
	else
		-- Skill multipliers: combo (pickups in a row) and Momentum (smooth fast routes), both server-computed.
		local meters = rt(player).Meters
		Momentum.Pickup(meters, os.clock())
		local combo = Momentum.ComboMultiplier(meters, PrestigeService.GetEffects(player).ComboCap)
		local skill = combo * Momentum.Multiplier(meters)
		local earned = EconomyService.GrantGifts(player, 1, gift.Mult * skill)
		SurgeMath.Add(runtime.Surge, os.clock())
		runtime.RoundGifts = BigNum.add(runtime.RoundGifts, earned)
		StateSync:FireClient(
			player,
			"Pickup",
			{ Pos = giftPosition, Value = BigNum.toString(earned), Golden = false, Variant = gift.Variant, Combo = meters.Combo }
		)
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
				PlotService.SpriteCollect(state, nearestId)
			end
		end
	end
	syncRound(state)
	if quotaReached then
		onQuotaReached(state)
	end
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
	runtimes[player] = nil
	announced[player] = nil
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

-- Sprites collect at half value with no combo or Momentum, and never touch golden gifts.
function PlotService.SpriteCollect(state: PlotState, giftId: number)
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
function PlotService.SpawnRushGift(state: PlotState)
	if
		state.Plot
		and (state.Round.Phase == "BeaconLit" or state.Round.Phase == "Collapsing")
		and countLooseGolden(state) < Config.Gifts.MaxRushGolden
	then
		spawnGift(state, true, true)
	end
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
	end
end

function PlotService.MemberCount(player: Player): number
	local state = plots[player]
	return if state then memberCount(state) else 1
end

-- Applies an enemy hit to one member: invulnerability and shields first, then the penalty table.
function PlotService.ApplyHit(state: PlotState, enemyId: string, away: Vector3, player: Player?)
	local victim = player or state.Player
	local r = rt(victim)
	local now = os.clock()
	if now < r.InvulnUntil or r.Falling then
		return
	end
	local glass = CurseMath.OneHitKills(DataService.GetProfile(victim).Data.Curses.Active)
	if r.Shields > 0 and not glass then
		r.Shields -= 1
		r.InvulnUntil = now + 1
		StateSync:FireClient(victim, "Shield", r.Shields)
		return
	end
	local collapsing = state.Round.Phase == "Collapsing"
	local outcome = EnemyLogic.Hit(enemyId, collapsing)
	if glass then
		-- Glass Soul: every hit is lethal.
		outcome = { Combo = true, Knockback = false, Respawn = true, LoseCollapseGold = collapsing, TileRot = false }
	end
	AnalyticsLog.Event(victim, "EnemyHit", 1, { Enemy = enemyId })
	if outcome.Respawn then
		-- Heavy hit: you are knocked out (lockout, lost progress, daze). See `die`.
		die(state, victim, enemyId)
		return
	end
	-- Light hits and knockbacks still hurt: they stagger you and bleed your Momentum and Surge.
	r.Meters.Value *= Config.Death.MomentumKeptOnHit
	SurgeMath.Reset(r.Surge)
	if outcome.Combo then
		Momentum.BreakCombo(r.Meters)
		StateSync:FireClient(victim, "Stun", Config.Death.StaggerSeconds)
	end
	if outcome.Knockback then
		StateSync:FireClient(victim, "Knockback", away)
	end
end

-- Studio debug: land a hit from `enemyId` on a player ("Echo" knocks out, "Wisp" staggers, ...).
function PlotService.DebugHit(player: Player, enemyId: string)
	local state = plots[player]
	if state and Config.Enemies[enemyId] then
		PlotService.ApplyHit(state, enemyId, Vector3.new(1, 0, 0), player)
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
		if tile:GetAttribute("Solid") and tile:GetAttribute("GiftSpot") then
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
		table.insert(state.Decoys, decoy)
	end
end

-- Called by ClassService after a validated ability use: widens the speed allowance for a moment.
function PlotService.OnAbility(player: Player, ability)
	local r = rt(player)
	local boost = (ability.SpeedMult or 1) * (if ability.Kind == "Dash" then 4 else 1) + 1
	r.SpeedAllowance = boost
	if ability.Kind == "Grapple" then
		r.RadiusBonus, r.RadiusUntil = 6, os.clock() + 3 -- simplified HookPull passive
	elseif ability.Kind == "Ghost" then
		r.GhostUntil = os.clock() + ability.Duration
	end
	if ability.Momentum then
		r.Meters.Value = math.min(100, r.Meters.Value + ability.Momentum) -- Runner: sprint fills Momentum
	end
	task.delay((ability.Duration or 0.5) + 1, function()
		if r.SpeedAllowance == boost then
			r.SpeedAllowance = nil
		end
	end)
end

-- Samples the player's horizontal speed from server-side positions (never client-reported).
function PlotService.SampleMeters(player: Player, dt: number)
	local r = rt(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local m = Config.Movement
	local pos = Vector3.new(root.Position.X, 0, root.Position.Z)
	if r.LastPos and not r.Falling then
		local speed = (pos - r.LastPos).Magnitude / dt
		-- Fastest this player can legitimately go right now: gear and class, ice, the Surge from recent pickups and a
		-- slide's kick. Anything beyond SpeedCheat x this is flagged and costs their Momentum.
		local profile = DataService.GetProfile(player)
		local gear = if profile
			then ItemMath.SpeedMult(profile.Data.Items) * (Config.Classes[profile.Data.Classes.Equipped].Passive.SpeedMult or 1)
			else 1
		local slideAllowed = r.Sliding or os.clock() < r.SlideGraceUntil -- a slide (and a slide-hop) can exceed top speed
		local possibleMax = (m.MaxSpeed * gear * m.IceSpeed + SurgeMath.Current(r.Surge, os.clock()))
			* (if slideAllowed then Config.Slide.CapMult else 1)
		if not Momentum.CheckSpeed(r.Meters, speed, possibleMax * (r.SpeedAllowance or 1)) then
			Momentum.Update(r.Meters, dt, speed, m.MaxSpeed, if r.Sliding then Config.Slide.MomentumMult else 1)
		end
	end
	r.LastPos = pos
	local now = os.clock()
	Momentum.Tick(r.Meters, now)
	if now - r.MetersSentAt >= 0.2 then
		r.MetersSentAt = now
		StateSync:FireClient(player, "Meters", {
			Combo = r.Meters.Combo,
			Momentum = math.floor(r.Meters.Value),
		})
	end
end

-- Revive markers: a teammate reaching one within 8 s restores the fallen player's collapse Gold.
local function tickMarkers(state: PlotState)
	for i = #state.Markers, 1, -1 do
		local marker = state.Markers[i]
		local expired = not PartyMath.CanRevive(os.clock() - marker.At)
		local revivedBy: Player? = nil
		if not expired then
			for member in state.Members do
				local root = member.Character and member.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if member ~= marker.Owner and root and (root.Position - marker.Part.Position).Magnitude < 8 then
					revivedBy = member
					break
				end
			end
		end
		if expired or revivedBy then
			if revivedBy then
				local r = rt(marker.Owner)
				r.PendingGold = BigNum.add(r.PendingGold, marker.Gold)
				local stats = DataService.GetProfile(revivedBy).Data.Stats
				stats.Revives += 1
				BadgeService.Check(revivedBy)
				syncRound(state)
			end
			marker.Part:Destroy()
			table.remove(state.Markers, i)
		end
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
	EventService.Start(runningStates)
	PrestigeService.SetRestartHandler(PlotService.Restart)
	EnemyService.Start(runningStates)

	DataService.ProfileLoaded:Connect(onProfileLoaded)
	DataService.ClientReady:Connect(function(player)
		local state = plots[player]
		if state and state.Round then
			syncRound(state)
		end
	end)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	CollectGift.OnServerEvent:Connect(collect)
	SlideState.OnServerEvent:Connect(function(player, on)
		-- Only a flag: it widens collect reach and speeds Momentum, both bounded; speed itself is still sampled.
		local r = rt(player)
		local was = r.Sliding
		r.Sliding = on == true and not r.Falling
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
						while accumulators[player] >= interval do
							accumulators[player] -= interval
							spawnNormal(state)
						end
					end
					SpriteService.Tick(state, dt, PrestigeService.GetShardEffects(player).SafeCollapse)
					tickMarkers(state)
					for member in state.Members do
						PlotService.SampleMeters(member, dt)
						local root = member.Character and member.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
						if root then
							PlotService.TickTriggers(state, member, root)
						end
						if root and root.Position.Y < state.Origin.Position.Y + VOID_Y then
							root.AssemblyLinearVelocity = Vector3.zero
							onFall(state, member)
						end
					end
				end
			end
		end
	end)
end

return PlotService
