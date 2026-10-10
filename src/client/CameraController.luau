-- CameraController: how the camera feels. It never moves the camera's position: after Roblox's camera script runs each
-- frame it adds a shake (trauma-based, Config.Camera), a roll into turns, and a short FOV punch on pickups; it also owns
-- the full-screen blur pulses for the big moments and a soft depth-of-field on the void. Reduce Effects turns all of it
-- off. Other controllers add shake through CameraController.AddTrauma.
-- Called by ClientMain; AddTrauma by FeedbackController (tile drops).

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ClientState = require(script.Parent.ClientState)
local MovementController = require(script.Parent.MovementController)

local CameraController = {}

local cfg = Config.Camera
local trauma = 0
local roll = 0
local lastYaw = 0
local wasGrounded = true
local lastVY = 0
local blur: BlurEffect

local function reduced(): boolean
	return ClientState.Settings.ReduceEffects == true
end

function CameraController.AddTrauma(amount: number)
	if not reduced() then
		trauma = math.min(1, trauma + amount)
	end
end

local function pulseBlur(size: number)
	if reduced() then
		return
	end
	blur.Size = size
	TweenService:Create(blur, TweenInfo.new(cfg.Blur.Seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = 0 }):Play()
end

local function angleDelta(from: number, to: number): number
	return (to - from + math.pi) % (2 * math.pi) - math.pi
end

-- Landing: a hard landing (fast fall, then grounded) kicks the camera in proportion to the speed.
local function watchLanding()
	local snap = MovementController.Snapshot
	if snap.Grounded and not wasGrounded and -lastVY > cfg.LandMinSpeed then
		local strength = math.clamp((-lastVY - cfg.LandMinSpeed) / (cfg.LandSpeed - cfg.LandMinSpeed), 0, 1)
		CameraController.AddTrauma(cfg.Trauma.Land * strength)
	end
	wasGrounded = snap.Grounded
	lastVY = snap.VY
end

local function step(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera or reduced() then
		trauma = 0
		return
	end
	watchLanding()
	-- Roll into turns, from how fast the heading changes.
	local snap = MovementController.Snapshot
	local turnRate = angleDelta(lastYaw, snap.Yaw) / math.max(dt, 1e-3)
	lastYaw = snap.Yaw
	local speedShare = math.clamp(snap.Speed / math.max(snap.Top, 1), 0, 1)
	local targetRoll = math.clamp(turnRate / cfg.TiltTurnRate, -1, 1) * cfg.TiltMax * speedShare
	roll += (targetRoll - roll) * math.min(1, dt * cfg.TiltSmoothing)
	-- Shake: smooth noise scaled by trauma squared.
	trauma = math.max(0, trauma - cfg.ShakeDecay * dt)
	local amount = trauma * trauma
	local t = os.clock() * cfg.ShakeFrequency
	local pitch = math.noise(t, 0.3) * cfg.ShakeMaxAngle * amount
	local yaw = math.noise(t, 4.7) * cfg.ShakeMaxAngle * amount
	local shakeRoll = math.noise(t, 9.1) * cfg.ShakeMaxRoll * amount
	camera.CFrame *= CFrame.Angles(math.rad(pitch), math.rad(yaw), math.rad(roll + shakeRoll))
end

local started = false

function CameraController.Start()
	if started then
		return
	end
	started = true
	blur = Instance.new("BlurEffect")
	blur.Name = "MomentBlur"
	blur.Size = 0
	blur.Parent = Lighting
	local dof = Instance.new("DepthOfFieldEffect")
	dof.Name = "VoidDepth"
	dof.FarIntensity = cfg.DepthOfField.FarIntensity
	dof.FocusDistance = cfg.DepthOfField.FocusDistance
	dof.InFocusRadius = cfg.DepthOfField.InFocusRadius
	dof.NearIntensity = cfg.DepthOfField.NearIntensity
	dof.Parent = Lighting

	RunService:BindToRenderStep("CameraFeel", Enum.RenderPriority.Camera.Value + 1, step)

	ClientState.GiftTouched:Connect(function(_id, _position, golden)
		CameraController.AddTrauma(if golden then cfg.Trauma.Golden else cfg.Trauma.Pickup)
		local camera = Workspace.CurrentCamera
		if camera and not reduced() then
			camera.FieldOfView += cfg.PickupFovPunch -- MovementController eases the FOV back to its speed target
		end
	end)
	ClientState.CollapseStarted:Connect(function()
		CameraController.AddTrauma(cfg.Trauma.CollapseStart)
		pulseBlur(cfg.Blur.Collapse)
	end)
	ClientState.RoundSummary:Connect(function(info)
		if info.Banked then
			CameraController.AddTrauma(cfg.Trauma.Bank)
			pulseBlur(cfg.Blur.Bank)
		end
	end)
	ClientState.Fell:Connect(function()
		CameraController.AddTrauma(cfg.Trauma.Fell)
		pulseBlur(cfg.Blur.Fell)
	end)
end

return CameraController
