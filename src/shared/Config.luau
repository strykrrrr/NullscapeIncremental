-- Config: central tuning values shared by server and client. The round rules follow docs/REWORK.md ("Core loop spec");
-- every number here is a starting value to tune in play-tests. World and art data live in ConfigWorld, character feel in
-- ConfigFeel; both are merged in at the bottom so call sites write `Config.X` for everything.

local Config = {}

-- ===== Saving =====
Config.DataVersion = 1
Config.DataStoreName = "PlayerData_rework1" -- new store for the rework: pre-rework saves are left untouched
Config.AutosaveInterval = 120 -- seconds between background saves
Config.SessionLockTimeout = 1800 -- seconds before a lock left by a crashed server is ignored
Config.LoadRetries = 5
Config.LoadRetryDelay = 2 -- seconds between lock attempts
Config.ShutdownSaveTimeout = 25 -- seconds BindToClose waits for saves

-- Save-format migrations. Migrations[n] upgrades data from version n to n + 1 in place.
Config.Migrations = {} :: { [number]: (data: { [string]: any }) -> () }

Config.Currencies = { "Gifts", "Gold", "Embers" }

-- ===== The round =====
Config.Round = {
	IntroSeconds = 3, -- 3-2-1 on the hub before gathering starts
	GiftsBase = 20, -- gifts placed on a plot = GiftsBase + GiftsPerDepth x Depth, at most GiftsMax
	GiftsPerDepth = 4,
	GiftsMax = 80,
	GiftSpacing = 6, -- studs between gifts along a walkway's centre line
	QuotaShare = 0.8, -- the collapse starts once this share of the placed gifts is collected
	ArrowShare = 0.6, -- past this share, an arrow points at the nearest gift
	CollapseSeconds = 25, -- every tile but the hub has fallen by then
	GoldenBase = 3, -- golden gifts at the collapse = GoldenBase + Depth / GoldenPerDepth, at most GoldenMax
	GoldenPerDepth = 5,
	GoldenMax = 8,
	GoldenBand = { 0.2, 0.6 }, -- golden gifts sit on tiles ranked this far along the collapse order (0 = falls first)
	BankDelay = 3, -- seconds the round summary stays up before the next plot builds
	FailDelay = 3, -- same, after a fall during the collapse
	RespawnSeconds = 1, -- a fall while gathering: back on the hub after this, nothing lost
	PlotWidthBase = 3, -- TileGen grid width; one step wider every PlotWidthEvery Depth, at most PlotWidthMax
	PlotWidthEvery = 4,
	PlotWidthMax = 9,
	VoidY = -60, -- relative to the plot origin: below this you have fallen
	SpawnClearance = 10, -- studs from the beacon axis where a respawn puts you (never inside its touch radius)
}

-- ===== Collecting =====
Config.Collect = {
	Radius = 6, -- studs from the root; Magnet adds to it
	Slack = 4, -- the server accepts up to Radius + Slack along the path it saw you take
	ConfirmWindow = 0.9, -- seconds the server keeps re-checking a touch it has not seen yet (its copy of you lags ~0.35 s)
	MaxPending = 32, -- unconfirmed touches held per player
	PredictTimeout = 1.5, -- a gift hidden on touch comes back if the server has not taken it by then
	TeleportLockout = 1, -- seconds without collecting after an unexplained jump in position (teleport exploits)
}

-- ===== Economy =====
Config.Economy = {
	GiftValuePerDepth = 1.15, -- each gift pays round(1.15^Depth x upgrades x Gold bonus), never below 1
	GoldPerGolden = 1, -- Gold per golden gift = GoldPerGolden + floor(Depth / GoldDepthStep)
	GoldDepthStep = 10,
	GoldBonusPerGold = 0.01, -- every Gold you own: +1% gift value
}

-- Gift upgrades: bought with Gifts between rounds (and on the hub). cost(L) = BaseCost x Scale^L (UpgradeMath).
-- Effect keys are read by EconomyMath.
Config.Upgrades = {
	{ Id = "GiftValue", Name = "Gift Value", Desc = "Every gift pays x1.25 per level", BaseCost = 15, Scale = 1.55, Softcap = 200 },
	{ Id = "Stride", Name = "Stride", Desc = "+4% top speed per level", BaseCost = 40, Scale = 1.9, Softcap = 200, MaxLevel = 15 },
	{
		Id = "Magnet",
		Name = "Magnet",
		Desc = "+0.5 studs pickup reach per level",
		BaseCost = 60,
		Scale = 2.1,
		Softcap = 200,
		MaxLevel = 10,
	},
}
Config.UpgradeEffects = {
	GiftValueMult = 1.25,
	StridePerLevel = 0.04,
	MagnetPerLevel = 0.5,
}
Config.UpgradesById = {} :: { [string]: any }
for _, def in Config.Upgrades do
	Config.UpgradesById[def.Id] = def
end

-- ===== Ignite (the one prestige layer) =====
-- Ignite resets Depth, Gifts and upgrades for Embers. Embers = floor((RunGifts / EmberDivisor) ^ EmberExponent);
-- each Ember gives +EmberBonus gift value, forever.
Config.Ignite = {
	MinDepth = 15,
	EmberDivisor = 1e4,
	EmberExponent = 0.5,
	EmberBonus = 0.1,
}

-- ===== Tiles =====
-- Only plain tiles and launcher pads in the rework; rarer tile types come back through docs/REWORK.md.
Config.TileTypes = {
	{ Id = "Plain", UnlockDepth = 1 },
	{ Id = "Bounce", UnlockDepth = 1 },
}

-- Tile warnings: a falling tile always telegraphs (shake, red flash, "!") for Lead seconds before it drops.
Config.TileWarning = {
	Lead = 1.5,
	MinSeconds = 0.6,
}

Config.Gifts = {
	BounceVelocity = 90, -- upward launch speed from a bounce pad (TileGeometry plans jumps with it)
}

-- Camera feel (CameraController). Shake uses "trauma" (0-1) that decays; the shake is trauma^2 x the maxima, so small
-- hits stay subtle and big moments really kick. Angles in degrees, times in seconds.
Config.Camera = {
	ShakeMaxAngle = 2.4, -- degrees of pitch / yaw at full trauma
	ShakeMaxRoll = 3,
	ShakeDecay = 1.6, -- trauma lost per second
	ShakeFrequency = 18, -- noise speed: higher is a tighter rattle
	ShakeMaxOffset = 0.35, -- studs the camera jolts sideways / up at full trauma (rotation alone reads as wobble)
	CollapseRumble = 0.3, -- trauma held the whole time the plot collapses: the ground is breaking
	-- Kicks: a damped spring on the camera's pitch. A landing dips the view and it springs back; a jump nods it up.
	Kick = { Stiffness = 170, Damping = 16, MaxDt = 1 / 30, Land = -180, Jump = 60, Golden = -90 }, -- deg/s impulses (Land peaks near 7 degrees)
	Trauma = {
		Pickup = 0.08,
		Golden = 0.35,
		Land = 0.3, -- at LandSpeed or faster; scaled below it (the kick carries most of a landing)
		CollapseStart = 0.75,
		TileDrop = 0.12, -- a tile falling near you
		Bank = 0.6,
		Fell = 0.5,
	},
	LandSpeed = 90, -- downward studs/s that count as a full-strength landing
	LandMinSpeed = 35, -- softer landings don't shake
	TiltMax = 6, -- degrees the camera rolls into a turn at full turn rate
	TiltTurnRate = 4, -- rad/s of heading change that counts as a full turn
	TiltSmoothing = 8,
	PickupFovPunch = 1.2, -- degrees added on each pickup (the FOV eases back)
	-- Framing (CameraMath.Framing): the camera shows you the move.
	Frame = {
		Distance = 11, -- studs behind the character at a walk
		Height = 2.6, -- pivot above the root
		Shoulder = 1.6, -- over the right shoulder
		Fov = 70,
		SpeedFrom = 14, -- from this speed...
		SpeedTo = 38, -- ...to this, the camera pulls back and widens
		SpeedDistance = 4,
		SpeedFov = 16,
		FlowStateAt = 0.95, -- flow meter share for flow state
		FlowStateFov = 5,
		Slide = { Distance = -3, Height = -1.4, Fov = 6 },
		WallRun = { Side = 4, Distance = 1.5, Tilt = 9 },
		WallClimb = { Distance = 2, Pitch = 12 },
		Skydive = { After = 0.55, Ramp = 0.6, Height = 9, Distance = 6, Pitch = -38, Fov = 8 },
	},
	-- Follow: how quickly each part of the framing catches up (1/s; higher is snappier).
	Follow = {
		Horizontal = 18, -- the pivot trails the character a touch
		Vertical = 9, -- softer vertically, so jumps and landings don't jerk the view
		Framing = 5, -- distance / side / height changes blend in
		Fov = 7,
		Tilt = 6,
		AutoYaw = 1.6, -- at speed, with no camera input for AutoYawDelay seconds, the view swings behind your run
		AutoYawDelay = 1.2,
		AutoYawSpeed = 18, -- ...only above this speed
	},
	Orbit = {
		MouseSensitivity = 0.0035, -- radians per pixel (times the player's Roblox mouse sensitivity)
		TouchSensitivity = 0.007,
		GamepadSpeed = 3.2, -- radians/s at full stick
		PitchMin = -70, -- degrees
		PitchMax = 50,
		ZoomMin = 6,
		ZoomMax = 22,
		ZoomStep = 1.5,
	},
	CollisionRadius = 0.6, -- the camera keeps this far from walls
	Blur = { Collapse = 14, Bank = 10, Fell = 18, Seconds = 0.45 }, -- full-screen blur pulse size, fading out
	DepthOfField = { FarIntensity = 0.35, FocusDistance = 30, InFocusRadius = 70, NearIntensity = 0 }, -- the void softens with distance
}

-- Sounds (SoundController). Licensed library or engine sounds only; swap ids here. Pickup pitch climbs while you chain
-- gifts (each within ChainWindow of the last), so a clean sweep sounds like a rising run.
Config.Sounds = {
	Pickup = { Id = "rbxasset://sounds/electronicpingshort.wav", Volume = 0.35, Pitch = 1, PitchStep = 0.04, PitchMax = 1.6 },
	ChainWindow = 1.2,
	Golden = { Id = "rbxasset://sounds/electronicpingshort.wav", Volume = 0.6, Pitch = 0.75 },
	CollapseStart = { Id = "rbxassetid://9118665419", Volume = 0.8, Pitch = 0.9 }, -- Pro Sound Effects: deep rock grind
	Bank = { Id = "rbxassetid://9047103106", Volume = 0.6, Pitch = 1 }, -- APM: short positive sting
	Fell = { Id = "rbxassetid://9126047550", Volume = 0.5, Pitch = 0.8 }, -- Pro Sound Effects: air whoosh
}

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
			TotalGifts = "0;0", -- ever
			RunGifts = "0;0", -- since the last Ignite (Embers are paid from this)
			Ignites = 0,
			Banked = 0,
		},
		Upgrades = {}, -- [upgradeId] = level
		Settings = {
			NumberFormat = "Suffix",
			ReduceEffects = false,
		},
	}
end

local ConfigWorld = require(script.Parent.ConfigWorld)
local ConfigFeel = require(script.Parent.ConfigFeel)
local ConfigRun = require(script.Parent.ConfigRun)
for _, part in { ConfigWorld, ConfigFeel, ConfigRun } do
	for key, value in part do
		Config[key] = value
	end
end

return Config
