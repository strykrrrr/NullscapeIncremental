-- PoseRig: poses ONE R15 character from a motion sample (PoseMath does the maths). Owns that character's joints (Motor6Ds
-- or the newer AnimationConstraints, looked up again when Roblox swaps in the avatar's body parts), its silenced default
-- animation, stride / breath / turn state, landing and launch events, and the 12 fps stepping with a short blend between
-- states. Never decides gameplay. Created by PoseController: one for the local character, one per nearby other player.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local PoseMath = require(Shared.PoseMath)

local PoseRig = {}
PoseRig.__index = PoseRig

local TURN_SMOOTHING = 10 -- per second: how quickly the turn lean follows the heading change

-- What the rig needs each frame: from MovementController for the local player, from replication for everyone else.
export type Sample = {
	Speed: number,
	Top: number,
	Yaw: number,
	VY: number,
	Grounded: boolean,
	Sliding: boolean,
	Dead: boolean,
	HitAt: number?, -- os.clock() of the last hit (local player only)
	HitSide: number?,
	StunUntil: number?,
}

type Joint = Motor6D | AnimationConstraint

local function isJoint(d: Instance): boolean
	return d:IsA("Motor6D") or d:IsA("AnimationConstraint")
end

local function collectJoints(character: Model): { [string]: Joint }
	local found: { [string]: Joint } = {}
	local wanted = {}
	for _, name in PoseMath.Joints do
		wanted[name] = true
	end
	for _, d in character:GetDescendants() do
		if isJoint(d) and wanted[d.Name] then
			found[d.Name] = d
		end
	end
	return found
end

local function jointsIntact(joints: { [string]: Joint }, character: Model): boolean
	for _, name in PoseMath.Joints do
		local motor = joints[name]
		if not motor or not motor:IsDescendantOf(character) then
			return false
		end
	end
	return true
end

-- Stops Roblox's default animation so it does not fight the procedural pose: the Animate script (also when it arrives
-- after the character) and any track its Animator starts. Returns the connections to drop later.
local function silenceDefaultAnimation(character: Model, humanoid: Humanoid): { RBXScriptConnection }
	local connections = {}
	local function silenceScript(child: Instance)
		if child.Name == "Animate" and child:IsA("LocalScript") then
			child.Disabled = true
		end
	end
	local function silenceAnimator(animator: Instance)
		if animator:IsA("Animator") then
			for _, track in animator:GetPlayingAnimationTracks() do
				track:Stop(0)
			end
			table.insert(
				connections,
				animator.AnimationPlayed:Connect(function(track)
					track:Stop(0)
				end)
			)
		end
	end
	for _, child in character:GetChildren() do
		silenceScript(child)
	end
	for _, child in humanoid:GetChildren() do
		silenceAnimator(child)
	end
	table.insert(connections, character.ChildAdded:Connect(silenceScript))
	table.insert(connections, humanoid.ChildAdded:Connect(silenceAnimator))
	return connections
end

-- Smallest signed angle from a to b.
local function angleDelta(from: number, to: number): number
	return (to - from + math.pi) % (2 * math.pi) - math.pi
end

function PoseRig.new(character: Model, humanoid: Humanoid)
	local self = setmetatable({}, PoseRig)
	self.Character = character
	self.Connections = silenceDefaultAnimation(character, humanoid)
	self.Joints = collectJoints(character)
	self.Events = PoseMath.NewEvents()
	self.Phase, self.BreathPhase, self.Turn = 0, 0, 0
	self.LastYaw = nil :: number?
	self.SlideStart, self.SlideEnd = nil :: number?, nil :: number?
	self.Accumulator, self.Frame = 0, 0
	self.StateName = ""
	self.Target = nil :: PoseMath.Pose?
	self.From = nil :: PoseMath.Pose?
	self.ChangedAt = 0
	self.Shown = nil :: PoseMath.Pose?
	return self
end

export type Rig = typeof(PoseRig.new(nil :: any, nil :: any))

function PoseRig.Destroy(self: Rig)
	for _, connection in self.Connections do
		connection:Disconnect()
	end
	table.clear(self.Connections)
end

-- Turns a frame's sample into the PoseMath input (stride, breath, turn lean, slide timing, reaction times).
local function buildInput(self: Rig, sample: Sample, dt: number, now: number): PoseMath.Input
	local walking = if sample.Grounded and not sample.Sliding then sample.Speed else 0
	self.Phase = PoseMath.Advance(self.Phase, walking, dt)
	self.BreathPhase = PoseMath.AdvanceBreath(self.BreathPhase, sample.Speed, sample.Top, dt)
	if sample.Sliding then
		self.SlideStart, self.SlideEnd = self.SlideStart or now, nil
	elseif self.SlideStart then
		self.SlideStart, self.SlideEnd = nil, now
	end
	-- Lean into turns from how fast the heading is changing, scaled by how fast we are going.
	if self.LastYaw and dt > 0 then
		local rate = angleDelta(self.LastYaw, sample.Yaw) / dt
		local goal = math.clamp(rate / Config.Pose.MaxTurnRate, -1, 1) * math.clamp(sample.Speed / sample.Top, 0, 1)
		self.Turn += (goal - self.Turn) * math.min(1, dt * TURN_SMOOTHING)
	end
	self.LastYaw = sample.Yaw
	PoseMath.TrackEvents(self.Events, sample.Grounded, sample.VY, now)
	local ev = self.Events
	return {
		Speed = sample.Speed,
		Top = sample.Top,
		Phase = self.Phase,
		BreathPhase = self.BreathPhase,
		Time = now,
		Frame = self.Frame,
		Grounded = sample.Grounded,
		VY = sample.VY,
		Sliding = sample.Sliding,
		SlideTime = if self.SlideStart then now - self.SlideStart else nil,
		SlideExit = if self.SlideEnd then now - self.SlideEnd else nil,
		Turn = self.Turn,
		Dead = sample.Dead,
		LandTime = if ev.LandAt then now - ev.LandAt else nil,
		LandHeavy = ev.LandHeavy,
		LaunchTime = if ev.LaunchAt then now - ev.LaunchAt else nil,
		HitTime = if sample.HitAt then now - sample.HitAt else nil,
		HitSide = sample.HitSide,
		StunLeft = if sample.StunUntil then math.max(0, sample.StunUntil - now) else nil,
	}
end

-- One frame: a new state shows on this frame; within a state the pose is re-evaluated 12 times a second; between
-- states it eases over Config.Pose.BlendSeconds. Writes each joint's Transform.
function PoseRig.Step(self: Rig, sample: Sample, dt: number, now: number)
	if not jointsIntact(self.Joints, self.Character) then
		self.Joints = collectJoints(self.Character) -- the avatar's body parts replaced the spawn rig
		if self.Joints.RightHip == nil or self.Joints.LeftHip == nil then
			return -- not an R15 rig (yet)
		end
	end
	local input = buildInput(self, sample, dt, now)
	local newState = PoseMath.State(input)
	self.Accumulator += dt
	if newState ~= self.StateName or self.Accumulator >= 1 / Config.Pose.StepsPerSecond or not self.Target then
		if newState ~= self.StateName then
			self.StateName, self.From, self.ChangedAt = newState, self.Shown, now
		end
		self.Accumulator %= 1 / Config.Pose.StepsPerSecond
		self.Frame += 1
		input.Frame = self.Frame
		self.Target = PoseMath.Target(input)
	end
	local target = self.Target :: PoseMath.Pose
	local alpha = math.clamp((now - self.ChangedAt + dt) / Config.Pose.BlendSeconds, 0, 1) -- already moving on the first frame
	local shown = if self.From and alpha < 1 then PoseMath.Blend(self.From, target, alpha) else target
	self.Shown = shown
	for name, motor in self.Joints do
		local angles = shown[name]
		if angles then
			motor.Transform = CFrame.Angles(angles[1], angles[2], angles[3])
		end
	end
end

return PoseRig
