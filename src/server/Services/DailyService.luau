-- DailyService: 7-day login calendar and 3 daily quests. Quests are the same for everyone each UTC day.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local EventMath = require(Shared.EventMath)
local DataService = require(script.Parent.DataService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent
local ClaimDaily = Remotes:WaitForChild("ClaimDaily") :: RemoteEvent

local DailyService = {}

local function sync(player: Player)
	local profile = DataService.GetProfile(player)
	if not profile then
		return
	end
	local daily = profile.Data.Daily
	local nextDay = EventMath.NextDailyDay(daily.LastClaimDay, daily.Streak, EventMath.DayNumber(os.time()))
	StateSync:FireClient(player, "Daily", { NextDay = nextDay, Streak = daily.Streak, Quests = daily.Quests })
end

-- New UTC day: replace the quest list.
local function rollQuests(player: Player)
	local profile = DataService.GetProfile(player)
	if not profile then
		return
	end
	local daily = profile.Data.Daily
	local today = EventMath.DayNumber(os.time())
	if daily.QuestDay ~= today then
		daily.QuestDay = today
		daily.Quests = EventMath.DailyQuests(today)
	end
end

local function pay(player: Player, currency: string, amount: number)
	DataService.AddCurrency(player, currency, BigNum.new(amount))
end

-- Adds progress to every matching quest ("Collect", "Bank", "Collapse", "Golden") and pays completed ones.
function DailyService.Progress(player: Player, kind: string, amount: number?)
	local profile = DataService.GetProfile(player)
	if not profile then
		return
	end
	rollQuests(player)
	local changed = false
	for _, quest in profile.Data.Daily.Quests do
		if quest.Id == kind and not quest.Done then
			quest.Progress = math.min(quest.Target, quest.Progress + (amount or 1))
			changed = true
			if quest.Progress >= quest.Target then
				quest.Done = true
				pay(player, quest.Reward.Currency, quest.Reward.Amount)
			end
		end
	end
	if changed then
		sync(player)
	end
end

function DailyService.Claim(player: Player): boolean
	local profile = DataService.GetProfile(player)
	if not profile then
		return false
	end
	local daily = profile.Data.Daily
	local today = EventMath.DayNumber(os.time())
	local day = EventMath.NextDailyDay(daily.LastClaimDay, daily.Streak, today)
	if not day then
		return false
	end
	daily.LastClaimDay = today
	daily.Streak = day
	pay(player, "Tokens", Config.Daily.Rewards[day])
	sync(player)
	return true
end

local started = false

function DailyService.Start()
	if started then
		return
	end
	started = true
	DataService.ProfileLoaded:Connect(function(player)
		rollQuests(player)
		sync(player)
	end)
	DataService.ClientReady:Connect(sync)
	ClaimDaily.OnServerEvent:Connect(function(player)
		DailyService.Claim(player)
	end)
end

return DailyService
