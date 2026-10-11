-- PoseController: animates the R15 rig. Reads how the body is moving from MovementController, picks a pose state
-- (PoseMath.State) and shows it: a character clip made in Blender when the state has one (ClipMath picks it, ClipPlayer
-- plays it: idle, walk, run, jump, fall, land, skydive, roll, slide, wall run, wall flip, vault), otherwise a procedural
-- pose (PoseMath: mantle, wall climb, stumble, dead, and any clip that has not loaded). Roblox's default animations are disabled because we
-- move the body ourselves. Procedural poses drive the joints directly: Motor6Ds on classic rigs, AnimationConstraints on
-- rigs with Roblox's newer avatar joints (same names, same Transform).
--
-- Procedural stepped style: within a pose STATE the target is re-evaluated 12 times a second (Config.Pose.StepsPerSecond), so the body
-- snaps from key pose to key pose. A state change (idle to run, run to slide...) is acted on in the same frame, with a short
-- blend (Config.Pose.BlendSeconds) so it does not pop: starting to run or slide never waits for the next step.
-- The pose is written in PreSimulation: after the Animator, before physics places the limbs from each joint's Transform.
-- Joints are looked up again whenever one goes missing (Roblox swaps in the avatar's own body parts, with new joints, after
-- the character spawns). R6 rigs have none of these joints and are left alone: the slide still crouches the whole body.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local PoseMath = require(Shared.PoseMath)
local ClipMath = require(Shared.ClipMath)
local ClientState = require(script.Parent.ClientState)
local ClipPlayer = require(script.Parent.ClipPlayer)
local MovementController = require(script.Parent.MovementController)

local PoseController = {}

local player = Players.LocalPlayer
local TURN_SMOOTHING = 10 -- per second: how quickly the turn lean follows the heading change

-- A joint the pose can drive: both kinds place the child part from their Transform.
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

-- True when every joint the pose drives is found and still in the character.
local function jointsIntact(joints: { [string]: Joint }, character: Model): boolean
	for _, name in PoseMath.Joints do
		local motor = joints[name]
		if not motor or not motor:IsDescendantOf(character) then
			return false
		end
	end
	return true
end

-- Stops Roblox's default animation so it does not fight ours: the Animate script (also when it arrives after the
-- character) and any track its Animator starts that is not one of our clips. Returns the connections to drop on respawn.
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
				if not ClipPlayer.IsOwn(track) then
					track:Stop(0)
				end
			end
			table.insert(
				connections,
				animator.AnimationPlayed:Connect(function(track)
					if not ClipPlayer.IsOwn(track) then
						track:Stop(0)
					end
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

-- What the procedural joints show right now (the clip's pose when switching away from a clip), for blending from it.
local function currentPose(joints: { [string]: Joint }): PoseMath.Pose
	local pose: PoseMath.Pose = {}
	for name, motor in joints do
		local x, y, z = motor.Transform:ToEulerAnglesXYZ()
		pose[name] = { x, y, z }
	end
	return pose
end

local connections: { RBXScriptConnection } = {}
local clips: ClipPlayer.ClipPlayer? = nil

local function bind(character: Model)
	for _, connection in connections do
		connection:Disconnect()
	end
	if clips then
		clips:Destroy()
	end
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	connections = silenceDefaultAnimation(character, humanoid)
	local joints = collectJoints(character)
	-- The server-made Animator: tracks loaded on it replicate, so other players see the clips too.
	local animator = humanoid:WaitForChild("Animator", 5) :: Animator?
	clips = if animator then ClipPlayer.new(animator) else nil
	local playingClip = false

	local step = 1 / Config.Pose.StepsPerSecond
	local phase, breathPhase, turn = 0, 0, 0
	local lastYaw: number? = nil
	local slideStart: number? = nil
	local slideEnd: number? = nil
	local airStart: number? = nil -- when we left the ground (nil while grounded)
	local landAt: number? = nil -- when we last touched down
	local landStrength, lastVY = 0, 0
	local accumulator, frame = 0, 0
	local stateName = ""
	local target: PoseMath.Pose? = nil
	local from: PoseMath.Pose? = nil -- what was on screen when the state last changed
	local changedAt = 0
	local shown: PoseMath.Pose? = nil

	table.insert(
		connections,
		RunService.PreSimulation:Connect(function(dt)
			if not jointsIntact(joints, character) then
				joints = collectJoints(character) -- the avatar's body parts replaced the spawn rig
				if joints.RightHip == nil or joints.LeftHip == nil then
					return -- not an R15 rig (yet)
				end
			end
			local snap = MovementController.Snapshot
			local now = os.clock()
			local walking = if snap.Grounded and not snap.Sliding then snap.Speed else 0
			phase = PoseMath.Advance(phase, walking, dt)
			breathPhase = PoseMath.AdvanceBreath(breathPhase, snap.Speed, snap.Top, dt)

			-- Slide timing: when it began, and when it ended (for the pop-up through a crouch).
			if snap.Sliding then
				slideStart, slideEnd = slideStart or now, nil
			elseif slideStart then
				slideStart, slideEnd = nil, now
			end

			-- Air and landing timing: how long we have been airborne, and how hard the last touchdown was.
			if not snap.Grounded then
				airStart = airStart or now
			elseif airStart then
				airStart, landAt, landStrength = nil, now, PoseMath.LandStrength(-lastVY)
			end
			lastVY = snap.VY

			-- Lean into turns from how fast the heading is changing, scaled by how fast we are going.
			if lastYaw and dt > 0 then
				local rate = angleDelta(lastYaw, snap.Yaw) / dt
				local goal = math.clamp(rate / Config.Pose.MaxTurnRate, -1, 1) * math.clamp(snap.Speed / snap.Top, 0, 1)
				turn += (goal - turn) * math.min(1, dt * TURN_SMOOTHING)
			end
			lastYaw = snap.Yaw

			local input: PoseMath.Input = {
				Speed = snap.Speed,
				Top = snap.Top,
				Phase = phase,
				BreathPhase = breathPhase,
				Time = now,
				Frame = frame,
				Grounded = snap.Grounded,
				VY = snap.VY,
				Sliding = snap.Sliding,
				SlideTime = if slideStart then now - slideStart else nil,
				SlideExit = if slideEnd then now - slideEnd else nil,
				Turn = turn,
				Dead = now < ClientState.DeadUntil,
				AirTime = if airStart then now - airStart else nil,
				LandTime = if landAt then now - landAt else nil,
				LandStrength = landStrength,
				Move = snap.Move,
				MoveTime = snap.MoveTime,
				MoveLength = snap.MoveLength,
				Skidding = snap.Skidding,
				WallSide = snap.WallSide,
			}
			local newState = PoseMath.State(input)
			local choice = ClipMath.Choose(newState, input)
			if choice and clips and clips:Ready(choice.Name) then
				clips:Play(choice)
				playingClip, stateName = true, newState
				return
			elseif clips then
				clips:Stop(Config.Clips.FadeSeconds)
			end
			if playingClip then -- back to a procedural pose: blend from where the clip left the body
				playingClip, stateName, target = false, "", nil
				shown = currentPose(joints)
			end

			-- A new state shows on this frame; within a state the pose is only re-evaluated 12 times a second.
			accumulator += dt
			if newState ~= stateName or accumulator >= step or not target then
				if newState ~= stateName then
					stateName, from, changedAt = newState, shown, now
				end
				accumulator %= step
				frame += 1
				input.Frame = frame
				target = PoseMath.Target(input)
			end

			-- Between states the pose eases over BlendSeconds; otherwise the stepped target shows as it is.
			local alpha = math.clamp((now - changedAt + dt) / Config.Pose.BlendSeconds, 0, 1) -- already moving on the first frame
			shown = if from and alpha < 1 then PoseMath.Blend(from, target :: PoseMath.Pose, alpha) else target
			for name, motor in joints do
				local angles = (shown :: PoseMath.Pose)[name]
				if angles then
					motor.Transform = CFrame.Angles(angles[1], angles[2], angles[3])
				end
			end
		end)
	)
end

local started = false

function PoseController.Start()
	if started then
		return
	end
	started = true
	player.CharacterAdded:Connect(bind)
	if player.Character then
		task.spawn(bind, player.Character)
	end
end

return PoseController
