-- PlayerHazardService: what happens to a player's body on a plot: knock-outs and falls (lockout, lost progress,
-- shields, Void Anchor), enemy hits, revive markers, tile triggers underfoot (bounce, lift, brittle, False Beacons),
-- ability speed allowances and the server-side position sampling that feeds Momentum (anti-cheat) and the recent-path
-- trail touch checks use (ContactMath).
-- It does not run the round: touching the risen beacon calls the handler the round owner registers.
-- Called by PlotService (tick loop, wiring), WardenService (slams) and Main (abilities, Studio debug hits).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigNum = require(Shared.BigNum)
local Config = require(Shared.Config)
local ContactMath = require(Shared.ContactMath)
local CurseMath = require(Shared.CurseMath)
local DeathLogic = require(Shared.DeathLogic)
local EnemyLogic = require(Shared.EnemyLogic)
local ItemMath = require(Shared.ItemMath)
local Momentum = require(Shared.Momentum)
local PartyMath = require(Shared.PartyMath)
local SurgeMath = require(Shared.SurgeMath)
local VisualStyle = require(Shared.VisualStyle)
local PlotState = require(script.Parent.PlotState)
local DataService = require(script.Parent.DataService)
local BadgeService = require(script.Parent.BadgeService)
local AnalyticsLog = require(script.Parent.AnalyticsLog)
local TileCrumble = require(script.Parent.TileCrumble)
local EnemyService = require(script.Parent.EnemyService)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent

local TILE_HEIGHT = Config.TileGen.Thickness
local GROUNDED_REACH = 3.6 -- root height above a surface that still counts as standing on it

type PlotState = PlotState.State

local PlayerHazardService = {}

local rt = PlotState.Runtime
local plots = PlotState.Plots
local syncRound = PlotState.SyncRound
local memberCount = PlotState.MemberCount
local tileUnder = PlotState.TileUnder

-- The round owner registers what touching the risen beacon does (it banks the round).
local onBeaconTouched: (PlotState) -> () = function(_state: PlotState) end

function PlayerHazardService.SetBeaconHandler(handler: (PlotState) -> ())
	onBeaconTouched = handler
end

-- Back to the spawn tile; the plot's enemies sleep again and chasers return home (EnemyService.OnRespawn).
local function respawn(state: PlotState, player: Player)
	PlotState.TeleportToSpawn(state, player)
	EnemyService.OnRespawn(state)
end

-- A fallen party member leaves a marker; a teammate touching it within 8 s restores their collapse Gold.
local function dropMarker(state: PlotState, player: Player, gold)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or memberCount(state) < 2 or BigNum.sign(gold) <= 0 then
		return
	end
	local part = Instance.new("Part")
	part.Name = "ReviveMarker"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(3, 3, 3)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.Color = VisualStyle.Palette.FrostTeal
	part.Material = VisualStyle.Materials.Emissive
	-- The player fell off the plot, so mark where they left it: the edge of the last tile they stood on.
	local height = state.Origin.Position.Y + TILE_HEIGHT + 3
	part.Position = Vector3.new(root.Position.X, height, root.Position.Z)
	part.Parent = state.Model
	table.insert(state.Markers, { Part = part, Owner = player, Gold = gold, At = os.clock() })
end

-- Knocked out or fell. The cost is TIME and round progress, never saved progress: you are out for a lockout that
-- grows with deaths in a row, you drop a slice of this round's gathering progress, lose your combo, Momentum and
-- Surge (and any collapse Gold at risk), and come back dazed.
local function die(state: PlotState, player: Player, reason: string)
	local r = rt(player)
	local now = os.clock()
	local data = DataService.GetProfile(player).Data
	r.DeathStreak = DeathLogic.NextStreak(r.DeathStreak, now - r.LastDeathAt)
	r.LastDeathAt = now
	r.Deaths += 1
	local lockout = DeathLogic.Lockout(r.DeathStreak)
	r.Falling = true
	r.DeadUntil = now + lockout
	r.Sliding = false
	Momentum.Reset(r.Meters)
	Momentum.BreakCombo(r.Meters)
	SurgeMath.Reset(r.Surge)
	data.Stats.CollapseStreak = 0
	if state.Round.Phase == "Warden" then
		state.WardenFailed = true
	end
	local lost = DeathLogic.QuotaLoss(state.Round.Collected, state.Round.Phase == "Gathering")
	state.Round.Collected -= lost
	local goldLost = false
	if state.Round.Phase == "Collapsing" then
		goldLost = BigNum.sign(r.PendingGold) > 0
		dropMarker(state, player, r.PendingGold)
		r.PendingGold = BigNum.Zero
	end
	AnalyticsLog.Event(player, "Death", 1, { Reason = reason, Phase = state.Round.Phase })
	StateSync:FireClient(
		player,
		"Death",
		{ Seconds = lockout, Reason = reason, Streak = r.DeathStreak, QuotaLost = lost, GoldLost = goldLost }
	)
	syncRound(state)
	task.delay(lockout, function()
		r.Falling = false
		if plots[player] == state then
			respawn(state, player)
			r.InvulnUntil = os.clock() + Config.Death.RespawnInvuln
			StateSync:FireClient(player, "Daze", Config.Death.DazeSeconds)
		end
	end)
end

function PlayerHazardService.OnFall(state: PlotState, player: Player)
	local r = rt(player)
	if r.Falling then
		return
	end
	local glass = CurseMath.OneHitKills(DataService.GetProfile(player).Data.Curses.Active)
	-- A shield absorbs one fall: no penalty, just a quick respawn (Glass Soul disables shields).
	if r.Shields > 0 and not glass then
		r.Shields -= 1
		r.Falling = true
		StateSync:FireClient(player, "Shield", r.Shields)
		task.delay(Config.Balance.RespawnDelay, function()
			r.Falling = false
			if plots[player] == state then
				respawn(state, player)
			end
		end)
		return
	end
	-- Void Anchor: once per round a fall teleports you back instead of costing anything.
	local data = DataService.GetProfile(player).Data
	if ItemMath.HasVoidAnchor(data.Items) and not r.AnchorUsed and not glass then
		r.AnchorUsed = true
		respawn(state, player)
		return
	end
	AnalyticsLog.Event(player, "Fall", 1, { Phase = state.Round.Phase })
	die(state, player, "Fell")
end

-- Brittle tiles drop shortly after being stepped on (and respawn next round). Triggers are read from the player's
-- position each tick (not Touched), because our character controller moves the body itself and non-colliding parts do
-- not reliably fire Touched. Bounce and lift pads are not here: they only move the body, so the client's
-- MovementController launches on the frame you land on one.
-- Runs every tick for each member standing on the plot: brittle tiles, banking by touching the beacon during a collapse,
-- and the False Beacons curse.
function PlayerHazardService.TickTriggers(state: PlotState, member: Player, root: BasePart)
	local r = rt(member)
	if r.Falling then
		return
	end
	local tile, tileType, surface = tileUnder(state, root.Position)
	local grounded = tile ~= nil and root.Position.Y <= (surface :: number) + GROUNDED_REACH
	if tile and grounded then
		if tileType == "Brittle" and not tile:GetAttribute("Protected") and not tile:GetAttribute("Crumbling") then
			-- The whole 3 s fuse is the warning: the tile shakes and flashes from the moment you step on it.
			TileCrumble.Crumble(tile, Config.Gifts.BrittleDropDelay)
		end
	end
	-- Touching the risen beacon banks the round (after a collapse, or after a Warden fight).
	local phase = state.Round.Phase
	if (phase == "Collapsing" or phase == "BeaconLit") and state.Beacon and os.clock() >= state.BeaconArmedAt then
		local dx, dz = root.Position.X - state.Beacon.Position.X, root.Position.Z - state.Beacon.Position.Z
		if EnemyLogic.InRange(dx, dz, Config.Beacon.TouchRadius) then
			onBeaconTouched(state)
		end
	end
	-- False Beacons: standing on a decoy stuns you.
	for _, decoy in state.Decoys do
		if decoy.Parent then
			local dx, dz = root.Position.X - decoy.Position.X, root.Position.Z - decoy.Position.Z
			if EnemyLogic.InRange(dx, dz, 4) and os.clock() > r.InvulnUntil then
				r.InvulnUntil = os.clock() + 2
				StateSync:FireClient(member, "Stun", 1.5)
			end
		end
	end
end

-- Applies an enemy hit to one member: invulnerability and shields first, then the penalty table.
function PlayerHazardService.ApplyHit(state: PlotState, enemyId: string, away: Vector3, player: Player?)
	local victim = player or state.Player
	local r = rt(victim)
	local now = os.clock()
	if now < r.InvulnUntil or r.Falling then
		return
	end
	local glass = CurseMath.OneHitKills(DataService.GetProfile(victim).Data.Curses.Active)
	if r.Shields > 0 and not glass then
		r.Shields -= 1
		r.InvulnUntil = now + Config.Contact.ShieldGrace
		StateSync:FireClient(victim, "Shield", r.Shields)
		return
	end
	local collapsing = state.Round.Phase == "Collapsing"
	local outcome = EnemyLogic.Hit(enemyId, collapsing)
	if glass then
		-- Glass Soul: every hit is lethal.
		outcome = { Combo = true, Knockback = false, Respawn = true, LoseCollapseGold = collapsing, TileRot = false }
	end
	AnalyticsLog.Event(victim, "EnemyHit", 1, { Enemy = enemyId })
	if outcome.Respawn then
		-- Heavy hit: you are knocked out (lockout, lost progress, daze). See `die`.
		die(state, victim, enemyId)
		return
	end
	-- Light hits and knockbacks still hurt: they stagger you and bleed your Momentum and Surge.
	r.Meters.Value *= Config.Death.MomentumKeptOnHit
	SurgeMath.Reset(r.Surge)
	if outcome.Combo then
		Momentum.BreakCombo(r.Meters)
		StateSync:FireClient(victim, "Stun", Config.Death.StaggerSeconds)
	end
	if outcome.Knockback then
		StateSync:FireClient(victim, "Knockback", away)
	end
end

-- Studio debug: land a hit from `enemyId` on a player ("Echo" knocks out, "Wisp" staggers, ...).
function PlayerHazardService.DebugHit(player: Player, enemyId: string)
	local state = plots[player]
	if state and Config.Enemies[enemyId] then
		PlayerHazardService.ApplyHit(state, enemyId, Vector3.new(1, 0, 0), player)
	end
end

-- Called by ClassService after a validated ability use: widens the speed allowance for a moment.
function PlayerHazardService.OnAbility(player: Player, ability)
	local r = rt(player)
	local boost = (ability.SpeedMult or 1) * (if ability.Kind == "Dash" then 4 else 1) + 1
	r.SpeedAllowance = boost
	if ability.Kind == "Grapple" then
		r.RadiusBonus, r.RadiusUntil = 6, os.clock() + 3 -- simplified HookPull passive
	elseif ability.Kind == "Ghost" then
		r.GhostUntil = os.clock() + ability.Duration
	end
	if ability.Momentum then
		r.Meters.Value = math.min(100, r.Meters.Value + ability.Momentum) -- Runner: sprint fills Momentum
	end
	task.delay((ability.Duration or 0.5) + 1, function()
		if r.SpeedAllowance == boost then
			r.SpeedAllowance = nil
		end
	end)
end

-- Samples the player's horizontal speed from server-side positions (never client-reported).
function PlayerHazardService.SampleMeters(player: Player, dt: number)
	local r = rt(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local m = Config.Movement
	local pos = Vector3.new(root.Position.X, 0, root.Position.Z)
	if r.LastPos and not r.Falling then
		local speed = (pos - r.LastPos).Magnitude / dt
		-- Fastest this player can legitimately go right now: gear and class, ice, the Surge from recent pickups and a
		-- slide's kick. Anything beyond SpeedCheat x this is flagged and costs their Momentum.
		local profile = DataService.GetProfile(player)
		local gear = if profile
			then ItemMath.SpeedMult(profile.Data.Items) * (Config.Classes[profile.Data.Classes.Equipped].Passive.SpeedMult or 1)
			else 1
		local slideAllowed = r.Sliding or os.clock() < r.SlideGraceUntil -- a slide (and a slide-hop) can exceed top speed
		local possibleMax = (m.MaxSpeed * gear * m.IceSpeed + SurgeMath.Current(r.Surge, os.clock()))
			* (if slideAllowed then Config.Slide.CapMult else 1)
		if not Momentum.CheckSpeed(r.Meters, speed, possibleMax * (r.SpeedAllowance or 1)) then
			Momentum.Update(r.Meters, dt, speed, m.MaxSpeed, if r.Sliding then Config.Slide.MomentumMult else 1)
		end
	end
	r.LastPos = pos
	local now = os.clock()
	ContactMath.Record(r.Trail, now, root.Position.X, root.Position.Y, root.Position.Z)
	Momentum.Tick(r.Meters, now)
	if now - r.MetersSentAt >= 0.2 then
		r.MetersSentAt = now
		StateSync:FireClient(player, "Meters", {
			Combo = r.Meters.Combo,
			Momentum = math.floor(r.Meters.Value),
		})
	end
end

-- Revive markers: a teammate reaching one within 8 s restores the fallen player's collapse Gold.
function PlayerHazardService.TickMarkers(state: PlotState)
	for i = #state.Markers, 1, -1 do
		local marker = state.Markers[i]
		local expired = not PartyMath.CanRevive(os.clock() - marker.At)
		local revivedBy: Player? = nil
		if not expired then
			for member in state.Members do
				local root = member.Character and member.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if member ~= marker.Owner and root and (root.Position - marker.Part.Position).Magnitude < 8 then
					revivedBy = member
					break
				end
			end
		end
		if expired or revivedBy then
			if revivedBy then
				local r = rt(marker.Owner)
				r.PendingGold = BigNum.add(r.PendingGold, marker.Gold)
				local stats = DataService.GetProfile(revivedBy).Data.Stats
				stats.Revives += 1
				BadgeService.Check(revivedBy)
				syncRound(state)
			end
			marker.Part:Destroy()
			table.remove(state.Markers, i)
		end
	end
end

return PlayerHazardService
