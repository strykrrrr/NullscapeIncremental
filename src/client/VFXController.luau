-- VFXController: the one client entry point for effects. `Play(name, cframe, params)` takes a pooled copy of the effect's
-- template (VFXLibrary), bursts each layer with :Emit at its delay, pulses its light, punches the camera for your own big
-- moments, and returns the copy to the pool after the effect's Life. It also plays what the server sends over PlayVFX.
-- Budgets (VFXMath): other players' effects thin out with distance, Reduce Effects halves counts and drops secondary
-- layers and camera feedback, and the live-particle cap trims bursts. Never decides game outcomes.
-- Called by FeedbackController (pickups, tiles) and the PlayVFX remote.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local VFXMath = require(Shared.VFXMath)
local ClientState = require(script.Parent.ClientState)
local VFXLibrary = require(script.Parent.VFXLibrary)
local PlayVFX = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PlayVFX") :: RemoteEvent

local VFXController = {}

export type Params = {
	Own: boolean?, -- the local player's own effect: full count wherever it is, camera feedback allowed
	Size: Vector3?, -- the box Area layers emit across (defaults to the effect's Area)
}

local cfg = Config.VFX
local templates: Folder
local live: Folder -- pooled copies in the world
local free: { [string]: { BasePart } } = {}
local created: { [string]: number } = {}
local liveParticles = 0
local started = false

local function reduced(): boolean
	return ClientState.Settings.ReduceEffects == true
end

local function acquire(name: string): BasePart?
	local pool = free[name]
	if pool and #pool > 0 then
		return table.remove(pool)
	end
	if (created[name] or 0) >= cfg.PoolPerEffect then
		return nil -- every copy is still playing: skip rather than pile up
	end
	local template = templates:FindFirstChild(name) :: BasePart?
	if not template then
		return nil
	end
	created[name] = (created[name] or 0) + 1
	local copy = template:Clone()
	copy.Parent = live
	return copy
end

local function release(name: string, holder: BasePart)
	free[name] = free[name] or {}
	table.insert(free[name], holder)
end

-- Bursts one layer, trimmed to the live-particle budget, and frees its share of the budget when its particles die.
local function emit(holder: BasePart, layer, scale: number)
	local point = holder:FindFirstChild("Point")
	local e = (holder:FindFirstChild(layer.Name) or (point and point:FindFirstChild(layer.Name))) :: ParticleEmitter?
	if not e then
		return
	end
	local count = VFXMath.Fit(VFXMath.Count(layer.Count, scale), liveParticles, cfg.Budget.LiveParticles)
	if count <= 0 then
		return
	end
	liveParticles += count
	live:SetAttribute("Particles", liveParticles) -- readable from Studio when checking the budget
	e:Emit(count)
	task.delay(layer.Lifetime[2], function()
		liveParticles -= count
		live:SetAttribute("Particles", liveParticles)
	end)
end

local function pulseLight(holder: BasePart, light)
	local point = holder:FindFirstChild("Point")
	local pointLight = point and point:FindFirstChildOfClass("PointLight")
	if pointLight then
		pointLight.Brightness = light.Brightness
		local info = TweenInfo.new(light.Seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(pointLight, info, { Brightness = 0 }):Play()
	end
end

-- A short FOV kick; MovementController eases the FOV back to its speed target every frame.
local function punchCamera(degrees: number)
	local camera = Workspace.CurrentCamera
	if camera then
		camera.FieldOfView = math.min(camera.FieldOfView + degrees, 120)
	end
end

local function cameraDistance(position: Vector3): number
	local camera = Workspace.CurrentCamera
	return if camera then (camera.CFrame.Position - position).Magnitude else 0
end

-- The box Area layers emit across: the caller's (a tile's footprint), else the effect's own, else a point.
local function holderSize(effect, params: Params?): Vector3
	if params and params.Size then
		return params.Size
	elseif effect.Area then
		return Vector3.new(effect.Area[1], effect.Area[2], effect.Area[3])
	end
	return Vector3.one * cfg.HolderSize
end

function VFXController.Play(name: string, cframe: CFrame, params: Params?)
	local effect = cfg.Effects[name]
	if not started or not effect then
		return
	end
	local own = params ~= nil and params.Own == true
	local reduce = reduced()
	local scale = VFXMath.Scale(if own then 0 else cameraDistance(cframe.Position), reduce, cfg.Budget)
	if scale <= 0 then
		return
	end
	local holder = acquire(name)
	if not holder then
		return
	end
	holder.Size = holderSize(effect, params)
	holder.CFrame = cframe
	for _, layer in effect.Layers do
		if VFXMath.LayerOn(layer, reduce) then
			if layer.Delay then
				task.delay(layer.Delay, emit, holder, layer, scale)
			else
				emit(holder, layer, scale)
			end
		end
	end
	if effect.Light then
		pulseLight(holder, effect.Light)
	end
	if effect.Camera and own and not reduce then
		punchCamera(effect.Camera.FovPunch)
	end
	task.delay(effect.Life, release, name, holder)
end

function VFXController.Start()
	if started then
		return
	end
	started = true
	templates = VFXLibrary.Build()
	live = Instance.new("Folder")
	live.Name = "VFX"
	live.Parent = Workspace

	-- Effects other players caused, or plot events (collapse, bank). The server sends only known ids and positions; check
	-- the types anyway, and unknown names are ignored by Play.
	PlayVFX.OnClientEvent:Connect(function(name, position, own)
		if type(name) == "string" and typeof(position) == "Vector3" then
			VFXController.Play(name, CFrame.new(position), { Own = own == true })
		end
	end)
end

return VFXController
