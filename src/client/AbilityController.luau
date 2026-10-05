-- AbilityController: the class ability on E / X / on-screen button (ContextActionService).
-- Movement runs here for responsiveness; the server validates the cooldown and widens the speed allowance.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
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
	elseif ability.Kind == "Grapple" then
		-- Hook the tile edge nearest the look direction within range, then swing toward it.
		local look = part.CFrame.LookVector
		local best, bestScore = nil, 0.8 -- needs to be roughly ahead (cosine of the angle)
		local plots = Workspace:FindFirstChild("Plots")
		local plot = plots and plots:FindFirstChild(Players.LocalPlayer.Name .. "_Plot")
		for _, child in if plot then plot:GetChildren() else {} do
			if child:IsA("BasePart") and child:GetAttribute("TileType") then
				local offset = child.Position - part.Position
				local flat = Vector3.new(offset.X, 0, offset.Z)
				if flat.Magnitude > 4 and flat.Magnitude <= ability.Range then
					local score = flat.Unit:Dot(Vector3.new(look.X, 0, look.Z).Unit)
					if score > bestScore then
						best, bestScore = child, score
					end
				end
			end
		end
		if best then
			local flat = Vector3.new(best.Position.X - part.Position.X, 0, best.Position.Z - part.Position.Z)
			MovementController.Burst(flat, math.min(70, flat.Magnitude / 0.4))
			part.AssemblyLinearVelocity = Vector3.new(0, 30, 0)
		end
	elseif ability.Kind == "Ghost" then
		-- Cosmetic only: the body fades while the ghost reaches out (the server widens the collect radius).
		local character = Players.LocalPlayer.Character
		if character then
			for _, d in character:GetDescendants() do
				if d:IsA("BasePart") then
					d.Transparency = 0.6
				end
			end
			task.delay(ability.Duration, function()
				for _, d in character:GetDescendants() do
					if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
						d.Transparency = 0
					end
				end
			end)
		end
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
