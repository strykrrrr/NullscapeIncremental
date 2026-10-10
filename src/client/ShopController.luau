-- ShopController: the upgrade shop (docs/REWORK.md: three upgrades, plain names, shop between rounds). It opens on its
-- own after each round, closes when the next round's gathering starts, and can be toggled any time with the Upgrades
-- button or the U key. Ignite shows once you have reached Config.Ignite.MinDepth. Costs are shown from UpgradeMath;
-- the server decides every purchase.
-- Called by ClientMain.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local EconomyMath = require(Shared.EconomyMath)
local Formatter = require(Shared.Formatter)
local UpgradeMath = require(Shared.UpgradeMath)
local VisualStyle = require(Shared.VisualStyle)
local ClientState = require(script.Parent.ClientState)
local UIKit = require(script.Parent.UIKit)
local UIScaler = require(script.Parent.UIScaler)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local PurchaseUpgrade = Remotes:WaitForChild("PurchaseUpgrade") :: RemoteEvent
local IgniteRemote = Remotes:WaitForChild("Ignite") :: RemoteEvent

local Palette = VisualStyle.Palette

local ShopController = {}

type Row = { Def: any, Level: TextLabel, Cost: TextLabel, Buy: TextButton, Max: TextButton }

local panel: Frame
local rows: { Row } = {}
local igniteButton: TextButton
local igniteLabel: TextLabel

local ROW_HEIGHT = 64
local IGNITE_HEIGHT = 96
local ROWS_HEIGHT = 44 + #Config.Upgrades * ROW_HEIGHT
local WIDTH = 360

local function fmt(value): string
	return Formatter.format(value, ClientState.Settings.NumberFormat)
end

local function label(parent: Instance, size: number, color: Color3, role: string, position: UDim2, width: number): TextLabel
	local l = UIKit.Label(parent, "", size, color, position, role)
	l.Size = UDim2.fromOffset(width, size + 6)
	return l
end

local function refresh()
	if not panel then
		return
	end
	local wallet = ClientState.Currencies.Gifts or BigNum.Zero
	for _, row in rows do
		local level = ClientState.Upgrades[row.Def.Id] or 0
		local maxed = UpgradeMath.Remaining(row.Def, level) <= 0
		row.Level.Text = if row.Def.MaxLevel then string.format("Lv %d / %d", level, row.Def.MaxLevel) else string.format("Lv %d", level)
		if maxed then
			row.Cost.Text = "MAX"
			row.Buy.Visible, row.Max.Visible = false, false
		else
			local cost = UpgradeMath.Cost(row.Def, level)
			local affordable = BigNum.atLeast(wallet, cost)
			row.Cost.Text = fmt(cost) .. " Gifts"
			row.Cost.TextColor3 = if affordable then UIKit.Currency.Gifts else Palette.Subtext
			row.Buy.Visible, row.Max.Visible = true, true
			row.Buy.AutoButtonColor = affordable
			row.Buy.BackgroundTransparency = if affordable then 0 else 0.6
		end
	end
	local stats = ClientState.Stats
	local canIgnite = (stats.HighestDepth or 1) >= Config.Ignite.MinDepth
	igniteButton.Visible, igniteLabel.Visible = canIgnite, canIgnite
	panel.Size = UDim2.fromOffset(WIDTH, ROWS_HEIGHT + (if canIgnite then IGNITE_HEIGHT else 12))
	if canIgnite then
		local embers = EconomyMath.EmbersFor(BigNum.fromString(stats.RunGifts or "0;0"))
		igniteLabel.Text = string.format(
			"Reset Depth, Gifts and upgrades for +%d Embers (each +%d%% gift value, forever)",
			embers,
			Config.Ignite.EmberBonus * 100
		)
		igniteButton.Text = if embers > 0 then "IGNITE" else "IGNITE (no Embers yet)"
	end
end

local function setOpen(open: boolean)
	panel.Visible = open
	if open then
		refresh()
		UIKit.Appear(panel)
	end
end

local function buildRow(parent: Instance, def, index: number)
	local y = 44 + (index - 1) * ROW_HEIGHT
	local name = label(parent, 18, Palette.Text, "Heading", UDim2.fromOffset(16, y), 200)
	name.Text = def.Name
	local desc = label(parent, 13, Palette.Subtext, "Body", UDim2.fromOffset(16, y + 22), 200)
	desc.Text = def.Desc
	local row: Row = {
		Def = def,
		Level = label(parent, 13, Palette.Subtext, "Body", UDim2.fromOffset(16, y + 40), 90),
		Cost = label(parent, 14, UIKit.Currency.Gifts, "Heading", UDim2.fromOffset(110, y + 40), 120),
		Buy = UIKit.Button(parent, "Buy", UDim2.fromOffset(WIDTH - 124, y + 8), UDim2.fromOffset(52, 40), function()
			PurchaseUpgrade:FireServer(def.Id, false)
		end),
		Max = UIKit.Button(parent, "Max", UDim2.fromOffset(WIDTH - 66, y + 8), UDim2.fromOffset(52, 40), function()
			PurchaseUpgrade:FireServer(def.Id, true)
		end, "Secondary"),
	}
	table.insert(rows, row)
end

local started = false

function ShopController.Start()
	if started then
		return
	end
	started = true
	local gui = Instance.new("ScreenGui")
	gui.Name = "Shop"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10

	local height = ROWS_HEIGHT + IGNITE_HEIGHT
	panel = UIKit.Panel(gui, UDim2.new(1, -UIKit.Layout.Margin, 0.5, 0), UDim2.fromOffset(WIDTH, height), Vector2.new(1, 0.5))
	panel.Visible = false
	local title = label(panel, 22, Palette.Text, "Number", UDim2.fromOffset(16, 10), 200)
	title.Text = "UPGRADES"
	UIKit.Button(panel, "X", UDim2.fromOffset(WIDTH - 50, 8), UDim2.fromOffset(36, 32), function()
		setOpen(false)
	end, "Quiet")
	for index, def in Config.Upgrades do
		buildRow(panel, def, index)
	end
	local igniteY = ROWS_HEIGHT + 6
	igniteLabel = label(panel, 13, Palette.Subtext, "Body", UDim2.fromOffset(16, igniteY), WIDTH - 32)
	igniteLabel.TextWrapped = true
	igniteLabel.Size = UDim2.fromOffset(WIDTH - 32, 34)
	igniteButton = UIKit.Button(panel, "IGNITE", UDim2.fromOffset(16, igniteY + 38), UDim2.fromOffset(WIDTH - 32, 40), function()
		IgniteRemote:FireServer()
	end, "Secondary")
	igniteButton.TextColor3 = Palette.EmberCore

	local toggle = UIKit.Button(
		gui,
		"UPGRADES (U)",
		UDim2.new(1, -UIKit.Layout.Margin, 1, -UIKit.Layout.BottomClear - 10),
		UDim2.fromOffset(150, 44),
		function()
			setOpen(not panel.Visible)
		end
	)
	toggle.AnchorPoint = Vector2.new(1, 1)

	UIScaler.Attach(gui)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	ContextActionService:BindAction("ToggleShop", function(_, state)
		if state == Enum.UserInputState.Begin then
			setOpen(not panel.Visible)
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.U)

	ClientState.CurrencyChanged:Connect(refresh)
	ClientState.UpgradeChanged:Connect(refresh)
	ClientState.StatsChanged:Connect(refresh)
	ClientState.LoadedSignal:Connect(refresh)
	ClientState.RoundSummary:Connect(function()
		setOpen(true) -- between rounds: time to spend
	end)
	ClientState.RoundChanged:Connect(function(round)
		if round.Phase == "Gathering" and panel.Visible then
			setOpen(false)
		end
	end)
end

return ShopController
