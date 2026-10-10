-- VisualStyle: the single source of truth for colours, materials and lighting.
-- See the Visual Style Guide tab in the design doc. Never type colour values anywhere else.

local VisualStyle = {}

VisualStyle.Palette = {
	VoidDeep = Color3.fromHex("0E1424"),
	VoidMist = Color3.fromHex("1E2A44"),
	VoidHaze = Color3.fromHex("3A4A6B"),
	StoneShadow = Color3.fromHex("2E313A"),
	StoneBase = Color3.fromHex("4A4E5A"),
	StoneLight = Color3.fromHex("6B7080"),
	GiftCream = Color3.fromHex("F2E6CF"),
	Amber = Color3.fromHex("FFB23F"),
	Gold = Color3.fromHex("FFD166"),
	EmberCore = Color3.fromHex("FF8A1F"),
	FrostTeal = Color3.fromHex("3FD8C8"),
	Ice = Color3.fromHex("A8E6F0"),
	SignalRed = Color3.fromHex("FF4A4A"),
	EnemyInk = Color3.fromHex("24202B"),
	HexPlum = Color3.fromHex("7A4A8C"),
	Panel = Color3.fromHex("151C2E"),
	Text = Color3.fromHex("F4F1EA"),
	Subtext = Color3.fromHex("A9B1C6"),
}

-- How each tile type looks (see the style guide, "Shape language"): a dark body, a lighter chamfered trim, and a coloured
-- top inset that carries the type. Launchers (Bounce, Lift) are discs sitting on a tile.
VisualStyle.TileBody = VisualStyle.Palette.StoneShadow
-- The spawn hub's top: darker than a plain tile, because the player's light is on it most of the time and a pale hub
-- would compete with the gifts. Its emblem carries its identity.
VisualStyle.HubLook = {
	Inset = VisualStyle.Palette.StoneBase:Lerp(VisualStyle.Palette.StoneShadow, 0.5),
	InsetMaterial = "Stone",
	Trim = VisualStyle.Palette.StoneLight,
	TrimMaterial = "Stone",
}
VisualStyle.TileLook = {
	Plain = {
		Inset = VisualStyle.Palette.StoneBase,
		InsetMaterial = "Stone",
		Trim = VisualStyle.Palette.StoneLight,
		TrimMaterial = "Stone",
	},
	-- Reward tiles: the top is stone tinted toward the reward colour and the full colour is only the thin edge trim, so a
	-- big slab never outshines the gifts on it (style guide: the brightest, warmest thing must be a reward).
	Rich = {
		Inset = VisualStyle.Palette.Amber:Lerp(VisualStyle.Palette.StoneBase, 0.55),
		InsetMaterial = "Stone",
		Trim = VisualStyle.Palette.Amber,
		TrimMaterial = "Painted",
	},
	Brittle = {
		Inset = VisualStyle.Palette.StoneShadow,
		InsetMaterial = "Stone",
		Trim = VisualStyle.Palette.EmberCore,
		TrimMaterial = "Painted",
	},
	Ice = {
		Inset = VisualStyle.Palette.Ice,
		InsetMaterial = "Glass",
		InsetTransparency = 0.3,
		Trim = VisualStyle.Palette.StoneLight,
		TrimMaterial = "Stone",
	},
	Gilded = {
		Inset = VisualStyle.Palette.Gold:Lerp(VisualStyle.Palette.StoneBase, 0.5),
		InsetMaterial = "Stone",
		Trim = VisualStyle.Palette.Gold,
		TrimMaterial = "Metal",
	},
	Bounce = {
		Inset = VisualStyle.Palette.FrostTeal,
		InsetMaterial = "Painted",
		Trim = VisualStyle.Palette.StoneLight,
		TrimMaterial = "Stone",
	},
	Lift = { Inset = VisualStyle.Palette.Ice, InsetMaterial = "Painted", Trim = VisualStyle.Palette.FrostTeal, TrimMaterial = "Painted" },
}

-- Gift variants: the silhouette stays a gift, only colour changes.
VisualStyle.VariantColors = {
	Prism = VisualStyle.Palette.Ice,
	Void = VisualStyle.Palette.HexPlum,
	Cracked = VisualStyle.Palette.EmberCore,
}

VisualStyle.Materials = {
	Stone = Enum.Material.Slate, -- textured with a MaterialVariant (MaterialVariants below)
	Painted = Enum.Material.SmoothPlastic,
	Metal = Enum.Material.Metal,
	Glass = Enum.Material.Glass, -- untextured: see-through shells
	Emissive = Enum.Material.Neon, -- untextured: light sources
	Shield = Enum.Material.ForceField,
}

-- The MaterialVariant each base material is drawn with (PartUtil.SetMaterial applies it), so every opaque surface
-- has a texture at one texel density (512 px per 16 studs). Declared in default.project.json (MaterialService);
-- textures drawn by tools/art/voidstone.py and tools/art/painted.py.
VisualStyle.MaterialVariants = {
	[Enum.Material.Slate] = "VoidStone",
	[Enum.Material.SmoothPlastic] = "VoidPaint",
	[Enum.Material.Metal] = "VoidGilt",
}

VisualStyle.Lighting = {
	Technology = Enum.Technology.Future,
	Brightness = 3,
	EnvironmentDiffuseScale = 0.4,
	EnvironmentSpecularScale = 0.3,
	ClockTime = 0,
	Atmosphere = { Density = 0.38, Offset = 0.2, Haze = 1.8, Glare = 0 },
	Bloom = { Intensity = 0.6, Size = 24, Threshold = 1.6 },
	ColorCorrection = { Contrast = 0.08, Saturation = 0.05 },
}

-- The world colour grade (style guide "Colour grade"): fog, void, ambient light and a whisper of tint all share one hue,
-- so stone, sky and fog read as one mood. Each Depth band only picks the hue; saturation and value come from here, so
-- every band stays dark and muted (darker and less saturated than a neon-blue look) and the meaning colours (amber
-- reward, teal player, red danger, plum curse) read the same in all of them. Values are HSV saturation and value.
VisualStyle.Grade = {
	Fog = { Saturation = 0.45, Value = 0.28 },
	Void = { Saturation = 0.5, Value = 0.11 },
	-- Ambient is what the play area is lit by: muted, so tile tops take the band's hue without recolouring a gift.
	Ambient = { Saturation = 0.12, Value = 0.66 },
	OutdoorAmbient = { Saturation = 0.1, Value = 0.84 },
	Tint = { Saturation = 0.02, Value = 1 },
}

-- Depth bands (every 25 Depth): the band's hue in degrees; Dim scales the fog and void value (Abyss is darker).
VisualStyle.DepthBands = {
	{ MinDepth = 1, Name = "Shallows", Hue = 225, Dim = 1 }, -- navy
	{ MinDepth = 25, Name = "Drift", Hue = 190, Dim = 1 }, -- dusk teal
	{ MinDepth = 50, Name = "Hollow", Hue = 285, Dim = 1 }, -- plum
	{ MinDepth = 75, Name = "Cinder", Hue = 18, Dim = 1.2 }, -- ember (muted, so amber rewards still stand out)
	{ MinDepth = 100, Name = "Abyss", Hue = 228, Dim = 0.7 }, -- near-black navy
}

function VisualStyle.GetDepthBand(depth: number)
	local current = VisualStyle.DepthBands[1]
	for _, band in VisualStyle.DepthBands do
		if depth >= band.MinDepth then
			current = band
		end
	end
	return current
end

local function graded(hue: number, target, dim: number): Color3
	return Color3.fromHSV(hue / 360, target.Saturation, target.Value * dim)
end

-- What a band sets, per instance: { Atmosphere = props, Lighting = props, ColorCorrection = props }. The server applies
-- it (EnvironmentService) and the client tweens to it when the Depth band changes (EnvironmentController).
function VisualStyle.BandLook(depth: number)
	local band = VisualStyle.GetDepthBand(depth)
	local grade = VisualStyle.Grade
	return {
		Atmosphere = { Color = graded(band.Hue, grade.Fog, band.Dim), Decay = graded(band.Hue, grade.Void, band.Dim) },
		Lighting = {
			Ambient = graded(band.Hue, grade.Ambient, 1),
			OutdoorAmbient = graded(band.Hue, grade.OutdoorAmbient, 1),
		},
		ColorCorrection = { TintColor = graded(band.Hue, grade.Tint, 1) },
	}
end

return VisualStyle
