-- UIKit: the shared look of every panel, label and button, following the style guide ("UI and icon style"): chunky rounded
-- shapes, the palette's meaning colours, one font family (Builder Sans), big numbers, a quiet 0.15 s slide-in, press feedback
-- on buttons, and touch targets of at least 44 px on phones. Controllers build their own layout and call these to look right.
-- UIKit.Layout names the rows the top-centre messages use, so a collapse timer, a tutorial prompt and a toast never overlap.

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local VisualStyle = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("VisualStyle"))

local UIKit = {}

local Palette = VisualStyle.Palette

UIKit.Fonts = {
	Heavy = Enum.Font.BuilderSansExtraBold, -- banners and big numbers
	Bold = Enum.Font.BuilderSansBold, -- headings and button labels
	Medium = Enum.Font.BuilderSansMedium, -- body text
}

-- Currency colours match their icons (style guide): Gifts cream, Gold amber, Embers ember, Shards teal-white.
UIKit.Currency = {
	Gifts = Palette.GiftCream,
	Gold = Palette.Amber,
	Embers = Palette.EmberCore,
	Shards = Palette.Ice,
	Tokens = Palette.Gold,
}

-- Screen rows (offsets from the top safe edge, which already sits below Roblox's top bar). Top-centre messages each get a row.
UIKit.Layout = {
	Margin = 10,
	CurrencyHeight = 70,
	TimerY = 84, -- the collapse countdown
	PromptY = 122, -- the tutorial step or tip
	ToastY = 160, -- badges, rewards, unlock messages
	LeftColumnY = 142, -- below the Depth panel: the event timer
	BottomClear = 48, -- bottom-left cards sit this far up, clear of the Studio debug toggle
	MinTouch = 44, -- smallest tappable size, in px
}

local PRESS_SCALE = 0.94
local PRESS_SECONDS = 0.06
local SLIDE_SECONDS = 0.15

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function stroke(parent: Instance, color: Color3, transparency: number, thickness: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Transparency = transparency
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

-- Panel look: Panel colour at 10% transparency, a 12 px corner and a 2 px Stone Light stroke at 40% (shown as 60% transparency).
function UIKit.StylePanel(frame: GuiObject)
	frame.BackgroundColor3 = Palette.Panel
	frame.BackgroundTransparency = 0.1
	frame.BorderSizePixel = 0
	corner(frame, 12)
	stroke(frame, Palette.StoneLight, 0.6, 2)
end

function UIKit.Panel(parent: Instance, position: UDim2, size: UDim2, anchor: Vector2?): Frame
	local frame = Instance.new("Frame")
	frame.Position = position
	frame.Size = size
	frame.AnchorPoint = anchor or Vector2.zero
	UIKit.StylePanel(frame)
	frame.Parent = parent
	return frame
end

-- Text roles: "Number" (big, heavy), "Heading", "Body", "Caption".
function UIKit.StyleText(label: TextLabel | TextButton, role: string)
	label.Font = if role == "Number" then UIKit.Fonts.Heavy elseif role == "Heading" then UIKit.Fonts.Bold else UIKit.Fonts.Medium
	label.BackgroundTransparency = if label:IsA("TextButton") then label.BackgroundTransparency else 1
end

function UIKit.Label(
	parent: Instance,
	text: string,
	size: number,
	color: Color3,
	position: UDim2,
	role: string?,
	anchor: Vector2?
): TextLabel
	local label = Instance.new("TextLabel")
	label.Text = text
	label.TextSize = size
	label.TextColor3 = color
	label.Position = position
	label.AnchorPoint = anchor or Vector2.zero
	label.Size = UDim2.fromOffset(260, size + 6)
	label.TextXAlignment = Enum.TextXAlignment.Left
	UIKit.StyleText(label, role or "Body")
	label.Parent = parent
	return label
end

-- Buttons: "Primary" is a Frost Teal fill with dark text; "Secondary" is the panel colour with a teal stroke; "Quiet" is flat.
-- Pressing scales to 0.94 and back. On touch devices nothing is smaller than 44 x 44.
function UIKit.StyleButton(button: TextButton, kind: string?)
	local style = kind or "Primary"
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Font = UIKit.Fonts.Bold
	corner(button, 10)
	if style == "Primary" then
		button.BackgroundColor3 = Palette.FrostTeal
		button.TextColor3 = Palette.VoidDeep
	elseif style == "Secondary" then
		button.BackgroundColor3 = Palette.Panel
		button.TextColor3 = Palette.Text
		stroke(button, Palette.FrostTeal, 0, 2)
	else
		button.BackgroundColor3 = Palette.VoidMist
		button.TextColor3 = Palette.Text
	end
	local scale = Instance.new("UIScale")
	scale.Parent = button
	local function to(value: number)
		TweenService:Create(scale, TweenInfo.new(PRESS_SECONDS), { Scale = value }):Play()
	end
	button.MouseButton1Down:Connect(function()
		to(PRESS_SCALE)
	end)
	button.MouseButton1Up:Connect(function()
		to(1)
	end)
	button.MouseLeave:Connect(function()
		to(1)
	end)
	if UserInputService.TouchEnabled then
		local limit = Instance.new("UISizeConstraint")
		limit.MinSize = Vector2.new(UIKit.Layout.MinTouch, UIKit.Layout.MinTouch)
		limit.Parent = button
	end
end

function UIKit.Button(parent: Instance, text: string, position: UDim2, size: UDim2, onClick: () -> (), kind: string?): TextButton
	local button = Instance.new("TextButton")
	button.Text = text
	button.TextSize = 16
	button.Position = position
	button.Size = size
	UIKit.StyleButton(button, kind)
	button.Activated:Connect(onClick)
	button.Parent = parent
	return button
end

-- A panel eases in: it slides 12 px and fades over 0.15 s with a slight overshoot.
function UIKit.Appear(frame: GuiObject)
	local rest = frame.Position
	frame.Position = rest + UDim2.fromOffset(0, 12)
	frame.BackgroundTransparency = 1
	local info = TweenInfo.new(SLIDE_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	TweenService:Create(frame, info, { Position = rest, BackgroundTransparency = 0.1 }):Play()
end

return UIKit
