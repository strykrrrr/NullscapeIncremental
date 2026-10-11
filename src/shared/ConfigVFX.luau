-- ConfigVFX: tuning data for visual effects (style guide "VFX language"): the shared texture library, the particle
-- budgets and one definition per effect. Colours are VisualStyle.Palette key names, never values. ConfigWorld exposes this
-- as `Config.VFX`. Pure data: it requires nothing. Read by VFXLibrary / VFXController (client) and VFXService (server).
--
-- An effect: Life (seconds before its pooled instance is reused; covers every layer), Max (style-guide particle cap),
-- AllAround (pickups only: random 360 degree bursts allowed), Area (box the Area layers emit across), optional Light
-- { Color, Brightness, Range, Seconds } and Camera { FovPunch } (the local player's own big moments only), and Layers.
-- A layer: Texture (library key), Color (palette key), Count, Lifetime / Speed {min, max}, Size {start, peak, end}
-- (peak at a quarter of the life), Alpha (starting transparency, held for Hold of the life, then fades out), Spread
-- (degrees around up), Drag, Rise (vertical acceleration), LightEmission, optional Orientation ("VelocityParallel", or
-- "VelocityPerpendicular" for a flat ring when moving up), Squash (-3 to 3; negative stretches a VelocityParallel
-- particle along its flight), Brightness (above 1 for bloom), Rotation / RotSpeed {min, max}, Delay (seconds after
-- Play), Area (emit across the effect's Area box instead of a point) and Secondary (skipped with Reduce Effects).

local VFX = {}

-- The shared texture library. Engine built-ins stand in until our own set is uploaded; swap the ids here only.
-- Checked in Studio: explosion01_core is an orange fire texture and fire_sparks is nearly invisible, so neither is used;
-- sparks are SoftDot particles stretched with Squash.
VFX.Textures = {
	SoftDot = "rbxasset://textures/particles/explosion01_implosion_main.dds",
	Ring = "rbxassetid://134872523844226", -- our own: a crisp bright shockwave ring
	Star = "rbxassetid://100210718258986", -- our own: a four-point sparkle
	Puff = "rbxasset://textures/particles/smoke_main.dds",
	Shard = "rbxasset://textures/particles/SquareParticle.png",
	Impact = "rbxassetid://86299637531098", -- our own 4x4 flipbook: an anime impact burst
	Slash = "rbxassetid://107961504145263", -- our own 4x4 flipbook: a crescent slash
	Swirl = "rbxassetid://82140409213736", -- our own: a soft spiral
}

-- Textures that are sprite sheets: VFXLibrary plays their frames once per particle.
VFX.Flipbooks = {
	Impact = { Layout = "Grid4x4" },
	Slash = { Layout = "Grid4x4" },
}

VFX.Budget = {
	LiveParticles = 1500, -- per client; bursts past this are trimmed
	FullRadius = 80, -- other players' effects play at full count within this many studs of the camera
	FarScale = 0.5, -- and at this share beyond it
	CullRadius = 200, -- and not at all beyond this (the server does not even send them)
	ReduceScale = 0.5, -- Reduce Effects halves counts and skips Secondary layers
}

VFX.PoolPerEffect = 16 -- pooled instances per effect; a burst with none free is skipped, never queued
VFX.HolderSize = 0.2 -- the invisible part an effect is emitted from (Area layers resize it)

VFX.Effects = {}

-- Normal gift pickup (Micro): white pop, cream ring, six amber dots burst out and fade. Briefs: docs/VFX.md.
VFX.Effects.GiftPickup = {
	Life = 0.3,
	Max = 8,
	AllAround = true,
	Layers = {
		{
			Name = "Core",
			Texture = "SoftDot",
			Color = "Text",
			Count = 1,
			Lifetime = { 0.12, 0.12 },
			Speed = { 0, 0 },
			Size = { 0.8, 1.8, 0 },
			Spread = 0,
			LightEmission = 1,
		},
		{
			Name = "Ring",
			Texture = "Ring",
			Color = "GiftCyan",
			Count = 1,
			Lifetime = { 0.2, 0.2 },
			Speed = { 0, 0 },
			Size = { 0.6, 3, 3.6 },
			Alpha = 0.2,
			Hold = 0.1,
			Spread = 0,
			LightEmission = 0.8,
			Secondary = true,
		},
		{
			Name = "Dots",
			Texture = "SoftDot",
			Color = "Amber",
			Count = 6,
			Lifetime = { 0.18, 0.26 },
			Speed = { 10, 16 },
			Size = { 0.3, 0.55, 0 },
			Spread = 180,
			Drag = 6,
			Rise = 6,
			LightEmission = 1,
		},
	},
}

-- Golden gift pickup (Action): white flash and a gold light pulse, gold ring, ten spinning stars, soft gold glow.
VFX.Effects.GoldenPickup = {
	Life = 0.5,
	Max = 16,
	AllAround = true,
	Light = { Color = "Gold", Brightness = 4, Range = 14, Seconds = 0.35 },
	Layers = {
		{
			Name = "Impact",
			Texture = "Impact",
			Color = "Gold",
			Count = 1,
			Lifetime = { 0.35, 0.35 },
			Speed = { 0, 0 },
			Size = { 2, 5, 6 },
			Alpha = 0,
			Hold = 0.7,
			Spread = 0,
			LightEmission = 1,
			Brightness = 1.4,
			Rotation = { 0, 360 },
		},
		{
			Name = "Flash",
			Texture = "SoftDot",
			Color = "Text",
			Count = 1,
			Lifetime = { 0.15, 0.15 },
			Speed = { 0, 0 },
			Size = { 1, 4, 0 },
			Spread = 0,
			LightEmission = 1,
		},
		{
			Name = "Ring",
			Texture = "Ring",
			Color = "Gold",
			Count = 1,
			Lifetime = { 0.3, 0.3 },
			Speed = { 0, 0 },
			Size = { 1, 6, 7 },
			Alpha = 0.1,
			Hold = 0.1,
			Spread = 0,
			LightEmission = 1,
			Secondary = true,
		},
		{
			Name = "Stars",
			Texture = "Star",
			Color = "Gold",
			Count = 10,
			Lifetime = { 0.3, 0.42 },
			Speed = { 12, 20 },
			Size = { 0.4, 1, 0 },
			Spread = 180,
			Drag = 6,
			Rise = -8,
			LightEmission = 1,
			Rotation = { 0, 360 },
			RotSpeed = { -240, 240 },
		},
		{
			Name = "Glow",
			Texture = "SoftDot",
			Color = "Gold",
			Count = 2,
			Lifetime = { 0.35, 0.35 },
			Speed = { 0, 1 },
			Size = { 2, 3.5, 0 },
			Alpha = 0.5,
			Spread = 180,
			LightEmission = 0.6,
			Secondary = true,
		},
	},
}

-- Collapse start (Event), at the spawn hub: white core and ember rings pulse, a flat shockwave races out, sparks shoot up, embers lift off the ground
-- all around the hub and rise. Area = the box the embers start in, centred on the hub top.
VFX.Effects.CollapseStart = {
	Life = 1.6,
	Max = 63,
	Area = { 70, 1, 70 }, -- studs (X, Y, Z)
	Light = { Color = "EmberCore", Brightness = 6, Range = 40, Seconds = 1 },
	Camera = { FovPunch = 2 },
	Layers = {
		{
			Name = "Impact",
			Texture = "Impact",
			Color = "EmberCore",
			Count = 1,
			Lifetime = { 0.6, 0.6 },
			Speed = { 0, 0 },
			Size = { 8, 22, 28 },
			Alpha = 0,
			Hold = 0.7,
			Spread = 0,
			LightEmission = 1,
			Brightness = 1.4,
			Rotation = { 0, 360 },
		},
		{
			Name = "Core",
			Texture = "SoftDot",
			Color = "Text",
			Count = 1,
			Lifetime = { 0.2, 0.2 },
			Speed = { 0, 0 },
			Size = { 1.5, 5, 0 },
			Spread = 0,
			LightEmission = 1,
		},
		{
			Name = "Rings",
			Texture = "Ring",
			Color = "EmberCore",
			Count = 2,
			Lifetime = { 0.5, 0.6 },
			Speed = { 0, 0 },
			Size = { 4, 22, 26 },
			Alpha = 0.1,
			Hold = 0.15,
			Spread = 0,
			LightEmission = 1,
			Secondary = true,
		},
		{
			Name = "Shockwave",
			Texture = "Ring",
			Color = "EmberCore",
			Count = 1,
			Lifetime = { 0.7, 0.7 },
			Speed = { 0.01, 0.01 },
			Size = { 6, 60, 80 }, -- a flat ring racing out across the plot: the ground is breaking
			Alpha = 0.05,
			Hold = 0.2,
			Spread = 0,
			LightEmission = 1,
			Orientation = "VelocityPerpendicular", -- moving straight up, so the ring lies flat on the hub
			Delay = 0.04,
		},
		{
			Name = "Sparks",
			Texture = "SoftDot",
			Squash = -2,
			Color = "EmberCore",
			Count = 12,
			Lifetime = { 0.4, 0.6 },
			Speed = { 25, 35 },
			Size = { 0.6, 1, 0.2 },
			Spread = 20,
			Drag = 6,
			Rise = -10,
			LightEmission = 1,
			Orientation = "VelocityParallel",
			Delay = 0.05,
		},
		{
			Name = "Embers",
			Texture = "SoftDot",
			Color = "EmberCore",
			Count = 40,
			Lifetime = { 1, 1.4 },
			Speed = { 2, 5 },
			Size = { 0.3, 0.6, 0 },
			Hold = 0.4,
			Spread = 20,
			Drag = 1,
			Rise = 6,
			LightEmission = 1,
			Area = true,
			Delay = 0.15,
		},
	},
}

-- Tile crack (Action), when a tile's warning starts: grit jumps off the tile top and one ember spark. Area = the tile
-- footprint (passed by the caller). With the drop, at most 10 particles per tile.
VFX.Effects.TileCrack = {
	Life = 0.6,
	Max = 3,
	Area = { 6, 0.5, 6 },
	Layers = {
		{
			Name = "Grit",
			Texture = "Shard",
			Color = "StoneLight",
			Count = 2,
			Lifetime = { 0.35, 0.5 },
			Speed = { 3, 6 },
			Size = { 0.3, 0.45, 0.2 },
			Spread = 30,
			Drag = 3,
			Rise = -20,
			Rotation = { 0, 360 },
			Area = true,
		},
		{
			Name = "Ember",
			Texture = "SoftDot",
			Color = "EmberCore",
			Count = 1,
			Lifetime = { 0.25, 0.3 },
			Speed = { 2, 4 },
			Size = { 0.2, 0.35, 0 },
			Spread = 30,
			LightEmission = 1,
			Area = true,
			Secondary = true,
		},
	},
}

-- Tile drop (Action), when the tile stops being floor: stone shards burst up and fall, a dust puff, one ember spark;
-- the tile itself then fades out as it falls (TileFadeSeconds).
VFX.Effects.TileDrop = {
	Life = 0.6,
	Max = 7,
	Area = { 6, 0.5, 6 },
	Layers = {
		{
			Name = "Shards",
			Texture = "Shard",
			Color = "StoneLight",
			Count = 5,
			Lifetime = { 0.45, 0.6 },
			Speed = { 8, 14 },
			Size = { 0.5, 0.75, 0.3 },
			Spread = 30,
			Drag = 2,
			Rise = -40,
			Rotation = { 0, 360 },
			RotSpeed = { -300, 300 },
			Area = true,
		},
		{
			Name = "Dust",
			Texture = "Puff",
			Color = "StoneBase",
			Count = 1,
			Lifetime = { 0.5, 0.5 },
			Speed = { 0, 1 },
			Size = { 2, 4, 5 },
			Alpha = 0.5,
			Hold = 0.1,
			Spread = 0,
			Secondary = true,
		},
		{
			Name = "Ember",
			Texture = "SoftDot",
			Color = "EmberCore",
			Count = 1,
			Lifetime = { 0.3, 0.4 },
			Speed = { 4, 7 },
			Size = { 0.2, 0.4, 0 },
			Spread = 30,
			Drag = 2,
			LightEmission = 1,
			Area = true,
			Secondary = true,
		},
	},
}
VFX.TileFadeSeconds = 1.2 -- a dropped tile fades out over this long as it falls (client-side only)

-- Bank at the beacon (Event), at the lantern, on top of the beacon's gold beam: white flare, gold glow and a big gold
-- light; a flat gold halo expands round the lantern; fourteen stretched gold streaks shoot up the beam; twelve gold stars
-- fountain out and fall. 3 degree FOV punch for plot members. The Gold counting into the HUD is the existing UI.
VFX.Effects.Bank = {
	Life = 1.3,
	Max = 42,
	Light = { Color = "Gold", Brightness = 10, Range = 30, Seconds = 0.3 }, -- short, so the stone stays neutral
	Camera = { FovPunch = 3 },
	Layers = {
		{
			Name = "Impact",
			Texture = "Impact",
			Color = "Gold",
			Count = 1,
			Lifetime = { 0.5, 0.5 },
			Speed = { 0, 0 },
			Size = { 6, 16, 20 },
			Alpha = 0,
			Hold = 0.7,
			Spread = 0,
			LightEmission = 1,
			Brightness = 1.4,
			Rotation = { 0, 360 },
		},
		{
			Name = "Flare",
			Texture = "SoftDot",
			Color = "Text",
			Count = 1,
			Lifetime = { 0.22, 0.22 },
			Speed = { 0, 0 },
			Size = { 2, 7, 0 }, -- small and short: a bigger white core blooms over the gold
			Spread = 0,
			LightEmission = 1,
		},
		{
			Name = "Glow",
			Texture = "SoftDot",
			Color = "Gold",
			Count = 2,
			Lifetime = { 0.6, 0.6 },
			Speed = { 0, 0 },
			Size = { 8, 18, 0 },
			Alpha = 0.55,
			Spread = 0,
			LightEmission = 1,
			Secondary = true,
		},
		{
			Name = "Halo",
			Texture = "Ring",
			Color = "Gold",
			Count = 1,
			Lifetime = { 0.6, 0.6 },
			Speed = { 0.01, 0.01 },
			Size = { 4, 30, 36 },
			Hold = 0.15,
			Spread = 0,
			LightEmission = 1,
			Orientation = "VelocityPerpendicular", -- moving straight up, so the ring lies flat round the lantern
			Delay = 0.05,
			Secondary = true,
		},
		{
			Name = "Streaks",
			Texture = "SoftDot",
			Color = "Gold",
			Count = 14,
			Lifetime = { 0.5, 0.7 },
			Speed = { 40, 60 },
			Size = { 1.2, 1.8, 0.4 },
			Squash = -2.5, -- stretched along their flight: streaks, not dots
			Spread = 12, -- fanned just wide enough to clear the beam's core
			Drag = 4,
			LightEmission = 1,
			Orientation = "VelocityParallel",
			Delay = 0.08,
		},
		{
			Name = "Stars",
			Texture = "Star",
			Color = "Gold",
			Count = 12,
			Lifetime = { 0.8, 1.1 }, -- the burst's tail after the flare
			Speed = { 20, 32 },
			Size = { 0.8, 1.6, 0 },
			Brightness = 2,
			Spread = 30,
			Drag = 3,
			Rise = -40,
			LightEmission = 1,
			Rotation = { 0, 360 },
			RotSpeed = { -200, 200 },
			Delay = 0.15,
		},
	},
}

return VFX
