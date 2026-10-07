-- ConfigFeel: tuning data for how the character feels, split out of Config so each file stays small: movement, Surge,
-- Slide, procedural poses, death and stances. Config merges every key of this table into itself, so call sites keep writing
-- `Config.Movement`, `Config.Slide` and so on. Pure data: it requires nothing.

local Feel = {}

-- Movement tuning (design doc "Movement"). All starting values; keep every feel number here.
Feel.Movement = {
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
Feel.Surge = {
	PerGift = 5,
	Cap = 16,
	Seconds = 1.6,
}

-- Slide (hold Shift / C / B): the speed tool. Hit it while running near full speed and you burst to 1.3x top speed, then
-- carve (steer by turning your heading, not by braking) while the speed bleeds off slowly. Gifts grabbed mid-slide add
-- speed back, jumping out of a slide launches you higher and keeps the speed, and it fills Momentum 2.5x faster. The
-- price: you cannot stop or turn sharply, the speed fades, and there is a short cooldown before the next one.
Feel.Slide = {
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

-- Procedural animation (style guide "Animation language"): angles in degrees, times in seconds. The pose is evaluated in
-- 12 fps steps for the stepped look, and eased only for BlendSeconds when the state changes (run to slide and so on).
Feel.Pose = {
	StepsPerSecond = 12,
	BlendSeconds = 0.06, -- short: a new state shows on the frame it starts, this only takes the pop out
	WalkSpeed = 7, -- studs/s that count as a walk (below it the lean scales down to standing)
	LeanWalkDeg = 18, -- torso pitch forward at a walk...
	LeanRunDeg = 40, -- ...and at top speed; the head counter-pitches to keep the eyes level
	BreathDeg = 3, -- +/- torso breathing
	BreathWalkSeconds = 0.9, -- breathing cycle at a walk...
	BreathRunSeconds = 0.75, -- ...and at top speed
	ArmBackWalkDeg = 50, -- arms swept back and out
	ArmBackRunDeg = 80,
	ArmOutWalkDeg = 18,
	ArmOutRunDeg = 26,
	ArmSwayDeg = 4,
	LegSwayDeg = 8, -- legs stay close together: only a small mirrored sway
	KneeBendDeg = 8,
	TurnLeanDeg = 15, -- lean into a turn, at full turn rate
	MaxTurnRate = 5, -- rad/s of heading change that counts as a full turn
	IdleBreathDeg = 1.2,
	SlideCrouchSeconds = 0.04, -- one quick crouch frame...
	SlideSnapSeconds = 0.08, -- ...then snap into the slide pose by the next 12 fps step
	SlideLeanBackDeg = 25,
	SlideJitterDeg = 1.5, -- tiny jitter while holding the slide pose
	SlideExitCrouchSeconds = 0.15, -- pop up through a crouch...
	SlideExitSettleSeconds = 0.35, -- ...and settle into the run lean by here
	SlideExitExtraLeanDeg = 10,
}

-- Death: enemy KOs and falls cost TIME. You are out for a lockout that grows with deaths in a row, lose a slice of the
-- round's progress while gathering, and come back dazed. Saved progress is never touched.
Feel.Death = {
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
Feel.Stances = {
	Grip = { Friction = 2, Turn = 0.1 / 0.3, Momentum = 0.5 },
	Balanced = { Friction = 1, Turn = 1, Momentum = 1 },
	Slide = { Friction = 0.5, Turn = 0.45 / 0.3, Momentum = 1.5 },
}

-- Contact: touching a gift, a pad or an enemy acts on the frame you touch it. The client sees the touch first (its own
-- position is current) and acts or asks at once; the server checks the request against the path it saw you take over the
-- last LagWindow seconds, so lag never turns a real touch into a miss. See ContactMath.
Feel.Contact = {
	LagWindow = 0.4, -- seconds of server-side positions a touch is checked against
	TeleportGap = 25, -- studs between two samples (0.1 s apart) that can only be a teleport: the trail starts over
	PredictTimeout = 0.75, -- a round trip's allowance: a predicted hit's echo is swallowed this long; a gift hidden on touch
	-- comes back after this plus PendingWindow if the server has not taken it
	-- Gift claims (GiftClaims). A request that is only too far is held and re-checked every frame for PendingWindow
	-- seconds (the server's copy of your position may still be catching up), then refused. Keep these small: they are
	-- the only slack between "your path came near the gift" and "you get it".
	PendingWindow = 0.35, -- seconds a too-far claim is re-checked before it is refused
	ReachMargin = 1.5, -- studs added to the server's collect reach (on top of Config.Balance.CollectSlack)
	StateGrace = 0.3, -- sliding / airborne count if they were true this recently (client and server see them at different times)
	-- Held claims per player at once (more are refused). A slide through a dense field touches dozens of gifts before the
	-- server's copy of you arrives, so this is high; each held claim is still checked against your real path.
	MaxPendingClaims = 200,
	EnemyCooldown = 1.5, -- seconds before the same enemy can hit you again
	ShieldGrace = 1, -- seconds you cannot be hit after a shield absorbs a hit
	EnemyHitboxScale = 0.85, -- enemy hitboxes are a little smaller than their art, so near misses stay misses
	EnemyHeight = 6, -- an enemy only hits you this close in height
	EnemyLagSlack = 3, -- extra studs the server allows on a reported enemy touch (the enemy moved since you saw it)
	PadCooldown = 0.3, -- seconds before a pad can launch you again
	PadFootprint = 2, -- studs: a pad fires as soon as any of this square under you is on it (the body's width), not just its centre
}

-- Camera feel (CameraFeelController): a subtle idle wobble that fades as you move, a roll into sideways motion with a light
-- bob at speed, and blur that ramps in when you go fast. Degrees, studs/s, seconds. Off with the CameraMotion setting
-- or Reduce Effects.
Feel.CameraFeel = {
	IdleDeg = 0.35, -- idle wobble amplitude
	IdleFreq = 0.9, -- radians/s of the idle wobble
	IdleFadeSpeed = 6, -- the wobble is gone by this speed
	RollDeg = 2.2, -- roll at full sideways speed
	RollSpeed = 24, -- sideways speed that gives the full roll
	BobDeg = 0.4, -- pitch bob at full speed
	BobFreq = 9,
	SwayFullSpeed = 30, -- the bob is at full strength from this speed
	Smoothing = 6, -- ease rate toward the targets (per second)
	BlurStartSpeed = 28, -- blur starts above base top speed...
	BlurFullSpeed = 42, -- ...and is full by a surged slide
	BlurMax = 6, -- BlurEffect.Size at full blur
}

return Feel
