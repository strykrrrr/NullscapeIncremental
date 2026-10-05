-- UIController: HUD built in code (no Studio-only state). Reads ClientState, never writes game state.
-- Top centre: Gifts / Gold. Top left: Depth, quota bar, combo. Right: upgrade shop. Bottom: beacon hint.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local Formatter = require(Shared.Formatter)
local UpgradeMath = require(Shared.UpgradeMath)
local VisualStyle = require(Shared.VisualStyle)
local UIScaler = require(script.Parent.UIScaler)
local ClientState = require(script.Parent.ClientState)
local PurchaseUpgrade = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PurchaseUpgrade") :: RemoteEvent

local Palette = VisualStyle.Palette
local UIController = {}

local gui: ScreenGui
local labels: { [string]: TextLabel } = {}
local quotaFill: Frame
local upgradeRows: { [string]: { Level: TextLabel, Buy: TextButton, Max: TextButton, Cost: TextLabel } } = {}

local function fmt(value): string
	return Formatter.format(value, ClientState.Settings.NumberFormat)
end

local function label(parent: Instance, text: string, size: number, color: Color3, position: UDim2, anchor: Vector2?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextSize = size
	l.TextColor3 = color
	l.Font = Enum.Font.GothamBold
	l.Position = position
	l.AnchorPoint = anchor or Vector2.zero
	l.Size = UDim2.fromOffset(260, size + 6)
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Parent = parent
	return l
end

local function panel(parent: Instance, position: UDim2, size: UDim2, anchor: Vector2?): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = Palette.Panel
	f.BackgroundTransparency = 0.15
	f.BorderSizePixel = 0
	f.Position = position
	f.Size = size
	f.AnchorPoint = anchor or Vector2.zero
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = f
	f.Parent = parent
	return f
end

local function button(parent: Instance, text: string, position: UDim2, size: UDim2, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Text = text
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.TextColor3 = Palette.Text
	b.BackgroundColor3 = Palette.VoidMist
	b.BorderSizePixel = 0
	b.Position = position
	b.Size = size
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = b
	b.Activated:Connect(onClick)
	b.Parent = parent
	return b
end

local function refreshCurrencies()
	local gifts = ClientState.Currencies.Gifts or BigNum.Zero
	local gold = ClientState.Currencies.Gold or BigNum.Zero
	labels.Gifts.Text = "Gifts  " .. fmt(gifts)
	labels.Gold.Text = "Gold  " .. fmt(gold)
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
		labels.Trial.Text = if trial then string.format("TRIAL: %s  (reach Depth %d)", trial.Name, trial.Target) else "WEEKLY TRIAL: go as deep as you can"
	else
		labels.Trial.Text = ""
	end
	local fraction = math.clamp(round.Collected / math.max(1, round.Quota), 0, 1)
	quotaFill.Size = UDim2.fromScale(fraction, 1)
	if table.find(ClientState.Curses.Active, "LiarsCounter") then
		-- Liar's Counter: the quota bar shows random numbers (the real bar still fills correctly).
		labels.Quota.Text = string.format("%d / %d gifts", math.random(0, 99), math.random(10, 99))
	else
		labels.Quota.Text = string.format("%d / %d gifts", math.min(round.Collected, round.Quota), round.Quota)
	end
	local hint = ""
	if round.Phase == "BeaconLit" then
		hint = "Beacon lit!  [R] Bank safely   [F] Collapse for gold"
	elseif round.Phase == "Collapsing" then
		hint = "COLLAPSE - grab golden gifts, then touch the beacon!  At risk: " .. fmt(round.PendingGold)
	elseif round.Phase == "Warden" then
		hint = string.format("SURVIVE THE WARDEN  %ds - step out of the red rings!", round.Timer or 0)
	elseif round.Phase == "Banked" then
		hint = "Banked. Next plot is one Depth deeper..."
	end
	labels.Hint.Text = hint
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
		else
			local cost = UpgradeMath.Cost(def, level)
			row.Cost.Text = fmt(cost)
			local affordable = BigNum.atLeast(gifts, cost)
			row.Buy.BackgroundColor3 = if affordable then Palette.FrostTeal else Palette.VoidMist
			row.Buy.TextColor3 = if affordable then Palette.VoidDeep else Palette.Subtext
		end
	end
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "HUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true

	local top = panel(gui, UDim2.new(0.5, 0, 0, 12), UDim2.fromOffset(300, 70), Vector2.new(0.5, 0))
	labels.Gifts = label(top, "", 26, Palette.Text, UDim2.fromOffset(14, 6))
	labels.Gold = label(top, "", 20, Palette.Gold, UDim2.fromOffset(14, 38))

	local left = panel(gui, UDim2.fromOffset(12, 12), UDim2.fromOffset(240, 92))
	labels.Depth = label(left, "Depth 1", 22, Palette.Text, UDim2.fromOffset(12, 6))
	local bar = Instance.new("Frame")
	bar.BackgroundColor3 = Palette.VoidMist
	bar.BorderSizePixel = 0
	bar.Position = UDim2.fromOffset(12, 40)
	bar.Size = UDim2.fromOffset(216, 12)
	bar.Parent = left
	quotaFill = Instance.new("Frame")
	quotaFill.BackgroundColor3 = Palette.FrostTeal
	quotaFill.BorderSizePixel = 0
	quotaFill.Size = UDim2.fromScale(0, 1)
	quotaFill.Parent = bar
	labels.Quota = label(left, "", 14, Palette.Subtext, UDim2.fromOffset(12, 56))
	labels.Combo = label(left, "", 14, Palette.Amber, UDim2.fromOffset(12, 72))
	labels.Trial = label(left, "", 14, Palette.HexPlum, UDim2.fromOffset(12, 92))
	left.Size = UDim2.fromOffset(240, 114)
	labels.Trial.Size = UDim2.fromOffset(300, 20)

	local shop = panel(gui, UDim2.new(1, -12, 0.5, 0), UDim2.fromOffset(280, 36 + #Config.GiftUpgrades * 58), Vector2.new(1, 0.5))
	label(shop, "Gift Upgrades", 18, Palette.Text, UDim2.fromOffset(12, 6))
	for i, def in Config.GiftUpgrades do
		local y = 36 + (i - 1) * 58
		local row = {}
		row.Level = label(shop, "", 14, Palette.Text, UDim2.fromOffset(12, y))
		row.Cost = label(shop, "", 13, Palette.Subtext, UDim2.fromOffset(12, y + 22))
		row.Buy = button(shop, "Buy", UDim2.fromOffset(150, y + 6), UDim2.fromOffset(56, 34), function()
			PurchaseUpgrade:FireServer(def.Id, 1)
		end)
		row.Max = button(shop, "Max", UDim2.fromOffset(212, y + 6), UDim2.fromOffset(56, 34), function()
			PurchaseUpgrade:FireServer(def.Id, "Max")
		end)
		upgradeRows[def.Id] = row
	end

	labels.Hint = label(gui, "", 20, Palette.Text, UDim2.new(0.5, 0, 1, -40), Vector2.new(0.5, 1))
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
