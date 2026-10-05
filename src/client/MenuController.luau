-- MenuController: Items and Classes menus (toggle with Q or the on-screen button).
-- Pure view code: every action is a request to the server, which validates it.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local Formatter = require(Shared.Formatter)
local ItemMath = require(Shared.ItemMath)
local TrialMath = require(Shared.TrialMath)
local PrestigeMath = require(Shared.PrestigeMath)
local UpgradeMath = require(Shared.UpgradeMath)
local VisualStyle = require(Shared.VisualStyle)
local UIScaler = require(script.Parent.UIScaler)
local ClientState = require(script.Parent.ClientState)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Palette = VisualStyle.Palette
local MenuController = {}

local gui: ScreenGui
local frame: Frame
local content: Frame
local tab = "Items"

local function fmt(v)
	return Formatter.format(v, ClientState.Settings.NumberFormat)
end

local function text(parent: Instance, str: string, size: number, color: Color3, pos: UDim2, width: number?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.BuilderSansMedium
	l.Text = str
	l.TextSize = size
	l.TextColor3 = color
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Position = pos
	l.Size = UDim2.fromOffset(width or 300, size + 4)
	l.Parent = parent
	return l
end

local function button(parent: Instance, str: string, pos: UDim2, size: UDim2, color: Color3, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Text = str
	b.Font = Enum.Font.BuilderSansBold
	b.TextSize = 13
	b.TextColor3 = Palette.VoidDeep
	b.BackgroundColor3 = color
	b.BorderSizePixel = 0
	b.Position = pos
	b.Size = size
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = b
	b.Activated:Connect(onClick)
	b.Parent = parent
	return b
end

local render -- forward declaration: some views re-render after a click

local function renderItems()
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

local function renderClasses()
	local y = 0
	local data = ClientState.Classes
	for _, name in Config.ClassOrder do
		local def = Config.Classes[name]
		local owned = data.Owned[name]
		local mastery = data.Mastery[name]
		local title = name .. (if data.Equipped == name then "  (equipped)" else "")
		text(content, title, 15, if owned then Palette.Text else Palette.Subtext, UDim2.fromOffset(8, y))
		local detail
		if owned then
			detail = "Mastery " .. (if mastery then mastery.Level else 0)
		elseif def.Unlock and def.Unlock.Embers then
			detail = def.Unlock.Embers .. " Embers"
		elseif def.Unlock and def.Unlock.Ascend then
			detail = "Needs Ascend " .. def.Unlock.Ascend
		else
			detail = "Needs a badge"
		end
		text(content, detail, 12, Palette.Subtext, UDim2.fromOffset(8, y + 19))
		if owned and data.Equipped ~= name then
			button(content, "Equip", UDim2.fromOffset(240, y + 2), UDim2.fromOffset(70, 30), Palette.FrostTeal, function()
				Remotes.EquipClass:FireServer(name)
			end)
		elseif not owned then
			button(content, "Unlock", UDim2.fromOffset(240, y + 2), UDim2.fromOffset(70, 30), Palette.Gold, function()
				Remotes.UnlockClass:FireServer(name)
			end)
		end
		y += 40
	end
	content.CanvasSize = UDim2.fromOffset(0, y)
end

local function renderEmbers()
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

local function renderParty()
	local party = ClientState.Party
	local y = 0
	if ClientState.PartyInvite then
		text(content, ClientState.PartyInvite.From .. " invited you", 15, Palette.Gold, UDim2.fromOffset(8, y))
		button(content, "Accept", UDim2.fromOffset(170, y), UDim2.fromOffset(64, 26), Palette.FrostTeal, function()
			Remotes.PartyRespond:FireServer(true)
			ClientState.PartyInvite = nil
			render()
		end)
		button(content, "Decline", UDim2.fromOffset(240, y), UDim2.fromOffset(64, 26), Palette.VoidHaze, function()
			Remotes.PartyRespond:FireServer(false)
			ClientState.PartyInvite = nil
			render()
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

local function renderHazards()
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

local function renderTrials()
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

local function renderDaily()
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

local function renderShards()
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

local function renderSettings()
	local s = ClientState.Settings
	local y = 4
	local function toggle(key: string, name: string)
		text(content, name .. ": " .. (if s[key] then "On" else "Off"), 15, Palette.Text, UDim2.fromOffset(8, y))
		button(content, "Toggle", UDim2.fromOffset(230, y - 2), UDim2.fromOffset(80, 28), Palette.FrostTeal, function()
			Remotes.SetSetting:FireServer(key, not s[key])
		end)
		y += 38
	end
	text(content, "Number format: " .. tostring(s.NumberFormat), 15, Palette.Text, UDim2.fromOffset(8, y))
	button(content, "Switch", UDim2.fromOffset(230, y - 2), UDim2.fromOffset(80, 28), Palette.FrostTeal, function()
		Remotes.SetSetting:FireServer("NumberFormat", if s.NumberFormat == "Suffix" then "Scientific" else "Suffix")
	end)
	y += 38
	toggle("ReduceEffects", "Reduce effects")
	toggle("AutoBank", "Auto-bank")
	toggle("AutoBuy", "Auto-buy")
	local order = { "Grip", "Balanced", "Slide" }
	local nextStance = order[(table.find(order, s.Stance or "Balanced") or 2) % 3 + 1]
	text(
		content,
		"Stance: " .. tostring(s.Stance) .. (if (ClientState.Highest or 1) < 8 then " (unlocks at Depth 8)" else ""),
		15,
		Palette.Text,
		UDim2.fromOffset(8, y),
		220
	)
	button(content, "Cycle", UDim2.fromOffset(230, y - 2), UDim2.fromOffset(80, 28), Palette.FrostTeal, function()
		Remotes.SetSetting:FireServer("Stance", nextStance)
	end)
	y += 38
	local presets = { 0, 10, 100, 1000, 10000 }
	local current = s.AutoIgniteAt or 0
	local nextPreset = presets[(table.find(presets, current) or 0) % #presets + 1]
	text(
		content,
		"Auto-Ignite at: " .. (if current == 0 then "Off" else current .. " Embers") .. " (needs Auto-Ignite node)",
		13,
		Palette.Text,
		UDim2.fromOffset(8, y),
		220
	)
	button(content, "Cycle", UDim2.fromOffset(230, y - 2), UDim2.fromOffset(80, 28), Palette.FrostTeal, function()
		Remotes.SetSetting:FireServer("AutoIgniteAt", nextPreset)
	end)
	y += 38
	content.CanvasSize = UDim2.fromOffset(0, y)
end

function render()
	for _, child in content:GetChildren() do
		child:Destroy()
	end
	if tab == "Items" then
		renderItems()
	elseif tab == "Classes" then
		renderClasses()
	elseif tab == "Embers" then
		renderEmbers()
	elseif tab == "Daily" then
		renderDaily()
	elseif tab == "Party" then
		renderParty()
	elseif tab == "Hazards" then
		renderHazards()
	elseif tab == "Shards" then
		renderShards()
	elseif tab == "Trials" then
		renderTrials()
	else
		renderSettings()
	end
end

local function setVisible(visible: boolean)
	frame.Visible = visible
	if visible then
		render()
	end
end

local started = false

function MenuController.Start()
	if started then
		return
	end
	started = true

	gui = Instance.new("ScreenGui")
	gui.Name = "Menus"
	gui.ResetOnSpawn = false

	frame = Instance.new("Frame")
	frame.BackgroundColor3 = Palette.Panel
	frame.BorderSizePixel = 0
	frame.AnchorPoint = Vector2.new(0, 0.5)
	frame.Position = UDim2.new(0, 12, 0.5, 0)
	frame.Size = UDim2.fromOffset(410, 440)
	frame.Visible = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame
	frame.Parent = gui

	for i, name in { "Items", "Classes", "Hazards", "Embers", "Shards", "Trials", "Daily", "Party", "Settings" } do
		button(frame, name, UDim2.fromOffset(4 + (i - 1) * 45, 8), UDim2.fromOffset(43, 28), Palette.VoidHaze, function()
			tab = name
			if name == "Trials" then
				Remotes.RequestWeekly:FireServer() -- refresh the weekly curses and leaderboard
			end
			render()
		end)
	end

	content = Instance.new("ScrollingFrame")
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.Position = UDim2.fromOffset(0, 44)
	content.Size = UDim2.new(1, 0, 1, -48)
	content.ScrollBarThickness = 4
	content.Parent = frame

	UIScaler.Attach(gui)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	ContextActionService:BindAction("ToggleMenu", function(_, state)
		if state == Enum.UserInputState.Begin then
			setVisible(not frame.Visible)
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.Q, Enum.KeyCode.ButtonStart)
	ContextActionService:SetTitle("ToggleMenu", "Menu")

	local function maybeRender()
		if frame.Visible then
			render()
		end
	end
	ClientState.CurrencyChanged:Connect(maybeRender)
	ClientState.UpgradeChanged:Connect(maybeRender)
	ClientState.ClassesChanged:Connect(maybeRender)
	ClientState.HazardsChanged:Connect(maybeRender)
	ClientState.RoundChanged:Connect(function(round)
		ClientState.Highest = math.max(ClientState.Highest or 1, round.Depth)
	end)
end

return MenuController
