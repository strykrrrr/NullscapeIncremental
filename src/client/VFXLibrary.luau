-- VFXLibrary: turns the effect definitions in Config.VFX into templates in ReplicatedStorage/VFX (built locally on this
-- client, so colours come from VisualStyle and nothing replicates). A template is an invisible anchored part with a
-- "Point" attachment: point layers are ParticleEmitters on the attachment, Area layers are box emitters on the part,
-- plus an optional PointLight. Emitters never run on their own (Rate 0); VFXController bursts them with :Emit.
-- Called only by VFXController.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local VisualStyle = require(Shared.VisualStyle)

local VFXLibrary = {}

local SIZE_PEAK_AT = 0.25 -- size grows fast to its peak, then shrinks

local function color(name: string): Color3
	local value = VisualStyle.Palette[name]
	if not value then
		warn("[VFX] unknown palette colour " .. tostring(name))
		return VisualStyle.Palette.Text
	end
	return value
end

local function range(pair: { number }): NumberRange
	return NumberRange.new(pair[1], pair[2])
end

local function emitter(layer): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = layer.Name
	e.Enabled = false
	e.Rate = 0
	e.Texture = Config.VFX.Textures[layer.Texture]
	e.Color = ColorSequence.new(color(layer.Color))
	e.Lifetime = range(layer.Lifetime)
	e.Speed = range(layer.Speed)
	e.SpreadAngle = Vector2.new(layer.Spread, layer.Spread)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, layer.Size[1]),
		NumberSequenceKeypoint.new(SIZE_PEAK_AT, layer.Size[2]),
		NumberSequenceKeypoint.new(1, layer.Size[3]),
	})
	local alpha, hold = layer.Alpha or 0, layer.Hold or 0.3
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, alpha),
		NumberSequenceKeypoint.new(hold, alpha),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Drag = layer.Drag or 0
	e.Acceleration = Vector3.new(0, layer.Rise or 0, 0)
	e.LightEmission = layer.LightEmission or 0
	e.Brightness = layer.Brightness or 1
	e.LightInfluence = 0
	e.Rotation = range(layer.Rotation or { 0, 0 })
	e.RotSpeed = range(layer.RotSpeed or { 0, 0 })
	e.EmissionDirection = Enum.NormalId.Top
	local flipbook = Config.VFX.Flipbooks[layer.Texture]
	if flipbook then
		-- A sprite sheet (the anime-style impact, slash): play its frames once over each particle's life.
		e.FlipbookLayout = Enum.ParticleFlipbookLayout[flipbook.Layout]
		e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	end
	if layer.Orientation then
		e.Orientation = Enum.ParticleOrientation[layer.Orientation]
	end
	if layer.Squash then
		e.Squash = NumberSequence.new(layer.Squash)
	end
	if layer.Area then
		e.Shape = Enum.ParticleEmitterShape.Box
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	end
	return e
end

local function build(name: string, effect): BasePart
	local holder = Instance.new("Part")
	holder.Name = name
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanTouch = false
	holder.CanQuery = false
	holder.CastShadow = false
	holder.Transparency = 1
	holder.Size = Vector3.one * Config.VFX.HolderSize
	local point = Instance.new("Attachment")
	point.Name = "Point"
	point.Parent = holder
	for _, layer in effect.Layers do
		emitter(layer).Parent = if layer.Area then holder else point
	end
	if effect.Light then
		local light = Instance.new("PointLight")
		light.Color = color(effect.Light.Color)
		light.Range = effect.Light.Range
		light.Brightness = 0
		light.Shadows = false
		light.Parent = point
	end
	return holder
end

-- Builds every template once and returns the folder (ReplicatedStorage/VFX).
function VFXLibrary.Build(): Folder
	local folder = ReplicatedStorage:FindFirstChild("VFX") :: Folder?
	if not folder then
		local created = Instance.new("Folder")
		created.Name = "VFX"
		created.Parent = ReplicatedStorage
		folder = created
	end
	assert(folder, "VFX folder")
	for name, effect in Config.VFX.Effects do
		if not folder:FindFirstChild(name) then
			build(name, effect).Parent = folder
		end
	end
	return folder
end

return VFXLibrary
