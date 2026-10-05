-- DebugPanel: playtest shortcuts, shown only in Roblox Studio. The server ignores the commands anywhere else.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UIScaler = require(script.Parent.UIScaler)
local VisualStyle = require(Shared.VisualStyle)
local DebugCommand = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DebugCommand") :: RemoteEvent

local Palette = VisualStyle.Palette
local DebugPanel = {}

local COMMANDS = {
	{ "Offer enemy", "OfferEnemy" },
	{ "Offer curse", "OfferCurse" },
	{ "Offer GREATER curse", "OfferGreater" },
	{ "Depth +5", "AddDepth", 5 },
	{ "Depth +25", "AddDepth", 25 },
	{ "Jump to Depth 99 (Warden next)", "SetDepth", 99 },
	{ "+1e9 Gifts", "GiveGifts" },
	{ "+1e9 Gold", "GiveGold" },
	{ "+1000 Embers", "GiveEmbers" },
	{ "Clear curses + enemies", "ClearHazards" },
	{ "Open Altar of Passage", "OpenPassage" },
	{ "Get knocked out (heavy hit)", "KnockOut" },
	{ "Get staggered (light hit)", "Stagger" },
	{ "Restart round", "RestartRound" },
}

local started = false

function DebugPanel.Start()
	if started or not RunService:IsStudio() then
		return
	end
	started = true

	local gui = Instance.new("ScreenGui")
	gui.Name = "Debug"
	gui.ResetOnSpawn = false

	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = Palette.Panel
	frame.BackgroundTransparency = 0.1
	frame.BorderSizePixel = 0
	frame.AnchorPoint = Vector2.new(0, 1)
	frame.Position = UDim2.new(0, 12, 1, -12)
	frame.Size = UDim2.fromOffset(220, 28 + #COMMANDS * 28)
	frame.Visible = false
	frame.Parent = gui

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.BuilderSansBold
	title.TextSize = 14
	title.TextColor3 = Palette.Gold
	title.Text = "Studio debug"
	title.Size = UDim2.new(1, 0, 0, 24)
	title.Parent = frame

	for i, entry in COMMANDS do
		local button = Instance.new("TextButton")
		button.Text = entry[1]
		button.Font = Enum.Font.BuilderSansMedium
		button.TextSize = 13
		button.TextColor3 = Palette.Text
		button.BackgroundColor3 = Palette.VoidMist
		button.BorderSizePixel = 0
		button.Position = UDim2.fromOffset(6, 26 + (i - 1) * 28)
		button.Size = UDim2.new(1, -12, 0, 24)
		button.Activated:Connect(function()
			DebugCommand:FireServer(entry[2], entry[3])
		end)
		button.Parent = frame
	end

	local toggle = Instance.new("TextButton")
	toggle.Text = "Debug"
	toggle.Font = Enum.Font.BuilderSansBold
	toggle.TextSize = 13
	toggle.TextColor3 = Palette.VoidDeep
	toggle.BackgroundColor3 = Palette.Gold
	toggle.BorderSizePixel = 0
	toggle.AnchorPoint = Vector2.new(0, 1)
	toggle.Position = UDim2.new(0, 12, 1, -12)
	toggle.Size = UDim2.fromOffset(60, 24)
	toggle.Activated:Connect(function()
		frame.Visible = not frame.Visible
		toggle.Position = if frame.Visible then UDim2.new(0, 238, 1, -12) else UDim2.new(0, 12, 1, -12)
	end)
	toggle.Parent = gui

	UIScaler.Attach(gui)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

return DebugPanel
