-- PoseController: animates the R15 rig procedurally (see PoseMath). Roblox's own animations are disabled because we move the
-- body ourselves, so without this the character would glide around in a stiff standing pose. Reads how the body is moving
-- from MovementController and drives the Motor6D joints.
--
-- Stepped style: the target pose is re-evaluated only 12 times a second (Config.Pose.StepsPerSecond), so the body snaps from
-- key pose to key pose. The only smoothing is a short blend (Config.Pose.BlendSeconds) when the pose STATE changes (idle to
-- run, run to slide...), so state changes do not pop.
-- R6 rigs (and anything missing the expected joints) are left alone: the slide still crouches and leans the whole body.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local PoseMath = require(Shared.PoseMath)
local ClientState = require(script.Parent.ClientState)
local MovementController = require(script.Parent.MovementController)

local PoseController = {}

local player = Players.LocalPlayer
local STEP_NAME = "ProceduralPose"
local TURN_SMOOTHING = 10 -- per second: how quickly the turn lean follows the heading change

local function collectJoints(character: Model): { [string]: Motor6D }
	local found: { [string]: Motor6D } = {}
	local wanted = {}
	for _, name in PoseMath.Joints do
		wanted[name] = true
	end
	for _, d in character:GetDescendants() do
		if d:IsA("Motor6D") and wanted[d.Name] then
			found[d.Name] = d
		end
	end
	return found
end

-- Stops Roblox's default animation so it does not fight the procedural pose.
local function silenceDefaultAnimation(character: Model)
	local animate = character:FindFirstChild("Animate")
	if animate then
		animate.Disabled = true
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if animator then
		for _, track in animator:GetPlayingAnimationTracks() do
			track:Stop(0)
		end
	end
end

-- Smallest signed angle from a to b.
local function angleDelta(from: number, to: number): number
	return (to - from + math.pi) % (2 * math.pi) - math.pi
end

local function bind(character: Model)
	RunService:UnbindFromRenderStep(STEP_NAME)
	character:WaitForChild("Humanoid")
	silenceDefaultAnimation(character)
	local joints = collectJoints(character)
	if joints.RightHip == nil or joints.LeftHip == nil then
		return -- not an R15 rig
	end

	local step = 1 / Config.Pose.StepsPerSecond
	local phase, breathPhase, turn = 0, 0, 0
	local lastYaw: number? = nil
	local slideStart: number? = nil
	local slideEnd: number? = nil
	local accumulator, frame = step, 0 -- start due, so the first frame already has a pose
	local stateName = ""
	local target: PoseMath.Pose? = nil
	local from: PoseMath.Pose? = nil -- what was on screen when the state last changed
	local changedAt = 0
	local shown: PoseMath.Pose? = nil

	-- Last in the frame, after the Animator, so our pose is the one that sticks.
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Last.Value, function(dt)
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

		-- Lean into turns from how fast the heading is changing, scaled by how fast we are going.
		if lastYaw and dt > 0 then
			local rate = angleDelta(lastYaw, snap.Yaw) / dt
			local goal = math.clamp(rate / Config.Pose.MaxTurnRate, -1, 1) * math.clamp(snap.Speed / snap.Top, 0, 1)
			turn += (goal - turn) * math.min(1, dt * TURN_SMOOTHING)
		end
		lastYaw = snap.Yaw

		-- The pose is only re-evaluated 12 times a second.
		accumulator += dt
		if accumulator >= step or not target then
			accumulator %= step
			frame += 1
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
			}
			local newState = PoseMath.State(input)
			if newState ~= stateName then
				stateName, from, changedAt = newState, shown, now
			end
			target = PoseMath.Target(input)
		end

		-- Between states the pose eases over BlendSeconds; otherwise the stepped target shows as it is.
		local alpha = math.clamp((now - changedAt) / Config.Pose.BlendSeconds, 0, 1)
		shown = if from and alpha < 1 then PoseMath.Blend(from, target :: PoseMath.Pose, alpha) else target
		for name, motor in joints do
			local angles = (shown :: PoseMath.Pose)[name]
			if angles and motor.Parent then
				motor.Transform = CFrame.Angles(angles[1], angles[2], angles[3])
			end
		end
	end)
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
