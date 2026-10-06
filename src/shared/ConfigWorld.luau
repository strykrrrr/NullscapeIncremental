-- ConfigWorld: tuning data for the world and its art, split out of Config so each file stays small: the tile layout
-- (TileGen, Vertical, unlock messages), the 3D props (Props, Beacon), the void around the plots (Environment) and the enemy
-- sprites (EnemyArt, EnemySprites). Config merges every key of this table into itself, so call sites keep writing
-- `Config.TileGen`, `Config.Props` and so on. Pure data: it requires nothing.

local World = {}

-- Sizes of the 3D props (style guide "Scale chart"). Studs.
World.Props = {
	Gift = {
		Size = 2.2, -- normal gift cube
		GoldenSize = 2.6,
		PrismSize = 3,
		BandHeight = 0.5, -- the ribbon girdle (it stands 0.1 proud of the cube on every side)
		BowLength = 1.8,
		BowHeight = 0.9,
		BowDepth = 0.7,
		KnotSize = 0.5, -- the golden gift's ember core
		Lift = 1.5, -- a gift hovers this far above the tile surface
		EdgeMargin = 4, -- gifts keep this far in from a tile edge
		DetailLimit = 60, -- gifts waiting beyond this many spawn as a plain cube (plot part budget)
		LightLimit = 12, -- golden gifts with a light, per plot
		LightRange = 8,
		BobAmplitude = 0.3, -- client-side hover: slow bob and spin
		BobSpeed = 2.2,
		SpinSpeed = 1.1,
		PrismHueSpeed = 0.25, -- prism gifts cycle through the rainbow
	},
	Altar = { Base = 5, BaseHeight = 1, Column = 3, ColumnHeight = 2.5, Cap = 4, CapHeight = 0.8, Gem = 1.6, GemLift = 2.4 },
	Mine = { Size = 2.5, Height = 0.8, Core = 0.9 },
	Echo = { Height = 5 }, -- a player-sized, translucent copy of the player's silhouette
	Warden = { Height = 20 }, -- the only enemy allowed to be big
}

-- The void around the plots: faint floating debris for depth, and how fast fog follows the Depth band.
World.Environment = {
	DebrisCount = 48,
	DebrisSeed = 7,
	DebrisSafeRadius = 760, -- plots sit on a ring of Config.TileGen.PlotRingRadius: inside this radius debris stays below them
	DebrisOuterRadius = 1300,
	DebrisBelowY = -40, -- top of the debris layer under the plots
	DebrisMinY = -240,
	DebrisMaxY = 260,
	DebrisMinSize = 10,
	DebrisMaxSize = 70,
	VoidFloorY = -420, -- a huge dim stone plate far below the plots: the void reads as having a bottom, which sells the height
	VoidFloorSize = 6000,
	VoidFloorTone = 0.5, -- blend of Void Mist toward Void Deep, so it stays darker than any tile
	BandTweenSeconds = 2.5,
	PlayerLightRange = 26, -- a subtle light that follows the player, so the character reads against the void
	PlayerLightBrightness = 2.2,
	PlayerRimTransparency = 0.45, -- the teal outline around the local character
}

-- The beacon waits hidden inside the spawn hub. When the quota fills the collapse starts and it rises with a light
-- column; touching it (after the rise) banks the round.
World.Beacon = {
	RiseSeconds = 2.5, -- also how long after the collapse starts before touching it banks
	TouchRadius = 5, -- studs from the pillar axis
	PillarWidth = 4, -- base width; it tapers to 2.2 under the lantern
	PillarHeight = 14,
	LanternSize = 3,
	CoreSize = 1.2, -- the one glowing element
	ColumnWidth = 3,
	ColumnHeight = 320, -- tall enough to be seen from anywhere on the largest plot
	ColumnTransparency = 0.65,
	LightRange = 24,
	LightBrightness = 3,
}

-- Vertical plots (a later-layer feature): each Rupture adds a tier. Tiers are bands of rows at increasing heights; the last
-- row of each lower band is a strip of Lift pads that throw you up onto the next band.
World.Vertical = {
	MaxTiers = 3,
	TierHeight = 22, -- studs between tiers
	PadVelocity = 105, -- Lift pad launch speed (reaches ~28 studs)
	MinWidth = 5, -- smaller plots stay flat
}

World.TileGen = {
	-- Tile type odds (see TileGen.TypeWeights)
	PlainShareAtDepth1 = 1,
	PlainShareFloor = 0.4, -- plain tiles fall to ~40% of rolls...
	PlainFloorDepth = 20, -- ...by this Depth

	-- The spawn hub: a raised square in the middle of the plot (the beacon rises here). Warden fights use a big flat one.
	HubSize = 26, -- larger than a pad, and raised (see HubTop)
	HubTop = 3,
	ArenaSize = 90,

	-- Islands: a plus-shaped tile is a centre pad with 2-4 arms. Plot Size (grid width 3-9) sets how many islands there are.
	IslandsPerWidth = 1.5,
	PadWide = 20, -- style guide: pads are 14-20 square
	PadNarrow = 14,
	ArmsMin = 2,
	ArmsMax = 4,
	ArmMin = 20, -- arms are 20-48 long
	ArmMax = 48,
	ArmWide = 12, -- 10-14 wide; the narrow variant is 6
	ArmNarrow = 6,

	-- Placement: islands sit a jumpable gap apart, facing each other, and never closer than Clearance to anything else.
	GapMin = 5,
	GapMax = 7.5, -- a plain jump (JumpRise) must clear this plus half a stud (see TileGeometry.JumpReach)
	Clearance = 4,
	MinOverlap = 4, -- facing edges overlap by at least this much, so the jump is a straight run
	MaxExtent = 170, -- nothing reaches further than this from the hub
	PlotRingRadius = 480, -- plots sit this far from the lobby centre: neighbours (2 x MaxExtent apart at worst) never touch
	PlaceTries = 200,
	Candidates = 4, -- valid spots compared per island; the one furthest out (plus jitter) wins, which spreads the plot
	SpreadJitter = 30,
	MinTop = -14, -- island heights relative to the hub's top
	MaxTop = 8,

	-- Height changes between neighbours. Up to JumpRise you simply jump; bigger rises get a launcher pad on the lower tile.
	JumpRise = 3,
	BounceRise = 9, -- a bounce pad (Config.Gifts.BounceVelocity) clears this much
	LiftRise = 24, -- a lift pad (Config.Vertical.PadVelocity) clears this much
	LauncherChance = 0.35, -- share of links (from the bounce-pad unlock on) that need a launcher
	LauncherSize = 6, -- bounce and lift pads are 6 across
	LauncherMin = 4, -- a tile too small for a launcher this big cannot host a link that needs one
	LauncherSlack = 3, -- the launcher is this much smaller than the tile (inset plus slack)
	ShapeRetries = 4, -- fresh island shapes tried for one slot when a link cannot be made
	ReachMargin = 0.85, -- validation assumes you only cover this share of the ideal jump distance

	-- Slopes (arms): ramps and steps unlock at Config.TileGen.Unlocks.Ramps.
	SlopeChance = 0.35,
	SlopeMinLength = 18,
	SlopeRiseMin = 3,
	SlopeRiseMax = 5,
	StepRiser = 0.9, -- steps rise at most this much each (the controller can step up 1 stud)
	Chamfer = 1, -- bevel size on a tile top edge, and the thickness of the coloured top inset

	-- Beams and rails: narrow walkways across gaps too wide to jump.
	BridgeMinGap = 10,
	BridgeMaxGap = 22,
	BridgeWidth = 5,
	RailWidth = 3,
	BridgeMaxSlope = 0.35, -- rise / length
	BridgesPerIslands = 3, -- one bridge attempt per this many islands

	-- Spires (tall stacked towers): pads climbing in Lift-pad steps, with gifts on the upper tiers.
	SpireTierRise = 12,
	SpireTiers = { 16, 14, 11, 9 }, -- pad sizes from the base up
	SpireGap = 5,
	SpiresPerDepth = 20, -- one more spire every this many Depth past the unlock, up to MaxSpires
	MaxSpires = 3,

	-- Geometry
	Thickness = 3, -- every tile is a 3 stud slab (all server maths uses this)
	PillarDepth = 120, -- how far the tapered pillar under each pad reaches
	MaxPieces = 140, -- a plot never holds more tile pieces than this (part budget)
	Unlocks = { Beams = 2, Ramps = 3, Steps = 3, Bounce = 3, Mines = 5, Ice = 12, Rails = 15, Spires = 20 },
}

-- One line shown the first time a feature can appear on your plot (keyed by the Depth it unlocks at).
World.UnlockMessages = {
	{ Depth = 2, Text = "New: beams - narrow walkways across the gaps." },
	{ Depth = 3, Text = "New: ramps, steps and bounce pads." },
	{ Depth = 5, Text = "New: mines can now join your plot." },
	{ Depth = 12, Text = "New: ice lanes - slide fast, turn slow." },
	{ Depth = 15, Text = "New: rails - fast, narrow bridges." },
	{ Depth = 20, Text = "New: spires - climb the towers for gifts on top." },
}

-- Enemy sprites (style guide "Sprite enemies"): each sprite enemy is an invisible hitbox with a billboard drawn over it.
-- Width / Height are the billboard in studs, Fps the flipbook rate (8-12), CuePitch tunes the placeholder telegraph sound.
-- `Image` is empty until final sprite sheets exist: then the in-engine placeholder art is skipped and that asset id is used
-- (a grid of Frames cells, Cell pixels each, laid out left to right).
World.EnemyArt = {
	Wisp = { Width = 2.5, Height = 2.5, Fps = 9, Image = "" },
	Hopper = { Width = 3.2, Height = 4, Fps = 8, CuePitch = 0.7, Image = "" },
	Blinker = { Width = 2.2, Height = 5, Fps = 10, CuePitch = 1.6, Image = "" },
	Sentry = { Width = 3, Height = 6, Fps = 8, CuePitch = 1, Image = "" },
	Hollow = { Width = 6, Height = 3.5, Fps = 8, CuePitch = 0.5, Image = "" },
}
World.EnemySprites = {
	Frames = 5, -- 4-6 frames, so they do not read as 2-frame jitter
	Cell = 64, -- pixels per frame cell in the placeholder sheet (<= 1024 x 1024 overall)
	GlowSize = 1.5, -- telegraph glow behind the sprite, as a multiple of its size
	GlowTransparency = 0.45,
	CueSound = "rbxasset://sounds/electronicpingshort.wav", -- placeholder cue until original audio exists
	CueVolume = 0.6,
	CueRange = 90, -- studs within which the cue is heard
	MaxDistance = 260, -- studs beyond which a sprite is not drawn
}

return World
