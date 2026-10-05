-- MovementController: momentum-based movement (see MovementMath), driven through the Humanoid.
--
-- The Humanoid keeps doing the walking, jumping and floor handling (fighting its controller with a custom
-- velocity constraint makes the character stick or jitter). Each frame we compute our own velocity with
-- MovementMath, then set Humanoid.WalkSpeed to its length and Humanoid:Move() along it, so the Humanoid
-- follows the acceleration, friction and turn-penalty curve exactly. Raw player input comes from the
-- PlayerModule (Humanoid.MoveDirection would just echo back our own Move calls).
-- The server only samples positions to compute Momentum; nothing here is trusted.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local ItemMath = require(Shared.ItemMath)
local SurgeMath = require(Shared.SurgeMath)
local MovementMath = require(Shared.MovementMath)
local ClientState = require(script.Parent.ClientState)
local SlideState = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SlideState") :: RemoteEvent
local ContextActionService = game:GetService("ContextActionService")

local MovementController = {}

local player = Players.LocalPlayer
local BASE_GRAVITY = 196.2
local STEP_NAME = "MomentumMove"

local stunnedUntil = 0
local pendingBurst: Vector3? = nil
local slideHeld = false
local sliding = false
local controls: any = nil -- PlayerModule controls, nil if unavailable (then default walking is left alone)

-- Temporary effects set by AbilityController.
MovementController.AbilitySpeedMult = 1 -- e.g. Runner sprint x2

-- Instantly adds horizontal speed (Vaulter dash, knockback, grapple): `speed` studs/s along `direction`.
function MovementController.Burst(direction: Vector3, speed: number)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 1e-3 then
		return
	end
	pendingBurst = flat.Unit * speed
end

-- Player input as a flat world-space vector (length 0..1), relative to the camera.
local function readInput(): Vector3
	local camera = Workspace.CurrentCamera
	if not controls or not camera then
		return Vector3.zero
	end
	local ok, moveVector = pcall(function()
		return controls:GetMoveVector()
	end)
	if not ok or typeof(moveVector) ~= "Vector3" then
		return Vector3.zero
	end
	local world = camera.CFrame:VectorToWorldSpace(moveVector)
	local flat = Vector3.new(world.X, 0, world.Z)
	if flat.Magnitude > 1 then
		flat = flat.Unit
	end
	return flat
end

local function bind(character: Model)
	RunService:UnbindFromRenderStep(STEP_NAME)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	local root = character:WaitForChild("HumanoidRootPart") :: BasePart

	-- Spring Boots: a second jump in mid-air.
	local doubleUsed = false
	humanoid.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Landed or new == Enum.HumanoidStateType.Running or new == Enum.HumanoidStateType.Jumping then
			doubleUsed = false
		end
	end)
	UserInputService.JumpRequest:Connect(function()
		if ItemMath.HasDoubleJump(ClientState.Items) and humanoid.FloorMaterial == Enum.Material.Air and not doubleUsed then
			doubleUsed = true
			humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
		end
	end)

	local rayParams = RaycastParams.new()
	rayParams.FilterDescendantsInstances = { character }
	rayParams.FilterType = Enum.RaycastFilterType.Exclude

	local vx, vz = 0, 0
	sliding = false
	-- Bound just after the default controls so our Move() call is the one that sticks each frame.
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Character.Value + 1, function(dt)
		if not controls or humanoid.Health <= 0 then
			return
		end
		local hit = Workspace:Raycast(root.Position, Vector3.new(0, -5, 0), rayParams)
		local tileType = if hit then hit.Instance:GetAttribute("TileType") else nil
		local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
		local class = Config.Classes[ClientState.Classes.Equipped]
		local speedMult = ItemMath.SpeedMult(ClientState.Items) * (class.Passive.SpeedMult or 1) * MovementController.AbilitySpeedMult
		local now = os.clock()
		local dead = now < ClientState.DeadUntil
		if now < ClientState.DazeUntil then
			speedMult *= Config.Death.DazeSpeed -- dazed after a respawn
		end

		-- Slide: an active carve. Hold it while moving fast; it keeps your speed but steers lazily.
		local speedNow = math.sqrt(vx * vx + vz * vz)
		local nowSliding, justStarted = MovementMath.SlideStep(sliding, slideHeld and not dead, speedNow, grounded)
		if justStarted and speedNow > 0.5 then
			vx += vx / speedNow * Config.Slide.Boost
			vz += vz / speedNow * Config.Slide.Boost
		end
		if nowSliding ~= sliding then
			sliding = nowSliding
			SlideState:FireServer(sliding)
		end

		local surge = SurgeMath.Current(ClientState.Surge, now)
		local params = MovementMath.ParamsFor(tileType, ClientState.Settings.Stance, grounded, speedMult, sliding, surge)
		params.AirControl = ItemMath.AirControl(ClientState.Items)

		local input = readInput()
		if now < stunnedUntil or dead then
			input = Vector3.zero -- stunned or knocked out: no input
		end
		if dead then
			vx, vz = 0, 0 -- frozen where you fell until the respawn
		end
		-- Heavy Air curse: lower gravity (harder to land).
		Workspace.Gravity = if table.find(ClientState.Curses.Active, "HeavyAir") then BASE_GRAVITY * 0.6 else BASE_GRAVITY

		if pendingBurst then
			vx, vz = pendingBurst.X, pendingBurst.Z
			pendingBurst = nil
		end
		vx, vz = MovementMath.Step(vx, vz, input.X, input.Z, params, dt)

		local speed = math.sqrt(vx * vx + vz * vz)
		-- Camera FOV opens up with speed so going fast feels fast (and slowing down is felt too).
		local camera = Workspace.CurrentCamera
		if camera and not ClientState.Settings.ReduceEffects then
			local top = Config.Movement.MaxSpeed + Config.Surge.Cap
			local target = 70 + 14 * math.clamp((speed - 10) / (top - 10), 0, 1)
			camera.FieldOfView += (target - camera.FieldOfView) * math.min(1, dt * 6)
		end
		if speed > 0.5 then
			humanoid.WalkSpeed = speed
			humanoid:Move(Vector3.new(vx, 0, vz) / speed, false)
		else
			vx, vz = 0, 0
			humanoid.WalkSpeed = 0.1
			humanoid:Move(Vector3.zero, false)
		end
	end)
end

local started = false

function MovementController.Start()
	if started then
		return
	end
	started = true

	-- If the PlayerModule cannot be reached we leave default walking alone rather than breaking movement.
	local ok, result = pcall(function()
		local scripts = player:WaitForChild("PlayerScripts", 10)
		local module = require(scripts:WaitForChild("PlayerModule", 10))
		return module:GetControls()
	end)
	if ok then
		controls = result
	else
		warn("[MovementController] PlayerModule unavailable, using default walking:", result)
	end

	-- Slide: hold Shift / C / controller B (and an on-screen button on touch devices).
	ContextActionService:BindAction("Slide", function(_, state)
		slideHeld = state == Enum.UserInputState.Begin
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.LeftShift, Enum.KeyCode.C, Enum.KeyCode.ButtonB)
	ContextActionService:SetTitle("Slide", "Slide")

	ClientState.Stunned:Connect(function(seconds)
		stunnedUntil = os.clock() + seconds
	end)
	ClientState.Launch:Connect(function(speed)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			root.AssemblyLinearVelocity = Vector3.new(root.AssemblyLinearVelocity.X, speed, root.AssemblyLinearVelocity.Z)
		end
	end)
	ClientState.Knockback:Connect(function(away)
		MovementController.Burst(away, 35)
	end)

	player.CharacterAdded:Connect(bind)
	if player.Character then
		task.spawn(bind, player.Character)
	end
end

return MovementController
