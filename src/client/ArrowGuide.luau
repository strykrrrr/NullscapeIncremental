-- ArrowGuide: a floating marker over the nearest gift. Used by the tutorial's first step and by the Gift Compass item.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ArrowGuide = {}

local wanted: { [string]: boolean } = {} -- reasons that currently want the arrow on ("Tutorial", "Compass")
local marker: BillboardGui? = nil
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
	label.Font = Enum.Font.GothamBlack
	label.TextSize = 36
	label.TextColor3 = Color3.fromRGB(255, 209, 102)
	label.Parent = gui
	marker = gui
	return gui
end

local function update()
	local gui = ensureMarker()
	local player = Players.LocalPlayer
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local plots = Workspace:FindFirstChild("Plots")
	local plot = plots and plots:FindFirstChild(player.Name .. "_Plot")
	if not root or not plot then
		gui.Adornee = nil
		return
	end
	local best, bestDist = nil, math.huge
	for _, child in plot:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("GiftId") then
			local d = (child.Position - root.Position).Magnitude
			if d < bestDist then
				best, bestDist = child, d
			end
		end
	end
	gui.Adornee = best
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
		if marker then
			marker.Adornee = nil
			marker.Parent = nil
		end
	end
end

return ArrowGuide
