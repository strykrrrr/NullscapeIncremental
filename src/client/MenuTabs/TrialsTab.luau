-- TrialsTab: the Trials tab: trials, the Weekly Trial and its leaderboard.
-- View only: every button is a request the server validates. Called by MenuController when this tab is shown.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local TrialMath = require(Shared.TrialMath)
local VisualStyle = require(Shared.VisualStyle)
local ClientState = require(script.Parent.Parent.ClientState)
local MenuWidgets = require(script.Parent.MenuWidgets)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Palette = VisualStyle.Palette
local text, button = MenuWidgets.Text, MenuWidgets.Button

local TrialsTab = {}

function TrialsTab.Render(content: ScrollingFrame)
	local unlocked = ClientState.Trees.Shards.Trialbound ~= nil
	local active = ClientState.Trials.ActiveId
	local fx = TrialMath.Effects(ClientState.Trials.Done)
	local y = 0
	if not unlocked then
		text(content, "Trials unlock with the Void Shard node Trialbound.", 13, Palette.Subtext, UDim2.fromOffset(8, y), 380)
		y += 24
	end
	text(
		content,
		string.format("Permanent: gift gain ^%.3f   +%d item stack   +%d curse option", fx.GiftPow, fx.ItemCap, fx.CurseOptions),
		12,
		Palette.Subtext,
		UDim2.fromOffset(8, y),
		390
	)
	y += 22
	if active then
		local trial = if active == "Weekly" then { Name = "Weekly Trial (no target - go as deep as you can)" } else TrialMath.Get(active)
		text(content, "RUNNING: " .. trial.Name, 15, Palette.Gold, UDim2.fromOffset(8, y), 290)
		button(content, "Abandon", UDim2.fromOffset(300, y - 2), UDim2.fromOffset(80, 26), Palette.SignalRed, function()
			Remotes.AbandonTrial:FireServer()
		end)
		y += 26
		text(content, "Your real progress is saved and comes back when it ends.", 12, Palette.Subtext, UDim2.fromOffset(8, y), 390)
		y += 24
	end
	-- Weekly Trial: a rotating curse set with a server-wide leaderboard.
	local weekly = ClientState.Weekly
	text(content, if weekly then weekly.Name else "Weekly Trial", 15, Palette.Gold, UDim2.fromOffset(8, y), 300)
	if weekly then
		local names = {}
		for _, curse in weekly.Curses do
			table.insert(names, Config.Curses[curse].Name)
		end
		text(
			content,
			table.concat(names, ", ") .. "   |   your best: Depth " .. weekly.Best,
			11,
			Palette.Subtext,
			UDim2.fromOffset(8, y + 17),
			390
		)
		if unlocked and not active then
			button(content, "Play", UDim2.fromOffset(320, y), UDim2.fromOffset(60, 26), Palette.Gold, function()
				Remotes.StartTrial:FireServer("Weekly")
			end)
		end
		y += 38
		for i, row in weekly.Board do
			text(content, string.format("%d. %s  -  Depth %d", i, row.Name, row.Score), 12, Palette.Text, UDim2.fromOffset(16, y), 360)
			y += 16
		end
		y += 8
	else
		y += 24
	end
	for _, trial in Config.Trials do
		local done = ClientState.Trials.Done[trial.Id]
		text(
			content,
			string.format("%s  (reach Depth %d)%s", trial.Name, trial.Target, if done then "  DONE" else ""),
			14,
			if done then Palette.FrostTeal else Palette.Text,
			UDim2.fromOffset(8, y),
			300
		)
		local names = {}
		for _, curse in trial.Curses do
			table.insert(names, Config.Curses[curse].Name)
		end
		text(
			content,
			table.concat(names, ", ") .. "  |  " .. TrialMath.RewardText(trial.Reward),
			11,
			Palette.Subtext,
			UDim2.fromOffset(8, y + 17),
			390
		)
		if unlocked and not active then
			button(
				content,
				"Start",
				UDim2.fromOffset(320, y),
				UDim2.fromOffset(60, 26),
				if done then Palette.VoidHaze else Palette.HexPlum,
				function()
					Remotes.StartTrial:FireServer(trial.Id)
				end
			)
		end
		y += 40
	end
	content.CanvasSize = UDim2.fromOffset(0, y)
end

return TrialsTab
