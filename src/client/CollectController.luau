-- CollectController: takes a gift on the frame you touch it. Each frame it looks for gifts within your collect reach;
-- a touched gift vanishes at once (with its pop) and the server is asked for it. The server re-checks existence,
-- ownership and the touch against the path it saw you take (ContactMath), then pays; a gift it does not take comes back
-- after Config.Contact.PredictTimeout. This only decides when to ask, never what you earn.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local ContactMath = require(Shared.ContactMath)
local ItemMath = require(Shared.ItemMath)
local ClientState = require(script.Parent.ClientState)
local MovementController = require(script.Parent.MovementController)
local PlotLocator = require(script.Parent.PlotLocator)
local CollectGift = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CollectGift") :: RemoteEvent

local CollectController = {}

type Touched = { Part: BasePart, At: number }
local touched: { [number]: Touched } = {} -- giftId -> the gift hidden on touch, waiting for the server

local started = false

-- Shows or hides a gift (body, ribbon, bow and any light) on this client only.
local function setHidden(gift: BasePart, hidden: boolean)
	for _, part in { gift, unpack(gift:GetDescendants()) } do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = if hidden then 1 else 0
		elseif part:IsA("Light") then
			part.Enabled = not hidden
		end
	end
end

-- Your collect reach right now: the same base the server uses (items, class, sliding). Server-only bonuses (Hookshot,
-- Phantom) only make the server more lenient, never stricter.
local function reach(): number
	local class = Config.Classes[ClientState.Classes.Equipped]
	local radius = ItemMath.CollectRadius(ClientState.Items, not MovementController.IsGrounded(), class and class.Passive)
	if MovementController.IsSliding() then
		radius += Config.Slide.CollectBonus
	end
	return radius
end

local function step(player: Player)
	local now = os.clock()
	for id, entry in touched do
		if not entry.Part.Parent then
			touched[id] = nil -- taken
		elseif now - entry.At > Config.Contact.PredictTimeout then
			touched[id] = nil -- the server said no: put it back
			ClientState.ForgetGift(id)
			setHidden(entry.Part, false)
		end
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local plot = PlotLocator.Current() -- our plot, or the host's while in a party
	if not root or not plot or now < ClientState.DeadUntil then
		return
	end
	local phase = ClientState.Round and ClientState.Round.Phase
	local radius = reach()
	for _, child in plot:GetChildren() do
		local id = child:GetAttribute("GiftId")
		if id and not touched[id] and child:IsA("BasePart") and (child.Position - root.Position).Magnitude <= radius then
			local golden = child:GetAttribute("Golden") == true
			if ContactMath.GiftCollectable(golden, child:GetAttribute("Instant") == true, phase) then
				touched[id] = { Part = child, At = now }
				setHidden(child, true)
				ClientState.TouchGift(id, child.Position, golden)
				CollectGift:FireServer(id)
			end
		end
	end
end

function CollectController.Start()
	if started then
		return
	end
	started = true
	local player = Players.LocalPlayer
	RunService.Heartbeat:Connect(function()
		step(player)
	end)
end

return CollectController
