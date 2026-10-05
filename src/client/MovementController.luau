-- MovementController: this game's own character controller. Roblox's Humanoid walking is switched off.
--
-- Each physics step we (1) read player input, (2) turn it into a horizontal velocity with MovementMath (snappy ground,
-- Surge from gifts, Slide, daze, stun), (3) let CharacterController do gravity, jumps and ground contact against real
-- raycasts, and (4) write the result straight onto the character's root part. The Humanoid is only kept for health and
-- for reading the thumbstick / keys (PlatformStand stops it from balancing, walking or fighting us).
-- The server never trusts this: it samples positions to compute Momentum and checks speed against what the player
-- could legitimately reach (see PlotService.SampleMeters).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CharacterController = require(Shared.CharacterController)
local Config = require(Shared.Config)
local ItemMath = require(Shared.ItemMath)
local MovementMath = require(Shared.MovementMath)
local SurgeMath = require(Shared.SurgeMath)
local ClientState = require(script.Parent.ClientState)
local SlideState = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SlideState") :: RemoteEvent

local MovementController = {}

local player = Players.LocalPlayer
local BASE_GRAVITY = 196.2
local STAND = 3 -- root height above the ground when standing (R15: hip height 2 + half the root part)
local SLIDE_STAND = 2.2 -- sliding crouches the body
local TELEPORT_DISTANCE = 4 -- if the root is this far from where we put it, the server moved us

local stunnedUntil = 0
local pendingBurst: Vector3? = nil
local pendingJump = false
local slideHeld = false
local sliding = false
local body: CharacterController.State? = nil
local glideCap: number? = nil
local stepConnection: RBXScriptConnection? = nil

-- Temporary effects set by AbilityController.
MovementController.AbilitySpeedMult = 1 -- e.g. Runner sprint x2

-- Instantly sets horizontal speed (Vaulter dash, knockback): `speed` studs/s along `direction`.
function MovementController.Burst(direction: Vector3, speed: number)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 1e-3 then
		return
	end
	pendingBurst = flat.Unit * speed
end

-- Throws the body upward (bounce pads, grapple).
function MovementController.Launch(upSpeed: number)
	if body then
		CharacterController.Launch(body, upSpeed)
	end
end

-- Kite's glide: while on, falling is capped at `cap` (a negative speed).
function MovementController.SetGlide(cap: number?)
	glideCap = cap
end

function MovementController.IsGrounded(): boolean
	return body ~= nil and body.Grounded
end

function MovementController.IsSliding(): boolean
	return sliding
end

-- ===== Input =====

-- Player input as a flat world-space vector (length 0..1). The Humanoid reads the thumbstick and keys for us;
-- if it reports nothing we read the keys ourselves, relative to the camera.
local function readInput(humanoid: Humanoid): Vector3
	local move = humanoid.MoveDirection
	local flat = Vector3.new(move.X, 0, move.Z)
	if flat.Magnitude > 0.05 then
		return if flat.Magnitude > 1 then flat.Unit else flat
	end
	if UserInputService:GetFocusedTextBox() then
		return Vector3.zero
	end
	local camera = Workspace.CurrentCamera
	if not camera then
		return Vector3.zero
	end
	local forward = (if UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Up) then 1 else 0)
		- (if UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down) then 1 else 0)
	local right = (if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then 1 else 0)
		- (if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then 1 else 0)
	if forward == 0 and right == 0 then
		return Vector3.zero
	end
	local look = camera.CFrame.LookVector
	local lookFlat = Vector3.new(look.X, 0, look.Z)
	if lookFlat.Magnitude < 1e-3 then
		return Vector3.zero
	end
	lookFlat = lookFlat.Unit
	local rightFlat = Vector3.new(-lookFlat.Z, 0, lookFlat.X)
	local dir = lookFlat * forward + rightFlat * right
	return if dir.Magnitude > 1 then dir.Unit else dir
end

-- ===== Ground =====

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.RespectCanCollide = true -- gifts, enemies and other decoration never count as floor

-- The body is a little wider than a single ray, so the floor is probed at the centre and a short way to each side.
-- That keeps you grounded across the thin cracks between tiles instead of dipping into the void for a frame.
local PROBE_OFFSETS = { { 0, 0 }, { 0.8, 0 }, { -0.8, 0 }, { 0, 0.8 }, { 0, -0.8 } }

-- Highest solid surface under (x, z) between fromY and toY. Tiles that are crumbling (Solid = false) do not count, so
-- you fall with them.
local function ground(character: Model): CharacterController.GroundFn
	return function(x, z, fromY, toY)
		local best: number? = nil
		for _, offset in PROBE_OFFSETS do
			local ignore = { character }
			for _ = 1, 4 do
				groundParams.FilterDescendantsInstances = ignore
				local result = Workspace:Raycast(Vector3.new(x + offset[1], fromY, z + offset[2]), Vector3.new(0, toY - fromY, 0), groundParams)
				if not result then
					break
				end
				if result.Instance:GetAttribute("Solid") == false then
					table.insert(ignore, result.Instance)
				else
					if best == nil or result.Position.Y > best then
						best = result.Position.Y
					end
					break
				end
			end
		end
		return best
	end
end

-- ===== The body =====

local function makeGhostly(character: Model)
	-- We do all the colliding ourselves, so the character's own parts must not push against the tiles.
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
		end
	end
	character.DescendantAdded:Connect(function(d)
		if d:IsA("BasePart") then
			d.CanCollide = false
		end
	end)
end

local function bind(character: Model)
	if stepConnection then
		stepConnection:Disconnect()
	end
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	local root = character:WaitForChild("HumanoidRootPart") :: BasePart

	humanoid.PlatformStand = true -- no balancing, no walking: movement is ours
	humanoid.AutoRotate = false
	makeGhostly(character)

	local pos = root.Position
	body = CharacterController.new(pos.X, pos.Y, pos.Z)
	local state = body :: CharacterController.State
	local groundFn = ground(character)
	local vx, vz = 0, 0
	local yaw = 0
	sliding = false
	pendingJump = false

	stepConnection = RunService.PreSimulation:Connect(function(dt)
		if humanoid.Health <= 0 then
			return
		end
		-- The server moved us (respawn, party teleport): adopt that position instead of dragging the body back.
		local actual = root.Position
		if (actual - Vector3.new(state.X, state.Y, state.Z)).Magnitude > TELEPORT_DISTANCE then
			state.X, state.Y, state.Z = actual.X, actual.Y, actual.Z
			state.VY = 0
			vx, vz = 0, 0
		end

		local now = os.clock()
		local dead = now < ClientState.DeadUntil
		local class = Config.Classes[ClientState.Classes.Equipped]
		local speedMult = ItemMath.SpeedMult(ClientState.Items) * (class.Passive.SpeedMult or 1) * MovementController.AbilitySpeedMult
		if now < ClientState.DazeUntil then
			speedMult *= Config.Death.DazeSpeed -- dazed after a respawn
		end

		-- Slide: an active carve. Hold it while moving fast; it keeps your speed but steers lazily.
		local speedNow = math.sqrt(vx * vx + vz * vz)
		local nowSliding, justStarted = MovementMath.SlideStep(sliding, slideHeld and not dead, speedNow, state.Grounded)
		if justStarted and speedNow > 0.5 then
			vx += vx / speedNow * Config.Slide.Boost
			vz += vz / speedNow * Config.Slide.Boost
		end
		if nowSliding ~= sliding then
			sliding = nowSliding
			SlideState:FireServer(sliding)
		end

		local hit = Workspace:Raycast(Vector3.new(state.X, state.Y, state.Z), Vector3.new(0, -(STAND + 2), 0), groundParams)
		local tileType = if hit then hit.Instance:GetAttribute("TileType") else nil
		local surge = SurgeMath.Current(ClientState.Surge, now)
		local params = MovementMath.ParamsFor(tileType, ClientState.Settings.Stance, state.Grounded, speedMult, sliding, surge)
		params.AirControl = ItemMath.AirControl(ClientState.Items)

		local input = readInput(humanoid)
		if now < stunnedUntil or dead then
			input = Vector3.zero -- staggered or knocked out: no input
		end
		if pendingBurst then
			vx, vz = pendingBurst.X, pendingBurst.Z
			pendingBurst = nil
		end
		vx, vz = MovementMath.Step(vx, vz, input.X, input.Z, params, dt)
		if dead then
			vx, vz = 0, 0 -- frozen where you fell until the respawn
		end

		-- Vertical: gravity, jumping and ground contact.
		local gravity = if table.find(ClientState.Curses.Active, "HeavyAir") then BASE_GRAVITY * 0.6 else BASE_GRAVITY
		Workspace.Gravity = gravity
		local p = CharacterController.DefaultParams(gravity)
		p.Stand = if sliding then SLIDE_STAND else STAND
		p.ExtraJumps = if ItemMath.HasDoubleJump(ClientState.Items) then 1 else 0
		p.GlideCap = glideCap
		local jump = pendingJump and not dead
		pendingJump = false
		CharacterController.Step(state, vx, vz, dt, p, jump, groundFn)

		-- Face where we are going; lean back into a slide.
		local speed = math.sqrt(vx * vx + vz * vz)
		if speed > 2 then
			yaw = math.atan2(-vx, -vz)
		end
		local lean = if sliding then -0.45 else 0
		root.CFrame = CFrame.new(state.X, state.Y, state.Z) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(lean, 0, 0)
		root.AssemblyLinearVelocity = Vector3.new(vx, state.VY, vz)
		root.AssemblyAngularVelocity = Vector3.zero

		-- Camera FOV opens up with speed so going fast feels fast (and slowing down is felt too).
		local camera = Workspace.CurrentCamera
		if camera and not ClientState.Settings.ReduceEffects then
			local top = Config.Movement.MaxSpeed + Config.Surge.Cap
			local target = 70 + 14 * math.clamp((speed - 10) / (top - 10), 0, 1)
			camera.FieldOfView += (target - camera.FieldOfView) * math.min(1, dt * 6)
		end
	end)
end

local started = false

function MovementController.Start()
	if started then
		return
	end
	started = true

	UserInputService.JumpRequest:Connect(function()
		pendingJump = true
	end)

	-- Slide: hold Shift / C / controller B (and an on-screen button on touch devices).
	ContextActionService:BindAction("Slide", function(_, inputState)
		slideHeld = inputState == Enum.UserInputState.Begin
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.LeftShift, Enum.KeyCode.C, Enum.KeyCode.ButtonB)
	ContextActionService:SetTitle("Slide", "Slide")

	ClientState.Stunned:Connect(function(seconds)
		stunnedUntil = os.clock() + seconds
	end)
	ClientState.Launch:Connect(function(speed)
		MovementController.Launch(speed)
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
