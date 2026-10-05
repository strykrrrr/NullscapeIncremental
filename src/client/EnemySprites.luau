-- EnemySprites: draws sprite enemies. The server owns an invisible hitbox part per enemy (tagged "EnemySprite", with `Enemy`
-- and `State` attributes) and only moves it; this controller floats a billboard over it, steps a sprite-sheet flipbook at
-- 8-12 fps (ImageRectOffset), and reacts to `State`: on Telegraph the sprite gets a red glow behind it and a short cue sound,
-- so threats are learned by eye and by ear. Billboards ignore scene lighting (LightInfluence 0).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local VisualStyle = require(Shared.VisualStyle)
local ClientState = require(script.Parent.ClientState)
local SpriteSheet = require(script.Parent.SpriteSheet)

local EnemySprites = {}

local TAG = "EnemySprite"
local GLOW_PULSE_HZ = 3

type Sprite = {
	Part: BasePart,
	Image: ImageLabel?,
	Glow: Frame,
	Sheet: SpriteSheet.Sheet?,
	Fps: number,
	Phase: number, -- flipbook offset so enemies of one type do not animate in lockstep
	Frame: number,
	Telegraphing: boolean,
	Watch: RBXScriptConnection,
}

local sprites: { [BasePart]: Sprite } = {}
local stepper: RBXScriptConnection? = nil

-- A short, positional cue, pitched per enemy. The sound is a placeholder until original audio exists.
local function playCue(part: BasePart, pitch: number)
	local cfg = Config.EnemySprites
	local sound = Instance.new("Sound")
	sound.SoundId = cfg.CueSound
	sound.Volume = cfg.CueVolume
	sound.PlaybackSpeed = pitch
	sound.RollOffMaxDistance = cfg.CueRange
	sound.Parent = part
	sound:Play()
	task.delay(3, function()
		sound:Destroy()
	end)
end

-- Used when no sprite sheet can be made: one flat silhouette with its red eye, so the enemy is never invisible.
local function plainFallback(parent: Instance)
	local body = Instance.new("Frame")
	body.Size = UDim2.fromScale(0.8, 0.8)
	body.Position = UDim2.fromScale(0.1, 0.1)
	body.BackgroundColor3 = VisualStyle.Palette.EnemyInk
	body.BorderSizePixel = 0
	body.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.3, 0)
	corner.Parent = body
	local eye = Instance.new("Frame")
	eye.Size = UDim2.fromScale(0.25, 0.25)
	eye.Position = UDim2.fromScale(0.375, 0.35)
	eye.BackgroundColor3 = VisualStyle.Palette.SignalRed
	eye.BorderSizePixel = 0
	eye.Parent = body
	local eyeCorner = Instance.new("UICorner")
	eyeCorner.CornerRadius = UDim.new(1, 0)
	eyeCorner.Parent = eye
end

local function setFrame(sprite: Sprite, frame: number)
	if sprite.Image and sprite.Sheet and sprite.Frame ~= frame then
		sprite.Frame = frame
		sprite.Image.ImageRectOffset = Vector2.new((frame - 1) * sprite.Sheet.Cell, 0)
	end
end

local function step()
	local now = os.clock()
	local glowOn = not ClientState.Settings.ReduceEffects
	for part, sprite in sprites do
		if not part.Parent then
			continue
		end
		if sprite.Sheet then
			setFrame(sprite, (math.floor(now * sprite.Fps + sprite.Phase) % sprite.Sheet.Frames) + 1)
		end
		if sprite.Telegraphing then
			local pulse = if glowOn then 0.5 + 0.5 * math.sin(now * GLOW_PULSE_HZ * math.pi * 2) else 0.5
			sprite.Glow.BackgroundTransparency = Config.EnemySprites.GlowTransparency + 0.25 * pulse
		else
			sprite.Glow.BackgroundTransparency = 1
		end
	end
end

local function remove(part: BasePart)
	local sprite = sprites[part]
	if sprite then
		sprite.Watch:Disconnect()
		sprites[part] = nil
	end
	if stepper and next(sprites) == nil then
		stepper:Disconnect()
		stepper = nil
	end
end

local function attach(part: BasePart)
	local id = part:GetAttribute("Enemy")
	local art = Config.EnemyArt[id]
	if sprites[part] or not art then
		return
	end
	local cfg = Config.EnemySprites
	local sheet = SpriteSheet.Get(id)

	local gui = Instance.new("BillboardGui")
	gui.Name = "Sprite"
	gui.Adornee = part
	gui.Size = UDim2.fromScale(art.Width, art.Height) -- scale = studs
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.MaxDistance = cfg.MaxDistance
	gui.ResetOnSpawn = false

	local glow = Instance.new("Frame")
	glow.Name = "Glow"
	glow.AnchorPoint = Vector2.new(0.5, 0.5)
	glow.Position = UDim2.fromScale(0.5, 0.5)
	glow.Size = UDim2.fromScale(cfg.GlowSize, cfg.GlowSize)
	glow.BackgroundColor3 = VisualStyle.Palette.SignalRed
	glow.BackgroundTransparency = 1
	glow.BorderSizePixel = 0
	glow.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = glow

	local image: ImageLabel? = nil
	if sheet then
		image = Instance.new("ImageLabel")
		image.Name = "Art"
		image.BackgroundTransparency = 1
		image.Size = UDim2.fromScale(1, 1)
		image.ImageContent = sheet.Content
		image.ImageRectSize = Vector2.new(sheet.Cell, sheet.Cell)
		image.ImageRectOffset = Vector2.zero
		image.ResampleMode = Enum.ResamplerMode.Pixelated
		image.Parent = gui
	else
		plainFallback(gui)
	end
	gui.Parent = part

	local sprite: Sprite
	sprite = {
		Part = part,
		Image = image,
		Glow = glow,
		Sheet = sheet,
		Fps = art.Fps,
		Phase = math.random() * cfg.Frames,
		Frame = 1,
		Telegraphing = part:GetAttribute("State") == "Telegraph",
		Watch = part:GetAttributeChangedSignal("State"):Connect(function()
			local telegraphing = part:GetAttribute("State") == "Telegraph"
			if telegraphing and not sprite.Telegraphing then
				playCue(part, art.CuePitch or 1)
			end
			sprite.Telegraphing = telegraphing
		end),
	}
	sprites[part] = sprite
	if not stepper then
		stepper = RunService.RenderStepped:Connect(step)
	end
end

function EnemySprites.Start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(attach)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(remove)
	for _, part in CollectionService:GetTagged(TAG) do
		attach(part)
	end
end

return EnemySprites
