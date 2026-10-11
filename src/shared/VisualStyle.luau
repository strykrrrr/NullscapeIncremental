-- VisualStyle: the single source of truth for colours, materials and lighting ("stylized void", docs/REWORK.md "Art kit").
-- One violet void, lilac walkway tops on dark ink stone, cyan gifts, gold for anything worth Gold, neon only on the few
-- things that should glow. Never type colour values anywhere else.

local VisualStyle = {}

VisualStyle.Palette = {
	VoidDeep = Color3.fromHex("0B0E24"),
	VoidMist = Color3.fromHex("1E1A44"),
	VoidHaze = Color3.fromHex("3B2F78"),
	StoneShadow = Color3.fromHex("1A1530"), -- ink: tile bodies and pillars
	StoneBase = Color3.fromHex("3A2F6B"), -- violet stone
	StoneLight = Color3.fromHex("8A7AD6"), -- trims
	Walkway = Color3.fromHex("B9A8F0"), -- lilac walkway tops: the brightest large surface, so the route reads
	Violet = Color3.fromHex("5B3FD1"),
	GiftCyan = Color3.fromHex("5FE1FF"),
	GiftCream = Color3.fromHex("F2E6CF"),
	Amber = Color3.fromHex("FFB23F"),
	Gold = Color3.fromHex("FFC94A"),
	EmberCore = Color3.fromHex("FF8A1F"),
	FrostTeal = Color3.fromHex("3FD8C8"),
	Ice = Color3.fromHex("A8E6F0"),
	SignalRed = Color3.fromHex("FF4A4A"),
	EnemyInk = Color3.fromHex("24202B"),
	HexPlum = Color3.fromHex("7A4A8C"),
	Panel = Color3.fromHex("15122E"),
	Horizon = Color3.fromHex("423680"), -- the skybox band just above the horizon (assets/sky/skybox.py HORIZON)
	Text = Color3.fromHex("F4F1EA"),
	Subtext = Color3.fromHex("A9B1C6"),
}

-- How each tile type looks (see the style guide, "Shape language"): a dark body, a lighter chamfered trim, and a coloured
-- top inset that carries the type. Launchers (Bounce, Lift) are discs sitting on a tile.
VisualStyle.TileBody = VisualStyle.Palette.StoneShadow
VisualStyle.TileLook = {
	Plain = {
		Inset = VisualStyle.Palette.Walkway,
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
	Ambient = Color3.fromRGB(80, 72, 120), -- violet fill so the play area and the player read; the void stays dark
	OutdoorAmbient = Color3.fromRGB(110, 98, 160),
	Brightness = 1.2, -- with a daytime clock (below): Roblox darkens the skybox at night
	EnvironmentDiffuseScale = 0.4,
	EnvironmentSpecularScale = 0.3,
	ClockTime = 14,
	-- Thin: a denser atmosphere paints over the skybox's cloud sea below the horizon.
	Atmosphere = { Density = 0.06, Offset = 0, Haze = 0, Glare = 0 },
	Bloom = { Intensity = 0.7, Size = 28, Threshold = 1.25 }, -- neon parts glow; the lilac walkway tops stay just under it
	ColorCorrection = { Contrast = 0.15, Saturation = -0.05, TintColor = Color3.fromRGB(248, 244, 255) },
}

-- Depth bands change only the void and fog colours, never meaning colours.
VisualStyle.DepthBands = {
	{ MinDepth = 1, Name = "Shallows", Fog = Color3.fromHex("3A3170"), Void = Color3.fromHex("0B0E24") },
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
