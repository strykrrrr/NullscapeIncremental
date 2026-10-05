-- DailyTab: the Daily tab: daily reward and quests.
-- View only: every button is a request the server validates. Called by MenuController when this tab is shown.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local VisualStyle = require(Shared.VisualStyle)
local ClientState = require(script.Parent.Parent.ClientState)
local MenuWidgets = require(script.Parent.MenuWidgets)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Palette = VisualStyle.Palette
local text, button = MenuWidgets.Text, MenuWidgets.Button

local DailyTab = {}

function DailyTab.Render(content: ScrollingFrame)
	local d = ClientState.Daily
	if not d then
		text(content, "Loading...", 14, Palette.Subtext, UDim2.fromOffset(8, 4))
		return
	end
	text(content, "Daily reward (streak " .. d.Streak .. ")", 16, Palette.Text, UDim2.fromOffset(8, 0))
	if d.NextDay then
		text(
			content,
			"Day " .. d.NextDay .. ": " .. Config.Daily.Rewards[d.NextDay] .. " Tokens",
			13,
			Palette.Subtext,
			UDim2.fromOffset(8, 22)
		)
		button(content, "Claim", UDim2.fromOffset(240, 4), UDim2.fromOffset(70, 32), Palette.Gold, function()
			Remotes.ClaimDaily:FireServer()
		end)
	else
		text(content, "Come back tomorrow", 13, Palette.Subtext, UDim2.fromOffset(8, 22))
	end
	local y = 56
	text(content, "Daily quests", 16, Palette.Text, UDim2.fromOffset(8, y))
	y += 26
	for _, q in d.Quests do
		text(
			content,
			string.format("%s  (%d/%d)%s", q.Text, q.Progress, q.Target, if q.Done then "  done" else ""),
			13,
			if q.Done then Palette.FrostTeal else Palette.Text,
			UDim2.fromOffset(8, y),
			300
		)
		text(content, string.format("Reward: %d %s", q.Reward.Amount, q.Reward.Currency), 12, Palette.Subtext, UDim2.fromOffset(8, y + 16))
		y += 40
	end
	content.CanvasSize = UDim2.fromOffset(0, y)
end

return DailyTab
