-- ConfigWorld: tuning data for the world and its art, split out of Config so each file stays small: the tile layout
-- (TileGen, Vertical), the 3D props (Props, Beacon), the void around the plots (Environment) and the effects (VFX, kept in
-- ConfigVFX). Config merges every key of this table into
-- itself, so call sites keep writing `Config.TileGen`, `Config.VFX` and so on. Pure data: it requires only ConfigVFX.

local World = {}

-- Sizes of the 3D props (style guide "Scale chart"). Studs.
World.Props = {
	Gift = {
		Size = 2.2, -- normal gift cube
		GoldenSize = 2.6,
		BandHeight = 0.5, -- the ribbon girdle (it stands 0.1 proud of the cube on every side)
		BowLength = 1.8,
		BowHeight = 0.9,
		BowDepth = 0.7,
		KnotSize = 0.5, -- the golden gift's ember core
		Lift = 1.5, -- a gift hovers this far above the tile surface
		EdgeMargin = 4, -- gifts keep this far in from a tile edge
		DetailLimit = 80, -- gifts beyond this many spawn as a plain cube (plot part budget)
		LightLimit = 12, -- golden gifts with a light, per plot
		LightRange = 8,
		BobAmplitude = 0.3, -- client-side hover: slow bob and spin
		BobSpeed = 2.2,
		SpinSpeed = 1.1,
	},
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
	-- Far islands: dark rock silhouettes on the horizon (a slab of underside rock on a pillar), so the void has distance.
	FarIslandCount = 14,
	FarIslandSeed = 11,
	FarIslandRadius = { 1050, 1300 }, -- from the lobby centre; much farther and Roblox stops drawing them
	FarIslandWidth = { 70, 160 },
	FarIslandY = { 160, 340 }, -- height of each island's top: well above the plots, so they break the skyline
	FarIslandPillar = 3, -- pillar length as a multiple of the island's width
	FarIslandHaze = 0.3, -- islands are tinted this far toward the horizon colour, so they read as distant
	-- Motes: faint specks drifting around the local player (client only).
	Motes = { Rate = 18, Lifetime = { 6, 10 }, Size = { 0.12, 0.3 }, Speed = { 0.4, 1.4 }, Box = Vector3.new(90, 40, 90) },
	BandTweenSeconds = 2.5,
	PlayerLightRange = 26, -- a subtle light that follows the player, so the character reads against the void
	PlayerLightBrightness = 1, -- low: brighter washed the hub out under bloom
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
	BeamCoreWidth = 1.2, -- bright gold core
	BeamGlowWidth = 3, -- amber glow around it (a wider, fainter layer reads as a muddy brown slab, so there is none)
	BeamGlowTransparency = 0.5,
	BeamSparkleWidth = 5, -- scrolling star texture: light visibly streaming up
	BeamSparkleLength = 7, -- studs per texture repeat
	BeamSparkleSpeed = 1.6, -- texture repeats per second, upward
	BeamBrightness = 2, -- above 1 so the core blooms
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
	Chamfer = 1, -- width of the trim band on a tile's open edge (the kit rail is this wide); inset depth on slopes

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
	SpireCoreDrop = 60, -- the column reaches this far below the base tier's slab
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
	PillarWidth = 0.6, -- the pillar's top width, as a share of the pad's smaller side
	InsetHeight = 0.2, -- the coloured walkway layer on top of the body
	UndersideDepth = 0.7, -- the rough rock under a flat tile hangs this share of the tile's smaller side below it...
	UndersideSpread = 0.98, -- ...and is this share of the tile's footprint, so it tucks under the trim
	EdgeSnap = 0.05, -- two pieces closer than this (studs) at an edge, and at the same height, count as joined
	EdgeOverlap = 1, -- ...when they share at least this much of the edge
	RailMinLength = 1.5, -- open stretches of an edge shorter than this get no trim rail
	MaxPieces = 140, -- a plot never holds more tile pieces than this (part budget)
	Unlocks = { Beams = 2, Ramps = 3, Steps = 3, Bounce = 1, Rails = 15, Spires = 20 },
}

World.VFX = require(script.Parent.ConfigVFX)

return World
