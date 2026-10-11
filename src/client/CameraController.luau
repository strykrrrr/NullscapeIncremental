-- CameraController: how the camera feels. After Roblox's camera script runs each frame it adds a shake (trauma-based:
-- rotation plus a small positional jolt), a sprung pitch kick (landings dip the view and bounce back, jumps nod it up),
-- a held rumble while the plot collapses, a roll into turns and a short FOV punch on pickups. It also owns the
-- full-screen blur pulses for the big moments and a soft depth-of-field on the void. Reduce Effects turns all of it off.
-- Maths in CameraMath; numbers in Config.Camera. Other controllers add shake through CameraController.AddTrauma.
-- Called by ClientMain; AddTrauma by FeedbackController (tile drops).

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CameraMath = require(Shared:WaitForChild("CameraMath"))
local Config = require(Shared:WaitForChild("Config"))
local ClientState = require(script.Parent.ClientState)
local MovementController = require(script.Parent.MovementController)

local CameraController = {}

local cfg = Config.Camera
local trauma = 0
local roll = 0
local lastYaw = 0
local wasGrounded = true
local lastVY = 0
local rumble = 0 -- trauma floor: Config.Camera.CollapseRumble while the plot collapses, else 0
local kick = CameraMath.NewSpring()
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

-- Landing and take-off: a hard landing dips the view (and shakes a little) in proportion to the fall speed; leaving
-- the ground upward nods it up.
local function watchGround()
	local snap = MovementController.Snapshot
	if snap.Grounded and not wasGrounded then
		local strength = CameraMath.LandStrength(-lastVY, cfg.LandMinSpeed, cfg.LandSpeed)
		if strength > 0 then
			CameraMath.Kick(kick, cfg.Kick.Land * strength)
			CameraController.AddTrauma(cfg.Trauma.Land * strength)
		end
	elseif wasGrounded and not snap.Grounded and snap.VY > 0 then
		CameraMath.Kick(kick, cfg.Kick.Jump)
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
	watchGround()
	CameraMath.Step(kick, dt, cfg.Kick.Stiffness, cfg.Kick.Damping, cfg.Kick.MaxDt)
	-- Roll into turns, from how fast the heading changes.
	local snap = MovementController.Snapshot
	local turnRate = angleDelta(lastYaw, snap.Yaw) / math.max(dt, 1e-3)
	lastYaw = snap.Yaw
	local speedShare = math.clamp(snap.Speed / math.max(snap.Top, 1), 0, 1)
	local targetRoll = math.clamp(turnRate / cfg.TiltTurnRate, -1, 1) * cfg.TiltMax * speedShare
	roll += (targetRoll - roll) * math.min(1, dt * cfg.TiltSmoothing)
	-- Shake: smooth noise scaled by trauma squared, as a small jolt in position and in angle.
	trauma = CameraMath.Decay(trauma, cfg.ShakeDecay, dt, rumble)
	local amount = CameraMath.ShakeAmount(trauma)
	local t = os.clock() * cfg.ShakeFrequency
	local pitch = math.noise(t, 0.3) * cfg.ShakeMaxAngle * amount + kick.Angle
	local yaw = math.noise(t, 4.7) * cfg.ShakeMaxAngle * amount
	local shakeRoll = math.noise(t, 9.1) * cfg.ShakeMaxRoll * amount
	local offset = Vector3.new(math.noise(t, 13.3), math.noise(t, 17.9), 0) * cfg.ShakeMaxOffset * amount
	camera.CFrame *= CFrame.new(offset) * CFrame.Angles(math.rad(pitch), math.rad(yaw), math.rad(roll + shakeRoll))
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
		if golden and not reduced() then
			CameraMath.Kick(kick, cfg.Kick.Golden)
		end
		local camera = Workspace.CurrentCamera
		if camera and not reduced() then
			camera.FieldOfView += cfg.PickupFovPunch -- MovementController eases the FOV back to its speed target
		end
	end)
	ClientState.RoundChanged:Connect(function(round)
		rumble = if round and round.Phase == "Collapsing" then cfg.CollapseRumble else 0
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
