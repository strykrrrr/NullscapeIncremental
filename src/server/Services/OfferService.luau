-- OfferService: curse and enemy offers. One offer is pending per player; the client shows cards and
-- answers with ChooseOffer. Choices are re-validated here, never trusted.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CurseMath = require(Shared.CurseMath)
local OfferLogic = require(Shared.OfferLogic)
local TrialMath = require(Shared.TrialMath)
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local Formatter = require(Shared.Formatter)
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
		-- An offer is still open: send it again so a client that dismissed or missed it gets the cards back.
		StateSync:FireClient(player, "Offer", pending[player])
		return
	end
	local offer = table.remove(queued[player] or {}, 1)
	if offer then
		pending[player] = offer
		StateSync:FireClient(player, "Offer", offer)
	end
end

-- The offer currently waiting for an answer, if any (for tests and the debug tools).
function OfferService.GetPending(player: Player)
	return pending[player]
end

-- Shows an offer to a player now (used by the Studio debug panel). Queues behind any offer already open.
function OfferService.Present(player: Player, offer)
	queued[player] = queued[player] or {}
	table.insert(queued[player], offer)
	present(player)
end

-- Called after a round banks into `depth`. Queues any offer that is now due.
function OfferService.CheckOffers(player: Player, depth: number)
	local profile = DataService.GetProfile(player)
	if not profile then
		return
	end
	local data = profile.Data
	if TrialMath.IsActive(data) then
		return -- trials run under fixed curses: no offers inside one
	end
	queued[player] = queued[player] or {}
	local seed = depth * 1009 + player.UserId % 9973
	local enemy = OfferLogic.EnemyOffer(data.Enemies, depth, seed)
	if enemy then
		table.insert(queued[player], enemy)
	end
	local curse = OfferLogic.CurseOffer(data.Curses, depth, seed + 1, 3 + TrialMath.Effects(data.Trials.Done).CurseOptions)
	if curse then
		table.insert(queued[player], curse)
	end
	local greater = OfferLogic.GreaterOffer(data.Curses, depth)
	if greater then
		table.insert(queued[player], 1, greater) -- the big decision comes first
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
	local data = profile.Data

	if offer.Kind == "Greater" and choice == nil then
		-- Skipping a Greater Curse costs Gold; if the player cannot pay, the offer stays open.
		local cost = BigNum.mul(EconomyService.GoldenValue(player), Config.GreaterSkipGoldenGifts)
		local gold = DataService.GetCurrency(player, "Gold")
		if not BigNum.atLeast(gold, cost) then
			StateSync:FireClient(player, "Toast", "Skipping costs " .. Formatter.format(cost) .. " Gold")
			StateSync:FireClient(player, "Offer", offer) -- keep the cards on screen
			return
		end
		DataService.SetCurrency(player, "Gold", BigNum.max(BigNum.sub(gold, cost), BigNum.Zero))
	end
	pending[player] = nil
	if offer.Kind == "Greater" then
		data.Curses.NextGreaterDepth = OfferLogic.NextGreaterDepth(offer.Depth)
		if choice then
			table.insert(data.Curses.Active, choice)
			data.Stats.HighestCurseWeight = math.max(data.Stats.HighestCurseWeight, CurseMath.TotalWeight(data.Curses.Active))
		end
	elseif offer.Kind == "Curse" then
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
	DataService.ClientReady:Connect(function(player)
		local profile = DataService.GetProfile(player)
		if profile then
			StateSync:FireClient(player, "Hazards", { Curses = profile.Data.Curses, Enemies = profile.Data.Enemies })
		end
		if pending[player] then
			StateSync:FireClient(player, "Offer", pending[player])
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		pending[player] = nil
		queued[player] = nil
	end)
end

return OfferService
