-- EnvironmentController: tweens the world colour grade (fog, void, ambient light, tint) to the player's Depth band
-- (Shallows, Drift, Hollow, Cinder, Abyss; VisualStyle.BandLook). Meaning colours never change (see VisualStyle.Grade).

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local VisualStyle = require(Shared.VisualStyle)
local ClientState = require(script.Parent.ClientState)

local EnvironmentController = {}

local currentBand: any = nil

local function applyBand(depth: number)
	local band = VisualStyle.GetDepthBand(depth)
	if band == currentBand then
		return
	end
	currentBand = band
	local look = VisualStyle.BandLook(depth)
	local info = TweenInfo.new(Config.Environment.BandTweenSeconds, Enum.EasingStyle.Sine)
	local targets: { [string]: Instance? } = {
		Atmosphere = Lighting:FindFirstChildOfClass("Atmosphere"),
		Lighting = Lighting,
		ColorCorrection = Lighting:FindFirstChildOfClass("ColorCorrectionEffect"),
	}
	for key, instance in targets do
		if instance then
			TweenService:Create(instance, info, look[key]):Play()
		end
	end
end

-- A soft, cool light on the player: the play area is lit and the void is not, but the character always reads clearly.
local function addPlayerLight(character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not root then
		return
	end
	local light = Instance.new("PointLight")
	light.Name = "PlayerLight"
	light.Color = VisualStyle.Palette.Ice
	light.Range = Config.Environment.PlayerLightRange
	light.Brightness = Config.Environment.PlayerLightBrightness
	light.Shadows = false
	light.Parent = root

	-- A thin teal rim (teal means "you"), so a dark outfit still has a silhouette against the dark stone.
	local rim = Instance.new("Highlight")
	rim.Name = "PlayerRim"
	rim.FillTransparency = 1
	rim.OutlineColor = VisualStyle.Palette.FrostTeal
	rim.OutlineTransparency = Config.Environment.PlayerRimTransparency
	rim.DepthMode = Enum.HighlightDepthMode.Occluded
	rim.Parent = character
end

function EnvironmentController.Start()
	local player = Players.LocalPlayer
	if player.Character then
		task.spawn(addPlayerLight, player.Character)
	end
	player.CharacterAdded:Connect(addPlayerLight)
	ClientState.RoundChanged:Connect(function(round)
		if round and round.Depth then
			applyBand(round.Depth)
		end
	end)
	if ClientState.Round and ClientState.Round.Depth then
		applyBand(ClientState.Round.Depth)
	end
end

return EnvironmentController
