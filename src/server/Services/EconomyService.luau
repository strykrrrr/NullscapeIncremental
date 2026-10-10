-- EconomyService: the only place currencies change for gameplay reasons: paying gifts and Gold, buying upgrades and
-- Ignite. Values come from EconomyMath; this service validates requests and applies results. It never starts rounds:
-- after an Ignite it asks the round owner to restart through the handler PlotService registers.
-- Called by GiftService and RoundService (payouts), the PurchaseUpgrade and Ignite remotes, and DebugService.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local EconomyMath = require(Shared.EconomyMath)
local UpgradeMath = require(Shared.UpgradeMath)
local DataService = require(script.Parent.DataService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent
local PurchaseUpgrade = Remotes:WaitForChild("PurchaseUpgrade") :: RemoteEvent
local IgniteRemote = Remotes:WaitForChild("Ignite") :: RemoteEvent

local EconomyService = {}

local REQUEST_GAP = 0.08 -- seconds between accepted shop requests per player
local lastRequest: { [Player]: number } = {}
local onIgnite: (Player) -> () = function(_player: Player) end

local function data(player: Player)
	local profile = DataService.GetProfile(player)
	return if profile then profile.Data else nil
end

local function throttled(player: Player): boolean
	local now = os.clock()
	if now - (lastRequest[player] or 0) < REQUEST_GAP then
		return true
	end
	lastRequest[player] = now
	return false
end

function EconomyService.SyncStats(player: Player)
	local d = data(player)
	if d then
		StateSync:FireClient(player, "Stats", table.clone(d.Stats))
	end
end

-- What one normal gift is worth to this player at `depth` right now.
function EconomyService.GiftValue(player: Player, depth: number)
	local d = data(player)
	if not d then
		return BigNum.new(1)
	end
	return EconomyMath.GiftValue(depth, d.Upgrades, BigNum.fromString(d.Currencies.Gold), BigNum.fromString(d.Currencies.Embers))
end

-- Pays `count` gifts at `depth`. Returns what was paid (BigNum).
function EconomyService.GrantGifts(player: Player, depth: number, count: number)
	local d = data(player)
	if not d then
		return BigNum.Zero
	end
	local amount = BigNum.mul(EconomyService.GiftValue(player, depth), count)
	DataService.AddCurrency(player, "Gifts", amount)
	d.Stats.TotalGifts = BigNum.toString(BigNum.add(BigNum.fromString(d.Stats.TotalGifts), amount))
	d.Stats.RunGifts = BigNum.toString(BigNum.add(BigNum.fromString(d.Stats.RunGifts), amount))
	return amount
end

function EconomyService.GrantGold(player: Player, amount)
	DataService.AddCurrency(player, "Gold", amount)
end

-- Records a banked round: Depth + 1 and the highest Depth.
function EconomyService.SetDepth(player: Player, depth: number)
	local d = data(player)
	if not d then
		return
	end
	d.Stats.Depth = depth
	d.Stats.HighestDepth = math.max(d.Stats.HighestDepth, depth)
	EconomyService.SyncStats(player)
end

function EconomyService.AddBanked(player: Player)
	local d = data(player)
	if d then
		d.Stats.Banked += 1
	end
end

local function buy(player: Player, id: unknown, all: unknown)
	if type(id) ~= "string" or type(all) ~= "boolean" or throttled(player) then
		return
	end
	local def = Config.UpgradesById[id]
	local d = data(player)
	if not def or not d then
		return
	end
	local level = d.Upgrades[id] or 0
	local wallet = BigNum.fromString(d.Currencies.Gifts)
	local count = if all then UpgradeMath.MaxAffordable(def, level, wallet) else math.min(1, UpgradeMath.MaxAffordable(def, level, wallet))
	if count <= 0 then
		return
	end
	local cost = UpgradeMath.BulkCost(def, level, count)
	DataService.SetCurrency(player, "Gifts", BigNum.sub(wallet, cost))
	d.Upgrades[id] = level + count
	StateSync:FireClient(player, "Upgrade", id, d.Upgrades[id])
end

-- Ignite: from Config.Ignite.MinDepth, trade the run (Depth, Gifts, upgrades) for Embers.
local function ignite(player: Player)
	if throttled(player) then
		return
	end
	local d = data(player)
	if not d or d.Stats.HighestDepth < Config.Ignite.MinDepth then
		return
	end
	local embers = EconomyMath.EmbersFor(BigNum.fromString(d.Stats.RunGifts))
	if embers <= 0 then
		return
	end
	DataService.AddCurrency(player, "Embers", embers)
	DataService.SetCurrency(player, "Gifts", 0)
	d.Upgrades = {}
	d.Stats.Depth = 1
	d.Stats.HighestDepth = 1
	d.Stats.RunGifts = "0;0"
	d.Stats.Ignites += 1
	DataService.Resync(player)
	EconomyService.SyncStats(player)
	onIgnite(player)
end

-- The round owner restarts the player's run after an Ignite.
function EconomyService.SetIgniteHandler(handler: (Player) -> ())
	onIgnite = handler
end

local started = false

function EconomyService.Start()
	if started then
		return
	end
	started = true
	PurchaseUpgrade.OnServerEvent:Connect(buy)
	IgniteRemote.OnServerEvent:Connect(ignite)
	DataService.ClientReady:Connect(EconomyService.SyncStats)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

return EconomyService
