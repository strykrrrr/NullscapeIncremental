-- ClassService: equipped class, unlocks, ability cooldowns and Mastery XP.
-- Abilities move the player on the client for responsiveness; the server validates cooldown and
-- briefly widens the speed allowance so the anti-cheat does not flag a legitimate dash.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local ClassMath = require(Shared.ClassMath)
local Config = require(Shared.Config)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local BadgeService = require(script.Parent.BadgeService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent
local EquipClass = Remotes:WaitForChild("EquipClass") :: RemoteEvent
local UseAbility = Remotes:WaitForChild("UseAbility") :: RemoteEvent
local UnlockClass = Remotes:WaitForChild("UnlockClass") :: RemoteEvent

local ClassService = {}

local cooldowns: { [Player]: number } = {} -- os.clock() when the ability is next ready

local function syncClasses(player: Player)
	local profile = DataService.GetProfile(player)
	if profile then
		StateSync:FireClient(player, "Classes", profile.Data.Classes)
	end
end

function ClassService.Equip(player: Player, className: string): boolean
	local profile = DataService.GetProfile(player)
	local def = Config.Classes[className]
	if not profile or not def or not profile.Data.Classes.Owned[className] then
		return false
	end
	profile.Data.Classes.Equipped = className
	cooldowns[player] = nil
	EconomyService.Refresh(player)
	syncClasses(player)
	return true
end

-- Unlocks a class: meets its requirement and, if it costs Embers, pays them.
function ClassService.Unlock(player: Player, className: string): boolean
	local profile = DataService.GetProfile(player)
	local def = Config.Classes[className]
	if not profile or not def or profile.Data.Classes.Owned[className] then
		return false
	end
	local okRequirement = ClassMath.CanUnlock(className, profile.Data)
	if not okRequirement then
		return false
	end
	local embers = def.Unlock and def.Unlock.Embers
	if embers then
		local balance = DataService.GetCurrency(player, "Embers")
		if not BigNum.atLeast(balance, embers) then
			return false
		end
		DataService.SetCurrency(player, "Embers", BigNum.sub(balance, embers))
	end
	profile.Data.Classes.Owned[className] = true
	syncClasses(player)
	return true
end

-- Gives Mastery XP for gifts collected while a class is equipped (1 XP per gift).
function ClassService.AddMasteryXp(player: Player, amount: number)
	local profile = DataService.GetProfile(player)
	if not profile then
		return
	end
	local classes = profile.Data.Classes
	local before = classes.Mastery[classes.Equipped]
	local after = ClassMath.AddXp(before, amount)
	classes.Mastery[classes.Equipped] = after
	if not before or after.Level ~= before.Level then
		EconomyService.Refresh(player)
		syncClasses(player)
		BadgeService.Check(player)
	end
end

-- Returns (ok, ability). On success the cooldown starts and a short speed allowance is granted.
function ClassService.UseAbility(player: Player): (boolean, any?)
	local profile = DataService.GetProfile(player)
	if not profile then
		return false
	end
	local classes = profile.Data.Classes
	local ability = Config.Classes[classes.Equipped].Ability
	if not ability then
		return false
	end
	local now = os.clock()
	if now < (cooldowns[player] or 0) then
		return false
	end
	cooldowns[player] = now + ClassMath.Cooldown(classes.Equipped, classes.Mastery[classes.Equipped])
	return true, ability
end

local started = false

function ClassService.Start(onAbility: ((Player, any) -> ())?)
	if started then
		return
	end
	started = true
	Players.PlayerRemoving:Connect(function(player)
		cooldowns[player] = nil
	end)
	DataService.ProfileLoaded:Connect(syncClasses)
	DataService.ClientReady:Connect(syncClasses)

	EquipClass.OnServerEvent:Connect(function(player, className)
		if type(className) == "string" then
			ClassService.Equip(player, className)
		end
	end)
	UnlockClass.OnServerEvent:Connect(function(player, className)
		if type(className) == "string" then
			ClassService.Unlock(player, className)
		end
	end)
	UseAbility.OnServerEvent:Connect(function(player)
		local ok, ability = ClassService.UseAbility(player)
		if ok and onAbility then
			onAbility(player, ability)
		end
	end)
end

return ClassService
