-- MovementController: replaces Humanoid walking with momentum-based movement (see MovementMath).
-- Runs on the client for instant feel. The server only samples positions to compute Momentum.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MovementMath = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MovementMath"))
local ClientState = require(script.Parent.ClientState)

local MovementController = {}

local player = Players.LocalPlayer
local connection: RBXScriptConnection? = nil

local function bind(character: Model)
	if connection then
		connection:Disconnect()
	end
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	local root = character:WaitForChild("HumanoidRootPart") :: BasePart

	humanoid.WalkSpeed = 0 -- MoveDirection still reports input, we drive the velocity ourselves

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
		local params = MovementMath.ParamsFor(tileType, stance, grounded, ClientState.SpeedMult)
		local dir = humanoid.MoveDirection
		vx, vz = MovementMath.Step(vx, vz, dir.X, dir.Z, params, dt)
		velocity.PlaneVelocity = Vector2.new(vx, vz)
	end)
end

local started = false

function MovementController.Start()
	if started then
		return
	end
	started = true
	player.CharacterAdded:Connect(bind)
	if player.Character then
		task.spawn(bind, player.Character)
	end
end

return MovementController
