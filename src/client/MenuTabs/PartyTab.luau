-- PartyTab: the Party tab: invites, members, leaving and private servers.
-- View only: every button is a request the server validates. Called by MenuController when this tab is shown.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local VisualStyle = require(Shared.VisualStyle)
local ClientState = require(script.Parent.Parent.ClientState)
local MenuWidgets = require(script.Parent.MenuWidgets)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Palette = VisualStyle.Palette
local text, button = MenuWidgets.Text, MenuWidgets.Button

local PartyTab = {}

function PartyTab.Render(content: ScrollingFrame, rerender: () -> ())
	local party = ClientState.Party
	local y = 0
	if ClientState.PartyInvite then
		text(content, ClientState.PartyInvite.From .. " invited you", 15, Palette.Gold, UDim2.fromOffset(8, y))
		button(content, "Accept", UDim2.fromOffset(170, y), UDim2.fromOffset(64, 26), Palette.FrostTeal, function()
			Remotes.PartyRespond:FireServer(true)
			ClientState.PartyInvite = nil
			rerender()
		end)
		button(content, "Decline", UDim2.fromOffset(240, y), UDim2.fromOffset(64, 26), Palette.VoidHaze, function()
			Remotes.PartyRespond:FireServer(false)
			ClientState.PartyInvite = nil
			rerender()
		end)
		y += 36
	end
	if #party.Members > 0 then
		text(content, "Party (" .. #party.Members .. "/" .. Config.Party.MaxMembers .. ")", 16, Palette.Text, UDim2.fromOffset(8, y))
		button(content, "Leave", UDim2.fromOffset(240, y), UDim2.fromOffset(64, 26), Palette.SignalRed, function()
			Remotes.PartyLeave:FireServer()
		end)
		if party.Host == Players.LocalPlayer.Name and #party.Members >= 2 then
			button(content, "Private server", UDim2.fromOffset(310, y), UDim2.fromOffset(90, 26), Palette.HexPlum, function()
				Remotes.StartPrivateParty:FireServer()
			end)
		end
		y += 26
		for _, name in party.Members do
			text(content, (if name == party.Host then "[host] " else "") .. name, 14, Palette.Subtext, UDim2.fromOffset(16, y))
			y += 20
		end
		y += 10
	end
	text(content, "Invite a player", 16, Palette.Text, UDim2.fromOffset(8, y))
	y += 26
	for _, other in Players:GetPlayers() do
		if other ~= Players.LocalPlayer then
			text(content, other.Name, 14, Palette.Text, UDim2.fromOffset(8, y + 4))
			button(content, "Invite", UDim2.fromOffset(240, y), UDim2.fromOffset(64, 26), Palette.Gold, function()
				Remotes.PartyInvite:FireServer(other.UserId)
			end)
			y += 32
		end
	end
	content.CanvasSize = UDim2.fromOffset(0, y)
end

return PartyTab
