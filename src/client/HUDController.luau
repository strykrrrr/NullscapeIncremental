-- HUDController: the one in-round HUD (docs/REWORK.md: "one HUD"). Top left: Depth and the quota bar. Top centre: your
-- Gifts and Gold, and one message row (the 3-2-1 intro, the collapse countdown). Centre: the round summary card after a
-- bank or a failed collapse. Past Config.Round.ArrowShare of the quota, a marker shows the nearest gift (an arrow on
-- the screen edge when it is off screen). Reads ClientState only; never sends anything.
-- Called by ClientMain.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local Formatter = require(Shared.Formatter)
local VisualStyle = require(Shared.VisualStyle)
local ClientState = require(script.Parent.ClientState)
local PlotLocator = require(script.Parent.PlotLocator)
local UIKit = require(script.Parent.UIKit)
local UIScaler = require(script.Parent.UIScaler)

local Palette = VisualStyle.Palette
local Layout = UIKit.Layout

local HUDController = {}

local player = Players.LocalPlayer
local depthLabel: TextLabel
local quotaLabel: TextLabel
local quotaFill: Frame
local giftsLabel: TextLabel
local goldLabel: TextLabel
local messageLabel: TextLabel
local summaryCard: Frame
local summaryTitle: TextLabel
local summaryBody: TextLabel
local marker: TextLabel

local introEndsAt = 0
local collapseEndsAt = 0
local summaryHideAt = 0

local function fmt(value): string
	return Formatter.format(value, ClientState.Settings.NumberFormat)
end

local function text(parent: Instance, size: number, color: Color3, role: string): TextLabel
	local label = Instance.new("TextLabel")
	label.TextSize = size
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.6
	UIKit.StyleText(label, role)
	label.Parent = parent
	return label
end

local function buildDepthPanel(gui: ScreenGui)
	local panel = UIKit.Panel(gui, UDim2.fromOffset(Layout.Margin, Layout.Margin), UDim2.fromOffset(230, 74))
	depthLabel = text(panel, 26, Palette.Text, "Number")
	depthLabel.Position, depthLabel.Size = UDim2.fromOffset(14, 6), UDim2.new(1, -28, 0, 30)
	depthLabel.TextXAlignment = Enum.TextXAlignment.Left
	local bar = Instance.new("Frame")
	bar.BackgroundColor3 = Palette.VoidMist
	bar.BorderSizePixel = 0
	bar.Position, bar.Size = UDim2.fromOffset(14, 42), UDim2.new(1, -28, 0, 10)
	bar.Parent = panel
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = bar
	quotaFill = Instance.new("Frame")
	quotaFill.BackgroundColor3 = Palette.FrostTeal
	quotaFill.BorderSizePixel = 0
	quotaFill.Size = UDim2.fromScale(0, 1)
	quotaFill.Parent = bar
	corner:Clone().Parent = quotaFill
	quotaLabel = text(panel, 14, Palette.Subtext, "Body")
	quotaLabel.Position, quotaLabel.Size = UDim2.fromOffset(14, 54), UDim2.new(1, -28, 0, 16)
	quotaLabel.TextXAlignment = Enum.TextXAlignment.Left
end

local function buildTopCentre(gui: ScreenGui)
	local panel = UIKit.Panel(gui, UDim2.new(0.5, 0, 0, Layout.Margin), UDim2.fromOffset(280, 64), Vector2.new(0.5, 0))
	giftsLabel = text(panel, 28, UIKit.Currency.Gifts, "Number")
	giftsLabel.Position, giftsLabel.Size = UDim2.fromOffset(0, 4), UDim2.new(1, 0, 0, 32)
	goldLabel = text(panel, 16, UIKit.Currency.Gold, "Heading")
	goldLabel.Position, goldLabel.Size = UDim2.fromOffset(0, 38), UDim2.new(1, 0, 0, 20)
	messageLabel = text(gui, 26, Palette.Text, "Number")
	messageLabel.AnchorPoint = Vector2.new(0.5, 0)
	messageLabel.Position, messageLabel.Size = UDim2.new(0.5, 0, 0, Layout.TimerY), UDim2.fromOffset(700, 34)
	messageLabel.TextStrokeTransparency = 0.3
end

local function buildSummary(gui: ScreenGui)
	summaryCard = UIKit.Panel(gui, UDim2.fromScale(0.5, 0.36), UDim2.fromOffset(380, 130), Vector2.new(0.5, 0.5))
	summaryCard.Visible = false
	summaryTitle = text(summaryCard, 28, Palette.Gold, "Number")
	summaryTitle.Position, summaryTitle.Size = UDim2.fromOffset(0, 14), UDim2.new(1, 0, 0, 34)
	summaryBody = text(summaryCard, 18, Palette.Text, "Body")
	summaryBody.Position, summaryBody.Size = UDim2.fromOffset(16, 54), UDim2.new(1, -32, 0, 66)
	summaryBody.TextWrapped = true
end

local function buildMarker(gui: ScreenGui)
	marker = text(gui, 34, Palette.FrostTeal, "Number")
	marker.AnchorPoint = Vector2.new(0.5, 0.5)
	marker.Size = UDim2.fromOffset(40, 40)
	marker.Text = "v"
	marker.TextStrokeTransparency = 0.2
	marker.Visible = false
end

local function refreshCurrencies()
	giftsLabel.Text = fmt(ClientState.Currencies.Gifts or BigNum.Zero) .. " Gifts"
	local gold = ClientState.Currencies.Gold or BigNum.Zero
	local embers = ClientState.Currencies.Embers or BigNum.Zero
	local parts = { fmt(gold) .. " Gold" }
	if BigNum.sign(embers) > 0 then
		table.insert(parts, fmt(embers) .. " Embers")
	end
	goldLabel.Text = table.concat(parts, "   ")
end

local function refreshRound(round)
	depthLabel.Text = "DEPTH " .. tostring(round.Depth)
	local share = if round.Quota > 0 then math.clamp(round.Collected / round.Quota, 0, 1) else 0
	quotaFill.Size = UDim2.fromScale(share, 1)
	if round.Phase == "Collapsing" then
		quotaFill.BackgroundColor3 = Palette.Gold
		quotaLabel.Text = string.format("Golden gifts %d / %d   - touch the beacon", round.GoldenCollected, round.GoldenTotal)
	else
		quotaFill.BackgroundColor3 = Palette.FrostTeal
		quotaLabel.Text = string.format("%d / %d gifts to open the beacon", math.min(round.Collected, round.Quota), round.Quota)
	end
end

local function showSummary(info)
	if info.Banked then
		summaryTitle.Text = string.format("DEPTH %d CLEARED", info.Depth)
		summaryTitle.TextColor3 = Palette.Gold
		local gold = if BigNum.sign(info.Gold) > 0 then string.format("   +%s Gold", fmt(info.Gold)) else ""
		summaryBody.Text =
			string.format("+%s Gifts%s in %ds\nGolden gifts %d / %d", fmt(info.Gifts), gold, info.Seconds, info.Golden, info.GoldenTotal)
	else
		summaryTitle.Text = "THE PLOT FELL"
		summaryTitle.TextColor3 = Palette.SignalRed
		summaryBody.Text = string.format("Gifts kept: +%s. The Gold you carried is lost.\nDepth %d again.", fmt(info.Gifts), info.Depth)
	end
	summaryCard.Visible = true
	UIKit.Appear(summaryCard)
	summaryHideAt = os.clock() + Config.Round.BankDelay
end

-- Nearest gift you can take right now (golden ones during the collapse).
local function nearestGift(root: BasePart): BasePart?
	local plot = PlotLocator.Current()
	if not plot then
		return nil
	end
	local collapsing = ClientState.Round and ClientState.Round.Phase == "Collapsing"
	local best, bestDistance = nil, math.huge
	for _, child in plot:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("GiftId") and child.LocalTransparencyModifier < 1 then
			if not collapsing or child:GetAttribute("Golden") then
				local distance = (child.Position - root.Position).Magnitude
				if distance < bestDistance then
					best, bestDistance = child, distance
				end
			end
		end
	end
	return best
end

local function updateMarker()
	local round = ClientState.Round
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local camera = Workspace.CurrentCamera
	local wanted = round ~= nil
		and root ~= nil
		and camera ~= nil
		and (round.Phase == "Collapsing" or (round.Phase == "Gathering" and round.Collected >= round.Quota * Config.Round.ArrowShare))
	local target = if wanted then nearestGift(root :: BasePart) else nil
	if not target or not camera then
		marker.Visible = false
		return
	end
	marker.TextColor3 = if target:GetAttribute("Golden") then Palette.Gold else Palette.FrostTeal
	local point, onScreen = camera:WorldToViewportPoint(target.Position + Vector3.new(0, 3, 0))
	local size = camera.ViewportSize
	if onScreen then
		marker.Text = "v"
		marker.Rotation = 0
		marker.Position = UDim2.fromOffset(point.X, point.Y)
	else
		-- Off screen (or behind you): an arrow on the edge of the screen, pointing toward it.
		local dx, dy = point.X - size.X / 2, point.Y - size.Y / 2
		if point.Z < 0 then
			dx, dy = -dx, -dy
		end
		local angle = math.atan2(dy, dx)
		local edge = math.min(size.X, size.Y) / 2 - 50
		marker.Text = ">"
		marker.Rotation = math.deg(angle)
		marker.Position = UDim2.fromOffset(size.X / 2 + math.cos(angle) * edge, size.Y / 2 + math.sin(angle) * edge)
	end
	marker.Visible = true
end

local function updateMessage()
	local now = os.clock()
	local round = ClientState.Round
	if round and round.Phase == "Intro" and now < introEndsAt then
		messageLabel.Text = tostring(math.ceil(introEndsAt - now))
		messageLabel.TextColor3 = Palette.Text
	elseif round and round.Phase == "Collapsing" then
		local left = math.max(0, collapseEndsAt - now)
		messageLabel.Text = string.format("COLLAPSE  %d  -  grab the gold, touch the beacon!", math.ceil(left))
		messageLabel.TextColor3 = if left < 6 then Palette.SignalRed else Palette.Gold
	else
		messageLabel.Text = ""
	end
	if summaryCard.Visible and now > summaryHideAt then
		summaryCard.Visible = false
	end
end

local started = false

function HUDController.Start()
	if started then
		return
	end
	started = true
	local gui = Instance.new("ScreenGui")
	gui.Name = "HUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 5
	buildDepthPanel(gui)
	buildTopCentre(gui)
	buildSummary(gui)
	UIScaler.Attach(gui)
	gui.Parent = player:WaitForChild("PlayerGui")
	-- The gift marker works in raw viewport pixels, so it lives in its own unscaled ScreenGui.
	local markerGui = Instance.new("ScreenGui")
	markerGui.Name = "GiftMarker"
	markerGui.ResetOnSpawn = false
	markerGui.IgnoreGuiInset = true
	markerGui.DisplayOrder = 4
	buildMarker(markerGui)
	markerGui.Parent = gui.Parent

	refreshCurrencies()
	ClientState.CurrencyChanged:Connect(refreshCurrencies)
	ClientState.LoadedSignal:Connect(refreshCurrencies)
	ClientState.RoundChanged:Connect(refreshRound)
	if ClientState.Round then
		refreshRound(ClientState.Round)
	end
	ClientState.RoundIntro:Connect(function(info)
		introEndsAt = os.clock() + info.Seconds
	end)
	ClientState.CollapseStarted:Connect(function(info)
		collapseEndsAt = os.clock() + info.Seconds
	end)
	ClientState.RoundSummary:Connect(showSummary)
	RunService.RenderStepped:Connect(function()
		updateMessage()
		updateMarker()
	end)
end

return HUDController
