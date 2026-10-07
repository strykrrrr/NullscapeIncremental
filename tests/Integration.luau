-- Integration smoke test: boots the real server and client scripts against the mock Roblox API, then plays a
-- bot through rounds. It fails on any script error and reports what the player actually experienced.
-- Run with: tools/run-tests.sh --integration [seconds]

local Mock = require("./harness/Mock")
local bundle = require("./bundle")

local Vector3 = Mock.Vector3
local CFrame = Mock.CFrame
local CFrame = Mock.CFrame
local Instance = Mock.Instance
local DURATION = tonumber(...) or 600

local scripts = Mock.buildTree(bundle)
local player = Mock.newPlayer("Tester")
Mock.setLocalPlayer(player)

for _, s in scripts do
	if s.ClassName == "Script" then
		Mock.runScript(s)
	end
end
Mock.step(0.05)
Mock.addPlayer(player)
Mock.spawnCharacter(player, Vector3.new(0, 100, 0))
for _, s in scripts do
	if s.ClassName == "LocalScript" then
		Mock.runScript(s)
	end
end

local clientFolder = Mock.StarterPlayer:FindFirstChild("StarterPlayerScripts"):FindFirstChild("Client")
local ClientState = Mock.loadModule(clientFolder:FindFirstChild("ClientState"))
local GiftField = Mock.loadModule(clientFolder:FindFirstChild("GiftField"))
local GiftRenderer = Mock.loadModule(clientFolder:FindFirstChild("GiftRenderer"))
local ServerPlotState =
	Mock.loadModule(Mock.ServerScriptService:FindFirstChild("Server"):FindFirstChild("Services"):FindFirstChild("PlotState"))

-- Gifts have no Instances: the server holds { Position, Golden, ... } per id, each client draws its own.
-- The gift on `who`'s plot (the tester's by default) nearest to `from`, as the server holds it: id, gift.
local function nearestGift(from, who: any?, normalOnly: boolean?)
	local state = ServerPlotState.Plots[who or player]
	local bestId, best, bestDist = nil, nil, math.huge
	for id, gift in if state then state.Gifts else {} do
		local d = (gift.Position - from).Magnitude
		if d < bestDist and not (normalOnly and gift.Golden) then
			bestId, best, bestDist = id, gift, d
		end
	end
	return bestId, best
end

-- How many gifts the server holds on `who`'s plot: total and golden.
local function serverGiftCount(who: any?): (number, number)
	local state = ServerPlotState.Plots[who or player]
	local total, golden = 0, 0
	for _, gift in if state then state.Gifts else {} do
		total += 1
		golden += if gift.Golden then 1 else 0
	end
	return total, golden
end
local Remotes = Mock.ReplicatedStorage:FindFirstChild("Remotes")
local Workspace = Mock.Workspace

local events = { Pickups = 0, Intros = 0, Summaries = 0, Deaths = 0, Dazes = 0, CollapseTimers = 0 }
ClientState.Pickup:Connect(function()
	events.Pickups += 1
end)
ClientState.RoundIntro:Connect(function()
	events.Intros += 1
end)
ClientState.RoundSummary:Connect(function()
	events.Summaries += 1
end)
ClientState.Died:Connect(function()
	events.Deaths += 1
end)
ClientState.CollapseStarted:Connect(function()
	events.CollapseTimers += 1
end)
local vfxSent: { [string]: number } = {} -- PlayVFX messages this client received, by effect id
Remotes:FindFirstChild("PlayVFX").OnClientEvent:Connect(function(id)
	vfxSent[id] = (vfxSent[id] or 0) + 1
end)
local slideEvents = {}
Remotes:FindFirstChild("SlideState").OnServerEvent:Connect(function(_, on)
	table.insert(slideEvents, on)
end)

local warn = { Warned = 0, Markers = 0, Unwarned = 0, TooShort = 0, WarnedAt = {}, Dropped = {} }
local seen = {
	Offers = {},
	Phases = {},
	Enemies = {},
	MaxDepth = 1,
	Collapses = 0,
	GiftsCollected = 0,
	Toasts = {},
}

local function plotModel()
	local plots = Workspace:FindFirstChild("Plots")
	return plots and plots:FindFirstChild("Tester_Plot")
end

local function root()
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart")
end

-- Banking is by touch: the server reads the player's position, so the bot stands on the risen beacon.
local function standOnBeacon(model)
	local beacon, r = model:FindFirstChild("Beacon"), root()
	if beacon and r then
		r.Position = beacon.Position
	end
end

local lastGiftCount = 0
local giftSync = { Checks = 0, Mismatches = 0, MaxDrawn = 0, CameBack = 0 }
-- A gift hidden on touch that the server never took comes back (ClientState.ForgetGift): count every one.
local forgetGift = ClientState.ForgetGift
ClientState.ForgetGift = function(id)
	giftSync.CameBack += 1
	forgetGift(id)
end
local nextBuy = 0
local wasCollapsing = false

for step = 1, DURATION * 10 do
	Mock.step(0.1)
	local now = Mock.Sched.time
	local model = plotModel()
	local round = ClientState.Round

	if round then
		seen.Phases[round.Phase] = (seen.Phases[round.Phase] or 0) + 1
		seen.MaxDepth = math.max(seen.MaxDepth, round.Depth)
	end

	-- Answer any offer the player was shown.
	if ClientState.Offer then
		local offer = ClientState.Offer
		seen.Offers[offer.Kind] = (seen.Offers[offer.Kind] or 0) + 1
		Remotes:FindFirstChild("ChooseOffer"):FireServer(offer.Options[1])
		if ClientState.Offer == offer then
			ClientState.Offer = nil -- (the server may already have queued the next offer; do not wipe it)
		end
	end

	if model then
		-- Every tile that breaks must have been announced first, for long enough to react.
		for _, child in model:GetChildren() do
			if child:GetAttribute("TileType") then
				if child:GetAttribute("Crumbling") and not warn.WarnedAt[child] then
					warn.WarnedAt[child] = now
					warn.Warned += 1
				end
				if child:FindFirstChild("CrumbleWarning") then
					warn.Markers += 1
				end
				if child:GetAttribute("Solid") == false and not warn.Dropped[child] then
					warn.Dropped[child] = true
					if not child:GetAttribute("Crumbling") then
						warn.Unwarned += 1
					elseif warn.WarnedAt[child] and now - warn.WarnedAt[child] < 0.45 then
						warn.TooShort += 1
					end
				end
			end
		end
		for _, child in model:GetChildren() do
			if
				child.ClassName == "Part"
				and (child.Name == "Wisp" or child.Name == "Mine" or child.Name == "Hopper" or child.Name == "Echo")
			then
				seen.Enemies[child.Name] = true
			end
		end

		-- The client's copy of the gifts matches the server's, and only a capped number of them are drawn.
		if step % 20 == 0 then
			Mock.runDue() -- removals queued this frame go out in the next scheduler pass (one frame of latency, as in Roblox)
			giftSync.Checks += 1
			if GiftField.Count() ~= serverGiftCount() then
				giftSync.Mismatches += 1
			end
			giftSync.MaxDrawn = math.max(giftSync.MaxDrawn, GiftRenderer.DrawnCount())
		end

		-- Walk onto the nearest gift (teleport; the mock has no physics) so the real collect path runs.
		local r = root()
		if r then
			local _, best = nearestGift(r.Position)
			if best then
				r.Position = best.Position
			end
			Workspace.CurrentCamera.CFrame = CFrame.new(r.Position + Vector3.new(0, 12, 20)) -- the mock camera does not follow
		end

		-- The collapse starts by itself when the quota fills; every few seconds the bot runs to the beacon and banks.
		local collapsing = round ~= nil and round.Phase == "Collapsing"
		if collapsing and not wasCollapsing then
			seen.Collapses += 1
		end
		wasCollapsing = collapsing
		if collapsing and step % 30 == 0 then
			standOnBeacon(model)
		end
	end

	-- Spend Gifts like an active player.
	if now >= nextBuy then
		nextBuy = now + 3
		for _, id in { "WrappingPaper", "RibbonPress", "QuickSpawn" } do
			Remotes:FindFirstChild("PurchaseUpgrade"):FireServer(id, "Max")
		end
	end
end

-- ===== Second phase: poke every menu tab and the prestige / class / settings paths =====
local function serverModule(path: string)
	local node = Mock.ServerScriptService:FindFirstChild("Server")
	for _, part in string.split(path, "/") do
		node = node:FindFirstChild(part)
	end
	return Mock.loadModule(node)
end
local function sharedModule(name: string)
	return Mock.loadModule(Mock.ReplicatedStorage:FindFirstChild("Shared"):FindFirstChild(name))
end

local DataService = serverModule("Services/DataService")
local BigNum = sharedModule("BigNum")
local profile = DataService.GetProfile(player)
if profile then
	-- Open the menu and click through every tab (these views only run when opened).
	Mock.Actions.ToggleMenu(nil, Mock.Enum.UserInputState.Begin)
	local menus = player:FindFirstChild("PlayerGui"):FindFirstChild("Menus")
	local function clickAll(text)
		for _, d in menus:GetDescendants() do
			if d.ClassName == "TextButton" and d.Text == text then
				d.Activated:Fire()
			end
		end
	end
	for _, tab in { "Items", "Classes", "Hazards", "Embers", "Shards", "Daily", "Party", "Settings" } do
		clickAll(tab)
		Mock.step(0.2)
	end
	-- Press every visible button once (buy, equip, unlock, toggle, ...).
	for _, tab in { "Items", "Classes", "Hazards", "Embers", "Shards", "Daily", "Party", "Settings" } do
		clickAll(tab)
		Mock.step(0.2)
		for _, d in menus:GetDescendants() do
			if d.ClassName == "TextButton" and d.Parent and d.Text ~= tab then
				d.Activated:Fire()
			end
		end
		Mock.step(0.5)
	end

	-- Prestige: give a big total, then Ignite, Ascend, Rupture through the real remotes.
	profile.Data.Stats.TotalGifts = BigNum.toString(BigNum.new("1e12"))
	profile.Data.Stats.AscendPeakLog = 800
	profile.Data.Stats.RupturePeakLog = 2e5
	profile.Data.Currencies.Embers = BigNum.toString(BigNum.new(2000))
	profile.Data.Currencies.Shards = BigNum.toString(BigNum.new(500))
	for _, id in { "WarmStart", "Kindling", "SpriteSpark", "AutoBank", "AutoBuyI" } do
		Remotes:FindFirstChild("BuyTreeNode"):FireServer(id)
		Mock.step(0.3)
	end
	for _, id in { "Remembrance", "SafeCollapse", "PrismSight", "VoidGifts", "Power1" } do
		Remotes:FindFirstChild("BuyShardNode"):FireServer(id)
		Mock.step(0.3)
	end
	Remotes:FindFirstChild("SetSetting"):FireServer("AutoBank", true)
	Remotes:FindFirstChild("SetSetting"):FireServer("AutoBuy", true)
	Remotes:FindFirstChild("Ignite"):FireServer()
	Mock.step(0.5)
	Remotes:FindFirstChild("Ascend"):FireServer()
	Mock.step(0.5)
	Remotes:FindFirstChild("Rupture"):FireServer()
	Mock.step(0.5)
	for _, className in { "Kite", "Hookshot", "Phantom", "Hoarder", "Runner" } do
		Remotes:FindFirstChild("UnlockClass"):FireServer(className)
		profile.Data.Classes.Owned[className] = true
		Remotes:FindFirstChild("EquipClass"):FireServer(className)
		Mock.step(0.3)
		Mock.Actions.ClassAbility(nil, Mock.Enum.UserInputState.Begin)
		Mock.step(0.3)
	end
	-- Play on at depth 100 (Warden), with hazards from every layer active.
	profile.Data.Stats.Depth = 99
	profile.Data.Enemies.Active = { "Wisp", "Mine", "Hopper", "Echo", "Blinker", "Sentry", "Hollow" }
	profile.Data.Curses.Active = { "Minefield", "FalseBeacons", "ShatteredWrapping", "HeavyAir", "CrumblingGround" }
	Remotes:FindFirstChild("SetSetting"):FireServer("AutoBank", false)
	profile.Data.GiftUpgrades.QuickSpawn = 53 -- fastest spawns so the bot can fill big quotas
	serverModule("Services/EconomyService").Refresh(player)
	serverModule("Services/PlotService").Restart(player) -- rebuild the round at the new Depth
	for step = 1, 3000 do
		Mock.step(0.1)
		if step % 300 == 0 then
			local rd = ClientState.Round
			print(
				string.format(
					"    t=%.0f depth=%s phase=%s server depth=%s",
					Mock.Sched.time,
					tostring(rd and rd.Depth),
					tostring(rd and rd.Phase),
					tostring(profile.Data.Stats.Depth)
				)
			)
		end
		local model = plotModel()
		local r = root()
		if model and r then
			local roundNow = ClientState.Round
			if not (roundNow and roundNow.Phase == "Warden") then
				local _, gift = nearestGift(r.Position)
				if gift then
					r.Position = gift.Position
				end
			end
			local round2 = ClientState.Round
			if round2 and round2.Phase == "Warden" then
				-- Dodge: stand well clear of any telegraphed slam.
				local disc = model:FindFirstChild("WardenSlam")
				if disc then
					-- Our controller has real gravity now, so dodge to the far side of the plot, not off it.
					local cx, cz, n = 0, 0, 0
					for _, tilePart in model:GetChildren() do
						if tilePart:GetAttribute("TileType") then
							cx += tilePart.Position.X
							cz += tilePart.Position.Z
							n += 1
						end
					end
					cx, cz = cx / n, cz / n
					local dx, dz = cx - disc.Position.X, cz - disc.Position.Z
					local len = math.sqrt(dx * dx + dz * dz)
					if len < 1 then
						dx, dz, len = 1, 0, 1
					end
					r.Position = Vector3.new(cx + dx / len * 18, r.Position.Y, cz + dz / len * 18)
				end
			end
			if round2 and (round2.Phase == "Collapsing" or round2.Phase == "BeaconLit") then
				standOnBeacon(model)
			end
			local pendingOffer = ClientState.Offer
			if pendingOffer then
				Remotes:FindFirstChild("ChooseOffer"):FireServer(pendingOffer.Options[1])
				if ClientState.Offer == pendingOffer then
					ClientState.Offer = nil
				end
			end
		end
	end
	print(
		"  phase two: depth "
			.. tostring(ClientState.Round and ClientState.Round.Depth)
			.. ", phase "
			.. tostring(ClientState.Round and ClientState.Round.Phase)
	)
end

-- Back to a plain gathering round at a modest Depth so the remaining phases start from a known state.
Remotes:FindFirstChild("DebugCommand"):FireServer("ClearHazards")
Remotes:FindFirstChild("DebugCommand"):FireServer("SetDepth", 10)
Mock.step(6)

-- ===== Third phase: playtest shortcuts must surface offers on the client =====
local function expectOffer(command: string, kind: string)
	ClientState.Offer = nil
	Remotes:FindFirstChild("DebugCommand"):FireServer(command)
	Mock.step(0.5)
	local offer = ClientState.Offer
	local ok = offer ~= nil and offer.Kind == kind and #offer.Options >= 1
	print(string.format("  debug %-12s -> %s", command, if ok then ("offer with " .. #offer.Options .. " options") else "NO OFFER"))
	assert(ok, "debug command " .. command .. " did not produce a " .. kind .. " offer on the client")
	-- The offer window must actually render: find its cards in the Offers gui and click one.
	local offers = player:FindFirstChild("PlayerGui"):FindFirstChild("Offers")
	local cards = 0
	for _, d in offers:GetDescendants() do
		if d.ClassName == "TextButton" and d.Text ~= "Skip" then
			cards += 1
		end
	end
	assert(cards == #offer.Options, string.format("%s offer showed %d cards for %d options", kind, cards, #offer.Options))
	Remotes:FindFirstChild("ChooseOffer"):FireServer(offer.Options[1])
	ClientState.Offer = nil
	Mock.step(0.5)
end
ClientState.Toast:Connect(function(t)
	print("    toast: " .. t)
end)
do
	local pend = serverModule("Services/OfferService").GetPending(player)
	print("    pending before debug: " .. (if pend then (pend.Kind .. " " .. table.concat(pend.Options, ",")) else "none"))
end
Remotes:FindFirstChild("DebugCommand"):FireServer("ClearHazards")
Mock.step(0.5)
expectOffer("OfferEnemy", "Enemy")
expectOffer("OfferCurse", "Curse")
expectOffer("OfferGreater", "Greater")
assert(ClientState.Loaded, "client never received its first snapshot")
do
	-- Every screen must scale with the viewport so phones are not clipped (see UIScaler).
	local count = 0
	for _, g in player:FindFirstChild("PlayerGui"):GetChildren() do
		if g.ClassName == "ScreenGui" then
			count += 1
			assert(g:FindFirstChild("ResponsiveScale"), g.Name .. " has no UIScale, it would overflow on a phone")
		end
	end
	assert(count >= 9, "expected the HUD, menus, offers, feedback and the other screens, found " .. count)
end
assert(#ClientState.Enemies.Active >= 1 and #ClientState.Curses.Active >= 1, "picked hazards were not reflected on the client")

-- ===== Fourth phase: death penalties, pickup feedback and the movement feel =====
do
	assert(events.Pickups > 0, "no Pickup events reached the client")
	assert(events.Intros > 0 and events.Summaries > 0, "round intro / summary events never arrived")
	assert(seen.Collapses == 0 or events.CollapseTimers > 0, "a collapse ran but no collapse timer event arrived")
	print(
		string.format(
			"  feedback events: %d pickups, %d intros, %d summaries, %d collapse timers",
			events.Pickups,
			events.Intros,
			events.Summaries,
			events.CollapseTimers
		)
	)

	-- Clean slate: no hazards, a normal gathering round.
	Remotes:FindFirstChild("DebugCommand"):FireServer("ClearHazards")
	Remotes:FindFirstChild("DebugCommand"):FireServer("SetDepth", 10) -- a normal gathering round (not a Warden)
	Mock.step(34) -- long enough for any earlier death streak to reset
	local guiRoot = player:FindFirstChild("PlayerGui")
	local roundBefore = ClientState.Round
	assert(
		roundBefore and roundBefore.Phase == "Gathering",
		"expected a gathering round, got " .. tostring(roundBefore and roundBefore.Phase)
	)

	-- Let the bot grab a few gifts so there is progress to lose.
	for _ = 1, 40 do
		if ClientState.Round.Collected >= 6 then
			break -- enough progress to lose, but well short of lighting the beacon
		end
		local r = root()
		local _, gift = nearestGift(r.Position)
		if gift then
			r.Position = gift.Position
		end
		Mock.step(0.2)
	end
	local collectedBefore = ClientState.Round.Collected
	local hadProgress = collectedBefore >= 2

	-- A heavy hit knocks you out: lockout, dropped progress, no collecting, then a dazed respawn.
	events.Deaths = 0
	Remotes:FindFirstChild("DebugCommand"):FireServer("KnockOut")
	Mock.step(0.3)
	assert(events.Deaths == 1, "heavy hit did not knock the player out")
	assert(ClientState.DeadUntil > Mock.Sched.time, "client does not know it is dead")
	local firstLockout = ClientState.DeadUntil - Mock.Sched.time
	assert(math.abs(firstLockout - 3) < 0.6, "first death should lock you out for about 3 s, got " .. firstLockout)
	local deathFrame
	for _, d in guiRoot:FindFirstChild("Feedback"):GetDescendants() do
		if d.ClassName == "TextLabel" and d.Text:find("Respawning") then
			deathFrame = d
		end
	end
	assert(deathFrame, "death screen never showed the respawn countdown")
	if hadProgress then
		assert(ClientState.Round.Collected < collectedBefore, "knock-out did not cost round progress")
	end
	local giftsBeforeDead = ClientState.Currencies.Gifts and BigNum.toString(ClientState.Currencies.Gifts)
	for _ = 1, 20 do -- stand on gifts while dead: nothing may be collected
		local _, gift = nearestGift(root().Position)
		if gift then
			root().Position = gift.Position
		end
		Mock.step(0.1)
	end
	assert(
		ClientState.Currencies.Gifts and BigNum.toString(ClientState.Currencies.Gifts) == giftsBeforeDead,
		"collected gifts while knocked out"
	)
	Mock.step(2.0) -- lockout (3 s) ends
	assert(ClientState.DeadUntil <= Mock.Sched.time and ClientState.DazeUntil > Mock.Sched.time, "respawn did not leave the player dazed")
	-- A second death soon after waits longer.
	Mock.step(1.7) -- past the respawn invulnerability
	Remotes:FindFirstChild("DebugCommand"):FireServer("KnockOut")
	Mock.step(0.3)
	assert(ClientState.DeadUntil - Mock.Sched.time > firstLockout + 0.5, "second death in a row should wait longer than the first")
	Mock.step(5)

	-- A light hit only staggers: no death.
	local deathsBefore = events.Deaths
	Mock.step(2)
	Remotes:FindFirstChild("DebugCommand"):FireServer("Stagger")
	Mock.step(0.3)
	assert(events.Deaths == deathsBefore, "a light hit must not knock you out")

	-- Movement feel, measured on the real body the controller drives (root position over time).
	-- Gifts would otherwise be collected mid-measurement (and surge the speed), so sweep them away as we go.
	local function step(seconds: number)
		local left = seconds
		while left > 1e-6 do
			local dtStep = math.min(0.05, left)
			Mock.step(dtStep)
			left -= dtStep
			local state = ServerPlotState.Plots[player]
			if state and next(state.Gifts) then
				serverModule("Services/GiftService").ClearGifts(state)
			end
		end
	end
	local Config = sharedModule("Config")
	local ItemMath = sharedModule("ItemMath")
	local humanoid = player.Character:FindFirstChild("Humanoid")
	local function freshRound()
		for _ = 1, 30 do -- a fall earlier in the test may have left us knocked out: wait it out
			if ClientState.DeadUntil <= Mock.Sched.time then
				break
			end
			Mock.step(0.5)
		end
		Remotes:FindFirstChild("DebugCommand"):FireServer("RestartRound")
		step(0.5)
		step(3.5)
		-- Movement is measured on plain floor: bounce pads launch you, ice changes your speed, brittle tiles drop.
		local hub
		for _, tilePart in plotModel():GetChildren() do
			if tilePart:GetAttribute("TileType") then
				tilePart:SetAttribute("TileType", "Plain")
				hub = hub or tilePart -- the hub is the first piece
			end
		end
		-- The generated plot is full of deliberate gaps, so movement is measured on a flat test floor around the hub.
		local floor = Instance.new("Part")
		floor.Name = "TestFloor"
		floor.Size = Vector3.new(140, hub.Size.Y, 140)
		floor.Position = hub.Position
		floor.Anchored = true
		floor:SetAttribute("TileType", "Plain")
		floor:SetAttribute("Solid", true)
		floor.Parent = plotModel()
	end
	local function distanceMoved(seconds: number)
		local start = root().Position
		step(seconds)
		local now = root().Position
		return math.sqrt((now.X - start.X) ^ 2 + (now.Z - start.Z) ^ 2)
	end
	local function topSpeed()
		return Config.Movement.MaxSpeed
			* ItemMath.SpeedMult(ClientState.Items)
			* (Config.Classes[ClientState.Classes.Equipped].Passive.SpeedMult or 1)
	end

	-- freshRound lays a flat test floor all around the hub, so any direction is safe to run in.
	local function safeDirection(): Vector3
		return Vector3.new(1, 0, 0)
	end
	-- Movement is measured on solid ground with no gifts to pick up mid-measurement.
	local savedBalance =
		{ Start = Config.Balance.SpawnIntervalStart, Min = Config.Balance.SpawnIntervalMin, Gifts = Config.Balance.StartGifts }
	Config.Balance.SpawnIntervalStart, Config.Balance.SpawnIntervalMin, Config.Balance.StartGifts = 1e9, 1e9, 0

	-- Our own controller has taken over from the Humanoid.
	assert(humanoid.PlatformStand == true, "Humanoid walking is still active (PlatformStand is off)")
	freshRound()
	local model = plotModel()
	local tile = model:FindFirstChild("Tile_" .. "2,2") or model:GetChildren()[1]
	local standingY = root().Position.Y
	local groundY = nil
	for _, child in model:GetChildren() do
		if child:GetAttribute("TileType") then
			groundY = child.Position.Y + child.Size.Y / 2
			break
		end
	end
	assert(math.abs(standingY - (groundY + 3)) < 0.2, string.format("not standing on the floor: y=%.2f, floor=%.2f", standingY, groundY))

	-- Walk: reaches top speed quickly, and stops almost at once when you let go (no ice).
	humanoid.MoveDirection = safeDirection()
	step(0.3)
	local walking = distanceMoved(0.2) / 0.2
	assert(math.abs(walking - topSpeed()) < 2.5, string.format("walking speed %.1f, expected about %.1f", walking, topSpeed()))
	humanoid.MoveDirection = Vector3.zero
	local stopDrift = distanceMoved(0.3)
	assert(stopDrift < 2.5, string.format("snappy stop expected, but you drifted %.1f studs", stopDrift))

	-- Jump: leaves the ground, comes back down.
	freshRound()
	local y0 = root().Position.Y
	Mock.UserInputService.JumpRequest:Fire()
	local peak = y0
	for _ = 1, 30 do
		step(0.03)
		peak = math.max(peak, root().Position.Y)
	end
	assert(peak - y0 > 5, string.format("jump too small: %.1f studs", peak - y0))
	step(1)
	assert(math.abs(root().Position.Y - y0) < 0.2, "did not land back on the floor")

	-- Slide: the speed tool. Starting it from a run must be FASTER than running, and it must carry, steer and hop.
	local function joint(name: string)
		local lower = player.Character:FindFirstChild("LowerTorso")
		return lower:FindFirstChild(name).Transform.Angles
	end
	local dustEvents = 0
	ClientState.SlideFx:Connect(function()
		dustEvents += 1
	end)

	-- (a) distance over the same short window: running vs sliding from the same run-up.
	freshRound()
	local dir = safeDirection()
	humanoid.MoveDirection = dir
	step(0.3)
	local runDist = distanceMoved(0.5)
	humanoid.MoveDirection = Vector3.zero
	freshRound()
	humanoid.MoveDirection = dir
	step(0.3)
	Mock.Actions.Slide(nil, Mock.Enum.UserInputState.Begin)
	step(0.05)
	assert(slideEvents[#slideEvents] == true, "sliding was not reported to the server")
	local slideSpeedNow = distanceMoved(0.1) / 0.1
	assert(
		slideSpeedNow > topSpeed() * 1.15,
		string.format("a slide should burst past top speed: %.1f vs top %.1f", slideSpeedNow, topSpeed())
	)
	local slideDist = distanceMoved(0.4) + slideSpeedNow * 0.1
	assert(
		slideDist > runDist * 1.1,
		string.format("slide should cover more ground than running: slide %.1f vs run %.1f", slideDist, runDist)
	)
	assert(dustEvents > 3, "a slide should kick up dust (" .. dustEvents .. " events)")
	-- the body crouches and the pose shows it
	local waist = joint("Waist")
	assert(waist[1] > 0.3, "slide pose should lean back, waist x = " .. waist[1])
	assert(joint("RightHip")[1] > 1.0 and joint("LeftKnee")[1] < -1.0, "slide pose should stretch one leg and tuck the other")
	local crouchY = root().Position.Y
	humanoid.MoveDirection = Vector3.zero
	Mock.Actions.Slide(nil, Mock.Enum.UserInputState.End)
	step(0.2)
	assert(slideEvents[#slideEvents] == false, "ending the slide was not reported")
	assert(root().Position.Y > crouchY + 0.4, "the body should stand back up after the slide")

	-- (b) cooldown: an immediate re-slide is refused; after a second it works again.
	freshRound()
	humanoid.MoveDirection = safeDirection()
	step(0.3)
	Mock.Actions.Slide(nil, Mock.Enum.UserInputState.Begin)
	step(0.1)
	Mock.Actions.Slide(nil, Mock.Enum.UserInputState.End)
	step(0.1)
	local before = #slideEvents
	Mock.Actions.Slide(nil, Mock.Enum.UserInputState.Begin)
	step(0.1)
	assert(#slideEvents == before, "a second slide started inside the cooldown")
	Mock.Actions.Slide(nil, Mock.Enum.UserInputState.End)
	humanoid.MoveDirection = Vector3.zero
	step(1.1) -- stand still through the cooldown (and so as not to run off the plot)
	freshRound()
	humanoid.MoveDirection = safeDirection()
	step(0.3)
	Mock.Actions.Slide(nil, Mock.Enum.UserInputState.Begin)
	step(0.1)
	assert(#slideEvents > before and slideEvents[#slideEvents] == true, "slide never came back after the cooldown")
	Mock.Actions.Slide(nil, Mock.Enum.UserInputState.End)
	humanoid.MoveDirection = Vector3.zero
	step(0.3)

	-- (c) coasting: letting go of the stick mid-slide keeps you moving (no sudden stop), unlike a normal run.
	freshRound()
	humanoid.MoveDirection = safeDirection()
	step(0.2)
	Mock.Actions.Slide(nil, Mock.Enum.UserInputState.Begin)
	step(0.05)
	humanoid.MoveDirection = Vector3.zero
	local slideCarry = distanceMoved(0.35)
	Mock.Actions.Slide(nil, Mock.Enum.UserInputState.End)
	assert(slideCarry > 7, string.format("slide should carry you after you let go, only %.1f studs", slideCarry))
	assert(slideCarry > stopDrift * 4, "slide should travel far further than a normal stop")
	step(0.4)

	-- (d) slide-hop: jumping out of a slide goes higher than a normal jump and keeps the speed.
	freshRound()
	local y0 = root().Position.Y
	Mock.UserInputService.JumpRequest:Fire()
	local normalPeak = y0
	for _ = 1, 30 do
		step(0.03)
		normalPeak = math.max(normalPeak, root().Position.Y)
	end
	normalPeak -= y0
	freshRound()
	humanoid.MoveDirection = safeDirection()
	step(0.25)
	Mock.Actions.Slide(nil, Mock.Enum.UserInputState.Begin)
	step(0.1)
	local startPos = root().Position
	Mock.UserInputService.JumpRequest:Fire()
	local peakY = y0
	for _ = 1, 8 do
		step(0.03)
		peakY = math.max(peakY, root().Position.Y)
	end
	Mock.Actions.Slide(nil, Mock.Enum.UserInputState.End)
	local airDist = distanceMoved(0.1) / 0.1
	assert(peakY - y0 > normalPeak * 0.9, string.format("slide-hop %.1f vs normal jump %.1f", peakY - y0, normalPeak))
	assert(airDist > topSpeed() * 1.05, string.format("speed should be carried through the hop, got %.1f", airDist))
	humanoid.MoveDirection = Vector3.zero
	step(1.5)

	-- (e) animation: Roblox's default animation is silenced and the run pose actually moves the legs.
	assert(player.Character:FindFirstChild("Animate").Disabled == true, "default Animate script is still running")
	freshRound()
	humanoid.MoveDirection = safeDirection()
	local maxHip = 0
	for _ = 1, 20 do
		step(0.03)
		maxHip = math.max(maxHip, math.abs(joint("RightHip")[1]))
	end
	-- Legs glide: a small mirrored sway (8 degrees), never a big stride; the torso leans forward and the head cancels it.
	assert(maxHip > 0.1 and maxHip < 0.16, "running should sway the legs a little, max hip angle " .. maxHip)
	assert(joint("Waist")[1] < -0.45, "running should lean the torso forward, waist " .. joint("Waist")[1])
	assert(math.abs(joint("Waist")[1] + joint("Neck")[1]) < 0.01, "the head should cancel the torso lean")
	humanoid.MoveDirection = Vector3.zero
	step(0.6)
	assert(math.abs(joint("RightHip")[1]) < 0.15, "legs should settle when standing still")

	-- (f) no delay: the slide pose starts on the very frame the slide does (not at the next 12 fps step).
	freshRound()
	humanoid.MoveDirection = safeDirection()
	step(0.4)
	local runKnee = joint("RightKnee")[1]
	Mock.Actions.Slide(nil, Mock.Enum.UserInputState.Begin)
	Mock.step(1 / 60)
	assert(joint("RightKnee")[1] < runKnee - 0.3, "the slide pose did not start on the frame of the slide, knee " .. joint("RightKnee")[1])
	Mock.Actions.Slide(nil, Mock.Enum.UserInputState.End)
	humanoid.MoveDirection = Vector3.zero
	step(1.5)

	-- (g) Roblox swaps in the avatar's own body parts (new joints) after the character spawns: the pose follows them.
	local lower = player.Character:FindFirstChild("LowerTorso")
	for _, name in { "Waist", "RightHip", "LeftHip", "RightKnee", "LeftKnee" } do
		lower:FindFirstChild(name):Destroy()
		local motor = Instance.new("Motor6D")
		motor.Name = name
		motor.Parent = lower
	end
	freshRound()
	humanoid.MoveDirection = safeDirection()
	step(0.4)
	assert(joint("Waist")[1] < -0.45, "the run pose stopped after the joints were replaced, waist " .. joint("Waist")[1])
	humanoid.MoveDirection = Vector3.zero
	step(0.6)

	-- Surge: chained pickups raise top speed, then it fades.
	freshRound()
	humanoid.MoveDirection = safeDirection()
	step(0.4)
	local baseSpeed = distanceMoved(0.1) / 0.1
	for _ = 1, 4 do
		Remotes:FindFirstChild("StateSync").OnClientEvent
			:Fire("Pickup", { Pos = root().Position, Value = "1;0", Golden = false, Combo = 3 })
	end
	step(0.15)
	local surgedSpeed = distanceMoved(0.1) / 0.1
	assert(surgedSpeed > baseSpeed + 8, string.format("pickups should surge speed: %.1f -> %.1f", baseSpeed, surgedSpeed))
	humanoid.MoveDirection = Vector3.zero

	-- Walking off the plot edge really falls (our own gravity), and the server then handles the fall.
	freshRound()
	humanoid.MoveDirection = Vector3.new(0, 0, 1)
	local lowest = root().Position.Y
	for _ = 1, 160 do
		step(0.03)
		lowest = math.min(lowest, root().Position.Y)
	end
	humanoid.MoveDirection = Vector3.zero
	assert(lowest < groundY - 20, string.format("walked off the edge but never fell (lowest y %.1f)", lowest))
	Config.Balance.SpawnIntervalStart, Config.Balance.SpawnIntervalMin, Config.Balance.StartGifts =
		savedBalance.Start, savedBalance.Min, savedBalance.Gifts
	print(
		string.format(
			"  movement: walk %.1f studs/s, stop %.1f studs | slide burst %.1f studs/s, %.1f vs run %.1f studs, coast %.1f | surge %.1f -> %.1f",
			walking,
			stopDrift,
			slideSpeedNow,
			slideDist,
			runDist,
			slideCarry,
			baseSpeed,
			surgedSpeed
		)
	)
end

-- ===== Fifth phase: Trials (sandbox run, restore on finish) =====
do
	local TrialMath = sharedModule("TrialMath")
	local profile5 = DataService.GetProfile(player)
	local function giveTrialNode()
		profile5.Data.Trees.Shards.Trialbound = 1
	end
	-- Locked until the Trialbound node is owned.
	profile5.Data.Trees.Shards.Trialbound = nil
	Remotes:FindFirstChild("StartTrial"):FireServer("Trial1")
	Mock.step(0.5)
	assert(ClientState.Trials.ActiveId == nil, "a trial started without the Trialbound node")

	giveTrialNode()
	Remotes:FindFirstChild("DebugCommand"):FireServer("ClearHazards")
	Remotes:FindFirstChild("DebugCommand"):FireServer("SetDepth", 40)
	Remotes:FindFirstChild("DebugCommand"):FireServer("GiveGifts")
	Mock.step(5)
	profile5.Data.GiftUpgrades.WrappingPaper = 12
	profile5.Data.Items.StrideBand = 2
	local realDepth, realHighest = profile5.Data.Stats.Depth, profile5.Data.Stats.HighestDepth
	local realGifts = profile5.Data.Currencies.Gifts

	Remotes:FindFirstChild("StartTrial"):FireServer("Trial1")
	Mock.step(4)
	assert(ClientState.Trials.ActiveId == "Trial1", "the trial did not start")
	assert(profile5.Data.Stats.Depth == 1 and next(profile5.Data.GiftUpgrades) == nil, "the trial should be a clean run")
	assert(table.find(ClientState.Curses.Active, "HeavyAir"), "the trial's curse is not active on the client")
	-- Prestige is locked while a trial runs.
	local ignitesBefore = profile5.Data.Stats.Ignites
	local trialGifts = profile5.Data.Stats.TotalGifts
	profile5.Data.Stats.TotalGifts = "1;50"
	Remotes:FindFirstChild("Ignite"):FireServer()
	Mock.step(0.5)
	assert(profile5.Data.Trials.Active ~= nil and profile5.Data.Stats.Ignites == ignitesBefore, "ignite ran inside a trial")
	profile5.Data.Stats.TotalGifts = trialGifts

	-- Play it out like the other phases: collect, buy, bank.
	local nextBuy5 = 0
	for step = 1, 6000 do
		Mock.step(0.1)
		local model = plotModel()
		local r = root()
		if model and r then
			local _, gift = nearestGift(r.Position)
			if gift then
				r.Position = gift.Position
			end
			local round5 = ClientState.Round
			if round5 and (round5.Phase == "Collapsing" or round5.Phase == "BeaconLit") then
				standOnBeacon(model)
			end
		end
		if Mock.Sched.time >= nextBuy5 and ClientState.Trials.ActiveId ~= nil then -- never buy once the trial has ended (that would spend real progress)
			nextBuy5 = Mock.Sched.time + 3
			for _, id in { "WrappingPaper", "RibbonPress", "QuickSpawn" } do
				Remotes:FindFirstChild("PurchaseUpgrade"):FireServer(id, "Max")
			end
		end
		assert(ClientState.Offer == nil, "an offer appeared inside a trial")
		if ClientState.Trials.ActiveId == nil then
			break
		end
		assert(profile5.Data.Stats.HighestDepth == realHighest, "trial depth leaked into HighestDepth")
	end
	assert(ClientState.Trials.ActiveId == nil, "the trial never finished (depth " .. tostring(profile5.Data.Stats.Depth) .. ")")
	assert(profile5.Data.Trials.Done.Trial1, "the win was not recorded")
	assert(profile5.Data.Stats.Depth == realDepth and profile5.Data.Stats.HighestDepth == realHighest, "real Depth not restored")
	assert(
		profile5.Data.GiftUpgrades.WrappingPaper == 12 and profile5.Data.Items.StrideBand == 2,
		"real upgrades not restored: WP="
			.. tostring(profile5.Data.GiftUpgrades.WrappingPaper)
			.. " stride="
			.. tostring(profile5.Data.Items.StrideBand)
	)
	assert(profile5.Data.Currencies.Gifts == realGifts, "real Gifts not restored")
	assert(#profile5.Data.Curses.Active == 0, "trial curses were not removed")
	local fx = TrialMath.Effects(ClientState.Trials.Done)
	assert(fx.ItemCap == 1, "the item cap reward was not applied")
	print("  trial: won Trial1, real progress restored, reward applied")

	-- Abandoning also restores everything.
	Remotes:FindFirstChild("StartTrial"):FireServer("Trial2")
	Mock.step(3)
	assert(ClientState.Trials.ActiveId == "Trial2")
	Remotes:FindFirstChild("AbandonTrial"):FireServer()
	Mock.step(3)
	assert(
		ClientState.Trials.ActiveId == nil and profile5.Data.Stats.Depth == realDepth and profile5.Data.GiftUpgrades.WrappingPaper == 12,
		"abandon did not restore progress"
	)
	assert(not profile5.Data.Trials.Done.Trial2, "an abandoned trial must not count")

	-- Weekly Trial: no target, score = deepest Depth cleared, submitted to the leaderboard when it ends.
	local tokensBefore = BigNum.fromString(profile5.Data.Currencies.Tokens)
	Remotes:FindFirstChild("StartTrial"):FireServer("Weekly")
	Mock.step(4)
	assert(ClientState.Trials.ActiveId == "Weekly", "the weekly trial did not start")
	assert(#ClientState.Curses.Active == 3, "the weekly trial should apply three curses")
	local nextBuyW = 0
	for step = 1, 4000 do
		Mock.step(0.1)
		local model = plotModel()
		local r = root()
		if model and r then
			local _, gift = nearestGift(r.Position)
			if gift then
				r.Position = gift.Position
			end
			if ClientState.Round and (ClientState.Round.Phase == "Collapsing" or ClientState.Round.Phase == "BeaconLit") then
				standOnBeacon(model)
			end
		end
		if Mock.Sched.time >= nextBuyW then
			nextBuyW = Mock.Sched.time + 3
			for _, id in { "WrappingPaper", "RibbonPress", "QuickSpawn" } do
				Remotes:FindFirstChild("PurchaseUpgrade"):FireServer(id, "Max")
			end
		end
		if (profile5.Data.Trials.Active.Best or 0) >= 2 then
			break
		end
	end
	local weeklyScore = profile5.Data.Trials.Active.Best
	assert(weeklyScore >= 2, "the weekly run never cleared two rounds")
	Remotes:FindFirstChild("AbandonTrial"):FireServer()
	Mock.step(3)
	assert(ClientState.Trials.ActiveId == nil and profile5.Data.Stats.Depth == realDepth, "ending the weekly run did not restore progress")
	local gained = BigNum.toNumber(BigNum.fromString(profile5.Data.Currencies.Tokens)) - BigNum.toNumber(tokensBefore)
	assert(gained >= weeklyScore * 2 - 0.5, string.format("expected %d Tokens, got %.0f", weeklyScore * 2, gained))
	Remotes:FindFirstChild("RequestWeekly"):FireServer()
	Mock.step(1)
	local board = ClientState.Weekly and ClientState.Weekly.Board
	assert(
		board and board[1] and board[1].Score == weeklyScore and board[1].Name == "Tester",
		"the weekly leaderboard does not show the score"
	)
	assert(ClientState.Weekly.Best == weeklyScore, "personal best not reported")
	print(string.format("  weekly trial: cleared Depth %d, +%d Tokens, leaderboard shows %s", weeklyScore, weeklyScore * 2, board[1].Name))

	-- Back to normal for anything after this.
	Remotes:FindFirstChild("DebugCommand"):FireServer("SetDepth", 10)
	Mock.step(4)
end

-- ===== Sixth phase: vertical plots (one tier per Rupture) =====
do
	local prof = DataService.GetProfile(player)
	local Config6 = sharedModule("Config")
	Remotes:FindFirstChild("DebugCommand"):FireServer("ClearHazards")
	prof.Data.GiftUpgrades.PlotSize = 6 -- a 9x9 plot, wide enough for tiers
	prof.Data.Stats.Ruptures = 2
	serverModule("Services/EconomyService").Refresh(player)
	Remotes:FindFirstChild("DebugCommand"):FireServer("SetDepth", 6)
	Mock.step(5)
	local model = plotModel()
	local hubTop = model:FindFirstChild("Beacon"):GetAttribute("HubTop")
	local lifts, topTier = {}, 0
	for _, tile in model:GetChildren() do
		local tier = tile:GetAttribute("Tier")
		if tier then
			topTier = math.max(topTier, tier)
			local top = tile.Position.Y + tile.Size.Y / 2
			assert(
				-- Slack: a tile body sits one chamfer under its surface, and a sloped arm ends up to SlopeRiseMax below its pad.
				top
					>= hubTop.Y
						+ Config6.TileGen.MinTop
						+ tier * Config6.Vertical.TierHeight
						- Config6.TileGen.Chamfer
						- Config6.TileGen.SlopeRiseMax,
				"an upper-tier island sits too low"
			)
			if tile:GetAttribute("TileType") == "Lift" then
				table.insert(lifts, tile)
			end
		end
	end
	assert(topTier == 2, "two Ruptures should give three tiers, got " .. (topTier + 1))
	assert(#lifts >= 2, "expected lift pads up to the higher tiers, found " .. #lifts)

	-- Landing on a lift pad launches you up on that frame (the client controller; the server sends nothing).
	local pad = lifts[1]
	for _ = 1, 30 do -- an earlier hit may have left us knocked out: wait it out
		if ClientState.DeadUntil <= Mock.Sched.time then
			break
		end
		Mock.step(0.5)
	end
	root().Position = Vector3.new(pad.Position.X, pad.Position.Y + 6, pad.Position.Z)
	local y0 = root().Position.Y
	local peak = y0
	for _ = 1, 40 do
		Mock.step(0.05)
		peak = math.max(peak, root().Position.Y)
	end
	assert(peak - y0 > 18, string.format("the lift pad did not launch the player: peak %.1f studs", peak - y0))
	print(string.format("  vertical plot: %d tiers, %d lift pads, launched %.1f studs", topTier + 1, #lifts, peak - y0))
	prof.Data.Stats.Ruptures = 0
	prof.Data.GiftUpgrades.PlotSize = nil
	Remotes:FindFirstChild("DebugCommand"):FireServer("SetDepth", 10)
	Mock.step(5)
end

-- ===== Seventh phase: a party of two on one plot =====
do
	local PartyService = serverModule("Services/PartyService")
	local PlotService = serverModule("Services/PlotService")
	local Config7 = sharedModule("Config")
	Remotes:FindFirstChild("DebugCommand"):FireServer("SetDepth", 10)
	Mock.step(5)
	local guest = Mock.newPlayer("Guest")
	Mock.addPlayer(guest)
	Mock.spawnCharacter(guest, Vector3.new(0, 100, 0))
	Mock.step(4) -- profile load + own plot
	assert(DataService.GetProfile(guest), "the guest's profile never loaded")
	assert(PlotService.MemberCount(player) == 1 and PlotService.MemberCount(guest) == 1)

	local quotaSolo = ClientState.Round.Quota
	assert(PartyService.Invite(player, guest), "the invite was refused")
	assert(PartyService.Respond(guest, true), "the guest could not join")
	Mock.step(4)
	assert(PlotService.MemberCount(player) == 2 and PlotService.MemberCount(guest) == 2, "both players should share one plot")
	assert(PartyService.PartySize(player) == 2 and PartyService.PartySize(guest) == 2)
	local partyQuota = sharedModule("GiftMath").RoundCount(ClientState.Round.Depth, 2)
	assert(
		quotaSolo == sharedModule("GiftMath").RoundCount(ClientState.Round.Depth, 1) and ClientState.Round.Quota == partyQuota,
		string.format("quota should be base + one extra player's share for two: %d -> %d", quotaSolo, ClientState.Round.Quota)
	)

	-- The guest stands on the host's plot, collects on it (server-validated), and is paid at their own rate.
	local model = plotModel()
	local gr = guest.Character:FindFirstChild("HumanoidRootPart")
	local hostCentre = nil
	for _, tile in model:GetChildren() do
		if tile:GetAttribute("TileType") then
			hostCentre = tile.Position
			break
		end
	end
	assert((gr.Position - hostCentre).Magnitude < 120, "the guest was not teleported to the host's plot")
	local guestGiftsBefore = BigNum.toNumber(DataService.GetCurrency(guest, "Gifts"))
	local giftId, giftTarget
	for _ = 1, 40 do
		giftId, giftTarget = nearestGift(gr.Position, guest)
		if giftTarget then
			break
		end
		Mock.step(0.3)
	end
	assert(giftTarget, "no gift appeared on the party plot")
	gr.Position = giftTarget.Position
	Remotes:FindFirstChild("CollectGift").OnServerEvent:Fire(guest, giftId)
	Mock.step(0.3)
	local guestGiftsAfter = BigNum.toNumber(DataService.GetCurrency(guest, "Gifts"))
	assert(guestGiftsAfter > guestGiftsBefore, "the guest collected a gift but was not paid")

	-- Banking pays every member, and the party bonus applies to both.
	local hostGold0 = BigNum.toNumber(DataService.GetCurrency(player, "Gold"))
	local guestGold0 = BigNum.toNumber(DataService.GetCurrency(guest, "Gold"))
	local roundBefore = ClientState.Round.Depth
	for _ = 1, 3000 do
		Mock.step(0.1)
		local _, gift = nearestGift(root().Position)
		if gift then
			root().Position = gift.Position
		end
		if ClientState.Round.Phase == "Collapsing" then
			break
		end
	end
	assert(ClientState.Round.Phase == "Collapsing", "filling the party's quota never started the collapse")
	local guestStatsBefore = DataService.GetProfile(guest).Data.Stats.Banked
	local beacon7 = plotModel():FindFirstChild("Beacon")
	Mock.step(Config7.Beacon.RiseSeconds + 0.5)
	guest.Character:FindFirstChild("HumanoidRootPart").Position = beacon7.Position -- the GUEST banks for everyone
	Mock.step(1)
	assert(DataService.GetProfile(guest).Data.Stats.Banked == guestStatsBefore + 1, "banking did not count for the guest")
	assert(DataService.GetProfile(player).Data.Stats.Banked >= 1)
	Mock.step(Config7.Balance.BankDelay + 2)

	-- Leaving sends the guest home with their progress.
	PartyService.Leave(guest)
	Mock.step(4)
	assert(PlotService.MemberCount(player) == 1 and PlotService.MemberCount(guest) == 1, "leaving the party did not separate the plots")
	assert(PartyService.PartySize(guest) == 1)
	local ownPlot = Mock.Workspace:FindFirstChild("Plots"):FindFirstChild("Guest_Plot")
	local ownCentre = ownPlot:GetAttribute("Center")
	assert(
		(guest.Character:FindFirstChild("HumanoidRootPart").Position - ownCentre).Magnitude < 60,
		"the guest was not sent back to their own plot"
	)
	print("  party: two players shared a plot, the guest collected and banked, then went home")
	Mock.removePlayer(guest)
	Mock.step(1)
end

-- ===== Eighth phase: private party servers (teleport out, party re-forms on arrival) =====
do
	local PartyService = serverModule("Services/PartyService")
	local PlotService = serverModule("Services/PlotService")
	local friend = Mock.newPlayer("Friend")
	Mock.addPlayer(friend)
	Mock.spawnCharacter(friend, Vector3.new(0, 100, 0))
	Mock.step(4)
	assert(not PartyService.StartPrivate(player), "a lone player cannot start a private party")
	assert(PartyService.Invite(player, friend) and PartyService.Respond(friend, true))
	Mock.step(3)
	assert(PartyService.StartPrivate(player), "the host could not start a private server")
	local tp = Mock.Teleports[#Mock.Teleports]
	assert(tp and #tp.Players == 2 and tp.Data.PartyHost == player.UserId and #tp.Data.Members == 2, "the teleport did not carry the party")
	assert(not PartyService.StartPrivate(friend), "only the host may start a private server")
	PartyService.Leave(friend)
	Mock.removePlayer(friend)
	Mock.step(2)

	-- New server: two players arrive carrying TeleportData; the party forms with no invites.
	local arriveHost = Mock.newPlayer("ArrivedHost")
	local arriveGuest = Mock.newPlayer("ArrivedGuest")
	local data = { TeleportData = { PartyHost = arriveHost.UserId, Members = { arriveHost.UserId, arriveGuest.UserId } } }
	arriveGuest.JoinData, arriveHost.JoinData = data, data
	Mock.addPlayer(arriveGuest) -- the guest loads first: nothing to join yet
	Mock.spawnCharacter(arriveGuest, Vector3.new(0, 100, 0))
	Mock.step(3)
	assert(PartyService.PartySize(arriveGuest) == 1, "the party cannot form before the host arrives")
	Mock.addPlayer(arriveHost)
	Mock.spawnCharacter(arriveHost, Vector3.new(0, 100, 0))
	Mock.step(5)
	assert(
		PartyService.PartySize(arriveHost) == 2 and PartyService.PartySize(arriveGuest) == 2,
		"the party did not re-form on the private server"
	)
	assert(PlotService.MemberCount(arriveGuest) == 2, "the arrived guest is not on the host's plot")
	print("  private party: teleport carried the party and it re-formed on arrival")
	PartyService.Leave(arriveGuest)
	Mock.removePlayer(arriveGuest)
	Mock.removePlayer(arriveHost)
	Mock.step(2)
end

-- ===== Ninth phase: standing around must not stockpile gifts, and golden gifts need an open passage (or an open beacon) =====
do
	local prof = DataService.GetProfile(player)
	Remotes:FindFirstChild("DebugCommand"):FireServer("ClearHazards")
	prof.Data.GiftUpgrades.QuickSpawn = 53 -- spawns as fast as possible, so any missing cap would show at once
	serverModule("Services/EconomyService").Refresh(player)
	Remotes:FindFirstChild("DebugCommand"):FireServer("SetDepth", 10)
	Mock.step(5)
	local function census()
		local total, golden = GiftField.Count() -- what this client was told is on the plot
		return total - golden, golden
	end
	local worstOver, maxGoldenWhileGathering, maxNormal = 0, 0, 0
	-- (a) idle for a long while: the plot never holds more than the round still needs, and no gold appears.
	for _ = 1, 240 do -- 120 s
		Mock.step(0.5)
		local r = ClientState.Round
		if r.Phase == "Gathering" then
			local normal, golden = census()
			maxNormal = math.max(maxNormal, normal)
			maxGoldenWhileGathering = math.max(maxGoldenWhileGathering, golden)
			worstOver = math.max(worstOver, normal - (r.Quota - r.Collected))
		end
		if r.Phase == "Collapsing" then
			break -- the idle player's own pickups filled the quota: the cap held all the way there
		end
	end
	assert(worstOver <= 1, string.format("the plot held %d more gifts than the round still needs", worstOver))
	assert(maxGoldenWhileGathering == 0, "golden gifts appeared while gathering without an altar")
	-- (b) with the passage open, golden gifts do appear, but only a few at a time, and the normal cap still holds.
	Remotes:FindFirstChild("DebugCommand"):FireServer("RestartRound")
	Mock.step(4)
	Remotes:FindFirstChild("DebugCommand"):FireServer("OpenPassage")
	-- Gifts stand on fixed spots, so a full plot only spawns as gifts are taken: collect normal gifts like a player would
	-- (leaving gold to be counted), with a quota big enough that the round does not end first.
	local passageState = ServerPlotState.Plots[player]
	passageState.Round.Quota = 100000
	ServerPlotState.SyncRound(passageState)
	local sawGolden, maxLoose = false, 0
	for _ = 1, 160 do
		local _, normalGift = nearestGift(root().Position, nil, true)
		if normalGift then
			root().Position = normalGift.Position
		end
		Mock.step(0.5)
		local r = ClientState.Round
		if r.Phase ~= "Gathering" then
			break
		end
		local normal, golden = census()
		sawGolden = sawGolden or golden > 0
		maxLoose = math.max(maxLoose, golden)
		assert(normal - (r.Quota - r.Collected) <= 1, "the normal-gift cap broke with the passage open")
	end
	assert(sawGolden, "the passage was open but no golden gift ever appeared")
	assert(maxLoose <= sharedModule("Config").Gifts.MaxLooseGolden, "too many golden gifts piled up: " .. maxLoose)
	print(
		string.format(
			"  gift cap: never more than quota-collected on the plot (peak %d), no gold without the passage, %d loose gold max with it",
			maxNormal,
			maxLoose
		)
	)
	prof.Data.GiftUpgrades.QuickSpawn = nil
	Mock.step(1)
end

-- Touch responsiveness: a gift is taken and an enemy hits on the frame you touch them (no polling, no waiting on the
-- server to react first), and the server's confirmation of a predicted hit does not play it twice.
do
	local prof = DataService.GetProfile(player)
	Remotes:FindFirstChild("DebugCommand"):FireServer("ClearHazards")
	Remotes:FindFirstChild("DebugCommand"):FireServer("RestartRound")
	Mock.step(4)
	for _ = 1, 30 do -- an earlier hit may have left us knocked out: wait it out
		if ClientState.DeadUntil + 2 <= Mock.Sched.time then
			break
		end
		Mock.step(0.5)
	end
	local giftId, gift
	for _ = 1, 20 do
		giftId, gift = nearestGift(root().Position, nil, true)
		if gift then
			break
		end
		Mock.step(0.5)
	end
	assert(gift, "no gift on the plot to touch")
	local pickupsBefore = events.Pickups
	root().Position = gift.Position
	Mock.step(1 / 60)
	local seenByClient = GiftField.Get(giftId)
	assert(
		ServerPlotState.Plots[player].Gifts[giftId] == nil
			and (seenByClient == nil or seenByClient.Hidden)
			and events.Pickups > pickupsBefore, -- sprites or the Chain Idol may add another pickup this frame
		string.format(
			"touching a gift did not take it on that frame (on server %s, hidden %s, pickups +%d, %.1f studs away, dead %s, round %s)",
			tostring(ServerPlotState.Plots[player].Gifts[giftId] ~= nil),
			tostring(seenByClient and seenByClient.Hidden),
			events.Pickups - pickupsBefore,
			(gift.Position - root().Position).Magnitude,
			tostring(ClientState.DeadUntil > Mock.Sched.time),
			tostring(ClientState.Round and ClientState.Round.Phase)
		)
	)

	local EnemyService = serverModule("Services/EnemyService")
	local PlotState = serverModule("Services/PlotState")
	local activeBefore = prof.Data.Enemies.Active
	prof.Data.Enemies.Active = { "Wisp" }
	EnemyService.AddEnemy(PlotState.Plots[player])
	prof.Data.Enemies.Active = activeBefore
	Mock.step(0.25) -- let the server tick it at least once, as it always has before anyone can reach it
	local wisp
	for _, child in plotModel():GetChildren() do
		if child:GetAttribute("Enemy") == "Wisp" then
			wisp = child
		end
	end
	assert(wisp, "no Wisp spawned")
	local runtime = PlotState.Runtime(player)
	runtime.Shields, runtime.InvulnUntil = 0, 0
	ClientState.Shields, ClientState.ShieldPoppedAt = 0, -math.huge
	local stuns, contacts = 0, 0
	local stunConnection = ClientState.Stunned:Connect(function()
		stuns += 1
	end)
	local contactConnection = Remotes:FindFirstChild("EnemyContact").OnServerEvent:Connect(function()
		contacts += 1
	end)
	root().Position = wisp.Position
	Mock.step(1 / 60)
	assert(contacts == 1, "touching a Wisp was not reported on that frame (" .. contacts .. " reports)")
	assert(stuns == 1, "the Wisp's stagger did not play on the frame of the touch (" .. stuns .. ")")
	assert(runtime.Meters.Combo == 0, "the server did not apply the reported hit")
	Mock.step(1)
	assert(stuns == 1, "the stagger played twice (prediction and the server's confirmation): " .. stuns)
	stunConnection:Disconnect()
	contactConnection:Disconnect()
	Remotes:FindFirstChild("DebugCommand"):FireServer("ClearHazards")
	print("  touch: gift taken and Wisp hit on the frame of the touch, server confirmation not replayed")
end

-- Claims under lag: a CollectGift that arrives before the server's copy of the position catches up is held and taken
-- once it does; a gift the path never came near is refused after the window; a slide seen just before still widens reach.
do
	local Config = sharedModule("Config")
	local ItemMath = sharedModule("ItemMath")
	Remotes:FindFirstChild("DebugCommand"):FireServer("ClearHazards")
	Remotes:FindFirstChild("DebugCommand"):FireServer("RestartRound")
	Mock.step(4)
	for _ = 1, 30 do
		if ClientState.DeadUntil + 2 <= Mock.Sched.time then
			break
		end
		Mock.step(0.5)
	end
	local state = ServerPlotState.Plots[player]
	local r = ServerPlotState.Runtime(player)
	local prof = DataService.GetProfile(player)
	local passive = Config.Classes[prof.Data.Classes.Equipped].Passive
	local baseReach = ItemMath.CollectRadius(prof.Data.Items, false, passive) + Config.Balance.CollectSlack + Config.Contact.ReachMargin
	-- A gift straight above where the player stands (the client is not told about it, so only these claims ask for it).
	local function testGift(height: number): number
		local id = state.NextGiftId
		state.NextGiftId += 1
		local at = root().Position + Vector3.new(0, height, 0)
		local slot = { Tile = nil, Position = at, TileType = "Plain", Gift = id, FreeAt = 0 } -- a spot of its own
		state.Gifts[id] = { Position = at, Slot = slot, Kind = "Normal", Golden = false, Mult = 1 }
		state.NormalGifts += 1
		return id
	end
	local claim = Remotes:FindFirstChild("CollectGift").OnServerEvent
	serverModule("Services/SpriteService").OnRoundEnd(state) -- Gift Sprites would fetch the test gifts themselves
	Mock.step(0.5) -- the trail settles where the player stands
	r.Sliding, r.SlideSeenAt, r.AirborneSeenAt = false, -math.huge, -math.huge

	-- (a) The claim lands while the server still sees the player short of the gift; the position catches up 0.15 s later.
	local lagged = testGift(baseReach + 6)
	claim:Fire(player, lagged)
	assert(state.Gifts[lagged], "a claim was taken while the path was still short of the gift")
	Mock.step(0.15)
	root().Position += Vector3.new(0, baseReach + 6, 0)
	Mock.step(0.05)
	assert(state.Gifts[lagged] == nil, "a claim was refused although the server's position caught up within the window")
	for _ = 1, 10 do -- drop back down, then let the trail forget the way down (it passes the next test gift's spot)
		Mock.step(0.1)
	end
	r.Sliding, r.SlideSeenAt, r.AirborneSeenAt = false, -math.huge, -math.huge

	-- (b) Anti-cheat: a gift the path never came near is never taken, however long the claim is held.
	local never = testGift(baseReach + 3)
	claim:Fire(player, never)
	for _ = 1, 10 do
		Mock.step(0.1)
		r.AirborneSeenAt = -math.huge -- standing still: keep the airborne reach out of this check
	end
	assert(state.Gifts[never], "a gift the player's path never came near was taken")

	-- (c) A slide the server saw end 0.2 s ago still counts (the client's slide state and SlideState arrive at different
	-- times); one that ended long ago does not.
	local slideGift = testGift(baseReach + Config.Slide.CollectBonus - 1)
	r.SlideSeenAt = Mock.Sched.time - 1 -- the server reads the virtual clock
	claim:Fire(player, slideGift)
	Mock.step(Config.Contact.PendingWindow + 0.1)
	assert(state.Gifts[slideGift], "an old slide still widened the reach")
	r.SlideSeenAt = Mock.Sched.time - 0.2
	claim:Fire(player, slideGift)
	assert(state.Gifts[slideGift] == nil, "a slide seen 0.2 s before the claim did not widen the reach")
	for _ = 1, 10 do -- settle again (the slide claim above left no trail to worry about, but keep the checks independent)
		Mock.step(0.1)
	end

	-- (d) A fast sweep through a dense field: 60 gifts touched before the server's copy of the player gets there are all
	-- held, then all taken as the position catches up (a cap on held claims used to refuse most of them).
	local sweep = {}
	for i = 1, 60 do
		sweep[i] = testGift(baseReach + 2 + i * 0.5)
	end
	for _, id in sweep do
		claim:Fire(player, id)
	end
	for _ = 1, 6 do
		Mock.step(0.05)
		root().Position += Vector3.new(0, 6, 0)
	end
	Mock.step(0.05)
	local swept = 0
	for _, id in sweep do
		swept += if state.Gifts[id] == nil then 1 else 0
	end
	assert(swept == #sweep, string.format("a fast sweep lost claims: %d / %d taken", swept, #sweep))
	print(
		"  claims: a lagging claim was held and taken, a never-near gift refused, a just-ended slide kept its reach, a 60-gift sweep all taken"
	)
	Remotes:FindFirstChild("DebugCommand"):FireServer("RestartRound")
	Mock.step(2)
end

-- Scale. A plot holds at most its gift spots (every tile's pattern): fill them all; the server keeps only ids and positions
-- (no Instances), the client hears of every gift and draws a capped number. Then 3,000 gifts pass through the plot
-- (spawn, collect, refill) to measure the server's cost per gift.
do
	local GiftService = serverModule("Services/GiftService")
	local Config = sharedModule("Config")
	local GIFTS = 3000
	Remotes:FindFirstChild("DebugCommand"):FireServer("ClearHazards")
	Remotes:FindFirstChild("DebugCommand"):FireServer("RestartRound")
	local state = ServerPlotState.Plots[player]

	-- The round's starting gifts fill whole tiles: at most one tile is part-filled (checked before the spawn tick adds
	-- single gifts to free spots).
	local perTile = {}
	for _, gift in state.Gifts do
		local tile = gift.Slot.Tile
		perTile[tile] = (perTile[tile] or 0) + 1
	end
	local partial = 0
	for _, spots in state.Slots.Tiles do
		local n = perTile[spots[1].Tile] or 0
		partial += if n > 0 and n < #spots then 1 else 0
	end
	assert(partial <= 1, partial .. " tiles were part-filled at round start (whole tiles expected)")
	Mock.step(4)

	local instancesBefore = #state.Model:GetDescendants()
	GiftService.ClearGifts(state)
	state.Round.Quota = GIFTS * 10 -- the pickups below must not fill the quota and end the round
	local capacity = #state.Slots.Slots
	local t0 = os.clock()
	while GiftService.SpawnGift(state, false) do
		assert(serverGiftCount() <= capacity, "more gifts than spots")
	end
	assert(os.clock() - t0 < 1, "filling every spot took over a second")
	Mock.step(0.05) -- the batched "Gifts" message goes out
	assert(serverGiftCount() == capacity, string.format("filled %d of %d spots", serverGiftCount(), capacity))
	assert(#state.Model:GetDescendants() == instancesBefore, "gifts created server Instances")
	assert(GiftField.Count() == capacity, "the client was not told about every gift: " .. GiftField.Count())

	-- 3,000 gifts through the plot: collect one (as a Sprite would, so no player path is needed), spawn one, repeat.
	local refill = Config.GiftPattern.RefillDelay
	Config.GiftPattern.RefillDelay = 0
	t0 = os.clock()
	for _ = 1, GIFTS do
		local id = next(state.Gifts)
		GiftService.SpriteCollect(state, id)
		assert(GiftService.SpawnGift(state, false), "a freed spot did not take a new gift")
	end
	local churnSeconds = os.clock() - t0
	Config.GiftPattern.RefillDelay = refill
	Mock.step(0.05)
	assert(GiftField.Count() == serverGiftCount(), "the client's gifts drifted during the churn")

	-- Validation cost: refused requests (unknown ids, far away, wrong type) and real pickups at the bot's feet.
	local collect = Remotes:FindFirstChild("CollectGift").OnServerEvent
	t0 = os.clock()
	for i = 1, 1000 do
		collect:Fire(player, if i % 3 == 0 then "x" else 1e9 + i)
	end
	local refuseSeconds = os.clock() - t0
	local farId, far = nearestGift(root().Position + Vector3.new(5000, 0, 0))
	if (far.Position - root().Position).Magnitude > 30 then
		collect:Fire(player, farId)
		assert(state.Gifts[farId] ~= nil, "a far-away gift was taken")
	end
	-- A teleport lands before the server's next position sample, so the first ask can be refused; the gift then comes
	-- back after Config.Contact.PredictTimeout and the client asks again, as it would for a real player.
	local taken = 0
	t0 = os.clock()
	for _ = 1, 30 do
		local id, gift = nearestGift(root().Position, nil, true)
		root().Position = gift.Position
		for _ = 1, 15 do
			Mock.step(0.1)
			if state.Gifts[id] == nil then
				taken += 1
				break
			end
		end
		if ClientState.Round.Phase ~= "Gathering" then
			break
		end
	end
	local pickSeconds = os.clock() - t0
	assert(taken >= 28, "pickups among 3,000 gifts failed: " .. taken .. " / 30")

	-- The plot tick with 3,000 gifts waiting, the camera on the player (the mock's camera does not follow by itself).
	Workspace.CurrentCamera.CFrame = CFrame.new(root().Position + Vector3.new(0, 12, 20))
	t0 = os.clock()
	for _ = 1, 20 do
		Mock.step(0.1)
	end
	local tickSeconds = (os.clock() - t0) / 20
	local drawn = GiftRenderer.DrawnCount()
	assert(drawn > 0 and drawn <= Config.Props.GiftRender.MaxDrawn, "drew " .. drawn .. " gifts, cap " .. Config.Props.GiftRender.MaxDrawn)
	-- Budgets are loose for the interpreted mock (Roblox runs this several times faster); they catch O(n^2) regressions.
	assert(churnSeconds < 3, string.format("%d gifts through the plot took %.2f s", GIFTS, churnSeconds))
	assert(refuseSeconds < 0.5, string.format("1,000 refused requests took %.2f s", refuseSeconds))
	assert(tickSeconds < 0.25, string.format("a full step with %d gifts took %.3f s", GIFTS, tickSeconds))
	print(
		string.format(
			"  scale: %d spots filled, %d gifts through the plot at %.1f us each, refused request %.1f us, %d pickups in %.2f s, step %.1f ms, %d drawn",
			capacity,
			GIFTS,
			churnSeconds / GIFTS * 1e6,
			refuseSeconds / 1000 * 1e6,
			taken,
			pickSeconds,
			tickSeconds * 1000,
			drawn
		)
	)
	Remotes:FindFirstChild("DebugCommand"):FireServer("RestartRound")
	Mock.step(2)
end

-- The client's gift copy matched the server's through the whole run.
print(
	string.format(
		"  gift sync: %d checks, %d mismatches between client and server, %d visuals drawn at most, %d touched gifts came back",
		giftSync.Checks,
		giftSync.Mismatches,
		giftSync.MaxDrawn,
		giftSync.CameBack
	)
)
assert(giftSync.CameBack == 0, giftSync.CameBack .. " gifts vanished on touch and then came back")
assert(giftSync.Checks > 0 and giftSync.Mismatches == 0, "the client's gifts drifted from the server's")
assert(giftSync.MaxDrawn > 0, "the client never drew a gift near its camera")

-- Tile warnings: nothing may fall unannounced, and the player must actually be shown the warning.
print(
	string.format(
		"  tile warnings: %d tiles warned, %d unwarned drops, %d too-short warnings, %d warning markers drawn",
		warn.Warned,
		warn.Unwarned,
		warn.TooShort,
		warn.Markers
	)
)
assert(warn.Unwarned == 0, warn.Unwarned .. " tiles fell without any warning")
assert(warn.TooShort == 0, warn.TooShort .. " tiles fell less than half a second after their warning")
assert(seen.Collapses == 0 or warn.Warned > 0, "a collapse ran but no tile was ever warned")
assert(warn.Warned == 0 or warn.Markers > 0, "tiles were warned but the client never drew a warning marker")
local errors = #Mock.Sched.errors
print("")
print("Integration run: " .. DURATION .. " s of play")
print("  script errors:   " .. errors)
print("  max Depth:       " .. seen.MaxDepth)
print("  banks/collapses: " .. events.Summaries .. " / " .. seen.Collapses)
local phases = {}
for k, v in seen.Phases do
	table.insert(phases, k .. "=" .. v)
end
table.sort(phases)
print("  phases seen:     " .. table.concat(phases, ", "))
local offers = {}
for k, v in seen.Offers do
	table.insert(offers, k .. "=" .. v)
end
table.sort(offers)
print("  offers shown:    " .. (if #offers > 0 then table.concat(offers, ", ") else "NONE"))
local enemies = {}
for k in seen.Enemies do
	table.insert(enemies, k)
end
table.sort(enemies)
print("  enemies spawned: " .. (if #enemies > 0 then table.concat(enemies, ", ") else "none"))
print("  gifts (client):  " .. tostring(ClientState.Currencies.Gifts and ClientState.Currencies.Gifts:__tostring() or "?"))
local vfx = {}
for k, v in vfxSent do
	table.insert(vfx, k .. "=" .. v)
end
table.sort(vfx)
print("  vfx:             " .. Mock.Emitted .. " particles emitted; PlayVFX " .. (if #vfx > 0 then table.concat(vfx, ", ") else "none"))
assert(events.Pickups == 0 or Mock.Emitted > 0, "gifts were collected but no effect particle was emitted")
assert(seen.Collapses == 0 or (vfxSent.CollapseStart or 0) > 0, "a collapse ran but its effect was never sent")
assert(events.Summaries == 0 or (vfxSent.Bank or 0) > 0, "a round banked but its effect was never sent")
print("  warnings: " .. #Mock.Sched.warnings)
for _, w in Mock.Sched.warnings do
	print("    " .. w)
end
if errors > 0 then
	error("integration run had script errors")
end
