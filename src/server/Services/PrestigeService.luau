-- PrestigeService: Ignite, the Ember tree, auto-buy, idle rate and offline earnings.
-- Tree effects reach gift value through the same multiplier pipeline as every other source.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local OfflineMath = require(Shared.OfflineMath)
local PrestigeMath = require(Shared.PrestigeMath)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local BadgeService = require(script.Parent.BadgeService)
local AnalyticsLog = require(script.Parent.AnalyticsLog)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent
local Ignite = Remotes:WaitForChild("Ignite") :: RemoteEvent
local BuyTreeNode = Remotes:WaitForChild("BuyTreeNode") :: RemoteEvent
local ClaimOffline = Remotes:WaitForChild("ClaimOffline") :: RemoteEvent

local PrestigeService = {}

local restartRound: ((Player) -> ())? = nil
local lastAction: { [Player]: number } = {}

-- PlotService registers how to rebuild a player's plot after Ignite resets Depth.
function PrestigeService.SetRestartHandler(handler: (Player) -> ())
	restartRound = handler
end

function PrestigeService.GetEffects(player: Player): PrestigeMath.Effects
	local profile = DataService.GetProfile(player)
	if not profile then
		return PrestigeMath.TreeEffects({}, BigNum.Zero)
	end
	return PrestigeMath.TreeEffects(profile.Data.Trees.Embers, BigNum.fromString(profile.Data.Currencies.Embers))
end

function PrestigeService.HasGamepassOfflineBoost(_player: Player): boolean
	return false -- wired to MarketplaceService once a gamepass id exists
end

-- Pipeline source: Kindling / Ember Echo / Blaze and the Ember effect (1 + Embers)^0.75.
EconomyService.RegisterMultProvider(function(_, data)
	local embers = BigNum.fromString(data.Currencies.Embers)
	local fx = PrestigeMath.TreeEffects(data.Trees.Embers, embers)
	return { Prestige = BigNum.mul(fx.GiftMult, PrestigeMath.EmberMult(embers)) }
end)

function PrestigeService.DoIgnite(player: Player): boolean
	local profile = DataService.GetProfile(player)
	if not profile then
		return false
	end
	local data = profile.Data
	local gain = PrestigeMath.EmbersGain(BigNum.fromString(data.Stats.TotalGifts))
	if BigNum.compare(gain, BigNum.One) < 0 then
		return false
	end
	PrestigeMath.ApplyIgnite(data, gain, PrestigeService.GetEffects(player))
	data.Stats.HighestDepth = math.max(data.Stats.HighestDepth, data.Stats.Depth)
	EconomyService.Refresh(player)
	DataService.Resync(player)
	BadgeService.Check(player)
	AnalyticsLog.First(player, "Ignite")
	if restartRound then
		restartRound(player)
	end
	return true
end

function PrestigeService.BuyNode(player: Player, nodeId: string): boolean
	local profile = DataService.GetProfile(player)
	if not profile then
		return false
	end
	local owned = profile.Data.Trees.Embers
	local embers = DataService.GetCurrency(player, "Embers")
	if not PrestigeMath.CanBuyNode(nodeId, owned, embers) then
		return false
	end
	local cost = PrestigeMath.NodeCost(nodeId, owned)
	DataService.SetCurrency(player, "Embers", BigNum.max(BigNum.sub(embers, cost), BigNum.Zero))
	owned[nodeId] = (owned[nodeId] or 0) + 1
	EconomyService.Refresh(player)
	StateSync:FireClient(player, "Tree", "Embers", owned)
	return true
end

-- Auto-buy toggle: spends Gifts on every gift upgrade the way an idle player would.
local function autoBuy(player: Player)
	local profile = DataService.GetProfile(player)
	if not profile or not profile.Data.Settings.AutoBuy or not PrestigeService.GetEffects(player).AutoBuy then
		return
	end
	for _, def in Config.GiftUpgrades do
		EconomyService.Purchase(player, def.Id, "Max")
	end
end

-- Saved idle rate (Gifts/s while away) for offline earnings.
local function updateIdleRate(player: Player)
	local profile = DataService.GetProfile(player)
	if not profile then
		return
	end
	local fx = PrestigeService.GetEffects(player)
	local rate = OfflineMath.IdleRate(EconomyService.GetGiftValue(player), fx.Sprites, fx.AutoBank and profile.Data.Settings.AutoBank)
	profile.Data.Stats.IdleRate = BigNum.toString(rate)
end

local function grantOffline(player: Player)
	local profile = DataService.GetProfile(player)
	if not profile then
		return
	end
	local data = profile.Data
	local away = if data.LastOnline > 0 then os.time() - data.LastOnline else 0
	local fx = PrestigeService.GetEffects(player)
	local cap = OfflineMath.CapSeconds(fx.OfflineHours, PrestigeService.HasGamepassOfflineBoost(player))
	local amount, paid = OfflineMath.Earnings(BigNum.fromString(data.Stats.IdleRate), away, cap)
	if paid > 0 then
		data.OfflinePending = BigNum.toString(BigNum.add(BigNum.fromString(data.OfflinePending), amount))
		data.OfflineSeconds = paid
	end
	if BigNum.sign(BigNum.fromString(data.OfflinePending)) > 0 then
		StateSync:FireClient(player, "Offline", data.OfflinePending, data.OfflineSeconds)
	end
end

function PrestigeService.ClaimOffline(player: Player)
	local profile = DataService.GetProfile(player)
	if not profile then
		return
	end
	local amount = BigNum.fromString(profile.Data.OfflinePending)
	if BigNum.sign(amount) <= 0 then
		return
	end
	profile.Data.OfflinePending = "0;0"
	profile.Data.OfflineSeconds = 0
	DataService.AddCurrency(player, "Gifts", amount)
	profile.Data.Stats.TotalGifts = BigNum.toString(BigNum.add(BigNum.fromString(profile.Data.Stats.TotalGifts), amount))
	StateSync:FireClient(player, "Offline", "0;0", 0)
end

local started = false

function PrestigeService.Start()
	if started then
		return
	end
	started = true

	DataService.ProfileLoaded:Connect(grantOffline)
	Players.PlayerRemoving:Connect(function(player)
		updateIdleRate(player) -- last chance to store the rate before the profile is released
		lastAction[player] = nil
	end)

	local function guarded(fn: (Player, any) -> ())
		return function(player, arg)
			local now = os.clock()
			if now - (lastAction[player] or 0) < 0.25 then
				return
			end
			lastAction[player] = now
			fn(player, arg)
		end
	end
	Ignite.OnServerEvent:Connect(guarded(function(player)
		PrestigeService.DoIgnite(player)
	end))
	BuyTreeNode.OnServerEvent:Connect(guarded(function(player, nodeId)
		if type(nodeId) == "string" then
			PrestigeService.BuyNode(player, nodeId)
		end
	end))
	ClaimOffline.OnServerEvent:Connect(function(player)
		PrestigeService.ClaimOffline(player)
	end)

	task.spawn(function()
		while true do
			task.wait(2)
			for _, player in Players:GetPlayers() do
				autoBuy(player)
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(20)
			for _, player in Players:GetPlayers() do
				updateIdleRate(player)
			end
		end
	end)
end

return PrestigeService
