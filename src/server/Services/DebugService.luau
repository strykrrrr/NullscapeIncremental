-- DebugService: playtest shortcuts. Only active inside Roblox Studio (RunService:IsStudio()); in a published game
-- the remote is never connected, so none of this can be used by players.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local OfferLogic = require(Shared.OfferLogic)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local OfferService = require(script.Parent.OfferService)

local DebugService = {}

local StateSync = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("StateSync") :: RemoteEvent
local DebugCommand = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DebugCommand") :: RemoteEvent

local restartRound: ((Player) -> ())? = nil
local landHit: ((Player, string) -> ())? = nil
local setMod: ((Player, string) -> ())? = nil

function DebugService.SetModHandler(handler: (Player, string) -> ())
	setMod = handler
end

function DebugService.SetHitHandler(handler: (Player, string) -> ())
	landHit = handler
end

function DebugService.SetRestartHandler(handler: (Player) -> ())
	restartRound = handler
end

local function give(player: Player, currency: string, amount)
	DataService.AddCurrency(player, currency, amount)
	if currency == "Gifts" then
		local profile = DataService.GetProfile(player)
		profile.Data.Stats.TotalGifts = BigNum.toString(BigNum.add(BigNum.fromString(profile.Data.Stats.TotalGifts), amount))
		StateSync:FireClient(player, "TotalGifts", profile.Data.Stats.TotalGifts)
	end
end

-- Builds an offer straight away, bypassing the Depth schedule (the pool uses unlockDepth so every option is eligible).
local function forceOffer(player: Player, kind: string)
	local profile = DataService.GetProfile(player)
	local data = profile.Data
	local depth = data.Stats.Depth
	local offer
	if kind == "Enemy" then
		local copy = { Active = data.Enemies.Active, NextOfferDepth = 0 }
		offer = OfferLogic.EnemyOffer(copy, 60, os.time())
	elseif kind == "Curse" then
		local copy = { Active = data.Curses.Active, NextOfferDepth = 0 }
		offer = OfferLogic.CurseOffer(copy, depth, os.time())
	else
		local copy = { Active = data.Curses.Active, NextGreaterDepth = 0 }
		offer = OfferLogic.GreaterOffer(copy, depth)
	end
	if offer then
		OfferService.Present(player, offer)
	else
		StateSync:FireClient(player, "Toast", "Nothing left to offer for " .. kind)
	end
end

local function run(player: Player, command: string, arg: any)
	local profile = DataService.GetProfile(player)
	if not profile then
		return
	end
	local data = profile.Data
	if command == "SetDepth" and type(arg) == "number" then
		data.Stats.Depth = math.clamp(math.floor(arg), 1, 1e6)
		data.Stats.HighestDepth = math.max(data.Stats.HighestDepth, data.Stats.Depth)
		EconomyService.Refresh(player)
		if restartRound then
			restartRound(player)
		end
	elseif command == "AddDepth" and type(arg) == "number" then
		run(player, "SetDepth", data.Stats.Depth + arg)
	elseif command == "GiveGifts" then
		give(player, "Gifts", BigNum.new("1e9"))
	elseif command == "GiveGold" then
		give(player, "Gold", BigNum.new("1e9"))
	elseif command == "GiveEmbers" then
		give(player, "Embers", BigNum.new(1000))
	elseif command == "OfferEnemy" then
		forceOffer(player, "Enemy")
	elseif command == "OfferCurse" then
		forceOffer(player, "Curse")
	elseif command == "OfferGreater" then
		forceOffer(player, "Greater")
	elseif command == "ClearHazards" then
		data.Enemies.Active = {}
		data.Curses.Active = {}
		EconomyService.Refresh(player)
		StateSync:FireClient(player, "Hazards", { Curses = data.Curses, Enemies = data.Enemies })
		if restartRound then
			restartRound(player)
		end
	elseif command == "OpenPassage" and setMod then
		setMod(player, "Passage")
	elseif command == "KnockOut" and landHit then
		landHit(player, "Echo") -- a heavy hit: lockout, lost progress, daze
	elseif command == "Stagger" and landHit then
		landHit(player, "Wisp") -- a light hit: combo and Momentum, short stagger
	elseif command == "RestartRound" and restartRound then
		restartRound(player)
	end
end

local started = false

function DebugService.Start()
	if started or not RunService:IsStudio() then
		return
	end
	started = true
	DebugCommand.OnServerEvent:Connect(function(player, command, arg)
		if type(command) == "string" then
			run(player, command, arg)
		end
	end)
end

return DebugService
