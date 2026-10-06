-- CameraFeelController: the camera's life: a subtle idle wobble, a roll into sideways motion with a light bob at speed,
-- and blur that ramps in when you go fast. Angles and blur come from CameraFeelMath (Config.CameraFeel); this module
-- only applies them right after Roblox's camera update, and takes them off again just before the next one.
-- Off with the CameraMotion setting or Reduce Effects. Never touches gameplay. Started by ClientMain.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CameraFeelMath = require(Shared.CameraFeelMath)
local Config = require(Shared.Config)
local ClientState = require(script.Parent.ClientState)

local CameraFeelController = {}

local STEP_UNDO, STEP_APPLY = "CameraFeelUndo", "CameraFeel"

local state = CameraFeelMath.NewState()
local blur: BlurEffect
local applied = { Pitch = 0, Roll = 0 } -- the tilt on the camera right now

-- Before the camera script runs: take last frame's tilt back off, so the camera script reads its own CFrame.
local function undo()
	local camera = Workspace.CurrentCamera
	if camera and (applied.Pitch ~= 0 or applied.Roll ~= 0) then
		camera.CFrame = camera.CFrame * CFrame.Angles(0, 0, -applied.Roll) * CFrame.Angles(-applied.Pitch, 0, 0)
	end
	applied.Pitch, applied.Roll = 0, 0
end

local function enabled(): boolean
	local settings = ClientState.Settings
	return settings.CameraMotion ~= false and settings.ReduceEffects ~= true
end

-- Planar speed and its sideways part relative to the camera (+ = to the camera's right).
local function motion(camera: Camera): (number, number)
	local player = Players.LocalPlayer
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return 0, 0
	end
	local velocity = root.AssemblyLinearVelocity
	local look = camera.CFrame.LookVector
	local right = Vector3.new(-look.Z, 0, look.X)
	local length = right.Magnitude
	local lateral = if length > 1e-3 then (velocity.X * right.X + velocity.Z * right.Z) / length else 0
	return math.sqrt(velocity.X * velocity.X + velocity.Z * velocity.Z), lateral
end

local function step(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	if enabled() then
		local speed, lateral = motion(camera)
		CameraFeelMath.Step(state, os.clock(), dt, speed, lateral, Config.CameraFeel)
	else
		state.Pitch, state.Roll, state.Blur = 0, 0, 0
	end
	camera.CFrame = camera.CFrame * CFrame.Angles(state.Pitch, 0, state.Roll)
	applied.Pitch, applied.Roll = state.Pitch, state.Roll
	blur.Size = state.Blur
	blur.Enabled = state.Blur > 0.05
end

local started = false

function CameraFeelController.Start()
	if started then
		return
	end
	started = true
	blur = Instance.new("BlurEffect")
	blur.Name = "SpeedBlur"
	blur.Size = 0
	blur.Enabled = false
	blur.Parent = Lighting
	-- Undo just before the default camera script, apply right after it: the tilt never feeds back into the camera.
	RunService:BindToRenderStep(STEP_UNDO, Enum.RenderPriority.Camera.Value - 1, undo)
	RunService:BindToRenderStep(STEP_APPLY, Enum.RenderPriority.Camera.Value + 1, step)
end

return CameraFeelController
