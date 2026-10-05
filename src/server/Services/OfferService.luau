-- OfferService: curse and enemy offers. One offer is pending per player; the client shows cards and
-- answers with ChooseOffer. Choices are re-validated here, never trusted.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CurseMath = require(Shared.CurseMath)
local OfferLogic = require(Shared.OfferLogic)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local BadgeService = require(script.Parent.BadgeService)
local AnalyticsLog = require(script.Parent.AnalyticsLog)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent
local ChooseOffer = Remotes:WaitForChild("ChooseOffer") :: RemoteEvent

local OfferService = {}

local pending: { [Player]: any } = {}
local queued: { [Player]: { any } } = {}

local function present(player: Player)
	if pending[player] then
		return
	end
	local offer = table.remove(queued[player] or {}, 1)
	if offer then
		pending[player] = offer
		StateSync:FireClient(player, "Offer", offer)
	end
end

-- Called after a round banks into `depth`. Queues any offer that is now due.
function OfferService.CheckOffers(player: Player, depth: number)
	local profile = DataService.GetProfile(player)
	if not profile then
		return
	end
	local data = profile.Data
	queued[player] = queued[player] or {}
	local seed = depth * 1009 + player.UserId % 9973
	local enemy = OfferLogic.EnemyOffer(data.Enemies, depth, seed)
	if enemy then
		table.insert(queued[player], enemy)
	end
	local curse = OfferLogic.CurseOffer(data.Curses, depth, seed + 1)
	if curse then
		table.insert(queued[player], curse)
	end
	present(player)
end

local function resolve(player: Player, choice: any)
	local offer = pending[player]
	local profile = DataService.GetProfile(player)
	if not offer or not profile then
		return
	end
	if choice ~= nil and type(choice) ~= "string" then
		return
	end
	if not OfferLogic.IsValidChoice(offer, choice) then
		return
	end
	pending[player] = nil
	local data = profile.Data

	if offer.Kind == "Curse" then
		data.Curses.NextOfferDepth = OfferLogic.NextCurseDepth(offer.Depth)
		if choice then
			table.insert(data.Curses.Active, choice)
			local weight = CurseMath.TotalWeight(data.Curses.Active)
			data.Stats.HighestCurseWeight = math.max(data.Stats.HighestCurseWeight, weight)
		end
	else
		data.Enemies.NextOfferDepth = OfferLogic.NextEnemyDepth(offer.Depth)
		if choice then
			table.insert(data.Enemies.Active, choice)
		end
	end
	EconomyService.Refresh(player)
	BadgeService.Check(player)
	AnalyticsLog.Event(player, if choice then "OfferPicked" else "OfferSkipped", 1, { Kind = offer.Kind, Choice = choice or "skip" })
	StateSync:FireClient(player, "Hazards", { Curses = data.Curses, Enemies = data.Enemies })
	present(player)
end

local started = false

function OfferService.Start()
	if started then
		return
	end
	started = true
	ChooseOffer.OnServerEvent:Connect(resolve)
	Players.PlayerRemoving:Connect(function(player)
		pending[player] = nil
		queued[player] = nil
	end)
end

return OfferService
