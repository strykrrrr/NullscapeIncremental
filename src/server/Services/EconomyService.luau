-- EconomyService: owns the gift pipeline, gift grants and upgrade purchases.
-- All math is server-side; clients only send "buy upgrade X" and the server decides the result.

local Players = game:GetService("Players")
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

local PURCHASE_COOLDOWN = 0.1 -- seconds between purchase requests per player
local MAX_BULK = 1e6

local EconomyService = {}

local pipelines: { [Player]: any } = {} -- cached gift pipeline per player
local lastRequest: { [Player]: number } = {}

local function rebuild(player: Player)
	local profile = DataService.GetProfile(player)
	if not profile then
		return
	end
	pipelines[player] = EconomyMath.BuildGiftPipeline(profile.Data.GiftUpgrades, profile.Data.Stats.Depth)
end

-- The player's pipeline, so other services can register their own mult/pow sources on it.
function EconomyService.GetPipeline(player: Player)
	if not pipelines[player] then
		rebuild(player)
	end
	return pipelines[player]
end

function EconomyService.GetGiftValue(player: Player)
	local profile = assert(DataService.GetProfile(player), "EconomyService: profile not loaded")
	return EconomyMath.GiftValue(profile.Data.GiftUpgrades, EconomyService.GetPipeline(player))
end

-- Pays out `count` gifts at the player's current gift value. Returns the amount earned.
-- `mult` is an extra per-gift multiplier such as the tile's GiftMult.
function EconomyService.GrantGifts(player: Player, count: number, mult: number?)
	local profile = DataService.GetProfile(player)
	if not profile or count <= 0 then
		return BigNum.Zero
	end
	local earned = BigNum.mul(EconomyService.GetGiftValue(player), count * (mult or 1))
	DataService.AddCurrency(player, "Gifts", earned)
	profile.Data.Stats.TotalGifts = BigNum.toString(BigNum.add(BigNum.fromString(profile.Data.Stats.TotalGifts), earned))
	return earned
end

-- Gold from golden gifts: gift value x the golden multiplier (starts x25). Returns the amount.
function EconomyService.GoldenValue(player: Player)
	return BigNum.mul(EconomyService.GetGiftValue(player), Config.Balance.GoldenMultiplier)
end

-- Call after Depth (or any stat feeding the pipeline) changes.
function EconomyService.Refresh(player: Player)
	rebuild(player)
end

-- Buys `amount` levels (a number, or "Max") of a gift upgrade. Returns the levels bought.
function EconomyService.Purchase(player: Player, upgradeId: string, amount: number | string): number
	local def = Config.GiftUpgradesById[upgradeId]
	local profile = DataService.GetProfile(player)
	if not def or not profile then
		return 0
	end
	local level = profile.Data.GiftUpgrades[upgradeId] or 0
	local balance = DataService.GetCurrency(player, def.Currency)

	local bought
	if amount == "Max" then
		bought = UpgradeMath.MaxAffordable(def, level, balance, MAX_BULK)
	elseif type(amount) == "number" and amount == amount and amount >= 1 and amount <= MAX_BULK then
		bought = math.min(math.floor(amount), UpgradeMath.Remaining(def, level))
		if bought > 0 and not BigNum.atLeast(balance, UpgradeMath.BulkCost(def, level, bought)) then
			return 0
		end
	else
		return 0
	end
	if bought <= 0 then
		return 0
	end

	local cost = UpgradeMath.BulkCost(def, level, bought)
	-- Float noise can leave the balance a hair under the cost; never go negative.
	DataService.SetCurrency(player, def.Currency, BigNum.max(BigNum.sub(balance, cost), BigNum.Zero))
	profile.Data.GiftUpgrades[upgradeId] = level + bought
	StateSync:FireClient(player, "Upgrade", upgradeId, level + bought)
	rebuild(player)
	return bought
end

local started = false

function EconomyService.Start()
	if started then
		return
	end
	started = true

	DataService.ProfileLoaded:Connect(rebuild)
	Players.PlayerRemoving:Connect(function(player)
		pipelines[player] = nil
		lastRequest[player] = nil
	end)

	PurchaseUpgrade.OnServerEvent:Connect(function(player, upgradeId, amount)
		if type(upgradeId) ~= "string" then
			return
		end
		local now = os.clock()
		if now - (lastRequest[player] or 0) < PURCHASE_COOLDOWN then
			return
		end
		lastRequest[player] = now
		EconomyService.Purchase(player, upgradeId, amount)
	end)
end

return EconomyService
