-- ShardsTab: the Shards tab: Ascend, Rupture and the Void Shard tree.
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

local ShardsTab = {}

function ShardsTab.Render(content: ScrollingFrame)
	local shards = ClientState.Currencies.Shards or BigNum.Zero
	local owned = ClientState.Trees.Shards
	local null = BigNum.toNumber(ClientState.Currencies.Null or BigNum.Zero)
	local gain = PrestigeMath.ShardsGainWithNull(ClientState.AscendPeakLog or 0, null)
	text(content, "Void Shards: " .. fmt(shards), 16, Palette.HexPlum, UDim2.fromOffset(8, 0))
	text(
		content,
		if gain >= 1 then "Ascend now for +" .. gain .. " Shards" else "Ascend needs about e300 total Gifts",
		13,
		Palette.Subtext,
		UDim2.fromOffset(8, 22),
		230
	)
	button(
		content,
		"Ascend",
		UDim2.fromOffset(240, 4),
		UDim2.fromOffset(70, 32),
		if gain >= 1 then Palette.HexPlum else Palette.VoidHaze,
		function()
			Remotes.Ascend:FireServer()
		end
	)
	local nullGain = PrestigeMath.NullGain(ClientState.RupturePeakLog or 0)
	text(
		content,
		"Null: "
			.. fmt(ClientState.Currencies.Null or BigNum.Zero)
			.. (if nullGain >= 1 then "   Rupture gives +" .. nullGain else "   Rupture needs about e1e5 Gifts"),
		13,
		Palette.Subtext,
		UDim2.fromOffset(8, 40),
		230
	)
	button(
		content,
		"Rupture",
		UDim2.fromOffset(240, 40),
		UDim2.fromOffset(70, 28),
		if nullGain >= 1 then Palette.SignalRed else Palette.VoidHaze,
		function()
			Remotes.Rupture:FireServer()
		end
	)
	local y = 76
	local nodes = table.clone(Config.ShardTree)
	table.insert(nodes, { Id = "Fracture", Name = "Fracture (repeatable)" })
	for _, node in nodes do
		local level = owned[node.Id] or 0
		local repeatable = node.Id == "Fracture"
		text(
			content,
			node.Name .. (if repeatable then "  Lv " .. level elseif level > 0 then "  (owned)" else ""),
			14,
			if level > 0 and not repeatable then Palette.FrostTeal else Palette.Text,
			UDim2.fromOffset(8, y)
		)
		if repeatable or level == 0 then
			local okBuy = PrestigeMath.CanBuyShardNode(node.Id, owned, shards)
			text(content, "Cost " .. fmt(PrestigeMath.ShardNodeCost(node.Id, owned)), 12, Palette.Subtext, UDim2.fromOffset(8, y + 18))
			button(
				content,
				"Buy",
				UDim2.fromOffset(250, y + 2),
				UDim2.fromOffset(60, 28),
				if okBuy then Palette.HexPlum else Palette.VoidHaze,
				function()
					Remotes.BuyShardNode:FireServer(node.Id)
				end
			)
		end
		y += 38
	end
	content.CanvasSize = UDim2.fromOffset(0, y)
end

return ShardsTab
