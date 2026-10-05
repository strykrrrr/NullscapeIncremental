-- MenuWidgets: the small label and button builders and the number format shared by the menu tabs.
-- Owns no state and sends nothing to the server. Called by MenuController and the MenuTabs modules.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Formatter = require(Shared.Formatter)
local VisualStyle = require(Shared.VisualStyle)
local ClientState = require(script.Parent.Parent.ClientState)

local Palette = VisualStyle.Palette
local MenuWidgets = {}

function MenuWidgets.Fmt(v)
	return Formatter.format(v, ClientState.Settings.NumberFormat)
end

function MenuWidgets.Text(parent: Instance, str: string, size: number, color: Color3, pos: UDim2, width: number?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.BuilderSansMedium
	l.Text = str
	l.TextSize = size
	l.TextColor3 = color
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Position = pos
	l.Size = UDim2.fromOffset(width or 300, size + 4)
	l.Parent = parent
	return l
end

function MenuWidgets.Button(parent: Instance, str: string, pos: UDim2, size: UDim2, color: Color3, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Text = str
	b.Font = Enum.Font.BuilderSansBold
	b.TextSize = 13
	b.TextColor3 = Palette.VoidDeep
	b.BackgroundColor3 = color
	b.BorderSizePixel = 0
	b.Position = pos
	b.Size = size
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = b
	b.Activated:Connect(onClick)
	b.Parent = parent
	return b
end

return MenuWidgets
