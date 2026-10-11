-- ConfigFeel: tuning data for how the character feels, split out of Config so each file stays small: movement, Surge,
-- Slide, procedural poses, character clips, the stance MovementMath reads and pad contact. Config merges every key of this table into itself, so call sites keep writing
-- `Config.Movement`, `Config.Slide` and so on. Pure data: it requires nothing.

local Feel = {}

-- Movement tuning (design doc "Movement"). All starting values; keep every feel number here.
Feel.Movement = {
	-- Feel (docs/REWORK.md, "Signature feel"): momentum is the currency. You reach running speed fast, and top speed
	-- keeps climbing with your flow meter (moves you chain), up to x(1 + FlowSpeedBonus). Nothing stops you dead.
	MaxSpeed = 24, -- studs/s: running (sprinting) top speed at zero flow
	WalkSpeed = 12, -- studs/s: top speed when not holding sprint (Shift); sprint is free, no stamina
	FlowSpeedBonus = 0.6, -- a full flow meter raises top speed by 60% (38 studs/s)
	Accel = 120, -- studs/s^2 up to running speed (~0.2 s)
	FlowAccel = 18, -- studs/s^2 above running speed: speed past a run is earned, not instant
	OverspeedDecay = 12, -- studs/s^2: speed above your current top (from a slide, a roll, a launch) fades this slowly...
	OverspeedDecayAir = 1.5, -- ...and barely at all in the air (slide-hops keep their speed)
	OverspeedTurn = 5, -- radians/s you can steer while carrying that extra speed
	Friction = 4, -- decel = Friction * FrictionScale studs/s^2 when there is no input...
	FrictionScale = 22, -- ...88 studs/s^2: a run stops in ~0.27 s, with a short skid you can see
	SkidMinSpeed = 18, -- letting go of every direction while sprinting at least this fast skids to a stop...
	SkidDecel = 52, -- ...braking at this many studs/s^2 (~0.45 s from a full sprint) so the skid can be seen
	SkidEndSpeed = 2, -- ...until slower than this
	TurnPenalty = 0.08, -- fraction of speed lost on a 90 degree turn
	AirControl = 0.65,
	FaceTurnRate = 15, -- radians/s the body turns to face where it moves (on the ground)...
	FaceTurnRateAir = 7, -- ...and in the air
	IceFriction = 0.5,
	IceSpeed = 1.15,
	IceMomentum = 2,
	SpeedCheat = 1.5, -- the server treats speeds above this x the possible max as a teleport (no collecting for a moment)
}

-- Jumping: a quick rise, a brief hang at the top while the button is held, a heavier fall. Tap for a short hop (the
-- rise is cut when you let go), and a jump pressed just before landing still happens (buffer).
Feel.Jump = {
	Speed = 46, -- studs/s up: ~7 studs high
	Gravity = 150, -- studs/s^2 while rising
	FallMult = 1.7, -- falling is this much heavier: snappy, not floaty
	ApexHangSpeed = 8, -- while |vertical speed| is under this and jump is held...
	ApexHangMult = 0.6, -- ...gravity is this share (a moment of hang time at the top)
	CutMult = 0.45, -- letting go of jump while rising keeps only this share of the upward speed
	Buffer = 0.12, -- seconds a jump press is remembered before landing
	Coyote = 0.12, -- seconds after walking off an edge that a jump still works
	MaxFall = 220,
}

-- Parkour (docs/REWORK.md, "Moves"): walls block you and can be run along, low obstacles are vaulted, ledges are mantled,
-- and a hard landing needs a timed roll. Heights are measured from the feet. Rules in ParkourMath, probes in
-- MovementController.
Feel.Parkour = {
	BodyRadius = 1.1, -- studs from the body's centre line to a wall it touches
	ProbeHeights = { 1.4, 3, 4.6 }, -- wall probes, above the feet (steps up to 1 stud are walked over)
	Lookahead = 0.6, -- extra probe length past the body, so fast moves see a wall a frame early
	StepHeight = 1, -- obstacles up to this are walked over (CharacterController steps up 1 stud)
	WallRun = {
		MinSpeed = 14, -- horizontal studs/s needed to catch a wall
		MaxAngle = 55, -- degrees between your heading and the wall at most (a wall straight ahead is a mantle or a stop)
		Reach = 2.4, -- side probe length from the body's centre
		MaxSeconds = 1.4, -- longest run on one wall
		StartLift = 6, -- upward speed when you catch the wall (a little hop onto it)
		Gravity = 0.22, -- share of normal gravity while running the wall: you sink slowly
		SinkCap = -14, -- and never faster than this
		JumpUp = 52, -- jumping off: up...
		JumpOut = 24, -- ...and away from the wall
		Regrab = 0.35, -- seconds before you can catch the same wall again
	},
	Vault = {
		MinHeight = 1.2, -- obstacles from here (above the feet)...
		MaxHeight = 3.8, -- ...to here are vaulted at speed
		MinSpeed = 8,
		Seconds = 0.3, -- time to clear it; horizontal speed is kept
		Clear = 0.6, -- studs above the top the body passes
		MaxDepth = 6, -- thicker than this is a platform to mantle onto, not a vault
	},
	Mantle = {
		MaxHeight = 7, -- a ledge up to here above the feet can be grabbed (jumping or running at it)
		Seconds = 0.35, -- the pull-up
	},
	WallClimb = {
		MinSpeed = 12, -- running at a tall wall this fast (airborne, or jumping into it) runs you up it
		MaxAngle = 35, -- degrees between your heading and straight into the wall at most
		Speed = 34, -- studs/s up the wall
		Seconds = 0.5, -- longest climb before you slide off
		Regrab = 0.6,
	},
	WallFlip = {
		Up = 48, -- jumping off a wall you are climbing: up...
		Out = 26, -- ...and out, away from it
		Seconds = 0.55, -- the spin
	},
	Roll = {
		MinFall = 70, -- landing faster than this (studs/s down) needs a roll (a full jump lands at ~60: no roll needed)
		Window = 0.3, -- seconds before touchdown the slide key counts as a roll
		Seconds = 0.45,
		Boost = 3, -- studs/s added on a clean roll
	},
	Stumble = {
		Seconds = 0.4,
		SpeedMult = 0.35, -- a hard landing without a roll keeps only this share of your speed
	},
}

-- Surge: every gift you collect kicks your top speed up, and a chain of pickups stacks it. It fades in ~1.6 s, so
-- the best routes string gifts together without stopping. (Studs/s added on top of max speed.)
Feel.Surge = {
	PerGift = 5,
	Cap = 16,
	Seconds = 1.6,
}

-- Slide (hold C / Left Ctrl / B): the speed tool. Hit it while running near full speed and you burst to 1.3x top speed, then
-- carve (steer by turning your heading, not by braking) while the speed bleeds off slowly. Gifts grabbed mid-slide add
-- speed back, jumping out of a slide launches you higher and keeps the speed. The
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
	-- Landing: an impact crouch scaled by how fast you were falling, held one step, then a quick recovery.
	LandMinSpeed = 30, -- falling slower than this lands without a crouch...
	LandFullSpeed = 90, -- ...and this fast lands in the deepest crouch
	LandImpactSeconds = 0.09, -- deepest for about one 12 fps step...
	LandSeconds = 0.3, -- ...back to running by here
	LandDepth = 0.85, -- share of the full crouch at a full-speed landing
	-- Skydive: a long fall tips the whole body flat, arms and legs spread, with a slight flutter.
	SkydiveAfter = 0.45, -- seconds in the air before it starts...
	SkydiveMinFall = 35, -- ...and only while falling faster than this (studs/s)
	SkydiveRampSeconds = 0.3, -- tipping over takes this long
	SkydivePitchDeg = 65, -- the whole body tips forward this far
	SkydiveFlutterDeg = 4,
	WallRunTiltDeg = 28, -- the body tilts this far away from the wall it runs along
	LandHardSeconds = 0.8, -- a landing at full strength stays in the landing pose this long (a light one: LandSeconds)
}

-- Character clips: animations made in Blender (assets/anims/blender, uploaded with tools/anim + tools/art/upload.py).
-- PoseController plays them through ClipPlayer, picked by ClipMath; states without a clip (mantle, wall climb,
-- stumble, dead) keep the procedural poses in PoseMath, which are also the fallback if a clip cannot load.
Feel.Clips = {
	Ids = {
		Idle = "rbxassetid://118585108645446",
		Walk = "rbxassetid://122533608542289",
		Run = "rbxassetid://84902189238460",
		Jump = "rbxassetid://115913077676493",
		Fall = "rbxassetid://139381336825438",
		Land = "rbxassetid://103593178101896",
		Skydive = "rbxassetid://96326388247968",
		Roll = "rbxassetid://105246223827765",
		Slide = "rbxassetid://83963625920593",
		SlideIn = "rbxassetid://73344848229522",
		SlideOut = "rbxassetid://128223839742010",
		Skid = "rbxassetid://103505838521118",
		WallRunR = "rbxassetid://83900302846239",
		WallRunL = "rbxassetid://97060294438529",
		WallFlip = "rbxassetid://114968959968279",
		Vault = "rbxassetid://103168282430633",
	},
	FadeSeconds = 0.15, -- crossfade between clips...
	ImpactFadeSeconds = 0.05, -- ...but a landing or a roll hits at once
	WalkRunSpeed = 15, -- studs/s: below this the walk plays, above it the run (walking tops out at Movement.WalkSpeed)
	WalkRateSpeed = 11, -- studs/s at which the walk plays at its authored speed...
	RunRateSpeed = 24, -- ...and the run (running top speed); faster or slower scales the playback
	MinRate = 0.6, -- playback speed limits for walk and run, so the stride never crawls or blurs
	MaxRate = 1.6,
	JumpSeconds = 0.5, -- the jump clip plays out over this (the rise is ~0.3 s, plus the hang at the top)
	SlideInSeconds = 0.18, -- the drop into a slide, before the held slide loop
}

-- MovementMath reads friction / turn / Momentum multipliers from a stance; the rework has only the balanced one.
Feel.Stances = {
	Balanced = { Friction = 1, Turn = 1, Momentum = 1 },
}

-- Contact: positions the server keeps for touch checks (ContactMath), and launcher pads, which fire on the client the
-- frame any part of your footprint is on one (MovementController).
Feel.Contact = {
	LagWindow = 0.4, -- seconds of server-side positions a touch is checked against
	TeleportGap = 25, -- studs between two samples (0.1 s apart) that can only be a teleport: the trail starts over
	PadCooldown = 0.3, -- seconds before a pad can launch you again
	PadFootprint = 2, -- studs: a pad fires as soon as any of this square under you is on it, not just its centre
}

return Feel
