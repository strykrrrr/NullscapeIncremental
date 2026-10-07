-- EnvironmentService: the void the game floats in. Removes the template's Baseplate, SpawnLocation and default sky
-- (players spawn on their plot's hub), applies VisualStyle.Lighting, and scatters faint floating debris for depth.
-- Depth-band fog tints are client-side (EnvironmentController), since each player can be at a different Depth.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local VisualStyle = require(Shared.VisualStyle)
local PartUtil = require(script.Parent.PartUtil)

local EnvironmentService = {}

local DEBRIS_COLORS = { VisualStyle.Palette.VoidDeep, VisualStyle.Palette.VoidMist, VisualStyle.Palette.StoneShadow }

local function removeTemplateScenery()
	local baseplate = Workspace:FindFirstChild("Baseplate")
	if baseplate then
		baseplate:Destroy()
	end
	for _, descendant in Workspace:GetDescendants() do
		if descendant:IsA("SpawnLocation") then
			descendant:Destroy()
		end
	end
	-- The template's sky, sun rays and depth of field do not fit the void look (VisualStyle.Lighting has no use for them).
	for _, child in Lighting:GetChildren() do
		if child:IsA("Sky") or child:IsA("SunRaysEffect") or child:IsA("DepthOfFieldEffect") then
			child:Destroy()
		end
	end
end

-- Reuses the place's own effect of this class if it has one, so the template's defaults are not duplicated.
local function ensure(className: string, name: string): Instance
	local existing = Lighting:FindFirstChildOfClass(className)
	if existing then
		return existing
	end
	local created = Instance.new(className)
	created.Name = name
	created.Parent = Lighting
	return created
end

-- Also used by ScreenshotRig to light edit-mode captures the way the game does. `depth` picks the colour-grade band
-- (default 1; in game each client tweens to its own band, EnvironmentController).
function EnvironmentService.ApplyLighting(depth: number?)
	local style = VisualStyle.Lighting
	local look = VisualStyle.BandLook(depth or 1)
	pcall(function()
		Lighting.Technology = style.Technology -- only settable from the place file in some builds; harmless if refused
	end)
	Lighting.Ambient = look.Lighting.Ambient
	Lighting.OutdoorAmbient = look.Lighting.OutdoorAmbient
	Lighting.Brightness = style.Brightness
	Lighting.EnvironmentDiffuseScale = style.EnvironmentDiffuseScale
	Lighting.EnvironmentSpecularScale = style.EnvironmentSpecularScale
	Lighting.ClockTime = style.ClockTime
	Lighting.GlobalShadows = true

	local atmosphere = ensure("Atmosphere", "VoidAtmosphere") :: Atmosphere
	atmosphere.Density = style.Atmosphere.Density
	atmosphere.Offset = style.Atmosphere.Offset
	atmosphere.Haze = style.Atmosphere.Haze
	atmosphere.Glare = style.Atmosphere.Glare
	atmosphere.Color = look.Atmosphere.Color
	atmosphere.Decay = look.Atmosphere.Decay

	local bloom = ensure("BloomEffect", "VoidBloom") :: BloomEffect
	bloom.Intensity = style.Bloom.Intensity
	bloom.Size = style.Bloom.Size
	bloom.Threshold = style.Bloom.Threshold

	local correction = ensure("ColorCorrectionEffect", "VoidColor") :: ColorCorrectionEffect
	correction.Contrast = style.ColorCorrection.Contrast
	correction.Saturation = style.ColorCorrection.Saturation
	correction.TintColor = look.ColorCorrection.TintColor

	-- A sky with no textures, stars or sun: the dark gradient comes from the atmosphere's colour and decay.
	if Lighting:FindFirstChild("VoidSky") then
		return
	end
	local sky = Instance.new("Sky")
	sky.Name = "VoidSky"
	sky.StarCount = 0
	sky.CelestialBodiesShown = false
	sky.Parent = Lighting
end

-- Faint, static, non-colliding shapes far from the plots (also used by ScreenshotRig). Fog does the fading; they only give the void a sense of depth.
function EnvironmentService.ScatterDebris(parent: Instance)
	local cfg = Config.Environment
	local rng = Random.new(cfg.DebrisSeed)
	local folder = Instance.new("Folder")
	folder.Name = "VoidDebris"
	for i = 1, cfg.DebrisCount do
		local angle = rng:NextNumber() * math.pi * 2
		local radius = rng:NextNumber() * cfg.DebrisOuterRadius
		local topY = if radius < cfg.DebrisSafeRadius then cfg.DebrisBelowY else cfg.DebrisMaxY
		local size = cfg.DebrisMinSize + rng:NextNumber() * (cfg.DebrisMaxSize - cfg.DebrisMinSize)
		local part = Instance.new(if i % 4 == 0 then "WedgePart" else "Part")
		part.Name = "Debris"
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		part.Size = Vector3.new(size, size * (0.4 + rng:NextNumber() * 0.8), size * (0.6 + rng:NextNumber() * 0.8))
		part.Color = DEBRIS_COLORS[rng:NextInteger(1, #DEBRIS_COLORS)]
		PartUtil.SetMaterial(part, VisualStyle.Materials.Stone)
		part.CFrame = CFrame.new(
			math.cos(angle) * radius,
			cfg.DebrisMinY + rng:NextNumber() * (topY - cfg.DebrisMinY),
			math.sin(angle) * radius
		) * CFrame.Angles(rng:NextNumber() * math.pi, rng:NextNumber() * math.pi, rng:NextNumber() * math.pi)
		part.Parent = folder
	end
	folder.Parent = parent
end

function EnvironmentService.BuildVoidFloor(parent: Instance)
	local cfg = Config.Environment
	local floor = Instance.new("Part")
	floor.Name = "VoidFloor"
	floor.Anchored = true
	floor.CanCollide = false
	floor.CanTouch = false
	floor.CanQuery = false
	floor.CastShadow = false
	floor.Size = Vector3.new(cfg.VoidFloorSize, 4, cfg.VoidFloorSize)
	floor.Position = Vector3.new(0, cfg.VoidFloorY, 0)
	floor.Color = VisualStyle.Palette.VoidMist:Lerp(VisualStyle.Palette.VoidDeep, cfg.VoidFloorTone)
	PartUtil.SetMaterial(floor, VisualStyle.Materials.Stone)
	floor.Parent = parent
end

function EnvironmentService.Start()
	removeTemplateScenery()
	EnvironmentService.ApplyLighting()
	EnvironmentService.BuildVoidFloor(Workspace)
	EnvironmentService.ScatterDebris(Workspace)
end

return EnvironmentService
