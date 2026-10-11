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
		Spark = 1.5,
	},
	GainPerSecond = {
		WallRun = 18,
		Slide = 6,
		Air = 5,
	},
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

return Run
