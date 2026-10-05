-- HazardsTab: the Hazards tab: upcoming offers, active enemies and curses, the enemy roster.
-- View only: every button is a request the server validates. Called by MenuController when this tab is shown.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local VisualStyle = require(Shared.VisualStyle)
local ClientState = require(script.Parent.Parent.ClientState)
local MenuWidgets = require(script.Parent.MenuWidgets)

local Palette = VisualStyle.Palette
local text = MenuWidgets.Text

local HazardsTab = {}

function HazardsTab.Render(content: ScrollingFrame)
	local y = 0
	local curses, enemies = ClientState.Curses, ClientState.Enemies
	local weight = 0
	for _, id in curses.Active do
		weight += Config.Curses[id].Weight
	end
	text(content, "Offers appear after you bank a round:", 13, Palette.Subtext, UDim2.fromOffset(8, y), 320)
	y += 20
	text(
		content,
		string.format("Enemy offer at Depth %d  (pick 1 of 2)", enemies.NextOfferDepth or 5),
		14,
		Palette.Text,
		UDim2.fromOffset(8, y),
		320
	)
	y += 20
	text(
		content,
		string.format("Curse offer at Depth %d  (pick 1 of 3, or skip)", curses.NextOfferDepth or 5),
		14,
		Palette.Text,
		UDim2.fromOffset(8, y),
		320
	)
	y += 20
	text(content, string.format("Greater Curse at Depth %d", curses.NextGreaterDepth or 25), 14, Palette.Text, UDim2.fromOffset(8, y), 320)
	y += 30
	text(content, "Active enemies", 15, Palette.Gold, UDim2.fromOffset(8, y))
	y += 22
	if #enemies.Active == 0 then
		text(content, "none yet", 13, Palette.Subtext, UDim2.fromOffset(16, y))
		y += 20
	end
	for _, id in enemies.Active do
		text(content, id, 13, Palette.Text, UDim2.fromOffset(16, y))
		y += 20
	end
	text(content, "Enemy roster (unlock Depth)", 15, Palette.Gold, UDim2.fromOffset(8, y + 6), 320)
	y += 28
	for _, id in Config.EnemyOrder do
		local def = Config.Enemies[id]
		local unlocked = (ClientState.Highest or 1) >= def.UnlockDepth
		text(
			content,
			string.format("%s  Depth %d%s", id, def.UnlockDepth, if table.find(enemies.Active, id) then "  (active)" else ""),
			13,
			if unlocked then Palette.Text else Palette.Subtext,
			UDim2.fromOffset(16, y)
		)
		y += 20
	end
	y += 8
	text(content, string.format("Active curses  (Weight %d)", weight), 15, Palette.Gold, UDim2.fromOffset(8, y), 320)
	y += 22
	if #curses.Active == 0 then
		text(content, "none yet", 13, Palette.Subtext, UDim2.fromOffset(16, y))
		y += 20
	end
	for _, id in curses.Active do
		local c = Config.Curses[id]
		text(content, string.format("%s  (Weight %d): %s", c.Name, c.Weight, c.Desc), 12, Palette.Text, UDim2.fromOffset(16, y), 370)
		y += 20
	end
	content.CanvasSize = UDim2.fromOffset(0, y + 10)
end

return HazardsTab
