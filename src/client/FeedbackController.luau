-- FeedbackController: juice. Gift bob and spin, pickup pops (floating numbers, plus particle effects through
-- VFXController), the knocked-out screen with its respawn countdown, hit flashes and the "dazed" tag. Purely visual: it
-- reads server events and never decides outcomes. "Reduce effects" (Settings) turns off sparks, flashes and the bob.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Formatter = require(Shared.Formatter)
local SurgeMath = require(Shared.SurgeMath)
local VisualStyle = require(Shared.VisualStyle)
local PlotLocator = require(script.Parent.PlotLocator)
local UIScaler = require(script.Parent.UIScaler)
local ClientState = require(script.Parent.ClientState)
local MovementController = require(script.Parent.MovementController)
local VFXController = require(script.Parent.VFXController)

local Palette = VisualStyle.Palette
local FeedbackController = {}

local player = Players.LocalPlayer
local gui: ScreenGui
local deathFrame: Frame
local deathTitle: TextLabel
local deathBody: TextLabel
local flash: Frame
local dazeLabel: TextLabel
local surgeBar: Frame
local surgeFill: Frame
local surgeLabel: TextLabel

type Anim = { Kind: string, Part: Part, Age: number, Life: number, From: Vector3?, Label: TextLabel? }
local anims: { Anim } = {}
local giftBase: { [Instance]: Vector3 } = {}
local giftParts: { [Instance]: { { Part: BasePart, Offset: CFrame } } } = {} -- a gift's other parts, relative to its body

local function fmt(value): string
	return Formatter.format(value, ClientState.Settings.NumberFormat)
end

local function reduced(): boolean
	return ClientState.Settings.ReduceEffects == true
end

-- ===== Pickup pops =====

local function floatingText(position: Vector3, text: string, color: Color3, size: number)
	local part = Instance.new("Part")
	part.Name = "PickupPop"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Position = position + Vector3.new(0, 2, 0)
	part.Parent = Workspace

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(160, 40)
	billboard.AlwaysOnTop = true
	billboard.Adornee = part
	billboard.Parent = part
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.BuilderSansExtraBold
	label.TextSize = size
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.4
	label.Text = text
	label.Parent = billboard

	table.insert(anims, { Kind = "text", Part = part, Age = 0, Life = 0.85, Label = label })
end

local function onPickup(info)
	local variantColor = if info.Variant then VisualStyle.VariantColors[info.Variant] else nil
	local color = if info.Golden then Palette.Gold elseif variantColor then variantColor else Palette.Text
	local text = "+" .. fmt(info.Value)
	if info.Golden then
		text ..= if info.AtRisk then " Gold (bank it!)" else " Gold"
	end
	local size = if info.Golden or info.Variant then 26 else math.clamp(18 + (info.Combo or 0) * 0.15, 18, 26)
	floatingText(info.Pos, text, color, size)
	if not info.Predicted then -- a touched gift already played its effect on the frame of the touch
		VFXController.Play(if info.Golden then "GoldenPickup" else "GiftPickup", CFrame.new(info.Pos), { Own = true })
	end
end

-- ===== Tiles about to break: shake, flash red, and a "!" =====
-- The server tags a tile Crumbling (with CrumbleSeconds) the moment its countdown starts. The warning grows over that time:
-- the tile shakes harder and flashes faster, and a "!" appears above it, so you can always see what is going next.
-- The warning starts with a crack effect; when the tile stops being floor it bursts into shards and fades out as it falls.

type Warned = {
	Start: number,
	Seconds: number,
	Base: CFrame,
	Colors: { [BasePart]: Color3 },
	Marker: BillboardGui?,
	MarkerLabel: TextLabel?,
	DroppedAt: number?,
	Parts: { BasePart }?,
}
local warnedTiles: { [Instance]: Warned } = {}

local function makeMarker(part: Part): (BillboardGui, TextLabel)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "CrumbleWarning"
	billboard.Size = UDim2.fromOffset(60, 60)
	billboard.StudsOffset = Vector3.new(0, 5, 0)
	billboard.AlwaysOnTop = true
	billboard.Adornee = part
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.BuilderSansExtraBold
	label.TextSize = 54
	label.Text = "!"
	label.TextColor3 = Palette.SignalRed
	label.TextStrokeTransparency = 0.2
	label.Parent = billboard
	billboard.Parent = part
	return billboard, label
end

-- Every visible part of a tile (body, inset, chamfers, steps) with its own colour, so the whole tile can flash red.
local function tileColors(tile: BasePart): { [BasePart]: Color3 }
	local colors = { [tile] = tile.Color }
	for _, descendant in tile:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Name ~= "Pillar" then
			colors[descendant] = descendant.Color
		end
	end
	return colors
end

-- A tile's resting top face and footprint: where its crack and drop effects emit from.
local function playTileEffect(name: string, info: Warned, tile: BasePart)
	local size = tile.Size
	VFXController.Play(name, info.Base * CFrame.new(0, size.Y / 2, 0), { Own = true, Size = Vector3.new(size.X, 0.5, size.Z) })
end

-- The tile has gone: shard burst once, then fade every part of it (pillar included) out while it falls.
local function fadeDroppedTile(info: Warned, tile: BasePart, now: number)
	if not info.DroppedAt then
		info.DroppedAt = now
		local parts = { tile }
		for _, descendant in tile:GetDescendants() do
			if descendant:IsA("BasePart") then
				table.insert(parts, descendant)
			end
		end
		info.Parts = parts
		playTileEffect("TileDrop", info, tile)
	end
	local fade = math.clamp((now - (info.DroppedAt or now)) / Config.VFX.TileFadeSeconds, 0, 1)
	for _, part in info.Parts or {} do
		part.LocalTransparencyModifier = fade
	end
end

local function animateTileWarnings()
	local plot = PlotLocator.Current()
	if not plot then
		return
	end
	local now = os.clock()
	local soft = reduced()
	for _, tile in plot:GetChildren() do
		if tile:GetAttribute("Crumbling") and tile:IsA("BasePart") then
			local info = warnedTiles[tile]
			if not info then
				info = {
					Start = now,
					Seconds = tile:GetAttribute("CrumbleSeconds") or Config.TileWarning.Lead,
					Base = tile.CFrame,
					Colors = tileColors(tile),
				}
				warnedTiles[tile] = info
				playTileEffect("TileCrack", info, tile)
			end
			if tile:GetAttribute("Solid") == false then
				-- It has gone: stop shaking, let physics take it. (The "!" disappears with the part.)
				if info.Marker then
					info.Marker.Enabled = false
				end
				fadeDroppedTile(info, tile, now)
			else
				local progress = math.clamp((now - info.Start) / info.Seconds, 0, 1)
				local pulse = 0.5 + 0.5 * math.sin(now * (8 + 18 * progress))
				-- Red gets stronger and flashes faster as the drop gets closer. Reduce-effects keeps a steady tint, no shake.
				local amount = if soft then 0.55 else 0.25 + 0.55 * pulse * (0.4 + 0.6 * progress)
				for part, color in info.Colors do
					part.Color = color:Lerp(Palette.SignalRed, amount)
				end
				if not soft then
					local shake = 0.05 + 0.35 * progress
					tile.CFrame = info.Base
						+ Vector3.new((math.random() - 0.5) * shake, (math.random() - 0.5) * shake * 0.4, (math.random() - 0.5) * shake)
				end
				if progress > 0.3 then
					if not info.Marker then
						info.Marker, info.MarkerLabel = makeMarker(tile)
					end
					if info.MarkerLabel then
						info.MarkerLabel.TextTransparency = 0.5 - 0.5 * pulse
					end
				end
			end
		end
	end
	for tile in warnedTiles do
		if not tile.Parent then
			warnedTiles[tile] = nil
		end
	end
end

-- ===== Slide dust: a spray of grit behind you, brighter the faster you go =====

local function slideDust(position: Vector3, direction: Vector3, speed: number)
	if reduced() then
		return
	end
	local back = if direction.Magnitude > 0.1 then -direction.Unit else Vector3.new(0, 0, 1)
	for i = 1, 2 do
		local part = Instance.new("Part")
		part.Name = "SlideDust"
		part.Shape = Enum.PartType.Ball
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		local size = 0.5 + math.random() * 0.5
		part.Size = Vector3.new(size, size, size)
		part.Color = if speed > 28 then Palette.Amber else Palette.Ice
		part.Material = VisualStyle.Materials.Emissive
		local side = Vector3.new(-back.Z, 0, back.X) * ((math.random() - 0.5) * 1.6)
		part.Position = position + back * (0.8 * i) + side
		part.Parent = Workspace
		table.insert(anims, { Kind = "dust", Part = part, Age = 0, Life = 0.35, From = part.Position })
	end
end

-- ===== Gifts: gentle bob and spin so they read as pickups =====

local function animateGifts(dt: number)
	if reduced() then
		return
	end
	local plot = PlotLocator.Current()
	if not plot then
		return
	end
	local t = os.clock()
	local gift = Config.Props.Gift
	for _, child in plot:GetChildren() do
		local id = child:GetAttribute("GiftId")
		if id and child:IsA("BasePart") then
			local base = giftBase[child]
			if not base then
				base = child.Position
				giftBase[child] = base
				-- The ribbon and bow are anchored children, so they are moved along with the body each frame.
				local rest = child.CFrame
				local others = {}
				for _, descendant in child:GetDescendants() do
					if descendant:IsA("BasePart") then
						table.insert(others, { Part = descendant, Offset = rest:ToObjectSpace(descendant.CFrame) })
					end
				end
				giftParts[child] = others
			end
			local bob = math.sin(t * gift.BobSpeed + id) * gift.BobAmplitude
			local placed = CFrame.new(base + Vector3.new(0, bob, 0)) * CFrame.Angles(0, t * gift.SpinSpeed + id, 0)
			child.CFrame = placed
			for _, other in giftParts[child] do
				other.Part.CFrame = placed * other.Offset
			end
			if child:GetAttribute("Variant") == "Prism" then
				-- The prism gift is the only rainbow object in the game, and the cycle stays on the gift itself.
				child.Color = Color3.fromHSV((t * gift.PrismHueSpeed + id * 0.1) % 1, 0.35, 1)
			end
		end
	end
	-- Forget gifts that have been collected.
	for part in giftBase do
		if not part.Parent then
			giftBase[part] = nil
			giftParts[part] = nil
		end
	end
	_ = dt
end

local function stepAnims(dt: number)
	for i = #anims, 1, -1 do
		local a = anims[i]
		a.Age += dt
		local f = math.min(1, a.Age / a.Life)
		if a.Kind == "text" then
			a.Part.Position += Vector3.new(0, 6 * dt, 0)
			if a.Label then
				a.Label.TextTransparency = f * f
				a.Label.TextStrokeTransparency = 0.4 + 0.6 * f
			end
		elseif a.Kind == "dust" and a.From then
			a.Part.Position = a.From + Vector3.new(0, f * 1.4, 0)
			a.Part.Transparency = f
		end
		if f >= 1 or not a.Part.Parent then
			a.Part:Destroy()
			table.remove(anims, i)
		end
	end
end

-- ===== Getting knocked out =====

local deathUntil = 0
local deathInfo: { [string]: any }? = nil

local REASONS = {
	Fell = "YOU FELL",
	Echo = "THE ECHO CAUGHT YOU",
	Blinker = "THE BLINKER GOT YOU",
	Warden = "THE WARDEN STRUCK",
}

local function onDeath(info)
	deathInfo = info
	deathUntil = os.clock() + info.Seconds
	deathTitle.Text = REASONS[info.Reason] or "KNOCKED OUT"
	deathFrame.Visible = true
end

local function refreshDeath()
	if not deathInfo then
		return
	end
	local left = deathUntil - os.clock()
	if left <= 0 then
		deathFrame.Visible = false
		deathInfo = nil
		return
	end
	local info = deathInfo
	local lines = { string.format("Respawning in %.1f s", left) }
	if info.Streak and info.Streak > 1 then
		table.insert(lines, string.format("Deaths in a row: %d  (longer wait each time)", info.Streak))
	end
	if info.QuotaLost and info.QuotaLost > 0 then
		table.insert(lines, string.format("Dropped %d gifts of this round's progress", info.QuotaLost))
	end
	if info.GoldLost then
		table.insert(lines, "Collapse Gold lost")
	end
	table.insert(lines, "You will be dazed for a few seconds")
	deathBody.Text = table.concat(lines, "\n")
	deathFrame.BackgroundTransparency = 0.55 + 0.1 * math.sin(os.clock() * 6)
end

-- ===== Hit flash and daze tag =====

local function flashScreen(color: Color3)
	if reduced() then
		return
	end
	flash.BackgroundColor3 = color
	flash.BackgroundTransparency = 0.45
	flash.Visible = true
	task.delay(0.18, function()
		flash.Visible = false
	end)
end

local started = false

function FeedbackController.Start()
	if started then
		return
	end
	started = true

	gui = Instance.new("ScreenGui")
	gui.Name = "Feedback"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 20

	flash = Instance.new("Frame")
	flash.Size = UDim2.fromScale(1, 1)
	flash.BorderSizePixel = 0
	flash.Visible = false
	flash.Parent = gui

	deathFrame = Instance.new("Frame")
	deathFrame.Size = UDim2.fromScale(1, 1)
	deathFrame.BackgroundColor3 = Palette.SignalRed
	deathFrame.BackgroundTransparency = 0.55
	deathFrame.BorderSizePixel = 0
	deathFrame.Visible = false
	deathFrame.Parent = gui

	deathTitle = Instance.new("TextLabel")
	deathTitle.BackgroundTransparency = 1
	deathTitle.Font = Enum.Font.BuilderSansExtraBold
	deathTitle.TextSize = 54
	deathTitle.TextColor3 = Palette.Text
	deathTitle.TextStrokeTransparency = 0.3
	deathTitle.AnchorPoint = Vector2.new(0.5, 0.5)
	deathTitle.Position = UDim2.fromScale(0.5, 0.4)
	deathTitle.Size = UDim2.fromOffset(900, 70)
	deathTitle.Parent = deathFrame

	deathBody = Instance.new("TextLabel")
	deathBody.BackgroundTransparency = 1
	deathBody.Font = Enum.Font.BuilderSansMedium
	deathBody.TextSize = 22
	deathBody.TextColor3 = Palette.Text
	deathBody.TextWrapped = true
	deathBody.AnchorPoint = Vector2.new(0.5, 0)
	deathBody.Position = UDim2.fromScale(0.5, 0.48)
	deathBody.Size = UDim2.fromOffset(700, 140)
	deathBody.Parent = deathFrame

	dazeLabel = Instance.new("TextLabel")
	dazeLabel.BackgroundTransparency = 1
	dazeLabel.Font = Enum.Font.BuilderSansBold
	dazeLabel.TextSize = 22
	dazeLabel.TextColor3 = Palette.Amber
	dazeLabel.Text = "DAZED - slowed for a moment"
	dazeLabel.AnchorPoint = Vector2.new(0.5, 0)
	dazeLabel.Position = UDim2.fromScale(0.5, 0.62)
	dazeLabel.Size = UDim2.fromOffset(500, 30)
	dazeLabel.Visible = false
	dazeLabel.Parent = gui

	-- Surge meter above the beacon hint: chain gifts to keep it full. Slide hint underneath.
	surgeBar = Instance.new("Frame")
	surgeBar.BackgroundColor3 = Palette.VoidMist
	surgeBar.BorderSizePixel = 0
	surgeBar.AnchorPoint = Vector2.new(0.5, 1)
	surgeBar.Position = UDim2.new(0.5, 0, 1, -86)
	surgeBar.Size = UDim2.fromOffset(240, 10)
	surgeBar.Parent = gui
	surgeFill = Instance.new("Frame")
	surgeFill.BackgroundColor3 = Palette.Amber
	surgeFill.BorderSizePixel = 0
	surgeFill.Size = UDim2.fromScale(0, 1)
	surgeFill.Parent = surgeBar
	surgeLabel = Instance.new("TextLabel")
	surgeLabel.BackgroundTransparency = 1
	surgeLabel.Font = Enum.Font.BuilderSansBold
	surgeLabel.TextSize = 13
	surgeLabel.TextColor3 = Palette.Subtext
	surgeLabel.Text = "SURGE - chain gifts to go faster      hold SHIFT / C / B to slide"
	surgeLabel.AnchorPoint = Vector2.new(0.5, 1)
	surgeLabel.Position = UDim2.new(0.5, 0, 1, -98)
	surgeLabel.Size = UDim2.fromOffset(460, 16)
	surgeLabel.Parent = gui

	UIScaler.Attach(gui, true)
	gui.Parent = player:WaitForChild("PlayerGui")

	ClientState.Pickup:Connect(onPickup)
	ClientState.GiftTouched:Connect(function(_id, position, golden)
		VFXController.Play(if golden then "GoldenPickup" else "GiftPickup", CFrame.new(position), { Own = true })
	end)
	ClientState.SlideFx:Connect(slideDust)
	ClientState.Died:Connect(function(info)
		onDeath(info)
		flashScreen(Palette.SignalRed)
	end)
	ClientState.Stunned:Connect(function()
		flashScreen(Palette.SignalRed)
	end)
	ClientState.Knockback:Connect(function()
		flashScreen(Palette.Amber)
	end)

	RunService.RenderStepped:Connect(function(dt)
		animateGifts(dt)
		animateTileWarnings()
		stepAnims(dt)
		refreshDeath()
		dazeLabel.Visible = os.clock() < ClientState.DazeUntil and os.clock() >= ClientState.DeadUntil
		local surge = SurgeMath.Current(ClientState.Surge, os.clock())
		surgeFill.Size = UDim2.fromScale(math.clamp(surge / Config.Surge.Cap, 0, 1), 1)
		local slideState, cooldown = MovementController.GetSlideStatus()
		surgeLabel.Text = if slideState == "sliding"
			then "SLIDING - steer to carve, jump to hop, release to end"
			elseif slideState == "cooldown" then string.format("slide ready in %.1fs", cooldown)
			else "SURGE: chain gifts   |   run fast, then hold SHIFT / C / B to SLIDE"
		surgeLabel.TextColor3 = if slideState == "sliding"
			then Palette.Amber
			elseif slideState == "ready" then Palette.Subtext
			else Palette.Subtext
	end)

	-- Knocked-out characters fade while they wait; they come back solid.
	task.spawn(function()
		local wasDead = false
		while true do
			task.wait(0.1)
			local dead = os.clock() < ClientState.DeadUntil
			if dead ~= wasDead then
				wasDead = dead
				local character = player.Character
				if character then
					for _, d in character:GetDescendants() do
						if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
							d.Transparency = if dead then 0.65 else 0
						end
					end
				end
			end
		end
	end)
end

return FeedbackController
