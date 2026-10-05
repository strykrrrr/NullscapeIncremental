-- UIController: HUD built in code (no Studio-only state). Reads ClientState, never writes game state.
-- Top left: Depth, quota bar, combo (and below it the event timer, EventController). Top centre: Gifts / Gold (messages get their
-- own rows underneath, see UIKit.Layout). Right: the upgrade shop. Bottom left: the next-goal card. Bottom centre: the hint.
-- Everything sits inside the safe area (below Roblox's top bar), so nothing hides under the menu buttons or the player list.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local Formatter = require(Shared.Formatter)
local PrestigeMath = require(Shared.PrestigeMath)
local UpgradeMath = require(Shared.UpgradeMath)
local VisualStyle = require(Shared.VisualStyle)
local UIKit = require(script.Parent.UIKit)
local UIScaler = require(script.Parent.UIScaler)
local ClientState = require(script.Parent.ClientState)
local PurchaseUpgrade = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PurchaseUpgrade") :: RemoteEvent

local Palette = VisualStyle.Palette
local Layout = UIKit.Layout
local UIController = {}

local ROW_HEIGHT = 60
local BUTTON_SIZE = UDim2.fromOffset(64, 44)

local gui: ScreenGui
local labels: { [string]: TextLabel } = {}
local quotaFill: Frame
local goalFill: Frame
type UpgradeRow = {
	Frame: Frame,
	Highlight: UIStroke,
	Level: TextLabel,
	Buy: TextButton,
	Max: TextButton,
	MaxStroke: UIStroke,
	Cost: TextLabel,
}
local upgradeRows: { [string]: UpgradeRow } = {}

local function fmt(value): string
	return Formatter.format(value, ClientState.Settings.NumberFormat)
end

local function refreshCurrencies()
	labels.Gifts.Text = "Gifts  " .. fmt(ClientState.Currencies.Gifts or BigNum.Zero)
	labels.Gold.Text = "Gold  " .. fmt(ClientState.Currencies.Gold or BigNum.Zero)
end

local function refreshRound()
	local round = ClientState.Round
	if not round then
		return
	end
	labels.Depth.Text = "Depth " .. (round.Depth or 1)
	local activeTrial = ClientState.Trials.ActiveId
	if activeTrial then
		local trial = Config.TrialsById[activeTrial]
		labels.Trial.Text = if trial
			then string.format("TRIAL: %s  (reach Depth %d)", trial.Name, trial.Target)
			else "WEEKLY TRIAL: go as deep as you can"
	else
		labels.Trial.Text = ""
	end
	quotaFill.Size = UDim2.fromScale(math.clamp(round.Collected / math.max(1, round.Quota), 0, 1), 1)
	if table.find(ClientState.Curses.Active, "LiarsCounter") then
		-- Liar's Counter: the quota bar shows random numbers (the real bar still fills correctly).
		labels.Quota.Text = string.format("%d / %d gifts", math.random(0, 99), math.random(10, 99))
	else
		labels.Quota.Text = string.format("%d / %d gifts", math.min(round.Collected, round.Quota), round.Quota)
	end
	local hint = ""
	if round.Phase == "BeaconLit" then
		hint = "Warden beaten! Touch the beacon to bank."
	elseif round.Phase == "Collapsing" then
		hint = "COLLAPSE - grab golden gifts, then touch the beacon!  At risk: " .. fmt(round.PendingGold)
	elseif round.Phase == "Warden" then
		hint = string.format("SURVIVE THE WARDEN  %ds - step out of the red rings!", round.Timer or 0)
	elseif round.Phase == "Banked" then
		hint = "Banked. Next plot is one Depth deeper..."
	end
	labels.Hint.Text = hint
end

-- The goal to show: Ignite when it is ready, otherwise the cheapest gift upgrade you can still buy, with progress toward it.
local function nextGoal(): (string, number)
	if PrestigeMath.CanIgnite(ClientState.TotalGifts or BigNum.Zero) then
		return "Ignite is ready! Press Q, then Embers", 1
	end
	local gifts = ClientState.Currencies.Gifts or BigNum.Zero
	local cheapest, cheapestCost = nil, nil
	for _, def in Config.GiftUpgrades do
		local level = ClientState.GiftUpgrades[def.Id] or 0
		if UpgradeMath.Remaining(def, level) > 0 then
			local cost = UpgradeMath.Cost(def, level)
			if not cheapestCost or BigNum.compare(cost, cheapestCost) < 0 then
				cheapest, cheapestCost = def, cost
			end
		end
	end
	if not cheapest or not cheapestCost then
		return "Every gift upgrade is maxed", 1
	end
	if BigNum.atLeast(gifts, cheapestCost) then
		return string.format("Buy %s now", cheapest.Name), 1
	end
	local fraction = math.clamp(BigNum.toNumber(BigNum.div(gifts, cheapestCost)), 0, 1)
	return string.format("%s: %s / %s", cheapest.Name, fmt(gifts), fmt(cheapestCost)), fraction
end

local function refreshGoal()
	local text, fraction = nextGoal()
	labels.Goal.Text = text
	goalFill.Size = UDim2.fromScale(fraction, 1)
end

local function refreshUpgrades()
	local gifts = ClientState.Currencies.Gifts or BigNum.Zero
	for id, row in upgradeRows do
		local def = Config.GiftUpgradesById[id]
		local level = ClientState.GiftUpgrades[id] or 0
		local maxed = UpgradeMath.Remaining(def, level) <= 0
		row.Level.Text = def.Name .. "  Lv " .. level
		if maxed then
			row.Cost.Text = "MAX"
			row.Buy.Visible, row.Max.Visible = false, false
			row.Highlight.Enabled = false
		else
			local cost = UpgradeMath.Cost(def, level)
			row.Cost.Text = fmt(cost)
			local affordable = BigNum.atLeast(gifts, cost)
			-- Affordable upgrades glow: a teal stroke on the row and a Frost Teal Buy button.
			row.Highlight.Enabled = affordable
			row.Buy.BackgroundColor3 = if affordable then Palette.FrostTeal else Palette.VoidMist
			row.Buy.TextColor3 = if affordable then Palette.VoidDeep else Palette.Subtext
			row.Max.TextColor3 = if affordable then Palette.Text else Palette.Subtext
			row.MaxStroke.Transparency = if affordable then 0 else 0.7
		end
	end
	refreshGoal()
end

local function bar(parent: Instance, position: UDim2, size: UDim2): Frame
	local track = Instance.new("Frame")
	track.BackgroundColor3 = Palette.VoidMist
	track.BorderSizePixel = 0
	track.Position = position
	track.Size = size
	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(0, 6)
	trackCorner.Parent = track
	track.Parent = parent
	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = Palette.FrostTeal
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(0, 1)
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, 6)
	fillCorner.Parent = fill
	fill.Parent = track
	return fill
end

local function buildShop()
	local shop = UIKit.Panel(
		gui,
		UDim2.new(1, -Layout.Margin, 0.5, 0),
		UDim2.fromOffset(300, 40 + #Config.GiftUpgrades * ROW_HEIGHT),
		Vector2.new(1, 0.5)
	)
	UIKit.Label(shop, "Gift Upgrades", 20, Palette.Text, UDim2.fromOffset(14, 8), "Heading")
	for i, def in Config.GiftUpgrades do
		local frame = Instance.new("Frame")
		frame.BackgroundTransparency = 1
		frame.Position = UDim2.fromOffset(6, 38 + (i - 1) * ROW_HEIGHT)
		frame.Size = UDim2.new(1, -12, 0, ROW_HEIGHT - 6)
		local rowCorner = Instance.new("UICorner")
		rowCorner.CornerRadius = UDim.new(0, 10)
		rowCorner.Parent = frame
		local highlight = Instance.new("UIStroke")
		highlight.Color = Palette.FrostTeal
		highlight.Thickness = 2
		highlight.Transparency = 0.2
		highlight.Enabled = false
		highlight.Parent = frame
		frame.Parent = shop

		local row = { Frame = frame, Highlight = highlight }
		row.Level = UIKit.Label(frame, "", 15, Palette.Text, UDim2.fromOffset(8, 4), "Heading")
		row.Cost = UIKit.Label(frame, "", 14, UIKit.Currency.Gifts, UDim2.fromOffset(8, 26), "Body")
		row.Buy = UIKit.Button(frame, "Buy", UDim2.new(1, -140, 0, 4), BUTTON_SIZE, function()
			PurchaseUpgrade:FireServer(def.Id, 1)
		end, "Primary")
		row.Max = UIKit.Button(frame, "Max", UDim2.new(1, -70, 0, 4), BUTTON_SIZE, function()
			PurchaseUpgrade:FireServer(def.Id, "Max")
		end, "Secondary")
		row.MaxStroke = row.Max:FindFirstChildOfClass("UIStroke")
		upgradeRows[def.Id] = row
	end
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "HUD"
	gui.ResetOnSpawn = false

	local top = UIKit.Panel(gui, UDim2.new(0.5, 0, 0, Layout.Margin), UDim2.fromOffset(320, Layout.CurrencyHeight), Vector2.new(0.5, 0))
	labels.Gifts = UIKit.Label(top, "", 26, UIKit.Currency.Gifts, UDim2.fromOffset(16, 6), "Number")
	labels.Gold = UIKit.Label(top, "", 22, UIKit.Currency.Gold, UDim2.fromOffset(16, 38), "Number")

	local left = UIKit.Panel(gui, UDim2.fromOffset(Layout.Margin, Layout.Margin), UDim2.fromOffset(240, 122))
	labels.Depth = UIKit.Label(left, "Depth 1", 24, Palette.Text, UDim2.fromOffset(14, 6), "Number")
	quotaFill = bar(left, UDim2.fromOffset(14, 42), UDim2.fromOffset(212, 12))
	labels.Quota = UIKit.Label(left, "", 15, Palette.Subtext, UDim2.fromOffset(14, 58), "Body")
	labels.Combo = UIKit.Label(left, "", 15, Palette.Amber, UDim2.fromOffset(14, 78), "Heading")
	labels.Trial = UIKit.Label(left, "", 14, Palette.HexPlum, UDim2.fromOffset(14, 100), "Heading")
	labels.Trial.Size = UDim2.fromOffset(220, 20)

	buildShop()

	-- Next goal: always one thing to aim for, with progress.
	local goal = UIKit.Panel(gui, UDim2.new(0, Layout.Margin, 1, -Layout.BottomClear), UDim2.fromOffset(300, 64), Vector2.new(0, 1))
	UIKit.Label(goal, "NEXT GOAL", 12, Palette.Subtext, UDim2.fromOffset(14, 6), "Heading")
	labels.Goal = UIKit.Label(goal, "", 16, Palette.Text, UDim2.fromOffset(14, 22), "Heading")
	labels.Goal.Size = UDim2.fromOffset(272, 20)
	labels.Goal.TextTruncate = Enum.TextTruncate.AtEnd
	goalFill = bar(goal, UDim2.fromOffset(14, 46), UDim2.fromOffset(272, 8))

	labels.Hint = UIKit.Label(gui, "", 22, Palette.Text, UDim2.new(0.5, 0, 1, -Layout.Margin - 40), "Heading", Vector2.new(0.5, 1))
	labels.Hint.Size = UDim2.fromOffset(900, 30)
	labels.Hint.TextXAlignment = Enum.TextXAlignment.Center
	labels.Hint.TextStrokeTransparency = 0.5

	UIScaler.Attach(gui)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

local started = false

function UIController.Start()
	if started then
		return
	end
	started = true
	build()

	local function refreshAll()
		refreshCurrencies()
		refreshRound()
		refreshUpgrades()
	end
	ClientState.LoadedSignal:Connect(refreshAll)
	ClientState.CurrencyChanged:Connect(function()
		refreshCurrencies()
		refreshUpgrades()
	end)
	ClientState.UpgradeChanged:Connect(refreshUpgrades)
	ClientState.RoundChanged:Connect(refreshRound)
	ClientState.MetersChanged:Connect(function(m)
		labels.Combo.Text = string.format("Combo x%d   Momentum %d%%", m.Combo, m.Momentum)
	end)
	if ClientState.Loaded then
		refreshAll()
	end
end

-- Other controllers (combo, momentum) write short text into the HUD through this.
function UIController.SetLabel(name: string, text: string)
	if labels[name] then
		labels[name].Text = text
	end
end

return UIController
