-- EnvironmentController: tints the fog and the void to the player's Depth band (Shallows, Tide, Dusk, Ash, Abyss),
-- lights the local character, and fills the air around them with faint drifting motes (Config.Environment.Motes).
-- Only the void and fog colours change, never the colours that carry meaning (see VisualStyle.DepthBands).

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

local function applyBand(depth: number)
	local band = VisualStyle.GetDepthBand(depth)
	if band == currentBand then
		return
	end
	currentBand = band
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atmosphere then
		return
	end
	local info = TweenInfo.new(Config.Environment.BandTweenSeconds, Enum.EasingStyle.Sine)
	TweenService:Create(atmosphere, info, { Color = band.Fog, Decay = band.Void }):Play()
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

-- Faint specks drifting in a box around the player, so speed and height read against the empty void. The box is an
-- invisible massless part welded to the root, so it follows without a per-frame loop. It lives outside the character
-- (character code sets its parts' look) and is destroyed when the character is removed.
local function addMotes(character: Model)
	if ClientState.Settings.ReduceEffects then
		return
	end
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not root then
		return
	end
	local cfg = Config.Environment.Motes
	local volume = Instance.new("Part")
	volume.Name = "MoteVolume"
	volume.Size = Vector3.new(cfg.Box[1], cfg.Box[2], cfg.Box[3])
	volume.Transparency = 1
	volume.Massless = true
	volume.CanCollide, volume.CanQuery, volume.CanTouch, volume.CastShadow = false, false, false, false
	volume.CFrame = root.CFrame
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = root, volume
	weld.Parent = volume
	local motes = Instance.new("ParticleEmitter")
	motes.Texture = Config.VFX.Textures.Star
	motes.Shape = Enum.ParticleEmitterShape.Box
	motes.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	motes.Rate = cfg.Rate
	motes.Lifetime = NumberRange.new(cfg.Lifetime[1], cfg.Lifetime[2])
	motes.Speed = NumberRange.new(cfg.Speed[1], cfg.Speed[2])
	motes.SpreadAngle = Vector2.new(180, 180)
	motes.Size = NumberSequence.new(cfg.Size[1], cfg.Size[2])
	motes.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0.35),
		NumberSequenceKeypoint.new(0.7, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	motes.Color = ColorSequence.new(VisualStyle.Palette.StoneLight, VisualStyle.Palette.Ice)
	motes.LightEmission = 1
	motes.Parent = volume
	volume.Parent = Workspace.CurrentCamera
	local removed
	removed = character.AncestryChanged:Connect(function(_, parent)
		if not parent then
			removed:Disconnect()
			volume:Destroy()
		end
	end)
end

function EnvironmentController.Start()
	local player = Players.LocalPlayer
	local function dress(character: Model)
		task.spawn(addPlayerLight, character)
		task.spawn(addMotes, character)
	end
	if player.Character then
		dress(player.Character)
	end
	player.CharacterAdded:Connect(dress)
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
