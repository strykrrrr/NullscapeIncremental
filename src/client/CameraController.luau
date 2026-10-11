-- CameraController: the game's own third-person camera ("it shows you the move", docs/REWORK.md). Roblox's camera
-- script is replaced: the camera is Scriptable and placed here every frame, after movement.
--   Orbit: right mouse drag (or the cursor while the mouse is locked), touch drag on the right of the screen, the right
--   stick; scroll / pinch-free zoom with the wheel.
--   Framing (CameraMath.Framing): pulls back and widens with speed, low and close in slides, out to the side and rolled
--   on wall runs, back on wall climbs, above and looking down in a skydive, wider in flow state.
--   Follow: the pivot trails the character a touch (softer vertically); at speed the view swings behind your run unless
--   you are steering the camera yourself.
--   Collision: a sphere cast pulls the camera in front of walls.
--   Feel: trauma shake (rotation and a positional jolt), sprung pitch kicks (landings dip, jumps nod), a held rumble
--   while the plot collapses, a roll into turns, FOV punches, full-screen blur pulses and depth of field on the void.
-- Reduce Effects keeps the framing and follow but turns shake, kicks, tilt and blur off.
-- Maths in CameraMath; numbers in Config.Camera. Other controllers use AddTrauma and PunchFov.
-- Called by ClientMain; AddTrauma by FeedbackController; PunchFov by VFXController.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CameraMath = require(Shared:WaitForChild("CameraMath"))
local Config = require(Shared:WaitForChild("Config"))
local ClientState = require(script.Parent.ClientState)
local MovementController = require(script.Parent.MovementController)

local CameraController = {}

local cfg = Config.Camera
local follow = cfg.Follow
local orbit = cfg.Orbit
local player = Players.LocalPlayer

-- Orbit state (radians) and zoom.
local yaw, pitch = 0, math.rad(-16)
local zoom = cfg.Frame.Distance
local lastOrbitInput = -math.huge
local orbiting = false
local orbitTouch: InputObject? = nil

-- Smoothed state.
local pivot: Vector3? = nil
local current =
	{ Distance = cfg.Frame.Distance, Height = cfg.Frame.Height, Side = cfg.Frame.Shoulder, Pitch = 0, Fov = cfg.Frame.Fov, Tilt = 0 }
local fovPunch = 0

-- Feel.
local trauma = 0
local roll = 0
local lastHeading = 0
local wasGrounded = true
local lastVY = 0
local rumble = 0 -- trauma floor: Config.Camera.CollapseRumble while the plot collapses, else 0
local kick = CameraMath.NewSpring()
local blur: BlurEffect
local castParams = RaycastParams.new()
castParams.FilterType = Enum.RaycastFilterType.Exclude
castParams.RespectCanCollide = true

local function reduced(): boolean
	return ClientState.Settings.ReduceEffects == true
end

function CameraController.AddTrauma(amount: number)
	if not reduced() then
		trauma = math.min(1, trauma + amount)
	end
end

-- A short widening of the view that eases back (pickups, impacts).
function CameraController.PunchFov(degrees: number)
	if not reduced() then
		fovPunch = math.min(fovPunch + degrees, 20)
	end
end

local function pulseBlur(size: number)
	if reduced() then
		return
	end
	blur.Size = size
	TweenService:Create(blur, TweenInfo.new(cfg.Blur.Seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = 0 }):Play()
end

-- ===== Input =====

local function addOrbit(dx: number, dy: number)
	yaw -= dx
	pitch = math.clamp(pitch - dy, math.rad(orbit.PitchMin), math.rad(orbit.PitchMax))
	lastOrbitInput = os.clock()
end

local function mouseSensitivity(): number
	local ok, settings = pcall(function()
		return UserSettings():GetService("UserGameSettings")
	end)
	return orbit.MouseSensitivity * (if ok and settings then settings.MouseSensitivity else 1)
end

local function bindInput()
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseButton2 and not processed then
			orbiting = true
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
		elseif input.UserInputType == Enum.UserInputType.Touch and not processed and not orbitTouch then
			local camera = Workspace.CurrentCamera
			if camera and input.Position.X > camera.ViewportSize.X * 0.4 then
				orbitTouch = input -- the left of the screen belongs to the thumbstick
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			orbiting = false
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		elseif input == orbitTouch then
			orbitTouch = nil
		end
	end)
	UserInputService.InputChanged:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			if orbiting or UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
				local s = mouseSensitivity()
				addOrbit(input.Delta.X * s, input.Delta.Y * s)
			end
		elseif input == orbitTouch then
			addOrbit(input.Delta.X * orbit.TouchSensitivity, input.Delta.Y * orbit.TouchSensitivity)
		elseif input.UserInputType == Enum.UserInputType.MouseWheel and not processed then
			zoom = math.clamp(zoom - input.Position.Z * orbit.ZoomStep, orbit.ZoomMin, orbit.ZoomMax)
		end
	end)
end

-- Right stick, read every frame.
local function gamepadOrbit(dt: number)
	for _, input in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
		if input.KeyCode == Enum.KeyCode.Thumbstick2 and input.Position.Magnitude > 0.15 then
			addOrbit(input.Position.X * orbit.GamepadSpeed * dt, -input.Position.Y * orbit.GamepadSpeed * dt)
		end
	end
end

-- ===== Feel =====

local function angleDelta(from: number, to: number): number
	return (to - from + math.pi) % (2 * math.pi) - math.pi
end

-- Landing and take-off: a hard landing dips the view (and shakes a little) in proportion to the fall speed; leaving
-- the ground upward nods it up.
local function watchGround(snap)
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

-- Shake, kick and the roll into turns, as an offset applied after framing.
local function feel(snap, dt: number): CFrame
	if reduced() then
		trauma, roll = 0, 0
		return CFrame.identity
	end
	watchGround(snap)
	CameraMath.Step(kick, dt, cfg.Kick.Stiffness, cfg.Kick.Damping, cfg.Kick.MaxDt)
	local turnRate = angleDelta(lastHeading, snap.Yaw) / math.max(dt, 1e-3)
	lastHeading = snap.Yaw
	local speedShare = math.clamp(snap.Speed / math.max(snap.Top, 1), 0, 1)
	local targetRoll = math.clamp(turnRate / cfg.TiltTurnRate, -1, 1) * cfg.TiltMax * speedShare
	roll = CameraMath.Approach(roll, targetRoll, cfg.TiltSmoothing, dt)
	trauma = CameraMath.Decay(trauma, cfg.ShakeDecay, dt, rumble)
	local amount = CameraMath.ShakeAmount(trauma)
	local t = os.clock() * cfg.ShakeFrequency
	local shakePitch = math.noise(t, 0.3) * cfg.ShakeMaxAngle * amount + kick.Angle
	local shakeYaw = math.noise(t, 4.7) * cfg.ShakeMaxAngle * amount
	local shakeRoll = math.noise(t, 9.1) * cfg.ShakeMaxRoll * amount
	local offset = Vector3.new(math.noise(t, 13.3), math.noise(t, 17.9), 0) * cfg.ShakeMaxOffset * amount
	return CFrame.new(offset) * CFrame.Angles(math.rad(shakePitch), math.rad(shakeYaw), math.rad(roll + shakeRoll))
end

-- ===== The camera =====

local function step(dt: number)
	local camera = Workspace.CurrentCamera
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not camera or not root then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	gamepadOrbit(dt)
	local snap = MovementController.Snapshot

	-- Framing for what you are doing, blended in.
	local target = CameraMath.Framing({
		Speed = snap.Speed,
		Top = snap.Top,
		Flow = snap.Flow,
		Sliding = snap.Sliding,
		Move = snap.Move,
		WallSide = snap.WallSide,
		Falling = not snap.Grounded and snap.VY < 0,
		AirTime = snap.AirTime,
	})
	for _, key in { "Distance", "Height", "Side", "Pitch", "Tilt" } do
		local rate = if key == "Tilt" then follow.Tilt else follow.Framing
		current[key] = CameraMath.Approach(current[key], target[key], rate, dt)
	end
	current.Fov = CameraMath.Approach(current.Fov, target.Fov, follow.Fov, dt)
	fovPunch = CameraMath.Approach(fovPunch, 0, follow.Fov, dt)

	-- At speed, with nobody steering the camera, swing round behind the run.
	if snap.Speed > follow.AutoYawSpeed and os.clock() - lastOrbitInput > follow.AutoYawDelay then
		yaw = CameraMath.ApproachAngle(yaw, snap.Yaw, follow.AutoYaw, dt)
	end

	-- The pivot trails the character: snappier sideways than up and down.
	local wanted = root.Position + Vector3.new(0, current.Height, 0)
	if not pivot or (pivot - wanted).Magnitude > 60 then
		pivot = wanted -- first frame, or a respawn / teleport: cut behind the character, don't swoop
		local facing = root.CFrame.LookVector
		yaw = math.atan2(-facing.X, -facing.Z)
	end
	local p = pivot :: Vector3
	pivot = Vector3.new(
		CameraMath.Approach(p.X, wanted.X, follow.Horizontal, dt),
		CameraMath.Approach(p.Y, wanted.Y, follow.Vertical, dt),
		CameraMath.Approach(p.Z, wanted.Z, follow.Horizontal, dt)
	)

	local look = CFrame.new(pivot :: Vector3)
		* CFrame.Angles(0, yaw, 0)
		* CFrame.Angles(math.clamp(pitch + math.rad(current.Pitch), math.rad(-85), math.rad(60)), 0, 0)
	local distance = current.Distance * zoom / cfg.Frame.Distance
	local offset = look.RightVector * current.Side + look.LookVector * -distance
	local origin = (pivot :: Vector3) + look.RightVector * current.Side * 0.3

	-- Keep the camera out of walls: cast from near the character toward where the camera wants to be.
	castParams.FilterDescendantsInstances = { character }
	local cast = Workspace:Spherecast(origin, cfg.CollisionRadius, (pivot :: Vector3) + offset - origin, castParams)
	local position = if cast then origin + ((pivot :: Vector3) + offset - origin).Unit * cast.Distance else (pivot :: Vector3) + offset

	camera.CFrame = CFrame.lookAt(position, position + look.LookVector) * CFrame.Angles(0, 0, math.rad(current.Tilt)) * feel(snap, dt)
	camera.Focus = CFrame.new(root.Position)
	camera.FieldOfView = math.clamp(current.Fov + fovPunch, 40, 120)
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

	bindInput()
	-- After movement has placed the character this frame, before rendering.
	RunService:BindToRenderStep("GameCamera", Enum.RenderPriority.Camera.Value, step)
	player.CharacterAdded:Connect(function()
		pivot = nil -- cut to the new character
	end)

	ClientState.GiftTouched:Connect(function(_id, _position, golden)
		CameraController.AddTrauma(if golden then cfg.Trauma.Golden else cfg.Trauma.Pickup)
		if golden and not reduced() then
			CameraMath.Kick(kick, cfg.Kick.Golden)
		end
		CameraController.PunchFov(cfg.PickupFovPunch)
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
