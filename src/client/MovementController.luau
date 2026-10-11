-- MovementController: this game's own character controller. Roblox's Humanoid walking is switched off.
--
-- Each physics step we (1) read player input, (2) turn it into a horizontal velocity with MovementMath (snappy ground,
-- Surge from gifts, Slide, daze, stun), (3) let CharacterController do gravity, jumps and ground contact against real
-- raycasts, and (4) write the result straight onto the character's root part. The Humanoid is only kept for health and
-- for reading the thumbstick / keys (PlatformStand stops it from balancing, walking or fighting us).
-- The server never trusts this: it samples positions and checks speed against what the player could legitimately reach
-- (see HazardService).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CharacterController = require(Shared.CharacterController)
local Config = require(Shared.Config)
local ContactMath = require(Shared.ContactMath)
local EconomyMath = require(Shared.EconomyMath)
local FlowMath = require(Shared.FlowMath)
local MovementMath = require(Shared.MovementMath)
local SurgeMath = require(Shared.SurgeMath)
local ClientState = require(script.Parent.ClientState)
local ParkourController = require(script.Parent.ParkourController)
local SlideState = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SlideState") :: RemoteEvent

local MovementController = {}

local player = Players.LocalPlayer
local STAND = 3 -- root height above the ground when standing (R15: hip height 2 + half the root part)
local SLIDE_STAND = Config.Slide.StandHeight -- sliding crouches the body
local TELEPORT_DISTANCE = 4 -- if the root is this far from where we put it, the server moved us

local vx, vz = 0, 0 -- horizontal velocity (module level so gift pickups can add slide speed)
local slideCooldownUntil = 0
local lastSlideFx = 0
local padReadyAt = 0
local pendingBurst: Vector3? = nil
local jumpBufferedUntil = 0 -- a jump pressed shortly before landing still happens
local jumpHeld = false
local slideHeld = false
local sprintHeld = false
local skidding = false
local sliding = false
local body: CharacterController.State? = nil
local parkour: ParkourController.Ctx? = nil
local flow = FlowMath.New() -- the flow meter: chained moves raise top speed (and, later, the Spark multiplier)
local stepConnection: RBXScriptConnection? = nil

-- What the pose and effects controllers read each frame.
-- Move is the parkour move in progress ("None", "WallRun", "Vault", "Mantle", "Roll", "Stumble"), MoveTime the seconds
-- since it began and WallSide 1 / -1 for a wall on the right / left while wall running.
MovementController.Snapshot = {
	Speed = 0,
	VY = 0,
	Grounded = true,
	Sliding = false,
	Top = Config.Movement.MaxSpeed,
	Yaw = 0,
	Flow = 0, -- flow meter share, 0..1
	AirTime = 0, -- seconds since leaving the ground (0 while grounded)
	Move = "None",
	MoveTime = 0,
	MoveLength = 0, -- seconds the move lasts when it has a set length (a vault, sized to the obstacle), else 0
	Skidding = false, -- braking to a stop from a sprint
	WallSide = 0,
}

-- "ready", "sliding" or the seconds of cooldown left (for the HUD).
function MovementController.GetSlideStatus(): (string, number)
	if sliding then
		return "sliding", 0
	end
	local left = slideCooldownUntil - os.clock()
	if left > 0 then
		return "cooldown", left
	end
	return "ready", 0
end

-- Instantly sets horizontal speed (Vaulter dash, knockback): `speed` studs/s along `direction`.
function MovementController.Burst(direction: Vector3, speed: number)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 1e-3 then
		return
	end
	pendingBurst = flat.Unit * speed
end

-- Throws the body upward (grapple, abilities; pads launch from the step itself).
function MovementController.Launch(upSpeed: number)
	if body then
		CharacterController.Launch(body, upSpeed)
	end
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
				local result =
					Workspace:Raycast(Vector3.new(x + offset[1], fromY, z + offset[2]), Vector3.new(0, toY - fromY, 0), groundParams)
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
	parkour = ParkourController.new(character)
	local moves = parkour :: ParkourController.Ctx
	vx, vz = 0, 0
	local yaw = 0
	local lastMove = "None"
	local airStart: number? = nil
	sliding = false
	jumpBufferedUntil = 0
	FlowMath.Fall(flow)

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
		local speedMult = EconomyMath.SpeedMult(ClientState.Upgrades) -- Stride

		-- Slide: the speed tool. Hit it while running near full speed for a burst past top speed, then carve; the
		-- speed bleeds off slowly. A cooldown stops it being chained forever.
		local flowShare = flow.Value / Config.Flow.Max
		local top = MovementMath.TopSpeed(flowShare, speedMult)
		local speedNow = math.sqrt(vx * vx + vz * vz)
		local nowSliding, justStarted = MovementMath.SlideStep(
			sliding,
			slideHeld and not dead and not ParkourController.Busy(moves),
			speedNow,
			state.Grounded,
			now >= slideCooldownUntil,
			top
		)
		if justStarted then
			vx, vz = MovementMath.SlideBoost(vx, vz, top)
		end
		if nowSliding ~= sliding then
			if not nowSliding then
				slideCooldownUntil = now + Config.Slide.Cooldown
			end
			sliding = nowSliding
			SlideState:FireServer(sliding)
		end

		local hit = Workspace:Raycast(Vector3.new(state.X, state.Y, state.Z), Vector3.new(0, -(STAND + 2), 0), groundParams)
		local tileType = if hit then hit.Instance:GetAttribute("TileType") else nil
		local surge = SurgeMath.Current(ClientState.Surge, now)
		local params = MovementMath.ParamsFor(tileType, ClientState.Settings.Stance, state.Grounded, speedMult, surge, flowShare)
		if not sprintHeld then
			MovementMath.Walking(params, speedMult)
		end

		local input = readInput(humanoid)
		if dead then
			input = Vector3.zero -- waiting to respawn: no input
		end
		if pendingBurst then
			vx, vz = pendingBurst.X, pendingBurst.Z
			pendingBurst = nil
		end
		skidding = MovementMath.SkidStep(skidding, vx, vz, input.X, input.Z, state.Grounded, sliding)
		if skidding then
			params.Friction = Config.Movement.SkidDecel
		end
		if sliding then
			vx, vz = MovementMath.SlideMove(vx, vz, input.X, input.Z, dt) -- carving, not running
		elseif skidding then
			vx, vz = MovementMath.Step(vx, vz, 0, 0, params, dt) -- braking: the input waits until the skid is over
		else
			vx, vz = MovementMath.Step(vx, vz, input.X, input.Z, params, dt)
		end
		if dead then
			vx, vz = 0, 0 -- frozen where you fell until the respawn
		end

		-- Vertical: gravity, jumping and ground contact.
		local p = CharacterController.DefaultParams()
		p.Stand = if sliding then SLIDE_STAND else STAND
		if sliding then
			p.JumpSpeed *= Config.Slide.JumpBoost -- hopping out of a slide launches you higher (and keeps the speed)
		end
		p.ExtraJumps = 0
		local jump = now < jumpBufferedUntil and not dead
		-- Parkour: walls, wall runs, vaults, mantles; then the body step; then how we landed.
		local move = ParkourController.Before(moves, state, vx, vz, dt, p.Stand, input.Magnitude > 0.1, jump, now)
		vx, vz = move.VX, move.VZ
		if not move.Kinematic then
			p.Gravity *= move.GravityScale
			p.GlideCap = move.FallCap
			local fall = -state.VY
			local landed, jumped = CharacterController.Step(state, vx, vz, dt, p, jump and not move.UsedJump, groundFn, jumpHeld)
			if jumped or move.UsedJump then
				jumpBufferedUntil = 0
			end
			if landed then
				vx, vz = ParkourController.Landed(moves, fall, vx, vz, now)
			end
		elseif move.UsedJump then
			jumpBufferedUntil = 0
		end
		-- Bounce and lift pads launch on the frame any part of your feet is on one (a footprint the body's width swept down,
		-- not one ray from the centre, which fired only once the middle of the body was over the pad, ~4 frames late).
		-- Launching only moves your own body, so there is no round trip to the server.
		if state.Grounded and now >= padReadyAt and not dead then
			groundParams.FilterDescendantsInstances = { character }
			local foot = Config.Contact.PadFootprint
			local under = Workspace:Blockcast(
				CFrame.new(state.X, state.Y, state.Z),
				Vector3.new(foot, 0.5, foot),
				Vector3.new(0, -(p.Stand + 1), 0),
				groundParams
			)
			local launch = ContactMath.PadLaunch(if under then under.Instance:GetAttribute("TileType") else nil)
			if launch then
				padReadyAt = now + Config.Contact.PadCooldown
				CharacterController.Launch(state, launch)
			end
		end

		-- Flow: moves fill it (once, as they start), held moves and sprinting fill it over time, slowing drains it.
		local speed = math.sqrt(vx * vx + vz * vz)
		if moves.Move ~= lastMove then
			if moves.Move == "Stumble" then
				FlowMath.Stumble(flow)
			elseif moves.Move ~= "None" and moves.Move ~= "WallRun" then
				FlowMath.Move(flow, moves.Move, now)
			end
			lastMove = moves.Move
		end
		local doing = if moves.Move == "WallRun"
			then "WallRun"
			elseif sliding then "Slide"
			elseif not state.Grounded then "Air"
			elseif sprintHeld and speed >= params.RunSpeed * 0.95 then "Sprint"
			else nil
		FlowMath.Step(flow, doing, speed, dt, now)

		-- Face where we are going (turning at a limited rate, never snapping). The slide's lean back is in its clip.
		yaw = MovementMath.Face(yaw, vx, vz, state.Grounded, dt)
		root.CFrame = CFrame.new(state.X, state.Y, state.Z) * CFrame.Angles(0, yaw, 0)
		local snap = MovementController.Snapshot
		snap.Speed, snap.VY, snap.Grounded, snap.Sliding, snap.Top = speed, state.VY, state.Grounded, sliding, top
		snap.Yaw = yaw
		snap.Flow = flow.Value / Config.Flow.Max
		if state.Grounded then
			airStart = nil
		else
			airStart = airStart or now
		end
		snap.AirTime = if airStart then now - airStart else 0
		snap.Move, snap.MoveTime, snap.WallSide = moves.Move, now - moves.Started, moves.WallSide
		snap.MoveLength = moves.MoveLength
		snap.Skidding = skidding
		-- Dust and sparks kicked up by the slide (FeedbackController draws them).
		if sliding and now - lastSlideFx > 0.04 then
			lastSlideFx = now
			ClientState.EmitSlideFx(Vector3.new(state.X, state.Y - SLIDE_STAND, state.Z), Vector3.new(vx, 0, vz), speed)
		end
		root.AssemblyLinearVelocity = Vector3.new(vx, state.VY, vz)
		root.AssemblyAngularVelocity = Vector3.zero
	end)
end

local started = false

function MovementController.Start()
	if started then
		return
	end
	started = true

	UserInputService.JumpRequest:Connect(function()
		jumpBufferedUntil = os.clock() + Config.Jump.Buffer
	end)
	-- Whether jump is held: letting go while rising cuts the jump short (a short hop).
	local function trackJump(input: InputObject, down: boolean)
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
			jumpHeld = down
		end
	end
	UserInputService.InputBegan:Connect(function(input)
		trackJump(input, true)
	end)
	UserInputService.InputEnded:Connect(function(input)
		trackJump(input, false)
	end)
	UserInputService.TouchStarted:Connect(function()
		jumpHeld = true -- touch: the jump button cannot be told apart cheaply, so touch jumps are always full
	end)

	-- Sprint: hold Shift / controller left stick click (and an on-screen button on touch devices). Walking otherwise.
	ContextActionService:BindAction("Sprint", function(_, inputState)
		sprintHeld = inputState == Enum.UserInputState.Begin
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3)
	ContextActionService:SetTitle("Sprint", "Sprint")

	-- Slide: hold C / Left Ctrl / controller B (and an on-screen button on touch devices).
	ContextActionService:BindAction("Slide", function(_, inputState)
		slideHeld = inputState == Enum.UserInputState.Begin
		if slideHeld and parkour then
			ParkourController.SlidePressed(parkour, os.clock()) -- pressed just before a hard landing: a roll
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.C, Enum.KeyCode.LeftControl, Enum.KeyCode.ButtonB)
	ContextActionService:SetTitle("Slide", "Slide")

	-- A gift grabbed mid-slide gives some of the speed back, on the frame you touch it.
	local function slidePickup(golden: boolean)
		if sliding and not golden then
			vx, vz = MovementMath.SlidePickup(vx, vz, MovementController.Snapshot.Top)
		end
	end
	ClientState.GiftTouched:Connect(function(_id, _position, golden)
		slidePickup(golden)
	end)

	player.CharacterAdded:Connect(bind)
	if player.Character then
		task.spawn(bind, player.Character)
	end
end

return MovementController
