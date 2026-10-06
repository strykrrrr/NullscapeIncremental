-- GiftVisual: THE one function that builds what a gift looks like. Swap this module to restyle gifts; nothing else builds
-- gift parts. Contract: Build returns one anchored, non-colliding body Part at `position`; any decoration is anchored
-- BaseParts (and lights) parented under it, so moving the body plus its descendants by the same offset moves the gift.
-- Builds Instances but holds no state and requires no services. Called by GiftRenderer (client pool) and ScreenshotRig.

local Config = require(script.Parent.Config)
local VisualStyle = require(script.Parent.VisualStyle)

local GiftVisual = {}

local Palette, Materials = VisualStyle.Palette, VisualStyle.Materials

local KINDS = {
	Normal = { Size = Config.Props.Gift.Size, Body = Palette.GiftCream, BodyMaterial = Materials.Painted },
	Golden = { Size = Config.Props.Gift.GoldenSize, Body = Palette.Gold, BodyMaterial = Materials.Metal },
	Prism = { Size = Config.Props.Gift.PrismSize, Body = VisualStyle.VariantColors.Prism, BodyMaterial = Materials.Painted },
	Void = { Size = Config.Props.Gift.Size, Body = VisualStyle.VariantColors.Void, BodyMaterial = Materials.Painted },
	Cracked = { Size = Config.Props.Gift.Size, Body = VisualStyle.VariantColors.Cracked, BodyMaterial = Materials.Painted },
}

local function newPart(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.Color = color
	part.Material = material
	part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
	return part
end

-- Decoration under `host`, at `offset` from the host's own CFrame: anchored, no collision, queries, touches or shadow.
local function decor(host: Part, name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material): Part
	local part = newPart(name, size, host.CFrame * offset, color, material)
	part.CastShadow = false
	part.Parent = host
	return part
end

-- A gift of `kind` ("Normal", "Golden", "Prism", "Void", "Cracked") at `position`: rounded cube, ribbon girdle and an
-- oversized bow (golden: metal, ember knot and, with `light`, a small light). `detail` false gives the plain cube.
function GiftVisual.Build(kind: string, position: Vector3, detail: boolean, light: boolean): Part
	local look = KINDS[kind] or KINDS.Normal
	local cfg = Config.Props.Gift
	local size = look.Size
	local body = newPart("Gift", Vector3.one * size, CFrame.new(position), look.Body, look.BodyMaterial)
	if not detail then
		return body
	end
	local ribbon = if kind == "Prism" then Palette.Text else Palette.Amber
	local girdle = size + 0.2
	decor(body, "Ribbon", Vector3.new(girdle, cfg.BandHeight, girdle), CFrame.identity, ribbon, Materials.Painted)
	-- The bow is the focal point: a chunky flat bow tie turned 45 degrees so it reads from any side.
	local bow = decor(
		body,
		"Bow",
		Vector3.new(cfg.BowLength, cfg.BowHeight, cfg.BowDepth),
		CFrame.new(0, size / 2 + cfg.BowHeight / 2, 0) * CFrame.Angles(0, math.rad(45), 0),
		ribbon,
		Materials.Painted
	)
	if kind == "Golden" then
		decor(bow, "Knot", Vector3.one * cfg.KnotSize, CFrame.new(0, cfg.BowHeight / 2, 0), Palette.EmberCore, Materials.Emissive)
		if light then
			local glow = Instance.new("PointLight")
			glow.Color = Palette.Gold
			glow.Range = cfg.LightRange
			glow.Brightness = 1.5
			glow.Parent = body
		end
	end
	return body
end

return GiftVisual
