-- EnvironmentService: the void the game floats in. Removes the template's Baseplate, SpawnLocation and default sky
-- (players spawn on their plot's hub), applies VisualStyle.Lighting and the colour grade (our skybox included), builds the
-- cloud sea far below and scatters faint floating debris for depth. Depth-band changes are client-side
-- (EnvironmentController: it also drifts the cloud sea), since each player can be at a different Depth.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local VisualStyle = require(Shared.VisualStyle)
local PartUtil = require(script.Parent.PartUtil)

local EnvironmentService = {}

-- Neutral stone: the fog gives debris the band's hue, so it never clashes with a band.
local DEBRIS_COLORS = { VisualStyle.Palette.StoneShadow, VisualStyle.Palette.StoneBase }
local CLOUD_SEA = "CloudSea"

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

	-- Classic fog (VisualStyle.Lighting.Fog): an Atmosphere would cover the skybox's lower half, so none is kept.
	for _, child in Lighting:GetChildren() do
		if child:IsA("Atmosphere") then
			child:Destroy()
		end
	end
	Lighting.FogStart = style.Fog.Start
	Lighting.FogEnd = style.Fog.End
	Lighting.FogColor = look.Lighting.FogColor

	local bloom = ensure("BloomEffect", "VoidBloom") :: BloomEffect
	bloom.Intensity = style.Bloom.Intensity
	bloom.Size = style.Bloom.Size
	bloom.Threshold = style.Bloom.Threshold

	local correction = ensure("ColorCorrectionEffect", "VoidColor") :: ColorCorrectionEffect
	correction.Contrast = style.ColorCorrection.Contrast
	correction.Saturation = style.ColorCorrection.Saturation
	correction.TintColor = look.ColorCorrection.TintColor

	-- Our skybox (the band's cube map), no stars or sun.
	local sky = Lighting:FindFirstChild("VoidSky") :: Sky?
	if not sky then
		sky = Instance.new("Sky")
		sky.Name = "VoidSky"
		sky.StarCount = 0
		sky.CelestialBodiesShown = false
		sky.Parent = Lighting
	end
	for property, id in look.Sky do
		(sky :: any)[property] = id
	end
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

local function ghost(name: string, size: Vector3, position: Vector3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = false, false, false, false
	part.Size = size
	part.Position = position
	part.Parent = parent
	return part
end

-- A flat plate under the opaque sea, mesh-scaled to Config.Environment.HorizonSkirtScale sheets wide: past FogEnd it is
-- pure fog colour, so the sea meets the sky at the horizon instead of ending over the skybox's dark lower half.
local function buildHorizonSkirt(y: number, size: number, color: Color3, parent: Instance)
	local skirt = ghost("HorizonSkirt", Vector3.new(size, 1, size), Vector3.new(0, y, 0), parent)
	skirt.Color = color
	PartUtil.SetMaterial(skirt, VisualStyle.Materials.Painted)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Brick
	mesh.Scale = Vector3.new(Config.Environment.HorizonSkirtScale, 1, Config.Environment.HorizonSkirtScale)
	mesh.Parent = skirt
end

-- The cloud sea (also used by ScreenshotRig): invisible sheets far below the plots, each carrying one cloud Texture on
-- its top face, tinted to band 1 (the client re-tints per band and makes them drift), plus a few faint amber glints
-- between the lower layers. Static on the server.
function EnvironmentService.BuildCloudSea(parent: Instance)
	local cfg = Config.Environment
	local folder = Instance.new("Folder")
	folder.Name = CLOUD_SEA
	local tint = VisualStyle.BandLook(1).Sea.Color3
	local base = tint:Lerp(VisualStyle.CloudSeaBase.Toward, VisualStyle.CloudSeaBase.Amount)
	local size, tiles = cfg.CloudSeaSheet, cfg.CloudSeaTiles
	local first = -(tiles - 1) / 2 * size -- centre of the first sheet, so the grid is centred on the origin
	for i, layer in cfg.CloudSeaLayers do
		for gx = 0, tiles - 1 do
			for gz = 0, tiles - 1 do
				local position = Vector3.new(first + gx * size, layer.Y, first + gz * size)
				local sheet = ghost("Layer" .. i, Vector3.new(size, 1, size), position, folder)
				-- An opaque layer (the sea surface) is a solid sheet in the sea colour under its texture, so the sea runs on
				-- to the horizon where Roblox stops drawing distant textures; see-through layers are texture only.
				if layer.Transparency == 0 then
					sheet.Color = base
					PartUtil.SetMaterial(sheet, VisualStyle.Materials.Painted)
				else
					sheet.Transparency = 1
				end
				local texture = Instance.new("Texture")
				texture.Face = Enum.NormalId.Top
				texture.Texture = VisualStyle.CloudSea[layer.Texture]
				texture.StudsPerTileU, texture.StudsPerTileV = layer.StudsPerTile, layer.StudsPerTile
				texture.Transparency = layer.Transparency
				texture.Color3 = tint
				texture:SetAttribute("DriftSeconds", layer.DriftSeconds)
				texture:SetAttribute("Direction", layer.Direction)
				texture.Parent = sheet
			end
		end
		if layer.Transparency == 0 then
			buildHorizonSkirt(layer.Y - cfg.HorizonSkirtDrop, size, base, folder)
		end
	end
	local rng = Random.new(cfg.GlintSeed)
	local half = size * tiles / 2
	for _ = 1, cfg.GlintCount do
		local position = Vector3.new(rng:NextNumber(-half, half), rng:NextNumber(cfg.GlintMinY, cfg.GlintMaxY), rng:NextNumber(-half, half))
		local glint = ghost("Glint", Vector3.one * cfg.GlintSize, position, folder)
		glint.Color = VisualStyle.Palette.Amber
		glint.Transparency = cfg.GlintTransparency
		PartUtil.SetMaterial(glint, VisualStyle.Materials.Emissive)
	end
	folder.Parent = parent
end

function EnvironmentService.Start()
	removeTemplateScenery()
	EnvironmentService.ApplyLighting()
	EnvironmentService.BuildCloudSea(Workspace)
	EnvironmentService.ScatterDebris(Workspace)
end

return EnvironmentService
