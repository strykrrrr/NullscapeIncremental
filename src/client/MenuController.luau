-- MenuController: Items and Classes menus (toggle with Q or the on-screen button).
-- Pure view code: every action is a request to the server, which validates it.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local ClassMath = require(Shared.ClassMath)
local Config = require(Shared.Config)
local Formatter = require(Shared.Formatter)
local ItemMath = require(Shared.ItemMath)
local UpgradeMath = require(Shared.UpgradeMath)
local VisualStyle = require(Shared.VisualStyle)
local ClientState = require(script.Parent.ClientState)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Palette = VisualStyle.Palette
local MenuController = {}

local gui: ScreenGui
local frame: Frame
local content: Frame
local tab = "Items"

local function fmt(v)
	return Formatter.format(v, ClientState.Settings.NumberFormat)
end

local function text(parent: Instance, str: string, size: number, color: Color3, pos: UDim2, width: number?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamMedium
	l.Text = str
	l.TextSize = size
	l.TextColor3 = color
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Position = pos
	l.Size = UDim2.fromOffset(width or 300, size + 4)
	l.Parent = parent
	return l
end

local function button(parent: Instance, str: string, pos: UDim2, size: UDim2, color: Color3, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Text = str
	b.Font = Enum.Font.GothamBold
	b.TextSize = 13
	b.TextColor3 = Palette.VoidDeep
	b.BackgroundColor3 = color
	b.BorderSizePixel = 0
	b.Position = pos
	b.Size = size
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = b
	b.Activated:Connect(onClick)
	b.Parent = parent
	return b
end

local function renderItems()
	local gold = ClientState.Currencies.Gold or BigNum.Zero
	local highest = ClientState.Highest or 1
	local y = 0
	for _, def in Config.Items do
		local level = ClientState.Items[def.Id] or 0
		local unlocked = ItemMath.IsUnlocked(def, highest)
		text(content, string.format("%s  %d/%d", def.Name, level, def.MaxLevel), 15, if unlocked then Palette.Text else Palette.Subtext, UDim2.fromOffset(8, y))
		if not unlocked then
			text(content, "Unlocks at Depth " .. def.UnlockDepth, 12, Palette.Subtext, UDim2.fromOffset(8, y + 19))
		elseif level >= def.MaxLevel then
			text(content, "MAX", 12, Palette.Gold, UDim2.fromOffset(8, y + 19))
		else
			local cost = UpgradeMath.Cost(def, level)
			text(content, "Cost " .. fmt(cost) .. " Gold", 12, Palette.Subtext, UDim2.fromOffset(8, y + 19))
			local can = BigNum.atLeast(gold, cost)
			button(content, "Buy", UDim2.fromOffset(250, y + 2), UDim2.fromOffset(60, 30), if can then Palette.Gold else Palette.VoidHaze, function()
				Remotes.PurchaseItem:FireServer(def.Id, 1)
			end)
		end
		y += 40
	end
	content.CanvasSize = UDim2.fromOffset(0, y)
end

local function renderClasses()
	local y = 0
	local data = ClientState.Classes
	for _, name in Config.ClassOrder do
		local def = Config.Classes[name]
		local owned = data.Owned[name]
		local mastery = data.Mastery[name]
		local title = name .. (if data.Equipped == name then "  (equipped)" else "")
		text(content, title, 15, if owned then Palette.Text else Palette.Subtext, UDim2.fromOffset(8, y))
		local detail
		if owned then
			detail = "Mastery " .. (if mastery then mastery.Level else 0)
		elseif def.Unlock and def.Unlock.Embers then
			detail = def.Unlock.Embers .. " Embers"
		elseif def.Unlock and def.Unlock.Ascend then
			detail = "Needs Ascend " .. def.Unlock.Ascend
		else
			detail = "Needs a badge"
		end
		text(content, detail, 12, Palette.Subtext, UDim2.fromOffset(8, y + 19))
		if owned and data.Equipped ~= name then
			button(content, "Equip", UDim2.fromOffset(240, y + 2), UDim2.fromOffset(70, 30), Palette.FrostTeal, function()
				Remotes.EquipClass:FireServer(name)
			end)
		elseif not owned then
			button(content, "Unlock", UDim2.fromOffset(240, y + 2), UDim2.fromOffset(70, 30), Palette.Gold, function()
				Remotes.UnlockClass:FireServer(name)
			end)
		end
		y += 40
	end
	content.CanvasSize = UDim2.fromOffset(0, y)
end

local function render()
	for _, child in content:GetChildren() do
		child:Destroy()
	end
	if tab == "Items" then
		renderItems()
	else
		renderClasses()
	end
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
	frame.Size = UDim2.fromOffset(330, 420)
	frame.Visible = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame
	frame.Parent = gui

	for i, name in { "Items", "Classes" } do
		button(frame, name, UDim2.fromOffset(8 + (i - 1) * 100, 8), UDim2.fromOffset(92, 28), Palette.VoidHaze, function()
			tab = name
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
	ClientState.RoundChanged:Connect(function(round)
		ClientState.Highest = math.max(ClientState.Highest or 1, round.Depth)
	end)
end

return MenuController
