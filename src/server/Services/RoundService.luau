-- RoundService: one round on a plot, from start to bank (docs/REWORK.md, "Core loop spec"):
--   begin: build the plot, place every gift, put the player on the hub, a 3-2-1 intro, then gathering
--   quota: the beacon rises, golden gifts appear, tiles fall from the far edges inward over CollapseSeconds
--   bank:  touching the risen beacon pays the Gold at risk, Depth + 1, next plot
--   fail:  falling during the collapse loses the Gold at risk, same Depth again
-- It registers the quota, beacon and fall handlers with GiftService and HazardService, which cannot require it.
-- Called by PlotService (Begin on join, Restart) and DebugService.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local RoundLogic = require(Shared.RoundLogic)
local SurgeMath = require(Shared.SurgeMath)
local TileGen = require(Shared.TileGen)
local PlotState = require(script.Parent.PlotState)
local GiftService = require(script.Parent.GiftService)
local HazardService = require(script.Parent.HazardService)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local PlotBuilder = require(script.Parent.PlotBuilder)
local PropBuilder = require(script.Parent.PropBuilder)
local PartUtil = require(script.Parent.PartUtil)
local TileCrumble = require(script.Parent.TileCrumble)
local VFXService = require(script.Parent.VFXService)

local StateSync = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("StateSync") :: RemoteEvent

type State = PlotState.State

local RoundService = {}

local rt = PlotState.Runtime
local plots = PlotState.Plots
local syncRound = PlotState.SyncRound

local function stillCurrent(state: State, generation: number): boolean
	return state.GenerationId == generation and plots[state.Player] == state
end

local function buildPlot(state: State, depth: number)
	if state.Model then
		state.Model:Destroy()
	end
	local seed = os.time() + state.Slot * 7919 + state.GenerationId
	state.Plot = TileGen.Generate(seed, RoundLogic.PlotWidth(depth), depth, 0, 1, false)
	local model = Instance.new("Model")
	model.Name = state.Player.Name .. "_Plot"
	model:SetAttribute("Center", state.Origin.Position) -- PlotLocator finds the plot you stand on by this
	model.Parent = PlotState.Folder
	state.Model = model
	state.TileParts = PlotBuilder.Build(state.Plot, model, state.Origin)
	local hub = state.Plot.Hub
	local hubTop = state.Origin.Position + Vector3.new(hub.X, hub.TopA, hub.Z)
	state.Beacon = PropBuilder.Beacon(model, hubTop, nil, true)
	state.BeaconColumn = PropBuilder.BeaconBeam(state.Beacon :: Part)
	state.BeaconArmedAt = math.huge
end

local function begin(state: State)
	local profile = DataService.GetProfile(state.Player)
	if not profile then
		return
	end
	local depth = profile.Data.Stats.Depth
	state.GenerationId += 1
	local generation = state.GenerationId
	GiftService.Clear(state)
	buildPlot(state, depth)
	local placed = GiftService.Place(state, RoundLogic.GiftCount(depth))
	state.Round = RoundLogic.NewRound(depth, placed)
	state.RoundGifts = BigNum.Zero
	state.PendingGold = BigNum.Zero
	state.RoundStart = os.clock()
	SurgeMath.Reset(rt(state.Player).Surge)
	PlotState.TeleportToSpawn(state)
	StateSync:FireClient(
		state.Player,
		"RoundIntro",
		{ Depth = depth, Total = placed, Quota = state.Round.Quota, Seconds = Config.Round.IntroSeconds }
	)
	syncRound(state)
	task.delay(Config.Round.IntroSeconds, function()
		if stillCurrent(state, generation) and RoundLogic.StartGathering(state.Round) then
			syncRound(state)
		end
	end)
end

-- The beacon waits lowered inside the hub. It rises with its light beam; touching it banks only once it has risen, so
-- standing on the hub when the quota fills cannot bank by accident.
local function raiseBeacon(state: State)
	local beacon, column = state.Beacon, state.BeaconColumn
	if not beacon or not column then
		return
	end
	local cfg = Config.Beacon
	state.BeaconArmedAt = os.clock() + cfg.RiseSeconds
	local info = TweenInfo.new(cfg.RiseSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local lift = (beacon:GetAttribute("FinalPosition") :: Vector3) - beacon.Position
	for _, part in PartUtil.PartsOf(beacon) do
		TweenService:Create(part, info, { Position = part.Position + lift }):Play()
	end
	for _, child in column:GetChildren() do
		if child:IsA("Beam") then
			child.Enabled = true
		end
	end
	TweenService:Create(column:FindFirstChild("Top") :: Attachment, info, { Position = Vector3.new(0, cfg.ColumnHeight, 0) }):Play()
	local light = beacon:FindFirstChildWhichIsA("PointLight", true)
	if light then
		light.Enabled = true
	end
end

-- Every solid tile except the hub falls, furthest from the hub first; each is warned before it drops.
local function collapseTiles(state: State, generation: number): { { Key: string } }
	local falling = {}
	for _, piece in state.Plot.Pieces do
		local part = state.TileParts[piece.Key]
		if part and part:GetAttribute("Solid") and not part:GetAttribute("Protected") then
			table.insert(falling, piece)
		end
	end
	local rng = Random.new(state.Plot.Seed)
	local order = RoundLogic.CollapseOrder(falling, function()
		return rng:NextNumber()
	end)
	local interval = RoundLogic.DropInterval(#order)
	for i, cell in order do
		local dropAt = i * interval
		local warnAt = math.max(0, dropAt - Config.TileWarning.Lead)
		task.delay(warnAt, function()
			local part = state.TileParts[cell.Key]
			if part and stillCurrent(state, generation) then
				TileCrumble.Crumble(part, dropAt - warnAt, function()
					return stillCurrent(state, generation)
				end)
				task.delay(dropAt - warnAt, function()
					if stillCurrent(state, generation) then
						GiftService.RemoveOver(state, part)
					end
				end)
			end
		end)
	end
	return order
end

local function onQuotaReached(state: State)
	local generation = state.GenerationId
	if not RoundLogic.StartCollapse(state.Round, 0) then
		return
	end
	raiseBeacon(state)
	if state.Beacon then
		VFXService.Play("CollapseStart", state.Beacon:GetAttribute("HubTop") :: Vector3, { [state.Player] = true })
	end
	local order = collapseTiles(state, generation)
	state.Round.GoldenTotal = GiftService.PlaceGolden(state, order, RoundLogic.GoldenCount(state.Round.Depth))
	StateSync:FireClient(state.Player, "Collapse", { Seconds = Config.Round.CollapseSeconds, Golden = state.Round.GoldenTotal })
	syncRound(state)
end

local function summary(state: State, banked: boolean)
	StateSync:FireClient(state.Player, "RoundSummary", {
		Depth = state.Round.Depth,
		Banked = banked,
		Gifts = BigNum.toString(state.RoundGifts),
		Gold = BigNum.toString(state.PendingGold),
		Golden = state.Round.GoldenCollected,
		GoldenTotal = state.Round.GoldenTotal,
		Seconds = math.floor(os.clock() - state.RoundStart),
	})
end

local function nextRound(state: State, delay: number)
	local generation = state.GenerationId
	task.delay(delay, function()
		if stillCurrent(state, generation) then
			begin(state)
		end
	end)
end

local function bank(state: State)
	local nextDepth = RoundLogic.Bank(state.Round)
	if not nextDepth then
		return
	end
	local player = state.Player
	if BigNum.sign(state.PendingGold) > 0 then
		EconomyService.GrantGold(player, state.PendingGold)
	end
	EconomyService.AddBanked(player)
	EconomyService.SetDepth(player, nextDepth)
	local lantern = state.Beacon and state.Beacon:FindFirstChild("Lantern", true) :: BasePart?
	if lantern then
		VFXService.Play("Bank", lantern.Position, { [player] = true })
	end
	summary(state, true)
	syncRound(state)
	nextRound(state, Config.Round.BankDelay)
end

local function fail(state: State)
	if not RoundLogic.Fail(state.Round) then
		return
	end
	summary(state, false)
	state.PendingGold = BigNum.Zero
	syncRound(state)
	nextRound(state, Config.Round.FailDelay)
end

RoundService.Begin = begin
RoundService.Bank = bank

-- Debug: fills the quota at once (Studio only, via DebugService).
function RoundService.DebugFillQuota(state: State)
	if state.Round.Phase ~= "Gathering" then
		return
	end
	state.Round.Collected = state.Round.Quota - 1
	if RoundLogic.AddCollected(state.Round, 1) then
		onQuotaReached(state)
	end
end

local started = false

function RoundService.Start()
	if started then
		return
	end
	started = true
	GiftService.SetQuotaHandler(onQuotaReached)
	HazardService.SetHandlers(bank, fail)
end

return RoundService
