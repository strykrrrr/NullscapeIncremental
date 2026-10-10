-- EnvironmentController: tweens the world colour grade (fog, ambient light, tint, cloud sea tint) to the player's
-- Depth band and swaps in the band's skybox (Shallows, Drift, Hollow, Cinder, Abyss; VisualStyle.BandLook). Meaning
-- colours never change (see VisualStyle.Grade). Also makes the cloud sea drift: one looping tween per layer, no per-frame
-- code.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local VisualStyle = require(Shared.VisualStyle)
local ClientState = require(script.Parent.ClientState)

local EnvironmentController = {}

local currentBand: any = nil
local currentDepth = 1
local seaTextures: { Texture } = {}

local function applyBand(depth: number)
	local band = VisualStyle.GetDepthBand(depth)
	if band == currentBand then
		return
	end
	currentBand, currentDepth = band, depth
	local look = VisualStyle.BandLook(depth)
	local info = TweenInfo.new(Config.Environment.BandTweenSeconds, Enum.EasingStyle.Sine)
	local targets: { [string]: Instance? } = {
		Lighting = Lighting,
		ColorCorrection = Lighting:FindFirstChildOfClass("ColorCorrectionEffect"),
	}
	for key, instance in targets do
		if instance then
			TweenService:Create(instance, info, look[key]):Play()
		end
	end
	for _, texture in seaTextures do
		TweenService:Create(texture, info, look.Sea):Play()
	end
	local sky = Lighting:FindFirstChildOfClass("Sky")
	if sky then
		for property, id in look.Sky do
			(sky :: any)[property] = id
		end
	end
end

-- Each cloud layer slides one texture repeat in its own direction and time, then loops seamlessly.
local function driftCloudSea(folder: Instance)
	for _, texture in folder:GetDescendants() do
		if texture:IsA("Texture") then
			table.insert(seaTextures, texture)
			texture.Color3 = VisualStyle.BandLook(currentDepth).Sea.Color3
			local direction = texture:GetAttribute("Direction") :: number
			local info =
				TweenInfo.new(texture:GetAttribute("DriftSeconds") :: number, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1)
			TweenService:Create(texture, info, { OffsetStudsU = direction * texture.StudsPerTileU }):Play()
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
	task.spawn(function() -- the server builds the sea at start; never hold up the other controllers waiting for it
		local sea = Workspace:WaitForChild("CloudSea", Config.Environment.CloudSeaWaitSeconds)
		if sea then
			driftCloudSea(sea)
		end
	end)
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
