-- PoseMath: procedural animation for the R15 rig. Roblox's own animations are off (we move the body ourselves), so each
-- frame we compute target joint angles from how the character is moving and the client eases the Motor6Ds toward them.
-- Pure maths, so poses are unit-tested. Angles are radians { x, y, z } applied as CFrame.Angles(x, y, z) to Motor6D.Transform.
--
-- Conventions (the rig faces -Z): +X on a hip, shoulder or elbow swings that limb FORWARD; a knee flexes with -X; the waist
-- leans forward with -X; on shoulders +Z sends the right arm out (and -Z the left).

local PoseMath = {}

export type Angles = { number }
export type Pose = { [string]: Angles }
export type Input = {
	Speed: number, -- horizontal studs/s
	Top: number, -- this player's normal top speed
	Phase: number, -- stride phase (radians), advanced by PoseMath.Advance
	Time: number, -- os.clock(), for idle breathing
	Grounded: boolean,
	VY: number, -- vertical speed
	Sliding: boolean,
	Dead: boolean,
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

-- Radians of stride per stud travelled (about 3 steps a second at a full run).
local STRIDE_PER_STUD = 0.9

function PoseMath.Advance(phase: number, speed: number, dt: number): number
	return (phase + speed * dt * STRIDE_PER_STUD) % (2 * math.pi)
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

function PoseMath.Target(input: Input): Pose
	local pose = neutral()
	local sf = math.clamp(input.Speed / math.max(1, input.Top), 0, 1.7)

	if input.Dead then
		-- Limp: arms hang a little out, no cycle.
		pose.RightShoulder = a(0.1, 0, 0.25)
		pose.LeftShoulder = a(0.1, 0, -0.25)
		pose.Waist = a(0.15)
		return pose
	end

	if input.Sliding then
		-- Surfing the slide: lean back, front leg stretched out, rear leg tucked under, arms out for balance.
		pose.Waist = a(0.5)
		pose.Neck = a(-0.35)
		pose.RightHip = a(1.45)
		pose.RightKnee = a(-0.15)
		pose.LeftHip = a(0.5)
		pose.LeftKnee = a(-1.6)
		pose.RightShoulder = a(-0.5, 0, 0.95)
		pose.LeftShoulder = a(-0.5, 0, -0.95)
		pose.RightElbow = a(0.3)
		pose.LeftElbow = a(0.3)
		return pose
	end

	if not input.Grounded then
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

	if input.Speed < 1.5 then
		-- Idle: a slow breath and relaxed arms.
		local breath = math.sin(input.Time * 2) * 0.02
		pose.Waist = a(breath)
		pose.RightShoulder = a(0, 0, 0.12 + breath)
		pose.LeftShoulder = a(0, 0, -0.12 - breath)
		return pose
	end

	-- Run cycle: stride grows with speed, legs and arms counter-swing, the body leans into it.
	local amp = 0.25 + 0.75 * math.min(1, sf)
	local swing = math.sin(input.Phase) * amp
	pose.RightHip = a(swing)
	pose.LeftHip = a(-swing)
	pose.RightKnee = a(-(0.15 + math.max(0, math.cos(input.Phase)) * 0.9 * amp))
	pose.LeftKnee = a(-(0.15 + math.max(0, -math.cos(input.Phase)) * 0.9 * amp))
	pose.RightShoulder = a(-swing * 0.9, 0, 0.08)
	pose.LeftShoulder = a(swing * 0.9, 0, -0.08)
	local elbow = 0.5 + 0.7 * math.min(1, sf)
	pose.RightElbow = a(elbow)
	pose.LeftElbow = a(elbow)
	pose.Waist = a(-(0.05 + 0.3 * math.min(1, sf)))
	return pose
end

-- Eases `current` toward `target` (frame-rate independent). Mutates and returns `current`.
function PoseMath.Smooth(current: Pose, target: Pose, dt: number, rate: number?): Pose
	local k = 1 - math.exp(-(rate or 16) * dt)
	for name, goal in target do
		local now = current[name]
		if not now then
			current[name] = { goal[1], goal[2], goal[3] }
		else
			for i = 1, 3 do
				now[i] += (goal[i] - now[i]) * k
			end
		end
	end
	return current
end

return PoseMath
