-- UIScaler: keeps every screen readable and un-clipped on phones, tablets and big monitors.
--
-- Every ScreenGui gets a UIScale that tracks the viewport (so panels designed at desktop size shrink on a phone instead
-- of overflowing), and uses the device's safe insets so nothing hides under a notch or rounded corner. Layout inside
-- the GUIs uses anchor points and scale positions, so the scaled-down logical screen stays correctly arranged.

local Workspace = game:GetService("Workspace")

local UIScaler = {}

-- The layout was designed against roughly this much screen.
local DESIGN_WIDTH = 1100
local DESIGN_HEIGHT = 700
local MIN_SCALE = 0.5
local MAX_SCALE = 1.25

local scales: { UIScale } = {}
local connected = false

local function currentScale(): number
	local camera = Workspace.CurrentCamera
	if not camera then
		return 1
	end
	local size = camera.ViewportSize
	if not size or size.X <= 0 or size.Y <= 0 then
		return 1
	end
	return math.clamp(math.min(size.X / DESIGN_WIDTH, size.Y / DESIGN_HEIGHT), MIN_SCALE, MAX_SCALE)
end

local function refresh()
	local value = currentScale()
	for i = #scales, 1, -1 do
		local scale = scales[i]
		if scale.Parent then
			scale.Scale = value
		else
			table.remove(scales, i)
		end
	end
end

local function connect()
	if connected then
		return
	end
	connected = true
	local camera = Workspace.CurrentCamera
	if camera and typeof(camera.GetPropertyChangedSignal) == "function" then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(refresh)
	end
end

-- Call before parenting the ScreenGui. Returns the UIScale so a caller can adjust it if needed.
-- HUD guis stay inside Roblox's top bar and the device notches (CoreUISafeInsets); only full-screen overlays pass `fullScreen`.
function UIScaler.Attach(gui: ScreenGui, fullScreen: boolean?): UIScale
	local scale = Instance.new("UIScale")
	scale.Name = "ResponsiveScale"
	scale.Scale = currentScale()
	scale.Parent = gui
	pcall(function()
		gui.ScreenInsets = if fullScreen then Enum.ScreenInsets.DeviceSafeInsets else Enum.ScreenInsets.CoreUISafeInsets
	end)
	table.insert(scales, scale)
	connect()
	return scale
end

-- A frame that keeps its shape on any screen (square meters, round buttons).
function UIScaler.KeepAspect(frame: GuiObject, ratio: number)
	local constraint = Instance.new("UIAspectRatioConstraint")
	constraint.AspectRatio = ratio
	constraint.Parent = frame
end

-- Caps a panel's size so it never grows past (or shrinks below) something usable.
function UIScaler.LimitSize(frame: GuiObject, minSize: Vector2?, maxSize: Vector2?)
	local constraint = Instance.new("UISizeConstraint")
	if minSize then
		constraint.MinSize = minSize
	end
	if maxSize then
		constraint.MaxSize = maxSize
	end
	constraint.Parent = frame
end

return UIScaler
