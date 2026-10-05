-- ItemsTab: the Items tab: buy item levels with Gold.
-- View only: every button is a request the server validates. Called by MenuController when this tab is shown.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local ItemMath = require(Shared.ItemMath)
local TrialMath = require(Shared.TrialMath)
local UpgradeMath = require(Shared.UpgradeMath)
local VisualStyle = require(Shared.VisualStyle)
local ClientState = require(script.Parent.Parent.ClientState)
local MenuWidgets = require(script.Parent.MenuWidgets)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Palette = VisualStyle.Palette
local text, button, fmt = MenuWidgets.Text, MenuWidgets.Button, MenuWidgets.Fmt

local ItemsTab = {}

function ItemsTab.Render(content: ScrollingFrame)
	local gold = ClientState.Currencies.Gold or BigNum.Zero
	local highest = ClientState.Highest or 1
	local trialFx = TrialMath.Effects(ClientState.Trials.Done)
	local y = 0
	for _, baseDef in Config.Items do
		local def = TrialMath.ItemDef(baseDef, trialFx) -- trial rewards raise stack caps
		local level = ClientState.Items[def.Id] or 0
		local unlocked = ItemMath.IsUnlocked(def, highest)
		text(
			content,
			string.format("%s  %d/%d", def.Name, level, def.MaxLevel),
			15,
			if unlocked then Palette.Text else Palette.Subtext,
			UDim2.fromOffset(8, y)
		)
		if not unlocked then
			text(content, "Unlocks at Depth " .. def.UnlockDepth, 12, Palette.Subtext, UDim2.fromOffset(8, y + 19))
		elseif level >= def.MaxLevel then
			text(content, "MAX", 12, Palette.Gold, UDim2.fromOffset(8, y + 19))
		else
			local cost = UpgradeMath.Cost(def, level)
			text(content, "Cost " .. fmt(cost) .. " Gold", 12, Palette.Subtext, UDim2.fromOffset(8, y + 19))
			local can = BigNum.atLeast(gold, cost)
			button(
				content,
				"Buy",
				UDim2.fromOffset(250, y + 2),
				UDim2.fromOffset(60, 30),
				if can then Palette.Gold else Palette.VoidHaze,
				function()
					Remotes.PurchaseItem:FireServer(def.Id, 1)
				end
			)
		end
		y += 40
	end
	content.CanvasSize = UDim2.fromOffset(0, y)
end

return ItemsTab
