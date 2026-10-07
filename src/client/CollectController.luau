-- CollectController: takes a gift on the frame you touch it. Each frame it looks up gifts within your collect reach in
-- GiftField (a few grid cells, not the whole plot); a touched gift vanishes at once (with its pop) and the server is
-- asked for it. The server re-checks existence,
-- ownership and the touch against the path it saw you take (ContactMath), then pays; a gift it does not take comes back
-- after Config.Contact.PredictTimeout plus the server's PendingWindow (a claim the server holds while its copy of your
-- position catches up must not flash back first). This only decides when to ask, never what you earn.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local ContactMath = require(Shared.ContactMath)
local ItemMath = require(Shared.ItemMath)
local ClientState = require(script.Parent.ClientState)
local MovementController = require(script.Parent.MovementController)
local GiftField = require(script.Parent.GiftField)
local CollectGift = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CollectGift") :: RemoteEvent

local CollectController = {}

local touched: { [number]: number } = {} -- giftId -> os.clock() of the touch, hidden while the server decides
-- The server may hold a claim for PendingWindow before answering, on top of the usual round trip.
local HIDE_SECONDS = Config.Contact.PredictTimeout + Config.Contact.PendingWindow

local started = false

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
	for id, at in touched do
		if not GiftField.Get(id) then
			touched[id] = nil -- taken
		elseif now - at > HIDE_SECONDS then
			touched[id] = nil -- the server said no: put it back
			ClientState.ForgetGift(id)
			GiftField.SetHidden(id, false)
		end
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or now < ClientState.DeadUntil then
		return
	end
	local phase = ClientState.Round and ClientState.Round.Phase
	GiftField.Near(root.Position, reach(), function(gift)
		if not touched[gift.Id] and ContactMath.GiftCollectable(gift.Golden, gift.Instant, phase) then
			touched[gift.Id] = now
			GiftField.SetHidden(gift.Id, true)
			ClientState.TouchGift(gift.Id, gift.Position, gift.Golden)
			CollectGift:FireServer(gift.Id)
		end
	end)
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
