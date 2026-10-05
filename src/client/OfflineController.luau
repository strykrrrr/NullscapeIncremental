-- OfflineController: the "While you were away" popup with a Collect button.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Formatter = require(Shared.Formatter)
local VisualStyle = require(Shared.VisualStyle)
local UIScaler = require(script.Parent.UIScaler)
local ClientState = require(script.Parent.ClientState)
local ClaimOffline = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClaimOffline") :: RemoteEvent

local Palette = VisualStyle.Palette
local OfflineController = {}

local frame: Frame
local message: TextLabel

local function refresh()
	local offline = ClientState.Offline
	if not offline then
		frame.Visible = false
		return
	end
	local minutes = math.floor(offline.Seconds / 60)
	message.Text = string.format(
		"While you were away (%dh %dm)\nyour sprites gathered %s Gifts",
		minutes // 60,
		minutes % 60,
		Formatter.format(offline.Amount, ClientState.Settings.NumberFormat)
	)
	frame.Visible = true
end

local started = false

function OfflineController.Start()
	if started then
		return
	end
	started = true
	local gui = Instance.new("ScreenGui")
	gui.Name = "Offline"
	gui.ResetOnSpawn = false
	frame = Instance.new("Frame")
	frame.BackgroundColor3 = Palette.Panel
	frame.BorderSizePixel = 0
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.4)
	frame.Size = UDim2.fromOffset(380, 150)
	frame.Visible = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = frame
	frame.Parent = gui

	message = Instance.new("TextLabel")
	message.BackgroundTransparency = 1
	message.Font = Enum.Font.BuilderSansMedium
	message.TextSize = 18
	message.TextColor3 = Palette.Text
	message.TextWrapped = true
	message.Size = UDim2.new(1, -20, 0, 80)
	message.Position = UDim2.fromOffset(10, 10)
	message.Parent = frame

	local collect = Instance.new("TextButton")
	collect.Text = "Collect"
	collect.Font = Enum.Font.BuilderSansBold
	collect.TextSize = 18
	collect.TextColor3 = Palette.VoidDeep
	collect.BackgroundColor3 = Palette.Gold
	collect.BorderSizePixel = 0
	collect.Size = UDim2.fromOffset(140, 40)
	collect.Position = UDim2.new(0.5, -70, 1, -56)
	collect.Activated:Connect(function()
		ClaimOffline:FireServer()
		frame.Visible = false
	end)
	collect.Parent = frame

	UIScaler.Attach(gui)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	ClientState.OfflineChanged:Connect(refresh)
	ClientState.LoadedSignal:Connect(refresh)
	refresh()
end

return OfflineController
