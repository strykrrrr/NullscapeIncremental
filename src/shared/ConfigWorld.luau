-- ConfigWorld: tuning data for the world and its art, split out of Config so each file stays small: the tile layout
-- (TileGen, Vertical, unlock messages), the 3D props (Props, Beacon), the void around the plots (Environment), the enemy
-- sprites (EnemyArt, EnemySprites) and the effects (VFX, kept in ConfigVFX). Config merges every key of this table into
-- itself, so call sites keep writing `Config.TileGen`, `Config.VFX` and so on. Pure data: it requires only ConfigVFX.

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
		-- The Blender gift: the ribbon mesh's size and lift as shares of the box size (measured from the exported model).
		Mesh = { RibbonWidth = 1.04, RibbonHeight = 1.454, RibbonLift = 0.207 },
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
-- The tile-top motif texture (TileMotif): one repeat covers this many studs (4 x 4 diamonds, 2 studs each).
World.TileMotif = {
	StudsPerTile = 8,
}

-- Gift patterns (GiftPattern): every gift of a round is placed at once, in a symmetrical pattern per tile.
World.GiftPattern = {
	Spacing = 7, -- studs between neighbouring gifts at base density (about 55 gifts on a Depth 1 plot)
	MinSpacing = 2.6, -- never closer than this (gifts are 2.2 wide)
	LongRatio = 1.6, -- a tile this many times longer than wide gets the weaving line; others get the plus
	MinPerLongTile = 2,
	WeaveAmplitude = 0.35, -- how far end gifts stray sideways, as a share of the tile's usable width
	StraightMiddle = 0.4, -- the central share of a long tile where gifts run straight
	MaxPlusReach = 2, -- gifts per arm of a square tile's plus (plus the centre)
	TypeDensity = { Rich = 1.5, Gilded = 1.25, Brittle = 1.25 }, -- these tiles pack gifts closer
	FitAttempts = 4, -- tries to shrink the density so a round fits Config.Balance.MaxGiftsPerPlot
	BiggerPilesDensity = 0.08, -- +8% density per Bigger Piles level
	MaxDensity = 2,
}

World.Environment = {
	DebrisCount = 48,
	DebrisSeed = 7,
	DebrisSafeRadius = 760, -- plots sit on a ring of Config.TileGen.PlotRingRadius: inside this radius debris stays below them
	DebrisOuterRadius = 1300,
	DebrisBelowY = -40, -- top of the debris layer under the plots
	DebrisMinY = -240,
	DebrisMaxY = 260,
	DebrisMinSize = 10,
	DebrisMaxSize = 40, -- small enough that no block becomes a focal point against the sky
	-- The sea below the plots (plots sit at y 50; the pillars reach about -190 and rise out of it): an opaque mottled
	-- surface about 90 studs down, the biggest thing on screen, with a thin drifting haze over it, so every jump has a
	-- sense of height. Each layer: height, texture (VisualStyle.CloudSea), studs per texture repeat, transparency, and
	-- seconds to drift one repeat (the client loops it; the direction is per layer). A part is at most 2048 studs, so
	-- each layer is a CloudSeaTiles x CloudSeaTiles grid of 2048-stud sheets; every StudsPerTile divides 2048, so the
	-- texture runs on across the seams.
	CloudSeaSheet = 2048,
	CloudSeaTiles = 3, -- 3 x 2048 studs: past FogEnd, so the texture has faded into fog before the grid ends
	-- One flat plate in the sea colour under the grid, mesh-scaled far past any part's size limit, so the fogged sea runs
	-- on almost to the true horizon instead of ending in a hard line over the skybox's dark lower half.
	HorizonSkirtScale = 24,
	HorizonSkirtDrop = 1, -- studs under the opaque sea layer, so it never z-fights the textured sheets
	CloudSeaLayers = {
		{ Y = -30, Texture = "Wisp", StudsPerTile = 1024, Transparency = 0.8, DriftSeconds = 360, Direction = 1 },
		{ Y = -40, Texture = "Surface", StudsPerTile = 128, Transparency = 0, DriftSeconds = 900, Direction = -1 },
	},
	GlintCount = 12, -- faint amber lantern glints floating just over the sea
	GlintSeed = 11,
	GlintSize = 4,
	GlintMinY = -38, -- just over the surface, under the haze
	GlintMaxY = -33,
	GlintTransparency = 0.35,
	CloudSeaWaitSeconds = 10, -- how long the client waits for the server's cloud sea before skipping the drift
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
	-- The light beam (PropBuilder.BeaconBeam): camera-facing Beams from the lantern's top, grown while the beacon rises.
	ColumnHeight = 320, -- tall enough to be seen from anywhere on the largest plot
	BeamCoreWidth = 2.2, -- bright gold core
	BeamGlowWidth = 5.5, -- amber glow around it (a wider, fainter layer reads as a muddy brown slab, so there is none)
	BeamGlowTransparency = 0.5,
	BeamSparkleWidth = 5, -- scrolling star texture: light visibly streaming up
	BeamSparkleLength = 7, -- studs per texture repeat
	BeamSparkleSpeed = 1.6, -- texture repeats per second, upward
	BeamBrightness = 3, -- above 1 so the core blooms
	BeamFadeFrom = 0.8, -- share of the height after which the beam fades out to the sky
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
	HubSize = 32, -- clearly larger than any pad, and raised (see HubTop)
	HubTop = 4,
	StarterDrop = 7, -- the starter island sits this far below the hub (a bounce pad back up), so the hub reads as raised
	HubLinks = 3, -- islands linked straight to the hub (the starter included), each on a different side
	OppositeFirstWidth = 5, -- on plots up to this width the second hub link goes on the side opposite the starter
	HubClearance = 16, -- everything else keeps this far from the hub, so it stands alone
	ArenaSize = 90,

	-- Islands: a centre pad with arms, in one of several shapes (TilePieces). Plot Size (grid width 3-9) sets how many.
	IslandsPerWidth = 1.5,
	Shapes = { Plus = 0.3, T = 0.25, L = 0.15, Bend = 0.15, Long = 0.15 }, -- shape odds (sum to 1)
	PadMin = 14, -- style guide: pads are 14-20 square
	PadMax = 20,
	ArmMin = 20, -- arms are 20-48 long
	ArmMax = 48,
	ArmWide = 12, -- 10-14 wide; the narrow variant is 6
	ArmNarrow = 6,
	ArmWideShare = 0.75, -- most arms are wide; narrow ones are the exception
	BendArmMin = 18, -- each leg of a Bend (an arm that turns 90 degrees at its tip)
	BendArmMax = 30,
	LongMin = 36, -- a Long island is one platform this long...
	LongMax = 52,
	LongWidthMax = 18, -- ...and PadMin to this wide

	-- Placement: each island is linked to one placed piece by a jumpable gap, facing it; everything else keeps its distance.
	GapMin = 6,
	GapMax = 8.5, -- capped further by the jump reach for the link's rise (TileGeometry.JumpReach) minus GapSafety
	GapSafety = 0.5,
	Clearance = 14, -- pieces of different islands that are not a link stay at least this far apart...
	ParallelClearance = 18, -- ...and this far when they run side by side
	ParallelOverlap = 6, -- "side by side": their facing edges overlap by at least this much
	MinOverlap = 4, -- a link's facing edges overlap by at least this much, so the jump is a straight run...
	LinkMaxOverlap = 16, -- ...and at most this much, so a link reads as a jump, not as two tiles lying side by side
	MaxExtent = 170, -- nothing reaches further than this from the hub
	PlotRingRadius = 480, -- plots sit this far from the lobby centre: neighbours (2 x MaxExtent apart at worst) never touch
	PlaceTries = 200,
	Candidates = 8, -- valid spots compared per island; the best (far out, in an empty direction, plus jitter) wins
	SpreadJitter = 30,
	Sectors = 6, -- directions around the hub, for spreading islands evenly
	SectorPenalty = 80, -- score lost per island already in a spot's direction
	ChainChance = 0.35, -- share of islands linked to the newest island (winding paths) rather than any island
	MinTop = -20, -- island heights relative to the hub's top: all well below it, so the hub stays the high point
	MaxTop = -6,
	AxisBand = 14, -- island pads this close to a line through the hub (along X or Z) count as lined up on it...
	AxisLineMax = 2, -- ...and at most this many may line up on each line, so no spine of islands runs through the hub

	-- Height changes between neighbours. Up to JumpRise you simply jump; bigger rises get a launcher pad on the lower tile.
	JumpRise = 5, -- a plain jump peaks ~7.4 studs up (CharacterController JumpSpeed, Gravity); 5 leaves room to land
	JumpRiseMin = 3, -- every link changes height by at least this much, so heights read and no two tiles look joined
	FarChance = 0.3, -- share of links (from the bounce-pad unlock on) that cross a wide gap with a bounce pad at each end
	FarGapMin = 11, -- a far link is at least this wide (up to what Config.Gifts.BounceVelocity reaches, less GapSafety)
	EndToEndRatio = 2, -- pieces this elongated count as "long": a long piece never lies end to end on one line with another...
	EndToEndClearance = 30, -- ...long piece or an island pad closer than this (they would read as one strip), linked or not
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
	GiftSlopeMax = 0.2, -- ramps no steeper than this (rise / length) still carry gifts
	StepRiser = 0.9, -- steps rise at most this much each (the controller can step up 1 stud)
	Chamfer = 1, -- bevel size on a tile top edge, and the thickness of the coloured top inset

	-- Beams and rails: narrow walkways across gaps too wide to jump.
	BridgeMinGap = 10,
	BridgeMaxGap = 22,
	BridgeWidth = 5,
	RailWidth = 3,
	BridgeMaxSlope = 0.35, -- rise / length
	BridgesPerIslands = 3, -- one bridge attempt per this many islands

	-- Spires (towers): pads spiralling up around an empty core in Lift-pad steps, with gifts on the upper tiers.
	SpireTierRise = 12,
	SpireTiers = { 16, 14, 11, 9 }, -- pad sizes from the base up
	SpireCore = 10.5, -- each tier's inner edge is this far from the spire's centre line (keeps tiers clear of each other)
	SpireCoreWidth = 12, -- the stone column up the middle that makes a spire read as one tower (tiers sit SpireCore from its axis)
	SpireCapRise = 6, -- the column rises this far above the top tier...
	SpireCapWidth = 15, -- ...and ends in a wider cap this big
	SpireCapHeight = 2,
	SpireBracketHeight = 2, -- upper tiers have no pillar: a stone bracket this deep runs from the core under each one...
	SpireBracketWidth = 0.5, -- ...this share of the tier's width
	SpireChance = 0.8, -- each spire a plot may hold (SpiresPerDepth, MaxSpires) is tried this often: about half the plots get one
	SpiresPerDepth = 20, -- one more spire every this many Depth past the unlock, up to MaxSpires
	MaxSpires = 3,

	-- Geometry
	Thickness = 3, -- every tile is a 3 stud slab (all server maths uses this)
	PillarDepth = 240, -- how far the tapered pillar under each pad reaches (well past the fog, so height reads)
	MaxPieces = 140, -- a plot never holds more tile pieces than this (part budget)
	Unlocks = { Beams = 2, Ramps = 3, Steps = 3, Bounce = 1, Mines = 5, Ice = 12, Rails = 15, Spires = 20 },
}

-- One line shown the first time a feature can appear on your plot (keyed by the Depth it unlocks at).
World.UnlockMessages = {
	{ Depth = 2, Text = "New: beams - narrow walkways across the gaps." },
	{ Depth = 3, Text = "New: ramps and steps." },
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

World.VFX = require(script.Parent.ConfigVFX)

return World
