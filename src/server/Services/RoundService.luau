-- RoundService: the round on a plot from start to bank: begin a round (build the plot, reset per-round state, start
-- enemies, sprites, altars, curses and the Warden), the quota-reached decision, the collapse, raising the beacon and
-- banking (payouts, Depth, offers, trials, then the next round). It registers those as handlers with the services
-- below it (gifts, hazards, the Warden), which cannot require it. Called by PlotService (lifecycle, party changes).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local CurseMath = require(Shared.CurseMath)
local EconomyMath = require(Shared.EconomyMath)
local ItemMath = require(Shared.ItemMath)
local PartyMath = require(Shared.PartyMath)
local RoundLogic = require(Shared.RoundLogic)
local SurgeMath = require(Shared.SurgeMath)
local TileGen = require(Shared.TileGen)
local TrialMath = require(Shared.TrialMath)
local VisualStyle = require(Shared.VisualStyle)
local WardenLogic = require(Shared.WardenLogic)
local PlotState = require(script.Parent.PlotState)
local GiftService = require(script.Parent.GiftService)
local WardenService = require(script.Parent.WardenService)
local PlayerHazardService = require(script.Parent.PlayerHazardService)
local AltarService = require(script.Parent.AltarService)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local EnemyService = require(script.Parent.EnemyService)
local OfferService = require(script.Parent.OfferService)
local PrestigeService = require(script.Parent.PrestigeService)
local BadgeService = require(script.Parent.BadgeService)
local DailyService = require(script.Parent.DailyService)
local LeaderboardService = require(script.Parent.LeaderboardService)
local AnalyticsLog = require(script.Parent.AnalyticsLog)
local SpriteService = require(script.Parent.SpriteService)
local TileCrumble = require(script.Parent.TileCrumble)
local UnlockAnnouncer = require(script.Parent.UnlockAnnouncer)
local PlotBuilder = require(script.Parent.PlotBuilder)
local PartUtil = require(script.Parent.PartUtil)
local PropBuilder = require(script.Parent.PropBuilder)
local TrialService = require(script.Parent.TrialService)
local VFXService = require(script.Parent.VFXService)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent

type PlotState = PlotState.State

local RoundService = {}

local rt = PlotState.Runtime
local ownPlots = PlotState.OwnPlots
local syncRound = PlotState.SyncRound
local memberCount = PlotState.MemberCount
local teleportAll = PlotState.TeleportAll
local plotsFolder = PlotState.Folder

local clearGifts, spawnGift, spawnNormal = GiftService.ClearGifts, GiftService.SpawnGift, GiftService.SpawnNormal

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
	AltarService.SpawnFalseBeacons(state)
	RoundService.StartGatherFall(state)
	AltarService.SpawnAltar(state)
	WardenService.StartWarden(state)
	-- A few gifts are already waiting so the round starts moving immediately.
	if state.Round.Phase == "Gathering" then
		for _ = 1, EconomyMath.StartingGifts(DataService.GetProfile(state.Player).Data.GiftUpgrades) do
			spawnNormal(state)
		end
	end
	state.RoundStart = os.clock()
	UnlockAnnouncer.Announce(state.Player, state.Members, state.Round.Depth)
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

-- The bank effect plays at the lantern once the beacon has risen (a collapse), else at the hub top (Auto-Bank and
-- Warden rounds bank without raising it).
local function playBankEffect(state: PlotState, raised: boolean)
	local beacon = state.Beacon
	if not beacon then
		return
	end
	local lantern = beacon:FindFirstChild("Lantern", true) :: BasePart?
	local position = if raised and lantern then lantern.Position else beacon:GetAttribute("HubTop") :: Vector3
	VFXService.Play("Bank", position, state.Members)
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
	playBankEffect(state, wasCollapse)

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
	column.Transparency = cfg.ColumnTransparency
	column.Size = Vector3.new(cfg.ColumnWidth, 1, cfg.ColumnWidth)
	column.Position = hub
	-- The beacon waits lowered inside the hub; every part of it is tweened up by the same amount (they are anchored, not welded).
	local info = TweenInfo.new(cfg.RiseSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local lift = (beacon:GetAttribute("FinalPosition") :: Vector3) - beacon.Position
	for _, part in PartUtil.PartsOf(beacon) do
		TweenService:Create(part, info, { Position = part.Position + lift }):Play()
	end
	TweenService:Create(column, info, {
		Size = Vector3.new(cfg.ColumnWidth, cfg.ColumnHeight, cfg.ColumnWidth),
		Position = hub + Vector3.new(0, cfg.ColumnHeight / 2, 0),
	}):Play()
	local light = beacon:FindFirstChildWhichIsA("PointLight", true)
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
	if state.Beacon then
		VFXService.Play("CollapseStart", state.Beacon:GetAttribute("HubTop") :: Vector3, state.Members)
	end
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

-- Crumbling Ground (Greater Curse): tiles also fall while gathering, one every few seconds.
function RoundService.StartGatherFall(state: PlotState)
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
	local beacon = PropBuilder.Beacon(model, hubTop, nil, true)

	local column = Instance.new("Part")
	column.Name = "BeaconColumn"
	column.Size = Vector3.new(cfg.ColumnWidth, 1, cfg.ColumnWidth)
	column.Anchored = true
	column.CanCollide = false
	column.CanTouch = false
	column.CanQuery = false
	column.CastShadow = false
	column.Transparency = 1
	column.Color = VisualStyle.Palette.Amber
	column.Material = VisualStyle.Materials.Emissive
	column.Position = hubTop
	column.Parent = model

	state.Beacon = beacon
	state.BeaconColumn = column
	state.BeaconArmedAt = math.huge
end

RoundService.BeginRound = beginRound

local started = false

-- Registers the round's handlers with the services below it.
function RoundService.Start()
	if started then
		return
	end
	started = true
	PlayerHazardService.SetBeaconHandler(bank)
	GiftService.SetQuotaHandler(onQuotaReached)
	WardenService.SetRoundHandlers({
		Bank = bank,
		RaiseBeacon = raiseBeacon,
		BeginRound = beginRound,
		AutoBankOn = autoBankOn,
	})
end

return RoundService
