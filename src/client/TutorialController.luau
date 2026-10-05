-- TutorialController: shows the current tutorial step or one-time tip (see TutorialSteps) and keeps the
-- Gift Compass arrow in sync. Progress is saved server-side so it never repeats.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local VisualStyle = require(Shared.VisualStyle)
local TutorialSteps = require(Shared.TutorialSteps)
local ArrowGuide = require(script.Parent.ArrowGuide)
local UIKit = require(script.Parent.UIKit)
local UIScaler = require(script.Parent.UIScaler)
local ClientState = require(script.Parent.ClientState)
local TutorialDone = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("TutorialDone") :: RemoteEvent

local Palette = VisualStyle.Palette
local TutorialController = {}

local label: TextLabel
local TIP_SECONDS = 9
local shownTip: string? = nil

local function snapshot()
	return {
		Gifts = ClientState.Currencies.Gifts,
		TotalGifts = ClientState.TotalGifts,
		GiftUpgrades = ClientState.GiftUpgrades,
		Round = ClientState.Round,
		Enemies = ClientState.Enemies,
		Curses = ClientState.Curses,
		Highest = ClientState.Highest,
		Trees = ClientState.Trees,
	}
end

local function markDone(id: string)
	ClientState.Tutorial[id] = true
	TutorialDone:FireServer(id)
end

local function refresh()
	if not ClientState.Loaded then
		return
	end
	-- Gift Compass: an arrow to the nearest gift for owners (and the tutorial's first step).
	local prompt = TutorialSteps.Next(snapshot(), ClientState.Tutorial)
	ArrowGuide.Set("Compass", (ClientState.Items.GiftCompass or 0) > 0)
	if not prompt then
		label.Visible = false
		ArrowGuide.Set("Tutorial", false)
		return
	end
	if prompt.Complete then
		markDone(prompt.Id)
		refresh()
		return
	end
	label.Text = prompt.Text or ""
	label.Visible = true
	ArrowGuide.Set("Tutorial", prompt.Arrow)
	if prompt.IsTip and shownTip ~= prompt.Id then
		shownTip = prompt.Id
		task.delay(TIP_SECONDS, function()
			markDone(prompt.Id)
			shownTip = nil
			refresh()
		end)
	end
end

local started = false

function TutorialController.Start()
	if started then
		return
	end
	started = true
	local gui = Instance.new("ScreenGui")
	gui.Name = "Tutorial"
	gui.ResetOnSpawn = false
	label = Instance.new("TextLabel")
	UIKit.StylePanel(label)
	label.Font = Enum.Font.BuilderSansMedium
	label.TextSize = 18
	label.TextColor3 = Palette.Text
	label.TextWrapped = true
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, UIKit.Layout.PromptY)
	label.Size = UDim2.fromOffset(460, 52)
	label.Visible = false
	label.Parent = gui
	UIScaler.Attach(gui)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	ClientState.LoadedSignal:Connect(refresh)
	ClientState.CurrencyChanged:Connect(refresh)
	ClientState.UpgradeChanged:Connect(refresh)
	ClientState.RoundChanged:Connect(refresh)
	ClientState.HazardsChanged:Connect(refresh)
	ClientState.ClassesChanged:Connect(refresh)
	refresh()
end

return TutorialController
