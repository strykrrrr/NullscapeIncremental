-- EventController: top-right event timer (Golden Rush + community goal) and toast messages (badges etc.).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local VisualStyle = require(Shared.VisualStyle)
local UIKit = require(script.Parent.UIKit)
local UIScaler = require(script.Parent.UIScaler)
local ClientState = require(script.Parent.ClientState)

local Palette = VisualStyle.Palette
local EventController = {}

local timer: TextLabel
local goal: TextLabel
local toast: TextLabel

local function clock(seconds: number): string
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function refresh()
	local e = ClientState.Event
	if not e then
		return
	end
	if e.RushLeft > 0 then
		timer.Text = "GOLDEN RUSH  " .. clock(e.RushLeft)
		timer.TextColor3 = Palette.Gold
	else
		timer.Text = "Next Golden Rush  " .. clock(e.NextRush)
		timer.TextColor3 = Palette.Subtext
	end
	local boost = if e.BoostLeft > 0 then "   x2 boost " .. clock(e.BoostLeft) else ""
	goal.Text = string.format("Community goal %d: %d%%%s", e.GoalsDone + 1, math.floor(e.GoalProgress * 100), boost)
end

local function showToast(text: string)
	toast.Text = text
	toast.Visible = true
	task.delay(4, function()
		if toast.Text == text then
			toast.Visible = false
		end
	end)
end

local function makeLabel(gui: ScreenGui, y: number, size: number): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = UIKit.Fonts.Bold
	l.TextSize = size
	l.TextColor3 = Palette.Text
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Position = UDim2.fromOffset(UIKit.Layout.Margin + 4, y)
	l.Size = UDim2.fromOffset(340, size + 6)
	l.Parent = gui
	return l
end

local started = false

function EventController.Start()
	if started then
		return
	end
	started = true
	local gui = Instance.new("ScreenGui")
	gui.Name = "Events"
	gui.ResetOnSpawn = false
	timer = makeLabel(gui, UIKit.Layout.LeftColumnY, 18)
	goal = makeLabel(gui, UIKit.Layout.LeftColumnY + 24, 14)
	goal.TextColor3 = Palette.Subtext

	toast = Instance.new("TextLabel")
	toast.BackgroundColor3 = Palette.Panel
	toast.BackgroundTransparency = 0.1
	toast.Font = UIKit.Fonts.Bold
	UIKit.StylePanel(toast)
	toast.TextSize = 18
	toast.TextColor3 = Palette.Gold
	toast.AnchorPoint = Vector2.new(0.5, 0)
	toast.Position = UDim2.new(0.5, 0, 0, UIKit.Layout.ToastY)
	toast.Size = UDim2.fromOffset(360, 36)
	toast.Visible = false
	toast.Parent = gui

	UIScaler.Attach(gui)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	ClientState.ClassesChanged:Connect(refresh) -- the generic "state changed" signal also carries Event updates
	ClientState.Toast:Connect(showToast)
	task.spawn(function()
		-- Tick the countdown locally between the server's once-a-second updates.
		while true do
			task.wait(1)
			local e = ClientState.Event
			if e then
				e.RushLeft = math.max(0, e.RushLeft - 1)
				e.NextRush = math.max(0, e.NextRush - 1)
				e.BoostLeft = math.max(0, e.BoostLeft - 1)
				refresh()
			end
		end
	end)
end

return EventController
