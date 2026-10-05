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

Config.Currencies = { "Gifts", "Gold", "Embers", "Shards", "Tokens" }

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
	-- The design doc does not give a starting cap per tile; placeholder until Phase 2 tuning.
	StartGiftsPerTile = 3,
	CollapseBase = 15, -- collapse length = 15 s + 0.1 s per Depth, max 25 s
	CollapsePerDepth = 0.1,
	CollapseMax = 25,
	GoldenBase = 5, -- golden gifts per collapse = 5 + Depth / 5, max 40
	GoldenPerDepthDivisor = 5,
	GoldenMax = 40,
	CollectRadius = 6, -- studs; server accepts a collect within radius + CollectSlack
	CollectSlack = 4,
	RespawnDelay = 2, -- seconds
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
	MaxSpeed = 20, -- studs/s
	Accel = 60, -- studs/s^2
	Friction = 8, -- decel = Friction * FrictionScale studs/s^2 when there is no input
	FrictionScale = 4, -- placeholder conversion; tune for feel
	TurnPenalty = 0.3, -- fraction of speed lost on a 90 degree turn
	AirControl = 0.3,
	IceFriction = 0.15, -- friction multiplier on ice
	IceSpeed = 1.25,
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

-- Stances unlock at Depth 8: friction / turn penalty / Momentum gain multipliers.
Config.Stances = {
	Grip = { Friction = 2, Turn = 0.1 / 0.3, Momentum = 0.5 },
	Balanced = { Friction = 1, Turn = 1, Momentum = 1 },
	Slide = { Friction = 0.5, Turn = 0.45 / 0.3, Momentum = 1.5 },
}

Config.TileGen = {
	TileSize = 16, -- studs
	EmptyChance = 0.15, -- chance a non-spawn, non-beacon tile is void
	PlainShareAtDepth1 = 1,
	PlainShareFloor = 0.4, -- plain tiles fall to ~40% of rolls...
	PlainFloorDepth = 20, -- ...by this Depth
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
		},
		GiftUpgrades = {}, -- [upgradeId] = level
		Items = {}, -- [itemId] = stacks
		Trees = { Embers = {}, Shards = {} }, -- [nodeId] = level
		Classes = { Owned = { Runner = true, Vaulter = true }, Equipped = "Runner", Mastery = {} },
		Badges = {},
		Settings = { NumberFormat = "Suffix", ReduceEffects = false, AutoBank = false },
		LastOnline = 0,
	}
end

return Config
