-- ConfigRun: tuning data for a run (docs/REWORK.md v2): the flow meter, the district generator and the boon pool.
-- Pure data, merged into Config by Config.luau. Read by FlowMath, DistrictGen and BoonMath (and later the run service).

local Run = {}

-- Flow: moving well fills the meter; the tier it reaches multiplies every Spark. Gains are meter points (0 to Max).
Run.Flow = {
	Max = 100,
	Gain = {
		Vault = 8,
		Mantle = 6,
		Roll = 12,
		WallJump = 10,
		WallClimb = 6,
		WallFlip = 12,
		Spark = 1.5,
	},
	GainPerSecond = {
		Sprint = 4, -- running near full speed builds flow too, but only up to SprintCap: the rest takes moves
		WallRun = 18,
		Slide = 6,
		Air = 5,
	},
	SprintCap = 40,
	ChainWindow = 1.5, -- a move within this many seconds of the last one is a chain...
	ChainBonus = 0.5, -- ...and gains this much extra (+50%)
	SlowSpeed = 6, -- below this horizontal speed the meter drains...
	SlowDrain = 25, -- ...this many points per second
	IdleDelay = 0.4, -- seconds of slowness before the drain starts
	Stumble = 30, -- points lost on a hard landing without a roll
	Fall = 1, -- share of the meter lost on falling into the void (all of it)
	-- Tiers: the meter's floor for each, and the Spark multiplier it gives. The last tier is Flow State.
	Tiers = {
		{ Min = 0, Mult = 1, Name = "Steady" },
		{ Min = 25, Mult = 2, Name = "Moving" },
		{ Min = 50, Mult = 3, Name = "Rushing" },
		{ Min = 75, Mult = 5, Name = "Soaring" },
		{ Min = 100, Mult = 8, Name = "Flow State" },
	},
}

-- District generator v1 (DistrictGen): a line of rooftops along +X, joined by links that each need a move. Studs.
-- Every limit here is checked against the movement numbers in tests (Config.Movement, Config.Parkour).
Run.District = {
	Roofs = { 9, 12 }, -- rooftops per district at depth tier 1...
	RoofsPerTier = 0.5, -- ...plus this many per tier...
	MaxRoofs = 16, -- ...up to this
	RoofWidth = { 16, 26 }, -- across the run
	RoofLength = { 30, 54 }, -- along the run
	Drift = 4, -- on a straight link the next roof's centre line shifts up to this far sideways
	TurnChance = 0.35, -- a Jump or Drop link may turn the route 90 degrees, off the side of the roof
	TurnInset = 3, -- studs back from a roof's far end where the turned route leaves it
	BuildingDepth = 160, -- buildings reach this far down into the fog
	-- Links between roofs: weight and shape. A Climb's ledge is the next roof's face (mantle onto it).
	Links = {
		Jump = { Weight = 4, Gap = { 4, 9 }, Rise = { -2, 1 } },
		WallRun = { Weight = 2, Gap = { 16, 26 }, Rise = { -1, 0 }, WallHeight = 14, WallOverlap = 6, WallThickness = 2 },
		Drop = { Weight = 2, Gap = { 2, 6 }, Rise = { -18, -8 } },
		Climb = { Weight = 2, Gap = { 0, 0.5 }, Rise = { 3, 6.5 } },
	},
	Vaults = { 0, 2 }, -- vault obstacles per roof
	VaultHeight = { 2.2, 3.4 },
	VaultThickness = 1.5,
	VaultClearance = 8, -- studs kept clear at each roof end and between vaults
	SparkSpacing = 5, -- along the main route
	SparkLift = 2.5, -- above the surface
}

-- Boons (docs/REWORK.md, "Boons"): one slot per move. A boon for a filled slot replaces it (or levels it up if it is the
-- same boon). Each level's numbers are listed; Text uses {value} for the current level's main number.
Run.BoonSlots = { "WallRun", "Vault", "Roll", "Slide", "Collect", "Wildcard" }
Run.BoonMaxLevel = 3
Run.BoonOffer = 3 -- boons offered per pick
Run.BoonRarity = { -- offer weights by rarity; an elite gate offers Rare or better only
	Common = 70,
	Rare = 25,
	Legendary = 5,
}
Run.Boons = {
	Tailwind = {
		Slot = "WallRun",
		Rarity = "Common",
		Name = "Tailwind",
		Text = "Wall runs last {value} s longer.",
		Value = { 0.4, 0.7, 1 },
	},
	SparkTrail = {
		Slot = "WallRun",
		Rarity = "Rare",
		Name = "Spark Trail",
		Text = "Wall runs pull in Sparks within {value} studs.",
		Value = { 6, 8, 10 },
	},
	Kickoff = { Slot = "WallRun", Rarity = "Common", Name = "Kickoff", Text = "Wall jumps add {value} speed.", Value = { 4, 6, 8 } },
	CleanHop = { Slot = "Vault", Rarity = "Common", Name = "Clean Hop", Text = "Vaults add {value} speed.", Value = { 4, 6, 8 } },
	ChainVault = {
		Slot = "Vault",
		Rarity = "Rare",
		Name = "Chain Vault",
		Text = "Chained vaults give {value}x flow.",
		Value = { 1.5, 2, 2.5 },
	},
	SoftLanding = {
		Slot = "Roll",
		Rarity = "Common",
		Name = "Soft Landing",
		Text = "The roll window is {value} s wider.",
		Value = { 0.15, 0.25, 0.35 },
	},
	MomentumRoll = { Slot = "Roll", Rarity = "Rare", Name = "Momentum Roll", Text = "Rolls add {value} speed.", Value = { 4, 6, 9 } },
	LongSlide = {
		Slot = "Slide",
		Rarity = "Common",
		Name = "Long Slide",
		Text = "Slides lose speed {value}% slower.",
		Value = { 30, 45, 60 },
	},
	Slipstream = {
		Slot = "Slide",
		Rarity = "Rare",
		Name = "Slipstream",
		Text = "Sparks grabbed mid-slide are worth {value}x.",
		Value = { 2, 2.5, 3 },
	},
	Magnet = {
		Slot = "Collect",
		Rarity = "Common",
		Name = "Magnet",
		Text = "Collect Sparks {value} studs further away.",
		Value = { 1.5, 2.5, 3.5 },
	},
	BrightSparks = {
		Slot = "Collect",
		Rarity = "Common",
		Name = "Bright Sparks",
		Text = "Sparks are worth {value}% more.",
		Value = { 25, 45, 70 },
	},
	Echo = { Slot = "Collect", Rarity = "Rare", Name = "Echo", Text = "Every 10th Spark is worth {value}x.", Value = { 5, 7, 10 } },
	SecondWind = {
		Slot = "Wildcard",
		Rarity = "Legendary",
		Name = "Second Wind",
		Text = "Falling keeps {value}% of your flow.",
		Value = { 50, 65, 80 },
	},
	Overdrive = {
		Slot = "Wildcard",
		Rarity = "Legendary",
		Name = "Overdrive",
		Text = "Flow State multiplies Sparks by {value} more.",
		Value = { 2, 3, 4 },
	},
}

return Run
