-- EconomyService: owns the gift pipeline, gift grants and upgrade purchases.
-- All math is server-side; clients only send "buy upgrade X" and the server decides the result.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local EconomyMath = require(Shared.EconomyMath)
local ClassMath = require(Shared.ClassMath)
local CurseMath = require(Shared.CurseMath)
local EnemyLogic = require(Shared.EnemyLogic)
local ItemMath = require(Shared.ItemMath)
local TrialMath = require(Shared.TrialMath)
local UpgradeMath = require(Shared.UpgradeMath)
local DataService = require(script.Parent.DataService)
local AnalyticsLog = require(script.Parent.AnalyticsLog)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent
local PurchaseUpgrade = Remotes:WaitForChild("PurchaseUpgrade") :: RemoteEvent
local PurchaseItem = Remotes:WaitForChild("PurchaseItem") :: RemoteEvent

local PURCHASE_COOLDOWN = 0.1 -- seconds between purchase requests per player
local MAX_BULK = 1e6

local EconomyService = {}

local pipelines: { [Player]: any } = {} -- cached gift pipeline per player
local lastRequest: { [Player]: number } = {}
local lastTotalSync: { [Player]: number } = {}

-- Later systems (curses, prestige trees, passes) replace this hook to add their multipliers.
local extraProviders: { (Player, any) -> { [string]: any } } = {}

function EconomyService.RegisterMultProvider(provider: (Player, any) -> { [string]: any })
	table.insert(extraProviders, provider)
end

function EconomyService.ExtraMults(player: Player, data): { [string]: any }
	local out = {}
	for _, provider in extraProviders do
		for source, value in provider(player, data) do
			out[source] = value
		end
	end
	return out
end

-- Exponent sources (Void Shard tree, Trials, Void gifts): late-game power that pushes numbers into e(e) territory.
local powProviders: { (Player, any) -> { [string]: number } } = {}

function EconomyService.RegisterPowProvider(provider: (Player, any) -> { [string]: number })
	table.insert(powProviders, provider)
end

function EconomyService.ExtraPows(player: Player, data): { [string]: number }
	local out = {}
	for _, provider in powProviders do
		for source, value in provider(player, data) do
			out[source] = value
		end
	end
	return out
end

-- Temporary exponent boosts (Void gifts). Expiry triggers a pipeline refresh.
local timedPows: { [Player]: { [string]: { Value: number, Until: number } } } = {}

function EconomyService.AddTimedPow(player: Player, source: string, value: number, seconds: number)
	timedPows[player] = timedPows[player] or {}
	local untilAt = os.clock() + seconds
	timedPows[player][source] = { Value = value, Until = untilAt }
	EconomyService.Refresh(player)
	task.delay(seconds + 0.1, function()
		local entry = timedPows[player] and timedPows[player][source]
		if entry and entry.Until <= os.clock() then
			timedPows[player][source] = nil
			EconomyService.Refresh(player)
		end
	end)
end

EconomyService.RegisterPowProvider(function(player)
	local out = {}
	for source, entry in timedPows[player] or {} do
		if entry.Until > os.clock() then
			out[source] = entry.Value
		end
	end
	return out
end)

-- Built-in provider: curse rewards, the permanent Curse Weight bonus and the Survivor multiplier.
extraProviders[1] = function(_, data)
	return {
		Curses = CurseMath.Multipliers(data.Curses.Active).Gifts,
		CurseWeight = CurseMath.WeightBonus(data.Stats.HighestCurseWeight),
		Survivor = EnemyLogic.SurvivorMult(#data.Enemies.Active),
	}
end

local function rebuild(player: Player)
	local profile = DataService.GetProfile(player)
	if not profile then
		return
	end
	local data = profile.Data
	-- Everything that multiplies gift value registers here; other systems add sources the same way.
	local classes = data.Classes
	local passive = ClassMath.Passives(classes.Equipped)
	local mults = {
		ClassPassive = passive.Gift,
		Mastery = BigNum.mul(ClassMath.ClassMastery(classes.Mastery[classes.Equipped]), ClassMath.GlobalMastery(classes)),
	}
	for source, value in EconomyService.ExtraMults(player, data) do
		mults[source] = value
	end
	local pows = {}
	for source, value in EconomyService.ExtraPows(player, data) do
		pows[source] = value
	end
	pipelines[player] = EconomyMath.BuildGiftPipeline(data.GiftUpgrades, data.Stats.Depth, { Mults = mults, Pows = pows })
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
	-- The client shows "You will gain X Embers" from this, so keep it fresh but throttled.
	local now = os.clock()
	if now - (lastTotalSync[player] or 0) >= 1 then
		lastTotalSync[player] = now
		StateSync:FireClient(player, "TotalGifts", profile.Data.Stats.TotalGifts)
	end
	return earned
end

-- Extra Gold multipliers (party bonus, ...). Each returns a plain number >= 1.
local goldMultProviders: { (Player) -> number } = {}

function EconomyService.RegisterGoldMult(provider: (Player) -> number)
	table.insert(goldMultProviders, provider)
end

-- Gold from golden gifts: gift value x the golden multiplier (starts x25). Returns the amount.
function EconomyService.GoldenValue(player: Player)
	local data = assert(DataService.GetProfile(player)).Data
	local gold = ItemMath.GoldMult(data.Items)
		* (function()
			local m = 1
			for _, provider in goldMultProviders do
				m *= provider(player)
			end
			return m
		end)()
		* ClassMath.Passives(data.Classes.Equipped).Gold
		* CurseMath.Multipliers(data.Curses.Active).Gold
	return BigNum.mul(EconomyService.GetGiftValue(player), Config.Balance.GoldenMultiplier * gold)
end

-- Call after Depth (or any stat feeding the pipeline) changes.
function EconomyService.Refresh(player: Player)
	rebuild(player)
end

-- Shared purchase path for gift upgrades and items. `store` is the saved { [id] = level } table.
local function purchase(player: Player, def, store: { [string]: number }, amount: number | string, syncKind: string): number
	local profile = DataService.GetProfile(player)
	if not def or not profile then
		return 0
	end
	local level = store[def.Id] or 0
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
	store[def.Id] = level + bought
	StateSync:FireClient(player, syncKind, def.Id, level + bought)
	AnalyticsLog.Event(player, "Purchase", bought, { Id = def.Id })
	rebuild(player)
	return bought
end

-- Buys `amount` levels (a number, or "Max") of a gift upgrade. Returns the levels bought.
function EconomyService.Purchase(player: Player, upgradeId: string, amount: number | string): number
	local profile = DataService.GetProfile(player)
	if not profile then
		return 0
	end
	return purchase(player, Config.GiftUpgradesById[upgradeId], profile.Data.GiftUpgrades, amount, "Upgrade")
end

-- Buys item stacks with Gold. Items unlock by highest Depth; Exile may only buy speed items.
function EconomyService.PurchaseItem(player: Player, itemId: string, amount: number | string): number
	local profile = DataService.GetProfile(player)
	local baseDef = Config.ItemsById[itemId]
	if not profile or not baseDef then
		return 0
	end
	local def = TrialMath.ItemDef(baseDef, TrialMath.Effects(profile.Data.Trials.Done)) -- trial rewards raise stack caps
	if not ItemMath.IsUnlocked(def, profile.Data.Stats.HighestDepth) then
		return 0
	end
	if Config.Classes[profile.Data.Classes.Equipped].Passive.NoItemsExceptSpeed and itemId ~= "StrideBand" then
		return 0
	end
	return purchase(player, def, profile.Data.Items, amount, "Item")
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
		timedPows[player] = nil
		lastRequest[player] = nil
		lastTotalSync[player] = nil
	end)

	local function guarded(handler: (Player, string, any) -> number)
		return function(player, id, amount)
			if type(id) ~= "string" then
				return
			end
			local now = os.clock()
			if now - (lastRequest[player] or 0) < PURCHASE_COOLDOWN then
				return
			end
			lastRequest[player] = now
			handler(player, id, amount)
		end
	end
	PurchaseUpgrade.OnServerEvent:Connect(guarded(EconomyService.Purchase))
	PurchaseItem.OnServerEvent:Connect(guarded(EconomyService.PurchaseItem))
end

return EconomyService
