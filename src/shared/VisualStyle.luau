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
VisualStyle.TileLook = {
	Plain = {
		Inset = VisualStyle.Palette.StoneBase,
		InsetMaterial = "Stone",
		Trim = VisualStyle.Palette.StoneLight,
		TrimMaterial = "Stone",
	},
	Rich = { Inset = VisualStyle.Palette.Amber, InsetMaterial = "Painted", Trim = VisualStyle.Palette.StoneLight, TrimMaterial = "Stone" },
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
	Gilded = { Inset = VisualStyle.Palette.Gold, InsetMaterial = "Metal", Trim = VisualStyle.Palette.StoneLight, TrimMaterial = "Stone" },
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
	Stone = Enum.Material.Slate, -- swap for the VoidStone MaterialVariant once it exists
	Painted = Enum.Material.SmoothPlastic,
	Metal = Enum.Material.Metal,
	Glass = Enum.Material.Glass,
	Emissive = Enum.Material.Neon,
	Shield = Enum.Material.ForceField,
}

VisualStyle.Lighting = {
	Technology = Enum.Technology.Future,
	Ambient = Color3.fromRGB(96, 108, 148), -- raised so the play area and the player read; the void stays dark through the atmosphere
	OutdoorAmbient = Color3.fromRGB(150, 166, 214),
	Brightness = 2.6,
	EnvironmentDiffuseScale = 0.4,
	EnvironmentSpecularScale = 0.3,
	ClockTime = 0,
	Atmosphere = { Density = 0.35, Offset = 0.1, Haze = 1.5, Glare = 0 },
	Bloom = { Intensity = 0.6, Size = 24, Threshold = 1.6 },
	ColorCorrection = { Contrast = 0.08, Saturation = 0.05 },
}

-- Depth bands change only the void and fog colours, never meaning colours.
VisualStyle.DepthBands = {
	{ MinDepth = 1, Name = "Shallows", Fog = Color3.fromHex("1E2A44"), Void = Color3.fromHex("0E1424") },
	{ MinDepth = 25, Name = "Tide", Fog = Color3.fromHex("1C3B44"), Void = Color3.fromHex("0C1E22") },
	{ MinDepth = 50, Name = "Dusk", Fog = Color3.fromHex("33294A"), Void = Color3.fromHex("161226") },
	{ MinDepth = 75, Name = "Ash", Fog = Color3.fromHex("3A3A40"), Void = Color3.fromHex("18181C") },
	{ MinDepth = 100, Name = "Abyss", Fog = Color3.fromHex("141A2C"), Void = Color3.fromHex("06080F") },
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

return VisualStyle
