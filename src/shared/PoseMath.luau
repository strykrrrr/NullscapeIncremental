-- PoseMath: procedural animation for the R15 rig. Roblox's own animations are off (we move the body ourselves), so we compute
-- target joint angles from how the character is moving. Pure maths, so poses are unit-tested. Angles are radians { x, y, z }
-- applied as CFrame.Angles(x, y, z) to Motor6D.Transform. All tuning lives in Config.Pose.
--
-- Style (docs/style-guide.md, "Animation language"): strong key poses, torso lean carries speed, legs glide instead of stepping.
--   * Walk and run are ONE pose blended by speed: torso pitch 18 to 40 degrees, the head counter-pitches to keep the eyes
--     level, arms swept back and out 50 to 80 degrees, legs close together with a small mirrored sway, breathing +/- 3 degrees.
--   * Slide is timed: a quick crouch, a snap into the slide pose (torso back 25 degrees, lead leg out, rear leg tucked, one arm
--     forward, one trailing), a hold with tiny jitter, and on cancel a pop-up through a crouch that settles into the walk lean.
--   * Turns lean the body up to 15 degrees. The controller samples this in 12 fps steps and blends only between states.
--   * Landing: an impact crouch scaled by the fall speed, deepest for one step, then a quick recovery into the run.
--   * Skydive: after a long, fast fall the whole body (Root joint) tips flat, arms and legs spread, with a flutter.
--   * Parkour moves (MovementController.Snapshot.Move) override the rest: wall run (body tilted off the wall, fast steps),
--     vault (side tuck, one hand down), mantle (reach, then pull and step up), roll (a tucked forward roll in 12 fps
--     steps) and stumble (pitched forward, arms out, recovering into the run).
--
-- Conventions (the rig faces -Z): +X on a hip, shoulder or elbow swings that limb FORWARD; a knee flexes with -X; the waist
-- leans forward with -X and the neck cancels it with +X; on shoulders +Z sends the right arm out (and -Z the left); +Z at the
-- waist leans the body to its left, -Z to its right.

local Config = require(script.Parent.Config)

local PoseMath = {}

export type Angles = { number }
export type Pose = { [string]: Angles }
export type Input = {
	Speed: number, -- horizontal studs/s
	Top: number, -- this player's normal top speed
	Phase: number, -- stride phase (radians), advanced by PoseMath.Advance
	BreathPhase: number, -- breathing phase (radians), advanced by PoseMath.AdvanceBreath
	Time: number, -- os.clock(), for the idle breath
	Frame: number, -- count of 12 fps pose steps, so jitter alternates deterministically
	Grounded: boolean,
	VY: number, -- vertical speed
	Sliding: boolean,
	SlideTime: number?, -- seconds since the slide began (set while Sliding)
	SlideExit: number?, -- seconds since a slide ended (set for the settle window after it)
	Turn: number, -- -1..1: how hard you are turning (positive = left)
	Dead: boolean,
	AirTime: number?, -- seconds since leaving the ground (set while airborne)
	LandTime: number?, -- seconds since touching down (set for the landing window)
	LandStrength: number?, -- 0..1: how hard that landing was
	Move: string?, -- parkour move in progress ("None", "WallRun", "Vault", "Mantle", "Roll", "Stumble")
	MoveTime: number?, -- seconds since it began
	MoveLength: number?, -- seconds it lasts, for moves sized to the world (a vault); 0 or nil otherwise
	Skidding: boolean?, -- braking to a stop from a sprint
	WallSide: number?, -- 1: the wall is on the right, -1: on the left
}

PoseMath.Joints = {
	"Root", -- the whole body (LowerTorso on the root): only the skydive moves it
	"Waist",
	"Neck",
	"RightShoulder",
	"LeftShoulder",
	"RightElbow",
	"LeftElbow",
	"RightHip",
	"LeftHip",
	"RightKnee",
	"LeftKnee",
}

local cfg = Config.Pose
local rad = math.rad

-- Radians of stride per stud travelled.
local STRIDE_PER_STUD = 0.9

function PoseMath.Advance(phase: number, speed: number, dt: number): number
	return (phase + speed * dt * STRIDE_PER_STUD) % (2 * math.pi)
end

-- How far between a walk (0) and top speed (1) this speed is.
local function runFraction(speed: number, top: number): number
	return math.clamp((speed - cfg.WalkSpeed) / math.max(1, top - cfg.WalkSpeed), 0, 1)
end

-- The breathing cycle gets quicker as you speed up (0.9 s at a walk, 0.75 s at top speed).
function PoseMath.AdvanceBreath(phase: number, speed: number, top: number, dt: number): number
	local seconds = cfg.BreathWalkSeconds + (cfg.BreathRunSeconds - cfg.BreathWalkSeconds) * runFraction(speed, top)
	return (phase + dt / seconds * 2 * math.pi) % (2 * math.pi)
end

local function a(x: number?, y: number?, z: number?): Angles
	return { x or 0, y or 0, z or 0 }
end

local function neutral(): Pose
	local pose: Pose = {}
	for _, name in PoseMath.Joints do
		pose[name] = a()
	end
	return pose
end

-- Linear blend of two poses (alpha 0 = from, 1 = to). Returns a new pose.
function PoseMath.Blend(from: Pose, to: Pose, alpha: number): Pose
	local out = {}
	for _, name in PoseMath.Joints do
		local f, t = from[name], to[name]
		out[name] = { f[1] + (t[1] - f[1]) * alpha, f[2] + (t[2] - f[2]) * alpha, f[3] + (t[3] - f[3]) * alpha }
	end
	return out
end

-- ===== Poses =====

-- Walk and run, one pose: lean and arm sweep grow with speed, legs barely move.
local function locomotion(input: Input): Pose
	local pose = neutral()
	local t = runFraction(input.Speed, input.Top)
	local lean = if input.Speed < cfg.WalkSpeed
		then rad(cfg.LeanWalkDeg) * math.max(0, input.Speed) / cfg.WalkSpeed
		else rad(cfg.LeanWalkDeg + (cfg.LeanRunDeg - cfg.LeanWalkDeg) * t)
	local breath = rad(cfg.BreathDeg) * math.sin(input.BreathPhase)
	local pitch = lean + breath
	pose.Waist = a(-pitch, 0, rad(cfg.TurnLeanDeg) * math.clamp(input.Turn, -1, 1))
	pose.Neck = a(pitch) -- the head counter-pitches to keep the eyes level

	local back = rad(cfg.ArmBackWalkDeg + (cfg.ArmBackRunDeg - cfg.ArmBackWalkDeg) * t)
	local out = rad(cfg.ArmOutWalkDeg + (cfg.ArmOutRunDeg - cfg.ArmOutWalkDeg) * t)
	local sway = rad(cfg.ArmSwayDeg) * math.sin(input.Phase)
	pose.RightShoulder = a(-back + sway, 0, out)
	pose.LeftShoulder = a(-back - sway, 0, -out)
	pose.RightElbow = a(0.3)
	pose.LeftElbow = a(0.3)

	local legs = rad(cfg.LegSwayDeg) * math.sin(input.Phase)
	local bend = rad(cfg.KneeBendDeg)
	pose.RightHip = a(legs)
	pose.LeftHip = a(-legs)
	pose.RightKnee = a(-(bend + math.max(0, legs) * 0.7))
	pose.LeftKnee = a(-(bend + math.max(0, -legs) * 0.7))
	return pose
end

local function idle(input: Input): Pose
	local pose = neutral()
	local breath = math.sin(input.Time * 2) * rad(cfg.IdleBreathDeg)
	pose.Waist = a(breath, 0, 0)
	pose.RightShoulder = a(0, 0, 0.12 + breath)
	pose.LeftShoulder = a(0, 0, -0.12 - breath)
	return pose
end

-- Down low: knees deep, torso forward, arms back and low.
local function crouch(): Pose
	local pose = neutral()
	pose.Waist = a(-0.55)
	pose.Neck = a(0.4)
	pose.RightHip = a(1.0)
	pose.LeftHip = a(1.0)
	pose.RightKnee = a(-1.5)
	pose.LeftKnee = a(-1.5)
	pose.RightShoulder = a(-0.4, 0, 0.45)
	pose.LeftShoulder = a(-0.4, 0, -0.45)
	pose.RightElbow = a(0.4)
	pose.LeftElbow = a(0.4)
	return pose
end

-- Surfing: torso leaned back, lead leg out, rear leg tucked, one arm forward and one trailing.
local function slideHold(input: Input): Pose
	local pose = neutral()
	local jitter = rad(cfg.SlideJitterDeg) * (if input.Frame % 2 == 0 then 1 else -1)
	pose.Waist = a(rad(cfg.SlideLeanBackDeg) + jitter, 0, rad(cfg.TurnLeanDeg) * math.clamp(input.Turn, -1, 1))
	pose.Neck = a(-rad(cfg.SlideLeanBackDeg) * 0.6)
	pose.RightHip = a(1.45)
	pose.RightKnee = a(-0.15)
	pose.LeftHip = a(0.5)
	pose.LeftKnee = a(-1.6)
	pose.RightShoulder = a(1.4, 0, 0.35 + jitter)
	pose.LeftShoulder = a(-1.2, 0, -0.55 - jitter)
	pose.RightElbow = a(0.2 + jitter)
	pose.LeftElbow = a(0.5 - jitter)
	return pose
end

-- The slide's timeline, in steps: crouch, a half-way snap, then the hold.
local function slidePose(input: Input): Pose
	local t = input.SlideTime or math.huge
	if t < cfg.SlideCrouchSeconds then
		return crouch()
	elseif t < cfg.SlideSnapSeconds then
		return PoseMath.Blend(crouch(), slideHold(input), 0.5)
	end
	return slideHold(input)
end

-- Cancelling a slide: pop up through a crouch (three steps), then settle into the walk lean with a little extra forward lean.
local function slideExitPose(input: Input, moving: Pose): Pose
	local t = input.SlideExit or math.huge
	local pop = cfg.SlideExitCrouchSeconds
	if t < pop / 3 then
		return crouch()
	elseif t < pop * 2 / 3 then
		return PoseMath.Blend(crouch(), moving, 0.4)
	elseif t < pop then
		return PoseMath.Blend(crouch(), moving, 0.8)
	end
	local settle = math.clamp((t - pop) / (cfg.SlideExitSettleSeconds - pop), 0, 1)
	local extra = rad(cfg.SlideExitExtraLeanDeg) * (1 - settle)
	moving.Waist[1] -= extra
	moving.Neck[1] += extra
	return moving
end

local function airPose(input: Input): Pose
	local pose = neutral()
	if input.VY > 2 then
		-- Rising: knees up, arms thrown forward and up.
		pose.RightHip = a(0.7)
		pose.LeftHip = a(-0.2)
		pose.RightKnee = a(-1.0)
		pose.LeftKnee = a(-0.4)
		pose.RightShoulder = a(2.2, 0, 0.15)
		pose.LeftShoulder = a(2.2, 0, -0.15)
		pose.RightElbow = a(0.3)
		pose.LeftElbow = a(0.3)
		pose.Waist = a(-0.1)
	else
		-- Falling: arms out wide, legs loose.
		pose.RightHip = a(0.3)
		pose.LeftHip = a(-0.3)
		pose.RightKnee = a(-0.4)
		pose.LeftKnee = a(-0.4)
		pose.RightShoulder = a(0.2, 0, 1.3)
		pose.LeftShoulder = a(0.2, 0, -1.3)
		pose.RightElbow = a(0.2)
		pose.LeftElbow = a(0.2)
	end
	return pose
end

-- 0..1: how hard a landing was, from the downward speed just before touching down.
function PoseMath.LandStrength(fallSpeed: number): number
	return math.clamp((fallSpeed - cfg.LandMinSpeed) / (cfg.LandFullSpeed - cfg.LandMinSpeed), 0, 1)
end

-- How long a landing of this strength stays in the landing state: LandSeconds for a light one, up to LandHardSeconds.
function PoseMath.LandSeconds(strength: number): number
	return cfg.LandSeconds + (cfg.LandHardSeconds - cfg.LandSeconds) * math.clamp(strength, 0, 1)
end

-- Touching down: deepest crouch for the impact step, then back to the moving pose by LandSeconds.
local function landPose(input: Input, moving: Pose): Pose
	local t = input.LandTime or math.huge
	local depth = cfg.LandDepth * (input.LandStrength or 0)
	if t >= cfg.LandImpactSeconds then
		depth *= 1 - math.clamp((t - cfg.LandImpactSeconds) / (cfg.LandSeconds - cfg.LandImpactSeconds), 0, 1)
	end
	return PoseMath.Blend(moving, crouch(), depth)
end

-- Long fall: the body tips flat over SkydiveRampSeconds, arms and legs spread wide, knees and elbows soft, a flutter
-- alternating each 12 fps step. The head lifts to look ahead.
local function skydivePose(input: Input): Pose
	local pose = neutral()
	local ramp = math.clamp(((input.AirTime or 0) - cfg.SkydiveAfter) / cfg.SkydiveRampSeconds, 0, 1)
	local tip = rad(cfg.SkydivePitchDeg) * ramp
	local flutter = rad(cfg.SkydiveFlutterDeg) * (if input.Frame % 2 == 0 then 1 else -1)
	pose.Root = a(-tip)
	pose.Neck = a(tip * 0.7)
	pose.Waist = a(0.1 * ramp)
	pose.RightShoulder = a(0.35, 0, 1.35 + flutter)
	pose.LeftShoulder = a(0.35, 0, -1.35 - flutter)
	pose.RightElbow = a(0.6)
	pose.LeftElbow = a(0.6)
	pose.RightHip = a(-0.15, 0, 0.35 - flutter)
	pose.LeftHip = a(-0.15, 0, -0.35 + flutter)
	pose.RightKnee = a(-0.7)
	pose.LeftKnee = a(-0.5)
	return PoseMath.Blend(airPose(input), pose, ramp)
end

-- ===== Parkour moves =====

local pk = Config.Parkour

-- Running along a wall: the whole body tilts away from it, legs take quick full strides (alternating each step), the arm
-- away from the wall swings out for balance.
local function wallRunPose(input: Input): Pose
	local pose = neutral()
	local side = input.WallSide or 1
	local stride = if input.Frame % 2 == 0 then 1 else -1
	pose.Root = a(-0.25, 0, rad(cfg.WallRunTiltDeg) * side) -- +Z leans the body to its left, away from a right-hand wall
	pose.Neck = a(0.2, 0, -rad(cfg.WallRunTiltDeg) * side * 0.6)
	pose.RightHip = a(0.9 * stride)
	pose.LeftHip = a(-0.9 * stride)
	pose.RightKnee = a(-(0.4 + math.max(0, stride) * 1.2))
	pose.LeftKnee = a(-(0.4 + math.max(0, -stride) * 1.2))
	pose.RightShoulder = a(-0.9 * stride, 0, if side < 0 then 1.3 else 0.3)
	pose.LeftShoulder = a(0.9 * stride, 0, if side > 0 then -1.3 else -0.3)
	pose.RightElbow = a(0.6)
	pose.LeftElbow = a(0.6)
	return pose
end

-- Speed vault: the body turns sideways over the obstacle, legs tucked together, the leading hand planted.
local function vaultPose(input: Input): Pose
	local pose = neutral()
	local length = if (input.MoveLength or 0) > 0 then input.MoveLength :: number else pk.Vault.Seconds
	local t = math.clamp((input.MoveTime or 0) / length, 0, 1)
	local tuck = math.sin(t * math.pi) -- in, then out again as you clear it
	pose.Root = a(-0.2, 0, -0.5 * tuck)
	pose.Waist = a(-0.3)
	pose.RightHip = a(1.3 * tuck, 0, 0.3 * tuck)
	pose.LeftHip = a(1.1 * tuck, 0, 0.1 * tuck)
	pose.RightKnee = a(-1.5 * tuck)
	pose.LeftKnee = a(-1.7 * tuck)
	pose.RightShoulder = a(0.4, 0, 0.1) -- hand down on the obstacle
	pose.LeftShoulder = a(0.3, 0, -1.2) -- free arm out
	pose.RightElbow = a(0.1)
	pose.LeftElbow = a(0.5)
	return pose
end

-- Mantle: reach up to the ledge, then push down on it and bring a knee up onto it.
local function mantlePose(input: Input): Pose
	local pose = neutral()
	local t = math.clamp((input.MoveTime or 0) / pk.Mantle.Seconds, 0, 1)
	if t < 0.45 then
		pose.RightShoulder = a(2.9, 0, 0.2)
		pose.LeftShoulder = a(2.9, 0, -0.2)
		pose.RightElbow = a(0.3)
		pose.LeftElbow = a(0.3)
		pose.Waist = a(0.1)
		pose.RightHip = a(0.2)
		pose.LeftHip = a(-0.1)
		pose.RightKnee = a(-0.5)
		pose.LeftKnee = a(-0.3)
	else
		pose.Waist = a(-0.7)
		pose.Neck = a(0.5)
		pose.RightShoulder = a(0.5, 0, 0.3)
		pose.LeftShoulder = a(0.5, 0, -0.3)
		pose.RightElbow = a(1.3)
		pose.LeftElbow = a(1.3)
		pose.RightHip = a(1.5)
		pose.RightKnee = a(-1.8)
		pose.LeftHip = a(0.3)
		pose.LeftKnee = a(-0.6)
	end
	return pose
end

-- Forward roll: tucked tight while the whole body turns one full turn (stepped at 12 fps), then opens into the run.
local function rollPose(input: Input): Pose
	local pose = neutral()
	local t = math.clamp((input.MoveTime or 0) / pk.Roll.Seconds, 0, 1)
	pose.Root = a(-2 * math.pi * t)
	pose.Waist = a(-0.6)
	pose.Neck = a(-0.4)
	pose.RightHip = a(1.7)
	pose.LeftHip = a(1.7)
	pose.RightKnee = a(-2.2)
	pose.LeftKnee = a(-2.2)
	pose.RightShoulder = a(1.2, 0, 0.3)
	pose.LeftShoulder = a(1.2, 0, -0.3)
	pose.RightElbow = a(1.5)
	pose.LeftElbow = a(1.5)
	return pose
end

-- Stumble: pitched forward after a hard landing, arms thrown out, easing back into the run.
local function stumblePose(input: Input, moving: Pose): Pose
	local pose = crouch()
	pose.Waist = a(-0.9)
	pose.Neck = a(0.6)
	pose.RightShoulder = a(1.0, 0, 0.8)
	pose.LeftShoulder = a(0.6, 0, -1.1)
	local t = math.clamp((input.MoveTime or 0) / pk.Stumble.Seconds, 0, 1)
	return PoseMath.Blend(pose, moving, t * t)
end

local function deadPose(): Pose
	local pose = neutral()
	pose.RightShoulder = a(0.1, 0, 0.25)
	pose.LeftShoulder = a(0.1, 0, -0.25)
	pose.Waist = a(-0.15)
	return pose
end

-- Which pose family this input is in. A change of state is what the controller blends over BlendSeconds.
function PoseMath.State(input: Input): string
	local move = input.Move or "None"
	if input.Dead then
		return "Dead"
	elseif move ~= "None" then
		return move
	elseif input.Sliding then
		return "Slide"
	elseif input.Skidding and input.Grounded then
		return "Skid"
	elseif not input.Grounded then
		local falling = input.VY < -cfg.SkydiveMinFall and (input.AirTime or 0) >= cfg.SkydiveAfter
		return if falling then "Skydive" else "Air"
	elseif input.LandTime ~= nil and input.LandTime < PoseMath.LandSeconds(input.LandStrength or 0) and (input.LandStrength or 0) > 0 then
		return "Land"
	elseif input.SlideExit ~= nil and input.SlideExit < cfg.SlideExitSettleSeconds then
		return "SlideExit"
	elseif input.Speed < 1.5 then
		return "Idle"
	end
	return "Move"
end

function PoseMath.Target(input: Input): Pose
	local state = PoseMath.State(input)
	if state == "Dead" then
		return deadPose()
	elseif state == "Slide" then
		return slidePose(input)
	elseif state == "Air" then
		return airPose(input)
	elseif state == "Skydive" then
		return skydivePose(input)
	elseif state == "WallRun" then
		return wallRunPose(input)
	elseif state == "Vault" then
		return vaultPose(input)
	elseif state == "Mantle" then
		return mantlePose(input)
	elseif state == "Roll" then
		return rollPose(input)
	elseif state == "Stumble" then
		return stumblePose(input, locomotion(input))
	elseif state == "Land" then
		return landPose(input, if input.Speed < 1.5 then idle(input) else locomotion(input))
	elseif state == "SlideExit" then
		return slideExitPose(input, if input.Speed < 1.5 then idle(input) else locomotion(input))
	elseif state == "Idle" then
		return idle(input)
	end
	return locomotion(input)
end

return PoseMath
