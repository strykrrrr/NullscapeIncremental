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
--   * Reactions: landing (light / heavy squash, then a rise into what comes next), pad launch (one tuck frame, then a
--     stretch) and hit (a flinch away from the hit, then a wobble while stunned). TrackEvents spots landings and launches
--     from grounded / vertical speed, so remote players (posed from replicated motion, GuessRemote) get them too.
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
	LandTime: number?, -- seconds since the last landing worth a reaction (TrackEvents)
	LandHeavy: boolean?,
	LaunchTime: number?, -- seconds since a pad launch
	HitTime: number?, -- seconds since a hit (local player only)
	HitSide: number?, -- -1..1: which side the hit came from (+ = from the right); 0 = from the front
	StunLeft: number?, -- seconds of stun left
}

PoseMath.Joints = {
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

local function deadPose(): Pose
	local pose = neutral()
	pose.RightShoulder = a(0.1, 0, 0.25)
	pose.LeftShoulder = a(0.1, 0, -0.25)
	pose.Waist = a(-0.15)
	return pose
end

-- ===== Reactions =====

local function landTimes(heavy: boolean?): (number, number, number)
	return cfg.LandSquashSeconds,
		if heavy then cfg.HeavyContactSeconds else cfg.LandContactSeconds,
		if heavy then cfg.HeavyRiseSeconds else cfg.LandRiseSeconds
end

-- How long a landing reaction lasts.
function PoseMath.LandDuration(heavy: boolean?): number
	local squash, contact, rise = landTimes(heavy)
	return squash + contact + rise
end

-- Landing: down into a squash (deeper when heavy), hold the contact, then rise into `after` (run or idle).
local function landPose(input: Input, after: Pose): Pose
	local t = input.LandTime or math.huge
	local squash, contact, rise = landTimes(input.LandHeavy)
	local low = PoseMath.Blend(after, crouch(), if input.LandHeavy then 1 else cfg.LightLandDepth)
	if t < squash + contact then
		return low
	end
	return PoseMath.Blend(low, after, math.clamp((t - squash - contact) / rise, 0, 1))
end

-- Pad launch: one tuck frame, then stretched out: arms straight up, legs together and long, chest open, eyes up.
local function launchPose(input: Input): Pose
	if (input.LaunchTime or math.huge) < cfg.LaunchTuckSeconds then
		return crouch()
	end
	local pose = neutral()
	pose.Waist = a(0.18)
	pose.Neck = a(-0.25)
	pose.RightShoulder = a(2.9, 0, 0.12)
	pose.LeftShoulder = a(2.9, 0, -0.12)
	pose.RightElbow = a(0.1)
	pose.LeftElbow = a(0.1)
	pose.RightHip = a(-0.1)
	pose.LeftHip = a(-0.1)
	pose.RightKnee = a(-0.1)
	pose.LeftKnee = a(-0.25)
	return pose
end

-- Hit: whipped back and away from the hit with the arms up to guard; while stunned, a stepped wobble.
local function hitPose(input: Input): Pose
	local pose = neutral()
	local side = math.clamp(input.HitSide or 0, -1, 1)
	local flinching = (input.HitTime or math.huge) < cfg.HitFlinchSeconds
	local snap = if (input.HitTime or math.huge) < cfg.HitSnapSeconds then 1.25 else 1 -- the first step overshoots
	local back = (if flinching then 0.45 else 0.15) * snap
	local wobble = 0
	if not flinching then
		wobble = rad(cfg.StunWobbleDeg) * math.sin((input.Time or 0) * cfg.StunWobbleHz * 2 * math.pi)
	end
	-- Hit from the right: the body bends away, to its left (+Z at the waist).
	pose.Waist = a(back, 0, side * 0.3 * snap + wobble)
	pose.Neck = a(-back * 0.6, 0, -wobble * 0.5)
	pose.RightShoulder = a(1.5, 0, 0.3)
	pose.LeftShoulder = a(1.5, 0, -0.3)
	pose.RightElbow = a(1.4)
	pose.LeftElbow = a(1.4)
	pose.RightHip = a(-0.15)
	pose.LeftHip = a(0.35)
	pose.LeftKnee = a(-0.6)
	return pose
end

export type Events = { WasGrounded: boolean, FallVY: number, LastVY: number, LandAt: number?, LandHeavy: boolean, LaunchAt: number? }

function PoseMath.NewEvents(): Events
	return { WasGrounded = true, FallVY = 0, LastVY = 0, LandAt = nil, LandHeavy = false, LaunchAt = nil }
end

-- Spots landings (grounded again after falling at least LandMinVY; heavy from HeavyLandVY) and pad launches (vertical
-- speed jumping past LaunchVY in one frame) from what any client can see: grounded and vertical speed.
function PoseMath.TrackEvents(ev: Events, grounded: boolean, vy: number, now: number)
	if vy >= cfg.LaunchVY and ev.LastVY < cfg.LaunchVY then
		ev.LaunchAt = now
	end
	if not grounded then
		ev.FallVY = math.min(ev.FallVY, vy)
	elseif not ev.WasGrounded then
		local impact = -ev.FallVY
		if impact >= cfg.LandMinVY then
			ev.LandAt, ev.LandHeavy = now, impact >= cfg.HeavyLandVY
		end
		ev.FallVY = 0
	end
	ev.WasGrounded, ev.LastVY = grounded, vy
end

-- For another player: grounded and sliding guessed from how high their root is above the floor (nil = no floor found),
-- their vertical speed and their horizontal speed. Standing puts the root 3 studs up; a slide crouches it to 2.2.
function PoseMath.GuessRemote(height: number?, vy: number, speed: number): (boolean, boolean)
	local grounded = height ~= nil and height <= cfg.RemoteGroundedHeight and vy < cfg.LaunchVY * 0.5
	local sliding = grounded and (height :: number) <= cfg.RemoteSlideHeight and speed >= cfg.RemoteSlideMinSpeed
	return grounded, sliding
end

-- Which pose family this input is in. A change of state is what the controller blends over BlendSeconds.
function PoseMath.State(input: Input): string
	if input.Dead then
		return "Dead"
	elseif (input.HitTime or math.huge) < cfg.HitFlinchSeconds or (input.StunLeft or 0) > 0 then
		return "Hit"
	elseif input.Sliding then
		return "Slide"
	elseif not input.Grounded and (input.LaunchTime or math.huge) < cfg.LaunchSeconds and input.VY > 0 then
		return "Launch"
	elseif not input.Grounded then
		return "Air"
	elseif (input.LandTime or math.huge) < PoseMath.LandDuration(input.LandHeavy) then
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
	elseif state == "Hit" then
		return hitPose(input)
	elseif state == "Launch" then
		return launchPose(input)
	elseif state == "Land" then
		return landPose(input, if input.Speed < 1.5 then idle(input) else locomotion(input))
	elseif state == "Slide" then
		return slidePose(input)
	elseif state == "Air" then
		return airPose(input)
	elseif state == "SlideExit" then
		return slideExitPose(input, if input.Speed < 1.5 then idle(input) else locomotion(input))
	elseif state == "Idle" then
		return idle(input)
	end
	return locomotion(input)
end

return PoseMath
