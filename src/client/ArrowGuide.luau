-- ArrowGuide: a floating marker over the nearest gift. Used by the tutorial's first step and by the Gift Compass item.
-- Gifts have no Instance of their own (GiftField), so the marker sits on a small invisible anchor moved to the gift.

local GiftField = require(script.Parent.GiftField)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ArrowGuide = {}

local wanted: { [string]: boolean } = {} -- reasons that currently want the arrow on ("Tutorial", "Compass")
local marker: BillboardGui? = nil
local anchor: Part? = nil
local connection: RBXScriptConnection? = nil

local function ensureMarker(): BillboardGui
	if marker then
		return marker
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "GiftArrow"
	gui.Size = UDim2.fromOffset(40, 40)
	gui.StudsOffset = Vector3.new(0, 5, 0)
	gui.AlwaysOnTop = true
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = "v"
	label.Font = Enum.Font.BuilderSansExtraBold
	label.TextSize = 36
	label.TextColor3 = Color3.fromRGB(255, 209, 102)
	label.Parent = gui
	marker = gui
	local spot = Instance.new("Part")
	spot.Name = "GiftArrowAnchor"
	spot.Anchored, spot.CanCollide, spot.CanTouch, spot.CanQuery = true, false, false, false
	spot.Transparency = 1
	spot.Size = Vector3.one * 0.2
	anchor = spot
	gui.Adornee = spot
	return gui
end

local function update()
	local gui = ensureMarker()
	local player = Players.LocalPlayer
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local best = if root then GiftField.Nearest(root.Position) else nil
	local spot = anchor :: Part
	if best then
		spot.Position = best.Position
		spot.Parent = Workspace
	else
		spot.Parent = nil
	end
	gui.Parent = if best then player:FindFirstChildOfClass("PlayerGui") else nil
end

-- Turns the arrow on/off for one reason; it shows while any reason wants it.
function ArrowGuide.Set(reason: string, on: boolean)
	wanted[reason] = on or nil
	if next(wanted) and not connection then
		connection = RunService.Heartbeat:Connect(update)
	elseif not next(wanted) and connection then
		connection:Disconnect()
		connection = nil
		if marker and anchor then
			marker.Parent = nil
			anchor.Parent = nil
		end
	end
end

return ArrowGuide
