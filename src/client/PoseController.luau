-- PoseController: animates the R15 rig procedurally (see PoseMath). Roblox's own animations are disabled because we move the
-- body ourselves, so without this the character would glide around in a stiff standing pose. Reads how the body is moving
-- from MovementController and eases the Motor6D joints toward the matching pose every frame.
-- R6 rigs (and anything missing the expected joints) are left alone: the slide still crouches and leans the whole body.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PoseMath = require(Shared.PoseMath)
local ClientState = require(script.Parent.ClientState)
local MovementController = require(script.Parent.MovementController)

local PoseController = {}

local player = Players.LocalPlayer
local STEP_NAME = "ProceduralPose"

type Joint = { Motor: Motor6D, Rest: CFrame? }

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

local function bind(character: Model)
	RunService:UnbindFromRenderStep(STEP_NAME)
	character:WaitForChild("Humanoid")
	silenceDefaultAnimation(character)
	local joints = collectJoints(character)
	if joints.RightHip == nil or joints.LeftHip == nil then
		return -- not an R15 rig
	end

	local current: PoseMath.Pose = {}
	local phase = 0

	-- Last in the frame, after the Animator, so our pose is the one that sticks.
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Last.Value, function(dt)
		local snap = MovementController.Snapshot
		local dead = os.clock() < ClientState.DeadUntil
		phase = PoseMath.Advance(phase, if snap.Grounded and not snap.Sliding then snap.Speed else 0, dt)
		local target = PoseMath.Target({
			Speed = snap.Speed,
			Top = snap.Top,
			Phase = phase,
			Time = os.clock(),
			Grounded = snap.Grounded,
			VY = snap.VY,
			Sliding = snap.Sliding,
			Dead = dead,
		})
		-- Slides settle into the pose a touch faster so the crouch reads as a snap.
		PoseMath.Smooth(current, target, dt, if snap.Sliding then 24 else 16)
		for name, motor in joints do
			local angles = current[name]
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
