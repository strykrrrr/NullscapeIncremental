-- EmbersTab: the Embers tab: Ignite and the Ember tree.
-- View only: every button is a request the server validates. Called by MenuController when this tab is shown.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local PrestigeMath = require(Shared.PrestigeMath)
local VisualStyle = require(Shared.VisualStyle)
local ClientState = require(script.Parent.Parent.ClientState)
local MenuWidgets = require(script.Parent.MenuWidgets)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Palette = VisualStyle.Palette
local text, button, fmt = MenuWidgets.Text, MenuWidgets.Button, MenuWidgets.Fmt

local EmbersTab = {}

function EmbersTab.Render(content: ScrollingFrame)
	local embers = ClientState.Currencies.Embers or BigNum.Zero
	local owned = ClientState.Trees.Embers
	local gain = PrestigeMath.EmbersGain(ClientState.TotalGifts)
	text(content, "Embers: " .. fmt(embers), 16, Palette.EmberCore, UDim2.fromOffset(8, 0))
	local can = PrestigeMath.CanIgnite(ClientState.TotalGifts)
	text(
		content,
		if can then "Ignite now for +" .. fmt(gain) .. " Embers" else "Ignite needs 1e10 total Gifts",
		13,
		Palette.Subtext,
		UDim2.fromOffset(8, 22),
		230
	)
	button(
		content,
		"Ignite",
		UDim2.fromOffset(240, 4),
		UDim2.fromOffset(70, 32),
		if can then Palette.EmberCore else Palette.VoidHaze,
		function()
			Remotes.Ignite:FireServer()
		end
	)
	local y = 48
	local nodes = table.clone(Config.EmberTree)
	table.insert(nodes, { Id = "Blaze", Name = "Blaze (repeatable)" })
	for _, node in nodes do
		local level = owned[node.Id] or 0
		local isBlaze = node.Id == "Blaze"
		local label = node.Name .. (if isBlaze then "  Lv " .. level elseif level > 0 then "  (owned)" else "")
		text(content, label, 14, if level > 0 and not isBlaze then Palette.FrostTeal else Palette.Text, UDim2.fromOffset(8, y))
		if isBlaze or level == 0 then
			local okBuy, reason = PrestigeMath.CanBuyNode(node.Id, owned, embers)
			local cost = PrestigeMath.NodeCost(node.Id, owned)
			text(
				content,
				"Cost " .. fmt(cost) .. (if reason and not okBuy and BigNum.atLeast(embers, cost) then "  - " .. reason else ""),
				12,
				Palette.Subtext,
				UDim2.fromOffset(8, y + 18)
			)
			button(
				content,
				"Buy",
				UDim2.fromOffset(250, y + 2),
				UDim2.fromOffset(60, 28),
				if okBuy then Palette.EmberCore else Palette.VoidHaze,
				function()
					Remotes.BuyTreeNode:FireServer(node.Id)
				end
			)
		end
		y += 38
	end
	content.CanvasSize = UDim2.fromOffset(0, y)
end

return EmbersTab
