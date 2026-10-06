-- SettingsService: validated player settings (number format, effects, auto toggles, stance).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local DataService = require(script.Parent.DataService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SetSetting = Remotes:WaitForChild("SetSetting") :: RemoteEvent
local TutorialDone = Remotes:WaitForChild("TutorialDone") :: RemoteEvent
local AnalyticsLog = require(script.Parent.AnalyticsLog)

-- Tutorial ids the client may mark done (steps in order, then one-time tips).
local TUTORIAL_IDS = { Collect = 1, Upgrade = 2, Beacon = 3 }
for _, tip in require(Shared.TutorialSteps).Tips do
	TUTORIAL_IDS[tip.Id] = 100
end

local SettingsService = {}

-- Every accepted key and how to validate its value.
local validators: { [string]: (any, any) -> boolean } = {
	NumberFormat = function(v)
		return v == "Suffix" or v == "Scientific"
	end,
	ReduceEffects = function(v)
		return type(v) == "boolean"
	end,
	CameraMotion = function(v)
		return type(v) == "boolean"
	end,
	AutoBank = function(v)
		return type(v) == "boolean"
	end,
	AutoBuy = function(v)
		return type(v) == "boolean"
	end,
	AutoIgniteAt = function(v)
		return type(v) == "number" and v >= 0 and v == math.floor(v) and v <= 1e9
	end,
	Stance = function(v, profile)
		-- Stances unlock at Depth 8.
		return Config.Stances[v] ~= nil and (v == "Balanced" or profile.Data.Stats.HighestDepth >= 8)
	end,
}

function SettingsService.Set(player: Player, key: any, value: any): boolean
	local profile = DataService.GetProfile(player)
	local validate = type(key) == "string" and validators[key]
	if not profile or not validate or not validate(value, profile) then
		return false
	end
	profile.Data.Settings[key] = value
	Remotes.StateSync:FireClient(player, "Setting", key, value)
	return true
end

local started = false

function SettingsService.Start()
	if started then
		return
	end
	started = true
	SetSetting.OnServerEvent:Connect(function(player, key, value)
		SettingsService.Set(player, key, value)
	end)
	TutorialDone.OnServerEvent:Connect(function(player, id)
		local profile = DataService.GetProfile(player)
		if profile and type(id) == "string" and TUTORIAL_IDS[id] and not profile.Data.Tutorial[id] then
			profile.Data.Tutorial[id] = true
			if TUTORIAL_IDS[id] < 100 then
				AnalyticsLog.TutorialStep(player, TUTORIAL_IDS[id], id)
			end
		end
	end)
end

return SettingsService
