-- OfferController: popup cards for curse and enemy offers. Sends the choice to the server, which validates it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local VisualStyle = require(Shared.VisualStyle)
local UIScaler = require(script.Parent.UIScaler)
local ClientState = require(script.Parent.ClientState)
local ChooseOffer = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ChooseOffer") :: RemoteEvent

local Palette = VisualStyle.Palette
local OfferController = {}

local gui: ScreenGui
local root: Frame

local function describe(kind: string, id: string): (string, string)
	if kind == "Curse" or kind == "Greater" then
		local c = Config.Curses[id]
		local reward = c.Reward
		local text = if reward.Gifts
			then string.format("x%.2f gifts", reward.Gifts)
			elseif reward.Gold then string.format("x%.2f Gold", reward.Gold)
			else string.format("x%.2f all", reward.All)
		return c.Name, string.format("%s\n\nReward: %s\nWeight %d", c.Desc, text, c.Weight)
	end
	local blurbs = {
		Wisp = "Drifts toward you. Hit breaks your combo.",
		Mine = "Arms after 1 s. Knocks you back.",
		Hopper = "Jumps between tiles; watch the glow. Knocks you back.",
		Echo = "Follows your path 4 s behind. Hit respawns you.",
		Blinker = "Teleports in front of you after a warning cue. Hit respawns you.",
		Sentry = "Fires slow bolts from a tile edge. Break line of sight. Hit breaks combo.",
		Hollow = "Tiles it touches rot and fall. Clear its area first.",
	}
	return id, (blurbs[id] or "") .. "\n\nAdds a x1.1 Survivor bonus."
end

local function close()
	for _, child in root:GetChildren() do
		child:Destroy()
	end
	root.Visible = false
end

local function show(offer)
	close()
	if not offer then
		return
	end
	root.Visible = true
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.BuilderSansBold
	title.TextSize = 24
	title.TextColor3 = Palette.Text
	title.Text = if offer.Kind == "Curse"
		then "Choose a curse (or skip)"
		elseif offer.Kind == "Greater" then "GREATER CURSE - brutal, x10 reward (skipping costs Gold)"
		else "A new hazard joins your plot - pick one"
	title.Size = UDim2.new(1, 0, 0, 40)
	title.Parent = root

	local count = #offer.Options
	for i, id in offer.Options do
		local name, body = describe(offer.Kind, id)
		local card = Instance.new("TextButton")
		card.AutoButtonColor = true
		card.BackgroundColor3 = Palette.VoidMist
		card.BorderSizePixel = 0
		card.Size = UDim2.fromOffset(200, 190)
		card.Position = UDim2.new(0.5, (i - (count + 1) / 2) * 212 - 100, 0, 56)
		card.Text = name .. "\n\n" .. body
		card.TextWrapped = true
		card.TextSize = 14
		card.Font = Enum.Font.BuilderSansMedium
		card.TextColor3 = Palette.Text
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = card
		card.Activated:Connect(function()
			ChooseOffer:FireServer(id)
			close()
		end)
		card.Parent = root
	end
	if offer.Skippable then
		local skip = Instance.new("TextButton")
		skip.Text = "Skip"
		skip.Font = Enum.Font.BuilderSansBold
		skip.TextSize = 16
		skip.TextColor3 = Palette.VoidDeep
		skip.BackgroundColor3 = Palette.Subtext
		skip.BorderSizePixel = 0
		skip.Size = UDim2.fromOffset(120, 34)
		skip.Position = UDim2.new(0.5, -60, 0, 256)
		skip.Activated:Connect(function()
			ChooseOffer:FireServer(nil)
			close()
		end)
		skip.Parent = root
	end
end

local started = false

function OfferController.Start()
	if started then
		return
	end
	started = true
	gui = Instance.new("ScreenGui")
	gui.Name = "Offers"
	gui.ResetOnSpawn = false
	root = Instance.new("Frame")
	root.BackgroundColor3 = Palette.Panel
	root.BackgroundTransparency = 0.1
	root.BorderSizePixel = 0
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = UDim2.fromOffset(700, 310)
	root.Visible = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = root
	root.Parent = gui
	UIScaler.Attach(gui)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	ClientState.OfferChanged:Connect(show)
	if ClientState.Offer then
		show(ClientState.Offer)
	end
end

return OfferController
