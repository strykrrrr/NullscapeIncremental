-- Config: central tuning values shared by server and client.

local Config = {}

Config.DataVersion = 1
Config.DataStoreName = "PlayerData_v1"
Config.AutosaveInterval = 120 -- seconds between background saves
Config.SessionLockTimeout = 1800 -- seconds before a lock left by a crashed server is ignored
Config.LoadRetries = 5
Config.LoadRetryDelay = 2 -- seconds between lock attempts
Config.ShutdownSaveTimeout = 25 -- seconds BindToClose waits for saves

-- Save-format migrations. Migrations[n] upgrades data from version n to n + 1 in place.
-- Bump DataVersion and add an entry whenever a saved field changes shape.
Config.Migrations = {} :: { [number]: (data: { [string]: any }) -> () }

Config.Currencies = { "Gifts", "Gold", "Embers", "Shards", "Tokens", "Null" }

-- Balance numbers from the design doc ("Balance numbers and difficulty walls"). All are starting
-- values to tune in playtests.
Config.Balance = {
	GiftValueBase = 1,
	GiftValuePerDepth = 1.08, -- gift value x 1.08^Depth
	QuotaBase = 10,
	QuotaPerDepth = 1.15, -- round quota = 10 x 1.15^Depth
	QuotaCap = 300,
	SpawnIntervalStart = 1.5, -- seconds
	SpawnIntervalMin = 0.1,
	StartPlotWidth = 3,
	MaxPlotWidth = 9,
	CollapseBase = 15, -- collapse length = 15 s + 0.1 s per Depth, max 25 s
	CollapsePerDepth = 0.1,
	CollapseMax = 25,
	GoldenBase = 5, -- golden gifts per collapse = 5 + Depth / 5, max 40
	GoldenPerDepthDivisor = 5,
	GoldenMax = 40,
	CollectRadius = 6, -- studs; server accepts a collect within radius + CollectSlack
	CollectSlack = 4,
	RespawnDelay = 2, -- seconds (legacy; see Config.Death)
	BankDelay = 3.5, -- seconds the round summary stays up before the next plot builds
	StartGifts = 5, -- gifts already on the plot when a round begins (Bigger Piles adds more; never above the round quota)
	BiggerPilesGifts = 2, -- extra gifts waiting at round start per Bigger Piles level
	GoldenMultiplier = 25, -- golden gift value = normal gift value x 25
}

-- Tile types for the first launch set (Shrine/Cursed arrive with altars and curses).
-- UnlockDepth, GiftMult and the effects come from the design doc's tile table.
Config.TileTypes = {
	{ Id = "Plain", UnlockDepth = 1, GiftMult = 1 },
	{ Id = "Bounce", UnlockDepth = 3, GiftMult = 1 }, -- +1 gift on a high ledge
	{ Id = "Rich", UnlockDepth = 5, GiftMult = 2 },
	{ Id = "Brittle", UnlockDepth = 8, GiftMult = 3 }, -- drops 3 s after being stepped on
	{ Id = "Ice", UnlockDepth = 12, GiftMult = 1, SpawnRateMult = 1.5 },
	{ Id = "Gilded", UnlockDepth = 15, GiftMult = 1, GoldenChanceMult = 3 },
}

-- Movement tuning (design doc "Movement"). All starting values; keep every feel number here.
Config.Movement = {
	-- Feel: SNAPPY by default (you stop and turn when you mean to), and speed is something you EARN:
	-- gifts give a Surge, sliding gives carry. See SurgeMath and MovementMath.SlideStep.
	MaxSpeed = 20, -- studs/s
	Accel = 140, -- studs/s^2 (reaches full speed in ~0.15 s)
	Friction = 8, -- decel = Friction * FrictionScale studs/s^2 when there is no input
	FrictionScale = 22, -- 176 studs/s^2: you stop in ~0.12 s unless you are sliding
	TurnPenalty = 0.12, -- fraction of speed lost on a 90 degree turn
	AirControl = 0.55,
	IceFriction = 0.5, -- ice is a modest glide lane now, not the default feel
	IceSpeed = 1.15,
	IceMomentum = 2,
	MomentumThreshold = 0.7, -- fraction of max speed needed to fill
	MomentumFill = 25, -- per second
	MomentumDrain = 60, -- per second
	MomentumMax = 2, -- gift value multiplier at 100 Momentum (Ember/Shard nodes raise it)
	SpeedCheat = 1.5, -- server flags speeds above this x the possible max
	ComboWindow = 2, -- seconds between pickups
	ComboStep = 0.02,
	ComboCap = 3, -- value multiplier cap (combo 100)
}

-- Surge: every gift you collect kicks your top speed up, and a chain of pickups stacks it. It fades in ~1.6 s, so
-- the best routes string gifts together without stopping. (Studs/s added on top of max speed.)
Config.Surge = {
	PerGift = 5,
	Cap = 16,
	Seconds = 1.6,
}

-- Slide (hold Shift / C / B): the speed tool. Hit it while running near full speed and you burst to 1.3x top speed, then
-- carve (steer by turning your heading, not by braking) while the speed bleeds off slowly. Gifts grabbed mid-slide add
-- speed back, jumping out of a slide launches you higher and keeps the speed, and it fills Momentum 2.5x faster. The
-- price: you cannot stop or turn sharply, the speed fades, and there is a short cooldown before the next one.
Config.Slide = {
	StartFraction = 0.7, -- you must already be moving at this share of top speed to start
	EndSpeed = 8, -- the slide ends when it decays below this
	BoostMult = 1.3, -- on start your speed jumps to at least this x top speed
	Boost = 4, -- ...or +4 studs/s, whichever is higher
	Decay = 3.5, -- studs/s lost per second while sliding
	TurnRate = 2.4, -- radians/s you can swing your heading (carving)
	BrakeDecay = 14, -- extra loss while steering hard against your heading
	PickupBoost = 2.5, -- studs/s gained for each gift collected mid-slide
	CapMult = 1.6, -- slide speed never exceeds this x top speed
	Cooldown = 1.0, -- seconds before you can slide again
	JumpBoost = 1.2, -- jumping out of a slide is this much higher
	MomentumMult = 2.5, -- Momentum fill while sliding
	CollectBonus = 4, -- studs of extra collect reach while sliding
	StandHeight = 2.2, -- crouched root height (normal is 3)
}

-- Death: enemy KOs and falls cost TIME. You are out for a lockout that grows with deaths in a row, lose a slice of the
-- round's progress while gathering, and come back dazed. Saved progress is never touched.
Config.Death = {
	BaseSeconds = 3,
	PerStreak = 1, -- extra seconds for each death in a row
	MaxSeconds = 8,
	StreakResetSeconds = 30, -- a quiet half-minute clears the streak
	QuotaLoss = 0.15, -- share of this round's collected gifts you drop (gathering only)
	DazeSeconds = 4,
	DazeSpeed = 0.6, -- speed multiplier while dazed
	RespawnInvuln = 1.5,
	StaggerSeconds = 0.6, -- light hits (Wisp, Sentry) stagger you briefly
	MomentumKeptOnHit = 0.5,
}

-- Stances unlock at Depth 8: friction / turn penalty / Momentum gain multipliers.
Config.Stances = {
	Grip = { Friction = 2, Turn = 0.1 / 0.3, Momentum = 0.5 },
	Balanced = { Friction = 1, Turn = 1, Momentum = 1 },
	Slide = { Friction = 0.5, Turn = 0.45 / 0.3, Momentum = 1.5 },
}

-- Tile warnings: a breaking tile always telegraphs. Collapse and curse breaks warn for Lead seconds before they fall
-- (never less than MinSeconds); brittle tiles warn for their whole 3 s fuse.
Config.TileWarning = {
	Lead = 1.5,
	MinSeconds = 0.6,
	HollowFraction = 0.5, -- a tile the Hollow is rotting starts flashing once this much of its rot time has passed
}

-- The void around the plots: faint floating debris for depth, and how fast fog follows the Depth band.
Config.Environment = {
	DebrisCount = 48,
	DebrisSeed = 7,
	DebrisSafeRadius = 600, -- plots sit on a ring of Config.TileGen.PlotRingRadius: inside this radius debris stays below them
	DebrisOuterRadius = 1100,
	DebrisBelowY = -40, -- top of the debris layer under the plots
	DebrisMinY = -240,
	DebrisMaxY = 260,
	DebrisMinSize = 10,
	DebrisMaxSize = 70,
	BandTweenSeconds = 2.5,
}

-- The beacon waits hidden inside the spawn hub. When the quota fills the collapse starts and it rises with a light
-- column; touching it (after the rise) banks the round.
Config.Beacon = {
	RiseSeconds = 2.5, -- also how long after the collapse starts before touching it banks
	TouchRadius = 5, -- studs from the pillar axis
	PillarWidth = 4,
	PillarHeight = 12,
	ColumnWidth = 3,
	ColumnHeight = 320, -- tall enough to be seen from anywhere on the largest plot
	ColumnTransparency = 0.55,
	LightRange = 60,
	LightBrightness = 3,
}

-- Vertical plots (a later-layer feature): each Rupture adds a tier. Tiers are bands of rows at increasing heights; the last
-- row of each lower band is a strip of Lift pads that throw you up onto the next band.
Config.Vertical = {
	MaxTiers = 3,
	TierHeight = 22, -- studs between tiers
	PadVelocity = 105, -- Lift pad launch speed (reaches ~28 studs)
	MinWidth = 5, -- smaller plots stay flat
}

Config.TileGen = {
	-- Tile type odds (see TileGen.TypeWeights)
	PlainShareAtDepth1 = 1,
	PlainShareFloor = 0.4, -- plain tiles fall to ~40% of rolls...
	PlainFloorDepth = 20, -- ...by this Depth

	-- The spawn hub: a raised square in the middle of the plot (the beacon rises here). Warden fights use a big flat one.
	HubSize = 26,
	HubTop = 2,
	ArenaSize = 90,

	-- Islands: a plus-shaped tile is a centre pad with 2-4 arms. Plot Size (grid width 3-9) sets how many islands there are.
	IslandsPerWidth = 1.5,
	PadWide = 28,
	PadNarrow = 20,
	ArmsMin = 2,
	ArmsMax = 4,
	ArmMin = 14,
	ArmMax = 36,
	ArmWide = 14,
	ArmNarrow = 7,

	-- Placement: islands sit a jumpable gap apart, facing each other, and never closer than Clearance to anything else.
	GapMin = 5,
	GapMax = 7.5, -- a plain jump (JumpRise) must clear this plus half a stud (see TileGen.JumpReach)
	Clearance = 4,
	MinOverlap = 6, -- facing edges overlap by at least this much, so the jump is a straight run
	MaxExtent = 150, -- nothing reaches further than this from the hub
	PlotRingRadius = 420, -- plots sit on a ring this far from the lobby centre, so neighbouring plots never touch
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
	LauncherSize = 8,
	LauncherMin = 4, -- a tile too small for a launcher this big cannot host a link that needs one
	LauncherSlack = 3, -- the launcher is this much smaller than the tile (inset plus slack)
	ShapeRetries = 4, -- fresh island shapes tried for one slot when a link cannot be made
	ReachMargin = 0.85, -- validation assumes you only cover this share of the ideal jump distance

	-- Slopes (arms): ramps and steps unlock at Config.TileGen.Unlocks.Ramps.
	SlopeChance = 0.35,
	SlopeMinLength = 18,
	SlopeRiseMin = 3,
	SlopeRiseMax = 5,
	StepRiser = 0.8, -- steps rise at most this much each (the controller can step up 1 stud)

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
	Thickness = 2, -- every tile is a 2 stud slab (all server maths uses this)
	PillarDepth = 120, -- how far the tapered pillar under each pad reaches
	MaxPieces = 140, -- a plot never holds more tile pieces than this (part budget)
	Unlocks = { Beams = 2, Ramps = 3, Steps = 3, Bounce = 3, Mines = 5, Ice = 12, Rails = 15, Spires = 20 },
}

-- One line shown the first time a feature can appear on your plot (keyed by the Depth it unlocks at).
Config.UnlockMessages = {
	{ Depth = 2, Text = "New: beams - narrow walkways across the gaps." },
	{ Depth = 3, Text = "New: ramps, steps and bounce pads." },
	{ Depth = 5, Text = "New: mines can now join your plot." },
	{ Depth = 12, Text = "New: ice lanes - slide fast, turn slow." },
	{ Depth = 15, Text = "New: rails - fast, narrow bridges." },
	{ Depth = 20, Text = "New: spires - climb the towers for gifts on top." },
}

-- Gift upgrades (Gifts, infinite levels). cost(L) = Base * Scale^L, accelerating past Softcap
-- (see UpgradeMath). Effect is applied in EconomyMath. MaxLevel is nil for infinite upgrades.
-- Softcap is not specified in the doc; 200 is a placeholder for tuning.
Config.GiftUpgrades = {
	{ Id = "WrappingPaper", Name = "Wrapping Paper", Currency = "Gifts", BaseCost = 10, Scale = 1.15, Softcap = 200 },
	{ Id = "RibbonPress", Name = "Ribbon Press", Currency = "Gifts", BaseCost = 250, Scale = 3, Softcap = 200 },
	-- -5% per level reaches the 0.1 s floor at level 53.
	{ Id = "QuickSpawn", Name = "Quick Spawn", Currency = "Gifts", BaseCost = 50, Scale = 1.4, Softcap = 200, MaxLevel = 53 },
	{ Id = "BiggerPiles", Name = "Bigger Piles", Currency = "Gifts", BaseCost = 500, Scale = 4, Softcap = 200 },
	{ Id = "BetterOdds", Name = "Better Odds", Currency = "Gifts", BaseCost = 5000, Scale = 6, Softcap = 200 },
	{ Id = "PlotSize", Name = "Plot Size", Currency = "Gifts", BaseCost = 1e4, Scale = 100, Softcap = 200, MaxLevel = 6 },
}

-- Item upgrades (Gold, capped stacks). Effects/max stacks/unlock Depth come from the design doc;
-- BaseCost and Scale are PLACEHOLDERS (the doc gives no Gold prices) - tune with the simulator.
-- Effect keys are read by ItemMath.
Config.Items = {
	{ Id = "StrideBand", Name = "Stride Band", Currency = "Gold", BaseCost = 50, Scale = 2.5, MaxLevel = 3, UnlockDepth = 3 },
	{ Id = "MerchantSeal", Name = "Merchant Seal", Currency = "Gold", BaseCost = 60, Scale = 3, MaxLevel = 4, UnlockDepth = 3 },
	{ Id = "WageSlip", Name = "Wage Slip", Currency = "Gold", BaseCost = 80, Scale = 3, MaxLevel = 5, UnlockDepth = 3 },
	{ Id = "GiftCompass", Name = "Gift Compass", Currency = "Gold", BaseCost = 150, Scale = 1, MaxLevel = 1, UnlockDepth = 5 },
	{ Id = "SpringBoots", Name = "Spring Boots", Currency = "Gold", BaseCost = 200, Scale = 1, MaxLevel = 1, UnlockDepth = 5 },
	{ Id = "Lodestone", Name = "Lodestone", Currency = "Gold", BaseCost = 300, Scale = 2.5, MaxLevel = 5, UnlockDepth = 8 },
	{ Id = "FeatherCloak", Name = "Feather Cloak", Currency = "Gold", BaseCost = 400, Scale = 1, MaxLevel = 1, UnlockDepth = 8 },
	{ Id = "HuntersLens", Name = "Hunter's Lens", Currency = "Gold", BaseCost = 400, Scale = 1, MaxLevel = 1, UnlockDepth = 8 },
	{ Id = "WardCharm", Name = "Ward Charm", Currency = "Gold", BaseCost = 2000, Scale = 4, MaxLevel = 3, UnlockDepth = 15 },
	{ Id = "MomentumGem", Name = "Momentum Gem", Currency = "Gold", BaseCost = 2500, Scale = 1, MaxLevel = 1, UnlockDepth = 15 },
	{ Id = "ChainIdol", Name = "Chain Idol", Currency = "Gold", BaseCost = 8000, Scale = 1, MaxLevel = 1, UnlockDepth = 20 },
	{ Id = "VoidAnchor", Name = "Void Anchor", Currency = "Gold", BaseCost = 20000, Scale = 1, MaxLevel = 1, UnlockDepth = 25 },
}
Config.ItemsById = {} :: { [string]: any }
for _, def in Config.Items do
	Config.ItemsById[def.Id] = def
end

-- Classes. Unlock: nil = free, { Embers = n }, { Ascend = n } or { Badge = id }.
-- Passives/abilities follow the design doc; numeric ability tuning is in the Ability tables.
Config.Classes = {
	Runner = { Passive = { SpeedMult = 1.15 }, Ability = { Kind = "Sprint", Cooldown = 6, Duration = 2, SpeedMult = 2, Momentum = 20 } },
	Vaulter = { Passive = { MineImmuneWhileDashing = true }, Ability = { Kind = "Dash", Cooldown = 4, Distance = 25 } },
	Kite = { Unlock = { Embers = 50 }, Passive = { AirborneRadiusMult = 2 }, Ability = { Kind = "Glide", Stamina = 3, Cooldown = 0 } },
	Hookshot = { Unlock = { Embers = 200 }, Passive = { HookPull = true }, Ability = { Kind = "Grapple", Cooldown = 3, Range = 60 } },
	Phantom = {
		Unlock = { Embers = 1000 },
		Passive = { GhostShield = true },
		Ability = { Kind = "Ghost", Cooldown = 12, Duration = 6, Tether = 40 },
	},
	Hoarder = { Unlock = { Ascend = 1 }, Passive = { GoldMult = 3, SpeedMult = 0.8 } },
	Exile = { Unlock = { Badge = "Exile" }, Passive = { AllMult = 10, NoItemsExceptSpeed = true } },
}
Config.ClassOrder = { "Runner", "Vaulter", "Kite", "Hookshot", "Phantom", "Hoarder", "Exile" }

-- Mastery: XP per level is a PLACEHOLDER (the doc only gives rewards). x1.05 per level on that class,
-- +0.5% global gift value per level across all classes; milestones upgrade the ability.
Config.Mastery = {
	XpBase = 100,
	XpScale = 1.35,
	ClassMult = 1.05,
	GlobalPerLevel = 0.005,
	Milestones = { 10, 25, 50, 100 },
	CooldownPerMilestone = 0.85, -- placeholder: each milestone cuts the ability cooldown by 15%
}

-- Enemies are hazards, not combat. Unlock depth/behaviour/on-hit from the design doc; the tuning
-- numbers (radius, durations) are placeholders. Hit kinds: Combo, Knockback, Respawn (see EnemyLogic.Hit).
Config.Enemies = {
	Wisp = { UnlockDepth = 4, Hit = "Combo", Speed = 6, Radius = 3, Color = "SignalRed" },
	Mine = { UnlockDepth = 5, Hit = "Knockback", Radius = 4, ArmTime = 1, Color = "Amber" },
	Hopper = { UnlockDepth = 10, Hit = "Knockback", Radius = 6, Telegraph = 0.8, Act = 0.4, Cooldown = 1.2, Color = "EmberCore" },
	Echo = { UnlockDepth = 20, Hit = "Respawn", Radius = 3, Delay = 4, Speed = 14, Color = "HexPlum" },
	-- Teleports in front of you after a warning cue; stop or turn on the cue. Placeholder timings.
	Blinker = { UnlockDepth = 30, Hit = "Respawn", Radius = 4, Telegraph = 1, Act = 0.3, Cooldown = 3, Lead = 12, Color = "FrostTeal" },
	-- Stands on a tile edge and fires slow bolts; break line of sight.
	Sentry = {
		UnlockDepth = 40,
		Hit = "Combo",
		Radius = 2,
		Telegraph = 1,
		Act = 0.2,
		Cooldown = 2.5,
		Range = 70,
		BoltSpeed = 28,
		Color = "SignalRed",
	},
	-- Tiles it touches rot and fall; clear its area first.
	Warden = { UnlockDepth = math.huge, Hit = "Respawn", Radius = 9, Color = "SignalRed" }, -- boss attacks; never offered
	Hollow = { UnlockDepth = 50, Hit = "Tiles", Radius = 8, Speed = 3, RotDelay = 1.5, Color = "EnemyInk" },
}
Config.EnemyOrder = { "Wisp", "Mine", "Hopper", "Echo", "Blinker", "Sentry", "Hollow" }

-- Warden boss round every 100 Depth: survive 60 s while it attacks in patterns. Failing gives no Depth;
-- each failed attempt lowers its attack speed 10% (up to -50%) until beaten. Timings are placeholders.
Config.Warden = {
	EveryDepth = 100,
	SurviveSeconds = 60,
	PityPerFail = 0.1,
	PityMax = 0.5,
	AttackInterval = 2.5, -- seconds between attacks at full speed
	Telegraph = 1.2,
	Radius = 9,
}

-- Rarer gift variants (design doc "Gift variants"). Odds beyond Prism's 1-in-5,000 are placeholders.
Config.GiftVariants = {
	Prism = { ValueMult = 100, Chance = 1 / 5000 }, -- unlocked by the Prism Sight Shard node
	Void = { PowSeconds = 30, Pow = 1.01, Chance = 1 / 2000 }, -- unlocked by the Void Gifts Shard node
	Cracked = { ValueMult = 5, BreakSeconds = 4, Chance = 0.15 }, -- under the Shattered Wrapping curse (chance is a placeholder)
}
Config.EnemyScaling = { SpeedPerDepth = 0.01, SpeedMax = 1, DepthPerExtra = 15, MaxCount = 6, SurvivorPerType = 1.1 }
Config.EnemyOfferEvery = 10 -- Depth between enemy offers (first at the Wisp's unlock depth)

-- Curses: opt-in modifiers. Names are this game's own. Reward: { Gifts = x } / { Gold = x } / { All = x }.
-- Downside effects are implemented by the service named in Effect (see CurseService/PlotService).
Config.Curses = {
	HeavyAir = { Name = "Heavy Air", Weight = 1, Reward = { Gifts = 1.5 }, Desc = "Lower gravity, harder to land" },
	ShatteredWrapping = { Name = "Shattered Wrapping", Weight = 2, Reward = { Gifts = 2 }, Desc = "Gifts break after 4 s" },
	QuickRot = { Name = "Quick Rot", Weight = 2, Reward = { Gold = 1.75 }, Desc = "Collapse is 40% faster" },
	Encore = { Name = "Encore", Weight = 2, Reward = { Gold = 1.25 }, Desc = "Beacon needs 40% of golden gifts; slower collapse" },
	Minefield = { Name = "Minefield", Weight = 3, Reward = { Gifts = 2 }, Desc = "Mines on 20% of tiles" },
	LiarsCounter = { Name = "Liar's Counter", Weight = 1, Reward = { All = 1.5 }, Desc = "Quota bar shows random numbers" },
	FalseBeacons = { Name = "False Beacons", Weight = 3, Reward = { Gold = 2 }, Desc = "Two fake beacons stun you" },
	HungryVoid = { Name = "Hungry Void", Weight = 3, Reward = { Gifts = 2.5 }, Desc = "Enemies spawn 50% more often" },
}
Config.CurseOrder = { "HeavyAir", "ShatteredWrapping", "QuickRot", "Encore", "Minefield", "LiarsCounter", "FalseBeacons", "HungryVoid" }
-- Greater Curses: offered every 25 Depth, three brutal options, Weight 10 for x10 to a currency.
-- The first two examples are from the design doc; the third is this game's own.
Config.GreaterCurses = {
	CrumblingGround = {
		Name = "Crumbling Ground",
		Weight = 10,
		Reward = { Gifts = 10 },
		Desc = "Tiles fall during gathering too",
		Greater = true,
	},
	GlassSoul = { Name = "Glass Soul", Weight = 10, Reward = { Gold = 10 }, Desc = "One hit kills, shields disabled", Greater = true },
	StarvedVoid = { Name = "Starved Void", Weight = 10, Reward = { Gifts = 10 }, Desc = "Gifts spawn 60% slower", Greater = true },
}
Config.GreaterOrder = { "CrumblingGround", "GlassSoul", "StarvedVoid" }
for id, def in Config.GreaterCurses do
	Config.Curses[id] = def -- shared lookup so Weight and rewards flow through CurseMath
end
Config.GreaterOfferEvery = 25
Config.GreaterSkipGoldenGifts = 50 -- skipping a Greater Curse costs this many golden gifts' worth of Gold (placeholder)

Config.CurseOfferEvery = 5 -- Depth between curse offers
Config.CurseBonusBase = 1.1 -- permanent bonus = 1.1 ^ highest total Weight ever reached
Config.CurseSkipsFree = true

-- Ember tree (Ignite layer; resets on Ascend). Costs/effects/requirements from the design doc.
-- Effect keys are read by PrestigeMath.TreeEffects.
Config.EmberTree = {
	{ Id = "WarmStart", Name = "Warm Start", Cost = 1, Effect = { StartDepth = 5 } },
	{ Id = "Kindling", Name = "Kindling", Cost = 1, Effect = { GiftMult = 2 } },
	{ Id = "SpriteSpark", Name = "Sprite Spark", Cost = 3, Requires = "Kindling", Effect = { Sprites = 1 } },
	{ Id = "AutoBank", Name = "Auto-Bank", Cost = 5, Requires = "SpriteSpark", Effect = { AutoBank = true } },
	{ Id = "AutoBuyI", Name = "Auto-Buy I", Cost = 10, Requires = "WarmStart", Effect = { AutoBuy = true } },
	{ Id = "GoldenTouch", Name = "Golden Touch", Cost = 15, Requires = "Kindling", Effect = { GoldenChanceMult = 2 } },
	{ Id = "Keepsake", Name = "Keepsake", Cost = 25, Requires = "AutoBuyI", Effect = { KeepItemStacks = 1 } },
	{ Id = "ComboCap", Name = "Combo Cap", Cost = 40, Requires = "GoldenTouch", Effect = { ComboCap = 5 } },
	{ Id = "DeepStart", Name = "Deep Start", Cost = 100, Requires = "WarmStart", Effect = { StartDepth = 15 } },
	{ Id = "LongNap", Name = "Long Nap", Cost = 150, Requires = "AutoBank", Effect = { OfflineHours = 12 } },
	{ Id = "Swarm", Name = "Swarm", Cost = 300, Requires = "SpriteSpark", Effect = { Sprites = 3 } },
	{ Id = "EmberEcho", Name = "Ember Echo", Cost = 1000, Requires = "Kindling", Effect = { EmberEcho = 0.3 } },
}
-- Repeatable node: Blaze costs 10 x 3^n and gives Gifts x1.5 per level, requires Ember Echo.
Config.Blaze = { Id = "Blaze", Name = "Blaze", BaseCost = 10, Scale = 3, GiftMultPerLevel = 1.5, Requires = "EmberEcho" }
Config.EmberTreeById = {} :: { [string]: any }
for _, node in Config.EmberTree do
	Config.EmberTreeById[node.Id] = node
end

-- Void Shard tree (Ascend layer; resets on Rupture). Costs/effects from the design doc.
Config.ShardTree = {
	{ Id = "Remembrance", Name = "Remembrance", Cost = 1, Effect = { KeepEmberTree = true } },
	{ Id = "SafeCollapse", Name = "Safe Collapse", Cost = 2, Effect = { SafeCollapse = true } },
	{ Id = "PrismSight", Name = "Prism Sight", Cost = 3, Effect = { PrismGifts = true } },
	{ Id = "Trialbound", Name = "Trialbound", Cost = 5, Effect = { Trials = true } },
	{ Id = "VoidGifts", Name = "Void Gifts", Cost = 10, Effect = { VoidGifts = true } },
	{ Id = "Power1", Name = "Power I", Cost = 20, Effect = { Pow = 1.01 } },
	{ Id = "Power2", Name = "Power II", Cost = 200, Requires = "Power1", Effect = { Pow = 1.02 } },
	{ Id = "Power3", Name = "Power III", Cost = 2000, Requires = "Power2", Effect = { Pow = 1.03 } },
	{ Id = "AutoIgnite", Name = "Auto-Ignite", Cost = 50, Effect = { AutoIgnite = true } },
	{ Id = "SpriteLord", Name = "Sprite Lord", Cost = 100, Effect = { SpriteValue = 1.0 } },
}
Config.ShardTreeById = {} :: { [string]: any }
for _, node in Config.ShardTree do
	Config.ShardTreeById[node.Id] = node
end
-- Repeatable: Fracture costs 5 x 4^n and gives gift gain ^(1 + 0.005 n).
Config.Fracture = { Id = "Fracture", Name = "Fracture", BaseCost = 5, Scale = 4, PowPerLevel = 0.005 }

Config.Prestige = {
	NullLogOffset = 4, -- Null = floor(log10(log10(total Gifts)) - 4)
	NullShardPow = 0.1, -- Shard gain ^ (1 + 0.1 * Null)
	ShardLogDivisor = 300, -- Shards = floor((log10(total Gifts) / 300) ^ 3)
	ShardExponent = 3,
	ShardEffectPerLog = 0.02, -- gift gain ^ (1 + 0.02 * log10(1 + Shards))
	AutoIgniteAt = 0, -- default Ember threshold for Auto-Ignite until the player picks one
	EmberDivisor = 1e10, -- Embers = floor((total Gifts / 1e10) ^ 0.25)
	EmberExponent = 0.25,
	EmberEffectExponent = 0.75, -- Gifts x (1 + Embers) ^ 0.75
	StartDepth = 1,
}

Config.Sprites = {
	ValueMult = 0.5, -- sprites collect at gift value x 0.5
	Speed = 14, -- studs/s
	CollectRange = 3,
	RatePerSprite = 0.5, -- gifts per second one sprite averages (used for offline rate)
}

Config.Offline = {
	Fraction = 0.25, -- pay 25% of the saved idle rate
	BaseHours = 8,
	MinSeconds = 60,
	GamepassHours = 24,
}

-- Golden gift sources. Rare spawn base chance is from the doc (0.5%); the per-Ignite bonus is a placeholder.
Config.Gifts = {
	RareGoldenChance = 0.005, -- only while an Altar of Passage is open: golden gifts otherwise appear only once the beacon opens
	MaxLooseGolden = 3, -- golden gifts waiting on the plot at once (so standing idle never stockpiles them)
	MaxRushGolden = 8,
	IgniteGoldenBonus = 0.1, -- each Ignite raises golden chance by 10% of base (permanent)
	GildedCollapseWeight = 3, -- gilded tiles are 3x as likely to hold golden gifts during a collapse
	BrittleDropDelay = 3, -- seconds after a step before a brittle tile falls
	BounceVelocity = 70, -- upward launch speed from a bounce pad
}

-- Launch badges (design doc "Badges and milestones"). Token rewards for tier badges are placeholders
-- where the doc says only "Tokens". Check = predicate name evaluated by BadgeLogic.
Config.Badges = {
	{ Id = "FirstLight", Name = "First Light", Tokens = 10 },
	{ Id = "Greedy", Name = "Greedy", Tokens = 25 },
	{ Id = "Deep25", Name = "Into the Deep: 25", Tokens = 25 },
	{ Id = "Deep50", Name = "Into the Deep: 50", Tokens = 50 },
	{ Id = "Deep100", Name = "Into the Deep: 100", Tokens = 100 },
	{ Id = "Deep250", Name = "Into the Deep: 250", Tokens = 250 },
	{ Id = "Kindled", Name = "Kindled", Tokens = 25 },
	{ Id = "Cursed10", Name = "Cursed Soul: 10", Tokens = 25 },
	{ Id = "Cursed25", Name = "Cursed Soul: 25", Tokens = 50 },
	{ Id = "Cursed50", Name = "Cursed Soul: 50", Tokens = 100 },
	{ Id = "PerfectRun", Name = "Perfect Run", Tokens = 0 }, -- title
	{ Id = "Lifesaver", Name = "Lifesaver", Tokens = 0 }, -- party trail
	{ Id = "Collector100", Name = "Collector: 1e100", Tokens = 50 },
	{ Id = "Collector1e3", Name = "Collector: e1e3", Tokens = 100 },
	{ Id = "Collector1e6", Name = "Collector: e1e6", Tokens = 250 },
	{ Id = "MasterOfOne", Name = "Master of One", Tokens = 0 }, -- class skin
	{ Id = "Exile", Name = "Exile", Tokens = 0 }, -- unlocks the Exile class
}

Config.Events = {
	RushPeriod = 900, -- Golden Rush every 15 min
	RushLength = 60,
	RushSpawnInterval = 0.5, -- seconds between golden gifts during a rush
	GoalBase = 5000, -- community goal 1 target (placeholder), then x GoalScale per goal
	GoalScale = 2.5,
	GoalBoostSeconds = 600, -- everyone online gets x2 for 10 minutes
	GoalBoostMult = 2,
}

-- 7-day daily reward calendar (placeholder amounts; doc says "Tokens, temporary boosts").
Config.Daily = {
	Rewards = { 10, 15, 20, 25, 30, 40, 75 }, -- Tokens
	QuestsPerDay = 3,
}

-- Passes/products. Ids are 0 until the real ones exist; 0 means "not for sale".
Config.Passes = {
	DoubleGifts = { Id = 0, Mult = 2 },
	AutoCollect = { Id = 0, Radius = 10 },
	VIP = { Id = 0 },
	ExtraOffline = { Id = 0 },
}

-- Trials (unlocked by the Void Shard node "Trialbound"): a fixed set of curses, reach the target Depth, earn a permanent
-- reward. A Trial is a sandbox run: your real progress is snapshotted and restored whether you win or abandon.
-- Ten at launch of the layer; reward kinds from the design doc: +1 item stack cap, an extra curse option, gift gain ^1.02.
-- Curse sets and targets are this game's own tuning.
Config.Trials = {
	{ Id = "Trial1", Name = "First Shadow", Curses = { "HeavyAir" }, Target = 8, Reward = { Kind = "ItemCap", Value = 1 } },
	{
		Id = "Trial2",
		Name = "Brittle Hands",
		Curses = { "ShatteredWrapping", "LiarsCounter" },
		Target = 10,
		Reward = { Kind = "CurseOption", Value = 1 },
	},
	{ Id = "Trial3", Name = "Quick Rot", Curses = { "QuickRot", "HeavyAir" }, Target = 12, Reward = { Kind = "GiftPow", Value = 1.02 } },
	{ Id = "Trial4", Name = "Minefield", Curses = { "Minefield" }, Target = 14, Reward = { Kind = "ItemCap", Value = 1 } },
	{ Id = "Trial5", Name = "False Hope", Curses = { "FalseBeacons", "Encore" }, Target = 16, Reward = { Kind = "GiftPow", Value = 1.02 } },
	{
		Id = "Trial6",
		Name = "Hungry Dark",
		Curses = { "HungryVoid", "ShatteredWrapping" },
		Target = 18,
		Reward = { Kind = "CurseOption", Value = 1 },
	},
	{ Id = "Trial7", Name = "Glass Walk", Curses = { "GlassSoul" }, Target = 20, Reward = { Kind = "GiftPow", Value = 1.02 } },
	{
		Id = "Trial8",
		Name = "Ground Gives Way",
		Curses = { "CrumblingGround", "HeavyAir" },
		Target = 24,
		Reward = { Kind = "ItemCap", Value = 1 },
	},
	{
		Id = "Trial9",
		Name = "Starved",
		Curses = { "StarvedVoid", "Minefield", "HungryVoid" },
		Target = 28,
		Reward = { Kind = "GiftPow", Value = 1.02 },
	},
	{
		Id = "Trial10",
		Name = "The Whole Nightmare",
		Curses = { "GlassSoul", "CrumblingGround", "Minefield", "FalseBeacons" },
		Target = 32,
		Reward = { Kind = "GiftPow", Value = 1.03 },
	},
}
-- Weekly Trial: a rotating curse set (the same for everyone that week), no target: see how deep you can go. Your score is
-- the deepest Depth you clear; the best scores go on a server-wide weekly leaderboard.
Config.WeeklyTrial = {
	SecondsPerWeek = 604800,
	CurseCount = 3,
	TokensPerDepth = 2, -- Tokens for each Depth cleared when the run ends
	BoardSize = 10,
}
Config.TrialsById = {} :: { [string]: any }
for _, trial in Config.Trials do
	Config.TrialsById[trial.Id] = trial
end

Config.Party = {
	MaxMembers = 4,
	BonusPerExtra = 0.25, -- x1.25 for 2, x1.75 for 4 (1 + 0.25 per extra member)
	QuotaPerExtra = 1.6,
	GoldenPerExtra = 0.5,
	DepthWindow = 10, -- guests only gain Depth if the host is within this many of their own
}

-- Altars (shrine tiles): one per round at most, 25% chance from Depth 10. Costs are placeholders where the
-- doc says "Gold (scales)" / "Gold (large)".
Config.Altars = {
	Fortune = { Name = "Altar of Fortune", Desc = "Free: a random boon or bane for this round" },
	Greed = { Name = "Altar of Greed", Desc = "10% of your Gold: x3 golden gifts this collapse, enemies twice as fast" },
	Passage = {
		Name = "Altar of Passage",
		Desc = "Gold: golden gifts start appearing among the gifts this round (until then they only appear once the beacon opens)",
	},
	Ward = { Name = "Altar of Ward", Desc = "Gold: one shield that blocks a hit or a fall" },
	Cleansing = { Name = "Altar of Cleansing", Desc = "Gold: remove one active curse" },
	Mirror = { Name = "Mirror Shrine", Desc = "Free: repeat the last altar you used" },
}
Config.AltarOrder = { "Fortune", "Greed", "Passage", "Ward", "Cleansing", "Mirror" }
Config.AltarRules = {
	MinDepth = 10,
	Chance = 0.25,
	GreedGoldFraction = 0.1,
	PassageGoldenGifts = 10, -- placeholder cost: this many golden gifts of Gold
	PassageChanceMult = 10, -- with the passage open, golden gifts are this x the rare-golden chance among normal spawns
	WardGoldenGifts = 5, -- placeholder: Ward costs this many golden gifts' worth of Gold, scaling with Depth
	CleansingGoldenGifts = 40, -- placeholder ("Gold (large)")
	FortuneOutcomes = { "DoubleGold", "ExtraEnemy", "FreeShield" },
}

Config.GiftUpgradesById = {} :: { [string]: any }
for _, def in Config.GiftUpgrades do
	Config.GiftUpgradesById[def.Id] = def
end

-- Fresh data for a new player. BigNum values are stored as "mantissa;exponent" strings.
function Config.NewData()
	local currencies = {}
	for _, name in Config.Currencies do
		currencies[name] = "0;0"
	end
	return {
		Version = Config.DataVersion,
		Currencies = currencies,
		Stats = {
			Depth = 1,
			HighestDepth = 1,
			TotalGifts = "0;0",
			HighestCurseWeight = 0,
			Ignites = 0,
			Banked = 0, -- rounds banked, ever
			WardenFails = 0, -- failed attempts at the current Warden (pity lowers its attack speed)
			CollapseStreak = 0, -- consecutive collapses banked without falling
			BestCollapseStreak = 0,
			PerfectCollapse = false, -- banked a collapse with every golden gift collected
			Revives = 0,
			Ascensions = 0,
			RupturePeakLog = 0, -- highest log10(total Gifts) since the last Rupture
			Ruptures = 0,
			AscendPeakLog = 0, -- highest log10(total Gifts) reached since the last Ascend
			IdleRate = "0;0", -- Gifts per second while away (sprites + auto-bank), saved on leave
		},
		GiftUpgrades = {}, -- [upgradeId] = level
		Items = {}, -- [itemId] = stacks
		Trees = { Embers = {}, Shards = {} }, -- [nodeId] = level
		Classes = { Owned = { Runner = true, Vaulter = true }, Equipped = "Runner", Mastery = {} }, -- Mastery[class] = { Level, Xp }
		Enemies = { Active = {}, NextOfferDepth = 5 }, -- first offer at 5: Wisp + Mine are both unlocked, so it is a real pick of two
		Curses = { Active = {}, NextOfferDepth = 5, NextGreaterDepth = 25, LastAltar = "" },
		Badges = {},
		Tutorial = {}, -- [stepId] = true once shown/completed
		Trials = { Done = {}, Active = nil, WeeklyBest = { Week = 0, Score = 0 } }, -- Done[trialId] = true; Active = { Id, Snapshot } while a Trial is running
		Daily = { LastClaimDay = 0, Streak = 0, QuestDay = 0, Quests = {} },
		Settings = {
			NumberFormat = "Suffix",
			ReduceEffects = false,
			AutoBank = false,
			AutoBuy = false,
			Stance = "Balanced",
			AutoIgniteAt = 0,
		},
		OfflinePending = "0;0", -- unclaimed offline Gifts
		OfflineSeconds = 0,
		LastOnline = 0,
	}
end

return Config
