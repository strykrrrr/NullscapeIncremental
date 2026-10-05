-- RoundController: the round's start, middle and end. A banner when a round begins (Depth and what you need to do),
-- a collapse countdown with a gold counter and a pulsing danger border while tiles fall, and a summary card when you
-- bank (gifts, gold, time, deaths) so every round has a clear beginning and a payoff.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Formatter = require(Shared.Formatter)
local VisualStyle = require(Shared.VisualStyle)
local PlotLocator = require(script.Parent.PlotLocator)
local UIKit = require(script.Parent.UIKit)
local UIScaler = require(script.Parent.UIScaler)
local ClientState = require(script.Parent.ClientState)

local Palette = VisualStyle.Palette
local RoundController = {}

local BANNER_SUB_OFFSET = 48 -- px below the banner's centre line

local player = Players.LocalPlayer
local gui: ScreenGui
local banner: TextLabel
local bannerSub: TextLabel
local summary: Frame
local summaryBody: TextLabel
local summaryTitle: TextLabel
local timerLabel: TextLabel
local border: Frame

local bannerToken = 0
local summaryToken = 0
local collapseEndsAt = 0
local collapseGolden = 0

local function fmt(value): string
	return Formatter.format(value, ClientState.Settings.NumberFormat)
end

local function label(parent: Instance, size: number, color: Color3, font: Enum.Font?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = font or Enum.Font.BuilderSansBold
	l.TextSize = size
	l.TextColor3 = color
	l.TextStrokeTransparency = 0.5
	l.Parent = parent
	return l
end

local function clock(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

-- ===== Banner =====

local function showBanner(title: string, sub: string, color: Color3, seconds: number)
	bannerToken += 1
	local token = bannerToken
	banner.Text = title
	banner.TextColor3 = color
	bannerSub.Text = sub
	banner.Visible, bannerSub.Visible = true, true
	task.delay(seconds, function()
		if bannerToken == token then
			banner.Visible, bannerSub.Visible = false, false
		end
	end)
end

local function onIntro(info)
	summary.Visible = false
	collapseEndsAt = 0
	if info.Warden then
		showBanner("THE WARDEN", "Survive 60 seconds. Step out of the red rings!", Palette.SignalRed, 3.5)
		return
	end
	local sub = string.format("Collect %d gifts to start the collapse", info.Quota)
	if info.Party and info.Party > 1 then
		sub ..= string.format("  (party of %d)", info.Party)
	end
	showBanner("DEPTH " .. info.Depth, sub, Palette.Text, 2.8)
end

-- ===== Summary card =====

local function onSummary(info)
	summaryToken += 1
	local token = summaryToken
	collapseEndsAt = 0
	local lines = {
		string.format("Gifts earned   +%s", fmt(info.Gifts)),
		string.format("Gold banked    +%s", fmt(info.Gold)),
		string.format("Time           %s", clock(info.Seconds)),
	}
	if info.Deaths and info.Deaths > 0 then
		table.insert(lines, string.format("Knocked out     %d time%s", info.Deaths, if info.Deaths == 1 then "" else "s"))
	else
		table.insert(lines, "Flawless - no knock-outs")
	end
	if info.Collapsed then
		table.insert(lines, if info.Perfect then "Collapse: EVERY golden gift!" else "Collapse banked")
	end
	summaryTitle.Text = if info.Warden then "WARDEN DEFEATED" else "ROUND CLEAR"
	summaryBody.Text = table.concat(lines, "\n")
	summary.Visible = true
	task.delay(3.3, function()
		if summaryToken == token then
			summary.Visible = false
		end
	end)
end

-- ===== Collapse timer =====

local function onCollapse(info)
	collapseEndsAt = os.clock() + info.Seconds
	collapseGolden = info.Golden or 0
	summary.Visible = false
end

local function goldenRemaining(): number
	local plot = PlotLocator.Current()
	local n = 0
	if plot then
		for _, child in plot:GetChildren() do
			if child:GetAttribute("GiftId") and child:GetAttribute("Golden") then
				n += 1
			end
		end
	end
	return n
end

local function refreshCollapse()
	local round = ClientState.Round
	local collapsing = round ~= nil and round.Phase == "Collapsing"
	border.Visible = collapsing and not ClientState.Settings.ReduceEffects
	if collapsing then
		border.BackgroundTransparency = 0.82 + 0.1 * math.sin(os.clock() * 5)
		local left = collapseEndsAt - os.clock()
		timerLabel.Text = string.format(
			"COLLAPSE  %s    Golden gifts left: %d / %d    -> touch the beacon!",
			clock(left),
			goldenRemaining(),
			collapseGolden
		)
		timerLabel.TextColor3 = if left < 5 then Palette.SignalRed else Palette.Gold
		timerLabel.Visible = true
	else
		timerLabel.Visible = false
	end
end

local started = false

function RoundController.Start()
	if started then
		return
	end
	started = true

	gui = Instance.new("ScreenGui")
	gui.Name = "Round"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10

	border = Instance.new("Frame")
	border.Size = UDim2.fromScale(1, 1)
	border.BackgroundColor3 = Palette.SignalRed
	border.BackgroundTransparency = 0.85
	border.BorderSizePixel = 0
	border.Visible = false
	border.ZIndex = 0
	border.Parent = gui

	banner = label(gui, 64, Palette.Text, Enum.Font.BuilderSansExtraBold)
	banner.AnchorPoint = Vector2.new(0.5, 0.5)
	banner.Position = UDim2.fromScale(0.5, 0.3)
	banner.Size = UDim2.fromOffset(900, 80)
	banner.Visible = false
	bannerSub = label(gui, 22, Palette.Subtext, Enum.Font.BuilderSansMedium)
	bannerSub.AnchorPoint = Vector2.new(0.5, 0)
	bannerSub.Position = UDim2.new(0.5, 0, 0.3, BANNER_SUB_OFFSET) -- below the big title, which is centred on 0.3
	bannerSub.Size = UDim2.fromOffset(900, 30)
	bannerSub.Visible = false

	summary = Instance.new("Frame")
	summary.AnchorPoint = Vector2.new(0.5, 0.5)
	summary.Position = UDim2.fromScale(0.5, 0.42)
	summary.Size = UDim2.fromOffset(380, 230)
	summary.Visible = false
	UIKit.StylePanel(summary)
	summary.Parent = gui
	summaryTitle = label(summary, 30, Palette.FrostTeal, Enum.Font.BuilderSansExtraBold)
	summaryTitle.Position = UDim2.fromOffset(0, 10)
	summaryTitle.Size = UDim2.new(1, 0, 0, 40)
	summaryBody = label(summary, 20, Palette.Text, Enum.Font.BuilderSansMedium)
	summaryBody.Position = UDim2.fromOffset(0, 60)
	summaryBody.Size = UDim2.new(1, 0, 1, -70)
	summaryBody.TextWrapped = true

	timerLabel = label(gui, 24, Palette.Gold)
	timerLabel.AnchorPoint = Vector2.new(0.5, 0)
	timerLabel.Position = UDim2.new(0.5, 0, 0, UIKit.Layout.TimerY)
	timerLabel.Size = UDim2.fromOffset(900, 32)
	timerLabel.TextStrokeTransparency = 0.4 -- stays readable over the beacon's light column
	timerLabel.Visible = false

	UIScaler.Attach(gui)
	gui.Parent = player:WaitForChild("PlayerGui")

	ClientState.RoundIntro:Connect(onIntro)
	ClientState.RoundSummary:Connect(onSummary)
	ClientState.CollapseStarted:Connect(onCollapse)
	RunService.RenderStepped:Connect(refreshCollapse)
end

return RoundController
