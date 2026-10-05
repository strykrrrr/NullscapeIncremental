-- AbilityController: the class ability on E / X / on-screen button (ContextActionService).
-- Movement runs here for responsiveness; the server validates the cooldown and widens the speed allowance.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ClassMath = require(Shared.ClassMath)
local Config = require(Shared.Config)
local ClientState = require(script.Parent.ClientState)
local MovementController = require(script.Parent.MovementController)
local UseAbility = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("UseAbility") :: RemoteEvent

local AbilityController = {}

local readyAt = 0
local gliding = false
local glideStamina = 0

local function equippedAbility()
	local name = ClientState.Classes.Equipped
	return name, Config.Classes[name] and Config.Classes[name].Ability
end

local function root(): BasePart?
	local character = Players.LocalPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function activate(_, state: Enum.UserInputState)
	local name, ability = equippedAbility()
	if not ability then
		return Enum.ContextActionResult.Pass
	end

	if ability.Kind == "Glide" then
		gliding = state == Enum.UserInputState.Begin
		return Enum.ContextActionResult.Sink
	end
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end

	local now = os.clock()
	if now < readyAt then
		return Enum.ContextActionResult.Sink
	end
	local part = root()
	if not part then
		return Enum.ContextActionResult.Sink
	end
	readyAt = now + ClassMath.Cooldown(name, ClientState.Classes.Mastery[name])
	UseAbility:FireServer()

	if ability.Kind == "Sprint" then
		MovementController.AbilitySpeedMult = ability.SpeedMult
		task.delay(ability.Duration, function()
			MovementController.AbilitySpeedMult = 1
		end)
	elseif ability.Kind == "Dash" then
		local look = part.CFrame.LookVector
		local humanoid = Players.LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
		local direction = if humanoid and humanoid.MoveDirection.Magnitude > 0.1 then humanoid.MoveDirection else look
		MovementController.Burst(direction, ability.Distance / 0.25) -- cover the distance in ~0.25 s
	end
	return Enum.ContextActionResult.Sink
end

local started = false

function AbilityController.Start()
	if started then
		return
	end
	started = true
	ContextActionService:BindAction("ClassAbility", activate, true, Enum.KeyCode.E, Enum.KeyCode.ButtonX)
	ContextActionService:SetTitle("ClassAbility", "Ability")

	-- Kite glide: hold to slow the fall; stamina refills while on the ground.
	game:GetService("RunService").Heartbeat:Connect(function(dt)
		local _, ability = equippedAbility()
		local part = root()
		if not part or not ability or ability.Kind ~= "Glide" then
			return
		end
		local humanoid = Players.LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
		local airborne = humanoid and humanoid.FloorMaterial == Enum.Material.Air
		if gliding and airborne and glideStamina > 0 then
			glideStamina -= dt
			local v = part.AssemblyLinearVelocity
			if v.Y < -10 then
				part.AssemblyLinearVelocity = Vector3.new(v.X, -10, v.Z)
			end
		elseif not airborne then
			glideStamina = math.min(ability.Stamina, glideStamina + dt)
		end
	end)
end

-- Kite refills stamina by collecting gifts; CollectController may call this.
function AbilityController.RefillGlide(amount: number)
	local _, ability = equippedAbility()
	if ability and ability.Kind == "Glide" then
		glideStamina = math.min(ability.Stamina, glideStamina + amount)
	end
end

return AbilityController
