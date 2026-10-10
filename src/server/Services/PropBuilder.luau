-- PropBuilder: the 3D props that are not tiles, assembled from the art kit's meshes (MeshKit, AssetIds) and coloured from
-- VisualStyle. Every prop has one main part (what the game moves, names and attaches attributes to) and anchored,
-- non-colliding decoration as children (PartUtil.Fixture), so destroying the main part destroys the whole prop and
-- tweening PartUtil.PartsOf moves it.
--   Gift       bevelled cyan box, amber ribbon, ring bow (golden: gold box, amber bands, a glowing gem above)
--   Beacon     stepped plinth, tapering pillar, gold collar and lantern cage around a glowing crystal
--   BeaconBeam the gold light beam that grows out of the beacon's lantern when it rises
-- Called by GiftService (gifts) and RoundService (beacon).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local VisualStyle = require(Shared.VisualStyle)
local MeshKit = require(script.Parent.MeshKit)
local PartUtil = require(script.Parent.PartUtil)

local PropBuilder = {}

local Palette, Materials = VisualStyle.Palette, VisualStyle.Materials
local newPart = PartUtil.New

-- One kit part, coloured, at `origin` * its kit offset.
local function kitPart(prop: string, part: string, origin: CFrame, color: Color3, material: Enum.Material, scale: number?): BasePart
	local mesh, offset = MeshKit.Part(prop, part, scale)
	mesh.CFrame = origin * CFrame.new(offset)
	mesh.Color = color
	mesh.Material = material
	return mesh
end

-- ===== Gifts =====

-- Colour and material per kit part. Bright cyan reads as "pick me up" on lilac and ink; gold means Gold.
local GIFT_LOOK = {
	Normal = {
		Prop = "Gift",
		Main = "Body",
		Parts = {
			Body = { Palette.GiftCyan, Materials.Painted },
			Ribbon = { Palette.Amber, Materials.Painted },
			Bow = { Palette.Amber, Materials.Painted },
		},
	},
	Golden = {
		Prop = "GoldenGift",
		Main = "Body",
		Parts = {
			Body = { Palette.Gold, Materials.Metal },
			Bands = { Palette.Amber, Materials.Painted },
			Gem = { Palette.Gold, Materials.Emissive },
		},
	},
}

-- A gift centred at `position`. `detail` adds the ribbon and bow; the plain box is the cheap version for big plots.
-- `light` gives a golden gift a small light. Returns the body part, named by the caller.
function PropBuilder.Gift(kind: string, position: Vector3, detail: boolean, light: boolean): BasePart
	local look = GIFT_LOOK[kind]
	local origin = CFrame.new(position)
	local main = look.Parts[look.Main]
	local body = kitPart(look.Prop, look.Main, origin, main[1], main[2])
	body.Name = "Gift"
	if detail then
		for name, colour in look.Parts do
			if name ~= look.Main then
				PartUtil.Fixture(body, kitPart(look.Prop, name, origin, colour[1], colour[2]) :: Part)
			end
		end
	end
	if kind == "Golden" and light then
		local glow = Instance.new("PointLight")
		glow.Color = Palette.Gold
		glow.Range = Config.Props.Gift.LightRange
		glow.Brightness = 2
		glow.Parent = body
	end
	return body
end

-- ===== Beacon =====

-- `hidden` builds it lowered into the hub so raising it is one tween of every part; the main part carries HubTop,
-- FinalPosition, HiddenPosition and LanternTopOffset (from its centre, for the beam).
function PropBuilder.Beacon(parent: Instance, groundTop: Vector3, coreColor: Color3?, hidden: boolean): BasePart
	local height = 16 -- the kit beacon's full height in studs (assets/blender/kit.py)
	local finalOrigin = CFrame.new(groundTop)
	local origin = if hidden then finalOrigin * CFrame.new(0, -height, 0) else finalOrigin
	local main = kitPart("Beacon", "Base", origin, Palette.StoneShadow, Materials.Stone)
	main.Name = "Beacon"
	local base = main.Position - origin.Position
	main:SetAttribute("HubTop", groundTop)
	main:SetAttribute("FinalPosition", groundTop + base)
	main:SetAttribute("HiddenPosition", groundTop + base - Vector3.new(0, height, 0))
	PartUtil.Fixture(main, kitPart("Beacon", "Pillar", origin, Palette.StoneBase, Materials.Stone) :: Part)
	PartUtil.Fixture(main, kitPart("Beacon", "Collar", origin, Palette.Gold, Materials.Metal) :: Part)
	local cage = kitPart("Beacon", "Cage", origin, Palette.Gold, Materials.Metal)
	cage.Name = "Lantern"
	PartUtil.Fixture(main, cage :: Part)
	local core = kitPart("Beacon", "Core", origin, coreColor or Palette.Amber, Materials.Emissive)
	PartUtil.Fixture(main, core :: Part)
	local light = Instance.new("PointLight")
	light.Color = Palette.Amber
	light.Range = Config.Beacon.LightRange
	light.Brightness = Config.Beacon.LightBrightness
	light.Enabled = not hidden
	light.Parent = core
	main:SetAttribute("LanternTopOffset", (origin.Position.Y + height) - main.Position.Y)
	main.Parent = parent
	return main
end

local function beam(holder: Part, name: string, width: number, color: Color3, transparency: number): Beam
	local cfg = Config.Beacon
	local b = Instance.new("Beam")
	b.Name = name
	b.Attachment0 = holder:FindFirstChild("Bottom") :: Attachment
	b.Attachment1 = holder:FindFirstChild("Top") :: Attachment
	b.Width0, b.Width1 = width, width
	b.FaceCamera = true
	b.Color = ColorSequence.new(color)
	b.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, transparency),
		NumberSequenceKeypoint.new(cfg.BeamFadeFrom, transparency),
		NumberSequenceKeypoint.new(1, 1),
	})
	b.LightEmission = 1
	b.LightInfluence = 0
	b.Brightness = cfg.BeamBrightness
	b.Segments = 1
	b.Enabled = false
	b.Parent = holder
	return b
end

-- The beacon's light beam: an invisible holder on top of the lantern (a fixture of `beacon`, so it rises with it) with a
-- Bottom and a Top attachment and three camera-facing Beams: gold core, amber glow, and a star texture scrolling upward.
-- Starts disabled and zero-length; RoundService enables it and moves Top up as the beacon rises.
function PropBuilder.BeaconBeam(beacon: BasePart): Part
	local cfg = Config.Beacon
	local top = beacon:GetAttribute("LanternTopOffset") :: number
	local holder = newPart("BeaconColumn", Vector3.one * 0.2, beacon.CFrame * CFrame.new(0, top, 0), Palette.Gold, Materials.Emissive, nil)
	holder.Transparency = 1
	PartUtil.Fixture(beacon, holder)
	for _, name in { "Bottom", "Top" } do
		local attachment = Instance.new("Attachment")
		attachment.Name = name
		attachment.Parent = holder
	end
	beam(holder, "Glow", cfg.BeamGlowWidth, Palette.Amber, cfg.BeamGlowTransparency)
	beam(holder, "Core", cfg.BeamCoreWidth, Palette.Gold, 0)
	local sparkle = beam(holder, "Sparkle", cfg.BeamSparkleWidth, Palette.Gold, 0)
	sparkle.Texture = Config.VFX.Textures.Star
	sparkle.TextureMode = Enum.TextureMode.Wrap
	sparkle.TextureLength = cfg.BeamSparkleLength
	sparkle.TextureSpeed = cfg.BeamSparkleSpeed
	return holder
end

return PropBuilder
