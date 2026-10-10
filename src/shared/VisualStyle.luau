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
	TopLight = Color3.fromHex("D9D6E8"), -- walkable tops: the brightest large surface, so the path reads at once
	MotifInk = Color3.fromHex("27255C"), -- the deep indigo of the tile-top motif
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
	Inset = VisualStyle.Palette.TopLight:Lerp(VisualStyle.Palette.StoneBase, 0.25),
	InsetMaterial = "Stone",
	Trim = VisualStyle.Palette.StoneShadow,
	TrimMaterial = "Stone",
}
VisualStyle.TileLook = {
	-- Bright top, dark edge: the top reads as a lit plate against the void, the motif inlay carries the pattern.
	Plain = {
		Inset = VisualStyle.Palette.TopLight,
		InsetMaterial = "Stone",
		Trim = VisualStyle.Palette.StoneShadow,
		TrimMaterial = "Stone",
	},
	-- Reward tiles: the top is stone tinted toward the reward colour and the full colour is only the thin edge trim, so a
	-- big slab never outshines the gifts on it (style guide: the brightest, warmest thing must be a reward).
	Rich = {
		Inset = VisualStyle.Palette.Amber:Lerp(VisualStyle.Palette.TopLight, 0.55),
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
		Inset = VisualStyle.Palette.Gold:Lerp(VisualStyle.Palette.TopLight, 0.5),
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

-- Uploaded meshes (modelled in Blender, assets/models; ids of the MeshParts inside the uploaded model).
VisualStyle.Meshes = {
	GiftBox = "rbxassetid://100602896345367",
	GiftRibbon = "rbxassetid://118242732320440", -- ribbon bands, looped bow and knot in one mesh
}

-- Uploaded textures (original art, drawn in code; ids from the Open Cloud upload).
VisualStyle.Textures = {
	TileTop = "rbxassetid://122887980496053", -- assets/textures/tiletop_motif.png: 8 studs per repeat
}

-- The tile-top motif (TileMotif): a texture multiplied by a tint. Plain tops show it as painted; reward and special tiles
-- tint it toward their colour so the type still reads at a distance.
VisualStyle.TileMotif = {
	-- Under the midday light a full-white texture blooms; these tints keep the brightest top just under the bloom.
	Plain = Color3.new(0.8, 0.8, 0.84),
	Tint = {
		Hub = Color3.new(0.66, 0.66, 0.74),
		Rich = VisualStyle.Palette.Amber:Lerp(Color3.new(0.8, 0.8, 0.84), 0.45),
		Gilded = VisualStyle.Palette.Gold:Lerp(Color3.new(0.8, 0.8, 0.84), 0.4),
		Brittle = VisualStyle.Palette.EmberCore:Lerp(Color3.new(0.8, 0.8, 0.84), 0.55),
		Ice = VisualStyle.Palette.Ice,
	} :: { [string]: Color3 },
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
	-- Midday with a dim sun: Roblox draws a skybox at its painted values only by day (at night it dims it to black),
	-- and the sun is kept weak so the islands still read as lit by ambient light and the player's light.
	Brightness = 3,
	EnvironmentDiffuseScale = 0.4,
	EnvironmentSpecularScale = 0.3,
	ClockTime = 15.5, -- an afternoon sun: tiles cast long shadows onto each other and the sea, so shapes read
	-- Classic distance fog, not an Atmosphere: an Atmosphere paints over the lower half of the skybox (the far cloud sea),
	-- and classic fog leaves the sky alone while fading far islands, pillars and debris into the band's horizon colour.
	Fog = { Start = 220, End = 1400 },
	Bloom = { Intensity = 0.6, Size = 24, Threshold = 1.6 },
	ColorCorrection = { Contrast = 0.16, Saturation = 0.14 },
}

-- The world colour grade (style guide "Colour grade"): sky, fog, cloud sea, ambient light and a whisper of tint all share
-- one hue, so the world reads as one mood. Each Depth band only picks the hue; saturation and value come from here, so every
-- band stays dark and muted (darker and less saturated than a neon-blue look) and the meaning colours (amber reward, teal
-- player, red danger, plum curse) read the same in all of them. Values are HSV saturation and value; keep them low:
-- Roblox's tonemapping adds about 0.2 saturation to dark colours (painted 0.5 renders as 0.7).
VisualStyle.Grade = {
	-- The fog matches the skybox's horizon, so far islands and pillars melt into it.
	Fog = { Saturation = 0.3, Value = 0.6 },
	-- Ambient is what the play area is lit by: muted, so tile tops take the band's hue without recolouring a gift.
	Ambient = { Saturation = 0.12, Value = 0.5 },
	OutdoorAmbient = { Saturation = 0.12, Value = 0.6 }, -- lower than the sun, so lit and shaded sides differ
	Tint = { Saturation = 0.02, Value = 1 },
	-- The cloud sea's tint (its textures are near-white): a lighter, paler version of the band's hue.
	Sea = { Saturation = 0.62, Value = 0.95 }, -- deep and saturated, darker than the tile tops: the void stays below the play area
}

-- Our skybox, one cube map per Depth band (same streaks and amber glow, the band's hue). Drawn by tools/art/sky.py.
local function skybox(ids: { string }): { [string]: string }
	local faces = {}
	for i, face in { "Bk", "Ft", "Lf", "Rt", "Up", "Dn" } do
		faces["Skybox" .. face] = "rbxassetid://" .. ids[i]
	end
	return faces
end
VisualStyle.Skyboxes = {
	-- Bk, Ft, Lf, Rt, Up, Dn
	Shallows = skybox({
		"95503761067239",
		"109444310113776",
		"136813573595820",
		"96448714304577",
		"101804903316143",
		"107819737559964",
	}),
	Drift = skybox({
		"112116349496077",
		"89090662749323",
		"125800660275377",
		"71007460158588",
		"117570543354241",
		"120864505387377",
	}),
	Hollow = skybox({
		"118387670920120",
		"97494118783041",
		"105906819724623",
		"135078635524193",
		"122465399359944",
		"95027905970371",
	}),
	Cinder = skybox({
		"86969716570007",
		"130581533652653",
		"80336388877034",
		"74324710575545",
		"134506601051421",
		"91273143886302",
	}),
	Abyss = skybox({
		"126328525094081",
		"139020281997061",
		"90287872704144",
		"82940638574942",
		"121579761078285",
		"103692812982419",
	}),
}

-- The cloud sea's two textures (near-white with soft alpha; tinted per band). Drawn by tools/art/clouds.py.
VisualStyle.CloudSea = {
	Billow = "rbxassetid://74958369195200",
	Surface = "rbxassetid://134692768878841", -- assets/textures/sea_surface.png: the opaque mottled sea (grey, band-tinted)
	Wisp = "rbxassetid://115155648253349",
}
-- The solid sheet under the sea texture (and the horizon skirt): the sea tint darkened to the mottled texture's average,
-- so where Roblox stops drawing a far sheet's texture the sea doesn't jump brighter in a straight line.
VisualStyle.CloudSeaBase = { Toward = VisualStyle.Palette.VoidDeep, Amount = 0.3 }

-- Depth bands (every 25 Depth): the band's hue in degrees; Dim scales the fog and void value (Abyss is darker).
VisualStyle.DepthBands = {
	{ MinDepth = 1, Name = "Shallows", Hue = 225, Dim = 1 }, -- navy
	{ MinDepth = 25, Name = "Drift", Hue = 200, Dim = 0.9 }, -- dusk teal, bluer than Frost Teal (the player's colour)
	{ MinDepth = 50, Name = "Hollow", Hue = 280, Dim = 0.85 }, -- plum, dim so it never reads as Hex Plum (curses)
	{ MinDepth = 75, Name = "Cinder", Hue = 18, Dim = 0.85 }, -- ember, dim so amber rewards stay the warmest thing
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

-- What a band sets, per instance: { Lighting, ColorCorrection, Sky, Sea = props }. The server applies it
-- (EnvironmentService) and the client tweens to it when the Depth band changes (EnvironmentController); Sky is swapped,
-- not tweened (sky textures cannot blend), and Sea is the cloud sea textures' Color3.
function VisualStyle.BandLook(depth: number)
	local band = VisualStyle.GetDepthBand(depth)
	local grade = VisualStyle.Grade
	return {
		Lighting = {
			FogColor = graded(band.Hue, grade.Fog, band.Dim),
			Ambient = graded(band.Hue, grade.Ambient, 1),
			OutdoorAmbient = graded(band.Hue, grade.OutdoorAmbient, 1),
		},
		ColorCorrection = { TintColor = graded(band.Hue, grade.Tint, 1) },
		Sky = VisualStyle.Skyboxes[band.Name],
		Sea = { Color3 = graded(band.Hue, grade.Sea, band.Dim) },
	}
end

return VisualStyle
