-- MovementController: replaces Humanoid walking with momentum-based movement (see MovementMath).
-- Runs on the client for instant feel. The server only samples positions to compute Momentum.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local ItemMath = require(Shared.ItemMath)
local MovementMath = require(Shared.MovementMath)
local ClientState = require(script.Parent.ClientState)

local MovementController = {}

local player = Players.LocalPlayer
local connection: RBXScriptConnection? = nil

local stunnedUntil = 0
local BASE_GRAVITY = 196.2

-- Temporary effects set by AbilityController.
MovementController.AbilitySpeedMult = 1 -- e.g. Runner sprint x2
local pendingBurst: Vector3? = nil

-- Instantly adds horizontal speed (Vaulter dash): distance / duration along `direction`.
function MovementController.Burst(direction: Vector3, speed: number)
	pendingBurst = Vector3.new(direction.X, 0, direction.Z).Unit * speed
end

local function bind(character: Model)
	if connection then
		connection:Disconnect()
	end
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	local root = character:WaitForChild("HumanoidRootPart") :: BasePart

	humanoid.WalkSpeed = 0
	-- Spring Boots: a second jump in mid-air.
	local doubleUsed = false
	humanoid.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Landed or new == Enum.HumanoidStateType.Running then
			doubleUsed = false
		elseif new == Enum.HumanoidStateType.Jumping then
			doubleUsed = false
		end
	end)
	UserInputService.JumpRequest:Connect(function()
		if ItemMath.HasDoubleJump(ClientState.Items) and humanoid.FloorMaterial == Enum.Material.Air and not doubleUsed then
			doubleUsed = true
			humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
		end
	end) -- MoveDirection still reports input, we drive the velocity ourselves

	local attachment = Instance.new("Attachment")
	attachment.Name = "MovementAttachment"
	attachment.Parent = root
	local velocity = Instance.new("LinearVelocity")
	velocity.Attachment0 = attachment
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	velocity.PrimaryTangentAxis = Vector3.xAxis
	velocity.SecondaryTangentAxis = Vector3.zAxis
	velocity.PlaneVelocity = Vector2.zero
	velocity.MaxForce = 1e6
	velocity.Parent = root

	local rayParams = RaycastParams.new()
	rayParams.FilterDescendantsInstances = { character }
	rayParams.FilterType = Enum.RaycastFilterType.Exclude

	local vx, vz = 0, 0
	connection = RunService.PreSimulation:Connect(function(dt)
		local hit = Workspace:Raycast(root.Position, Vector3.new(0, -5, 0), rayParams)
		local tileType = if hit then hit.Instance:GetAttribute("TileType") else nil
		local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
		local stance = ClientState.Settings.Stance
		local class = Config.Classes[ClientState.Classes.Equipped]
		local speedMult = ItemMath.SpeedMult(ClientState.Items) * (class.Passive.SpeedMult or 1) * MovementController.AbilitySpeedMult
		local params = MovementMath.ParamsFor(tileType, stance, grounded, speedMult)
		params.AirControl = ItemMath.AirControl(ClientState.Items)
		if pendingBurst then
			vx, vz = pendingBurst.X, pendingBurst.Z
			pendingBurst = nil
		end
		local dir = humanoid.MoveDirection
		if os.clock() < stunnedUntil then
			dir = Vector3.zero -- stunned by a false beacon: no input
		end
		-- Heavy Air curse: lower gravity (harder to land).
		Workspace.Gravity = if table.find(ClientState.Curses.Active, "HeavyAir") then BASE_GRAVITY * 0.6 else BASE_GRAVITY
		vx, vz = MovementMath.Step(vx, vz, dir.X, dir.Z, params, dt)
		velocity.PlaneVelocity = Vector2.new(vx, vz)
	end)
end

local started = false

local function hookEvents()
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
end

function MovementController.Start()
	if started then
		return
	end
	started = true
	hookEvents()
	player.CharacterAdded:Connect(bind)
	if player.Character then
		task.spawn(bind, player.Character)
	end
end

return MovementController
