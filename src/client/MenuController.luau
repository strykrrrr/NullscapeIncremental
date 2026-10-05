-- MenuController: the menu shell (toggle with Q or the on-screen button): the panel, the tab bar and re-rendering
-- the open tab when state changes. Each tab draws itself in its own MenuTabs module.
-- Pure view code: every action is a request to the server, which validates it.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local VisualStyle = require(Shared.VisualStyle)
local UIScaler = require(script.Parent.UIScaler)
local ClientState = require(script.Parent.ClientState)
local MenuTabs = script.Parent.MenuTabs
local MenuWidgets = require(MenuTabs.MenuWidgets)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Palette = VisualStyle.Palette
local button = MenuWidgets.Button
local MenuController = {}

-- Tab bar order, and the module that draws each tab: Render(content, rerender).
local TAB_ORDER = { "Items", "Classes", "Hazards", "Embers", "Shards", "Trials", "Daily", "Party", "Settings" }
local TABS = {
	Items = require(MenuTabs.ItemsTab),
	Classes = require(MenuTabs.ClassesTab),
	Hazards = require(MenuTabs.HazardsTab),
	Embers = require(MenuTabs.EmbersTab),
	Shards = require(MenuTabs.ShardsTab),
	Trials = require(MenuTabs.TrialsTab),
	Daily = require(MenuTabs.DailyTab),
	Party = require(MenuTabs.PartyTab),
	Settings = require(MenuTabs.SettingsTab),
}

local gui: ScreenGui
local frame: Frame
local content: ScrollingFrame
local tab = "Items"

local function render()
	for _, child in content:GetChildren() do
		child:Destroy()
	end
	TABS[tab].Render(content, render)
end

local function setVisible(visible: boolean)
	frame.Visible = visible
	if visible then
		render()
	end
end

local started = false

function MenuController.Start()
	if started then
		return
	end
	started = true

	gui = Instance.new("ScreenGui")
	gui.Name = "Menus"
	gui.ResetOnSpawn = false

	frame = Instance.new("Frame")
	frame.BackgroundColor3 = Palette.Panel
	frame.BorderSizePixel = 0
	frame.AnchorPoint = Vector2.new(0, 0.5)
	frame.Position = UDim2.new(0, 12, 0.5, 0)
	frame.Size = UDim2.fromOffset(410, 440)
	frame.Visible = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame
	frame.Parent = gui

	for i, name in TAB_ORDER do
		button(frame, name, UDim2.fromOffset(4 + (i - 1) * 45, 8), UDim2.fromOffset(43, 28), Palette.VoidHaze, function()
			tab = name
			if name == "Trials" then
				Remotes.RequestWeekly:FireServer() -- refresh the weekly curses and leaderboard
			end
			render()
		end)
	end

	content = Instance.new("ScrollingFrame")
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.Position = UDim2.fromOffset(0, 44)
	content.Size = UDim2.new(1, 0, 1, -48)
	content.ScrollBarThickness = 4
	content.Parent = frame

	UIScaler.Attach(gui)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	ContextActionService:BindAction("ToggleMenu", function(_, state)
		if state == Enum.UserInputState.Begin then
			setVisible(not frame.Visible)
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.Q, Enum.KeyCode.ButtonStart)
	ContextActionService:SetTitle("ToggleMenu", "Menu")

	local function maybeRender()
		if frame.Visible then
			render()
		end
	end
	ClientState.CurrencyChanged:Connect(maybeRender)
	ClientState.UpgradeChanged:Connect(maybeRender)
	ClientState.ClassesChanged:Connect(maybeRender)
	ClientState.HazardsChanged:Connect(maybeRender)
	ClientState.RoundChanged:Connect(function(round)
		ClientState.Highest = math.max(ClientState.Highest or 1, round.Depth)
	end)
end

return MenuController
