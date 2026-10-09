-- EnemyService: spawns and runs plot hazards. Enemies are server-side parts driven by the small state
-- machines in EnemyLogic. Hits come two ways, both decided here with ContactMath (no Touched exploits): the client reports
-- the touch the moment it sees it (Contact, checked against both the player's and the enemy's recent paths), and the
-- server's own distance check every 0.1 s catches anything never reported.
-- Fairness: enemies spawn away from the hub (EnemyLogic.SpawnPool), moving ones stay out of it (KeepOut), all of them sleep
-- for a moment at round start and after the host respawns (OnRespawn, called by PlayerHazardService), and small plots hold
-- fewer (PlotCap). Called by PlotService (round start/end, tick, contact), AltarService (AddEnemy), PlayerHazardService.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local ContactMath = require(Shared.ContactMath)
local CurseMath = require(Shared.CurseMath)
local EnemyLogic = require(Shared.EnemyLogic)
local VisualStyle = require(Shared.VisualStyle)
local DataService = require(script.Parent.DataService)
local PartUtil = require(script.Parent.PartUtil)
local PropBuilder = require(script.Parent.PropBuilder)
local TileCrumble = require(script.Parent.TileCrumble)

local EnemyService = {}

local TICK = 0.1

type Enemy = {
	Id: string,
	Part: Part,
	Born: number,
	Machine: EnemyLogic.Machine?,
	Recorder: EnemyLogic.Recorder?,
	Target: Vector3?, -- Hopper landing spot / Blinker arrival point
	Bolts: { { Part: Part, Dir: Vector3, Left: number } }?, -- Sentry shots in flight
	Rot: { [Part]: number }?, -- Hollow: seconds each tile has been touched
	Cooling: number, -- seconds before this enemy may hit again
	Trail: ContactMath.Trail, -- where it was over the last Config.Contact.LagWindow (checking reported touches)
	HurtsUntil: number, -- a reported touch counts until then (its touch hurt at some point in the last LagWindow)
	Home: Vector3, -- where it spawned; chasers return here when the player respawns
}

type Runtime = {
	Enemies: { Enemy },
	Generation: number,
	AwakeAt: number, -- enemies sleep (cannot move or hurt) until then
	Hub: Vector3, -- hub centre, kept free of moving enemies
	HubRadius: number,
}

local S = Config.EnemyScaling
local active: { [any]: Runtime } = {} -- keyed by plot state
local hitHandler: ((any, string, Vector3, Player) -> ())? = nil

-- PlotService registers how a hit is applied (shield, combo, respawn, knockback).
function EnemyService.SetHitHandler(handler: (any, string, Vector3, Player) -> ())
	hitHandler = handler
end

-- The tag the client looks for to draw a billboard sprite over an enemy's hitbox (see EnemySprites).
local SPRITE_TAG = "EnemySprite"
local SPRITE_ENEMIES = { Wisp = true, Hopper = true, Blinker = true, Sentry = true, Hollow = true }

local function surfaceOf(tile: Part): Vector3
	return Vector3.new(tile.Position.X, tile:GetAttribute("SurfaceY") :: number, tile.Position.Z)
end

-- Height of an enemy's centre above the surface it stands on.
local function centreHeight(id: string): number
	if id == "Mine" then
		return Config.Props.Mine.Height / 2
	elseif id == "Echo" then
		return Config.Props.Echo.Height / 2
	end
	return Config.EnemyArt[id].Height / 2
end

local function standAt(tile: Part, id: string): Vector3
	return surfaceOf(tile) + Vector3.new(0, centreHeight(id), 0)
end

-- Mines and the Echo are small 3D models; every other enemy is an invisible hitbox the client draws a sprite over.
-- The `State` attribute (Idle, Telegraph, Act, Cooldown, Armed) is what the client reacts to for glows and sound cues.
local function newEnemyPart(state, id: string, tile: Part): Part
	local part
	if id == "Mine" then
		part = PropBuilder.Mine(state.Model, surfaceOf(tile))
	elseif id == "Echo" then
		part = PropBuilder.Echo(state.Model, standAt(tile, id))
	else
		local art = Config.EnemyArt[id]
		part = Instance.new("Part")
		part.Name = id
		part.Size = Vector3.new(art.Width, art.Height, art.Width)
		part.Transparency = 1
		part.Anchored = true
		part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
		part.Position = standAt(tile, id)
		part.Parent = state.Model
	end
	part:SetAttribute("Enemy", id)
	part:SetAttribute("State", "Idle")
	if SPRITE_ENEMIES[id] then
		CollectionService:AddTag(part, SPRITE_TAG) -- last: the client reads the attributes the moment the tag appears
	end
	return part
end

local function setState(part: Part, name: string)
	if part:GetAttribute("State") ~= name then
		part:SetAttribute("State", name)
	end
end

local function solidTiles(state): { Part }
	local out = {}
	for _, tile in state.TileParts do
		if tile.Parent and tile:GetAttribute("Solid") and tile:GetAttribute("GiftSpot") then
			table.insert(out, tile)
		end
	end
	return out
end

local function spawnEnemy(state, list: { Enemy }, id: string, tile: Part)
	local part = newEnemyPart(state, id, tile)
	local enemy: Enemy = { Id = id, Part = part, Born = os.clock(), Cooling = 0, Trail = {}, HurtsUntil = 0, Home = part.Position }
	local def = Config.Enemies[id]
	if id == "Hopper" or id == "Blinker" or id == "Sentry" then
		enemy.Machine = EnemyLogic.NewMachine(def)
		enemy.Bolts = {}
	elseif id == "Hollow" then
		enemy.Rot = {}
	elseif id == "Echo" then
		enemy.Recorder = EnemyLogic.NewRecorder(def.Delay)
	end
	table.insert(list, enemy)
end

local function horizontal(a: Vector3, b: Vector3): (number, number)
	return b.X - a.X, b.Z - a.Z
end

-- Tiles enemies may spawn on (away from the hub; the farthest ones on a tiny plot), and every tile's hub distance.
local function spawnTiles(state, runtime: Runtime): ({ Part }, { [Part]: number })
	local tiles, distances, byTile = {}, {}, {}
	for _, tile in solidTiles(state) do
		if not tile:GetAttribute("Protected") then
			local dx, dz = horizontal(runtime.Hub, tile.Position)
			local d = math.sqrt(dx * dx + dz * dz)
			table.insert(tiles, tile)
			table.insert(distances, d)
			byTile[tile] = d
		end
	end
	local pool = {}
	for _, i in EnemyLogic.SpawnPool(distances) do
		table.insert(pool, tiles[i])
	end
	return pool, byTile
end

local function islandCount(plot): number
	local seen, count = {}, 0
	for _, piece in plot.Pieces do
		if not seen[piece.Island] then
			seen[piece.Island], count = true, count + 1
		end
	end
	return count
end

-- Called by PlotService right after a plot is (re)built for a new round.
function EnemyService.OnRoundStart(state)
	local profile = DataService.GetProfile(state.Player)
	if not profile or state.Round.Phase == "Warden" then
		return -- the Warden is the only hazard in a boss round
	end
	local data = profile.Data
	local hubTile = state.TileParts[state.Plot.Hub.Key]
	local runtime: Runtime = {
		Enemies = {},
		Generation = state.GenerationId,
		AwakeAt = os.clock() + S.WakeDelay,
		Hub = if hubTile then hubTile.Position else state.Origin.Position,
		HubRadius = state.Plot.Hub.SizeX / 2 + S.HubKeepOutMargin,
	}
	active[state] = runtime

	local pool, distance = spawnTiles(state, runtime)
	local types = data.Enemies.Active
	if #types > 0 and #pool > 0 then
		local count = EnemyLogic.Count(state.Round.Depth, 0, CurseMath.EnemyCountMult(data.Curses.Active))
		count = math.min(count, EnemyLogic.PlotCap(islandCount(state.Plot)))
		for i = 1, count do
			spawnEnemy(state, runtime.Enemies, types[(i - 1) % #types + 1], pool[math.random(#pool)])
		end
	end

	-- Minefield: mines on 20% of tiles outside the safe radius, whether or not Mine is an active enemy type.
	local share = CurseMath.MineShare(data.Curses.Active)
	if share > 0 then
		for tile, d in distance do
			if d >= S.SpawnSafeRadius and math.random() < share then
				spawnEnemy(state, runtime.Enemies, "Mine", tile)
			end
		end
	end
end

-- Adds one enemy of a random active type to the plot right now (Altar of Fortune's bane).
function EnemyService.AddEnemy(state)
	local runtime = active[state]
	local profile = DataService.GetProfile(state.Player)
	if not runtime or not profile then
		return
	end
	local types = profile.Data.Enemies.Active
	local pool = spawnTiles(state, runtime)
	if #pool == 0 then
		return
	end
	local id = if #types > 0 then types[math.random(#types)] else "Mine"
	spawnEnemy(state, runtime.Enemies, id, pool[math.random(#pool)])
end

-- The host respawned: every enemy sleeps for a moment again, and chasers go back to where they spawned, so you never
-- come back next to the thing that just hit you. Called by PlayerHazardService.
function EnemyService.OnRespawn(state)
	local runtime = active[state]
	if not runtime then
		return
	end
	runtime.AwakeAt = math.max(runtime.AwakeAt, os.clock() + S.RespawnCalm)
	for _, enemy in runtime.Enemies do
		if enemy.Part.Parent and (enemy.Id == "Wisp" or enemy.Id == "Echo" or enemy.Id == "Hollow") then
			PartUtil.MoveTo(enemy.Part, enemy.Home)
			if enemy.Recorder then
				enemy.Recorder = EnemyLogic.NewRecorder(Config.Enemies.Echo.Delay)
			end
		end
	end
end

function EnemyService.OnRoundEnd(state)
	active[state] = nil
end

-- Whether a player at `at` touches an enemy of type `id` standing at `from`, with `slack` extra studs of reach.
local function touches(id: string, from: Vector3, at: Vector3, slack: number): boolean
	return ContactMath.Touching(id, at.X - from.X, at.Y - from.Y, at.Z - from.Z, slack)
end

local function rootOf(player: Player): BasePart?
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- A moving enemy's next spot, pushed out of the hub if it would enter it.
local function outsideHub(runtime: Runtime, x: number, z: number): (number, number)
	return EnemyLogic.KeepOut(x, z, runtime.Hub.X, runtime.Hub.Z, runtime.HubRadius)
end

local function step(state, runtime: Runtime, dt: number)
	-- Everyone playing on this plot (the host plus any party guests) can be targeted and hit.
	local roots: { [Player]: BasePart } = {}
	local anyRoot: BasePart? = nil
	for member in state.Members do
		local root = rootOf(member)
		if root then
			roots[member] = root
			anyRoot = anyRoot or root
		end
	end
	if not anyRoot then
		return
	end
	local speedMult = EnemyLogic.SpeedMult(state.Round.Depth) * (state.Mods and state.Mods.EnemySpeed or 1)
	local now = os.clock()

	local function nearest(pos: Vector3): BasePart
		local best, bestDist = anyRoot :: BasePart, math.huge
		for _, root in roots do
			local d = (root.Position - pos).Magnitude
			if d < bestDist then
				best, bestDist = root, d
			end
		end
		return best
	end

	for _, enemy in runtime.Enemies do
		local def = Config.Enemies[enemy.Id]
		local part = enemy.Part
		if not part.Parent then
			continue
		end
		if now < runtime.AwakeAt then
			-- Asleep: no moving, no hurting (ContactMath.TouchHurts), machines wait in Idle.
			setState(part, "Asleep")
			if enemy.Machine then
				enemy.Machine.State, enemy.Machine.Time = "Idle", 0
			end
			continue
		elseif part:GetAttribute("State") == "Asleep" then
			setState(part, "Idle")
		end
		enemy.Cooling = math.max(0, enemy.Cooling - dt)
		local pos = part.Position
		-- `strikes(root)` says whether this enemy currently hits a given player; set per type below.
		local strikes: (Vector3) -> boolean = function()
			return false
		end

		if enemy.Id == "Wisp" then
			local target = nearest(pos)
			local x, z = EnemyLogic.WispStep(pos.X, pos.Z, target.Position.X, target.Position.Z, def.Speed * speedMult, dt)
			x, z = outsideHub(runtime, x, z)
			PartUtil.MoveTo(part, Vector3.new(x, pos.Y, z))
			strikes = function(at)
				return touches(enemy.Id, part.Position, at, 0)
			end
		elseif enemy.Id == "Mine" then
			local armed = EnemyLogic.MineArmed(now - enemy.Born)
			if (part:GetAttribute("State") == "Armed") ~= armed then
				setState(part, if armed then "Armed" else "Idle")
				PropBuilder.SetMineArmed(part, armed)
			end
			strikes = function(at)
				return armed and touches(enemy.Id, pos, at, 0)
			end
		elseif enemy.Id == "Echo" then
			-- Echo retraces the host's path (or the nearest member's) a few seconds behind.
			local followed = roots[state.Player] or anyRoot
			local rec = enemy.Recorder :: EnemyLogic.Recorder
			EnemyLogic.Record(rec, now, followed.Position.X, followed.Position.Z)
			local x, z = EnemyLogic.Replay(rec, now)
			if x and z then
				x, z = outsideHub(runtime, x, z)
				PartUtil.MoveTo(part, Vector3.new(x, pos.Y, z))
				strikes = function(at)
					return touches(enemy.Id, part.Position, at, 0)
				end
			end
		elseif enemy.Id == "Hopper" then
			local machine = enemy.Machine :: EnemyLogic.Machine
			local target = nearest(pos)
			local dx, dz = horizontal(pos, target.Position)
			local changed = EnemyLogic.Update(machine, dt, EnemyLogic.InRange(dx, dz, 45))
			if changed == "Telegraph" then
				-- Aim at the nearest solid tile in the target's direction; the telegraph glow shows it.
				local best, bestDist = nil, math.huge
				for _, tile in solidTiles(state) do
					local d = (tile.Position - target.Position).Magnitude
					local hx, hz = horizontal(runtime.Hub, tile.Position)
					if d < bestDist and not EnemyLogic.InRange(hx, hz, runtime.HubRadius) then
						best, bestDist = tile, d
					end
				end
				enemy.Target = if best then standAt(best, enemy.Id) else nil
			elseif changed == "Act" and enemy.Target then
				PartUtil.MoveTo(part, enemy.Target)
				-- Landing shockwave: only this frame counts.
				strikes = function(at)
					return touches(enemy.Id, part.Position, at, 0)
				end
			end
		elseif enemy.Id == "Blinker" then
			local machine = enemy.Machine :: EnemyLogic.Machine
			local target = nearest(pos)
			local dx, dz = horizontal(pos, target.Position)
			local changed = EnemyLogic.Update(machine, dt, EnemyLogic.InRange(dx, dz, 45))
			if changed == "Telegraph" then
				-- Warning cue: glow where it will arrive, a little in front of where the player is heading.
				local ahead = target.CFrame.LookVector * def.Lead
				local x, z = outsideHub(runtime, target.Position.X + ahead.X, target.Position.Z + ahead.Z)
				enemy.Target = Vector3.new(x, pos.Y, z)
				PartUtil.MoveTo(part, enemy.Target)
			elseif changed == "Act" then
				strikes = function(at)
					return touches(enemy.Id, part.Position, at, 0)
				end
			end
		elseif enemy.Id == "Sentry" then
			local machine = enemy.Machine :: EnemyLogic.Machine
			local target = nearest(pos)
			local dx, dz = horizontal(pos, target.Position)
			local inRange = EnemyLogic.InRange(dx, dz, def.Range)
			-- Plots have no walls yet, so "line of sight" is just range; real cover comes with vertical plots.
			local changed = EnemyLogic.Update(machine, dt, inRange)
			if changed == "Act" then
				local aim = (target.Position - pos)
				if aim.Magnitude > 0.1 then
					local bolt = Instance.new("Part")
					bolt.Name = "SentryBolt"
					bolt.Shape = Enum.PartType.Ball
					bolt.Size = Vector3.new(1.5, 1.5, 1.5)
					bolt.Anchored = true
					bolt.CanCollide = false
					bolt.CanTouch = false
					bolt.Color = VisualStyle.Palette.SignalRed
					bolt.Material = VisualStyle.Materials.Emissive
					bolt.Position = pos
					bolt.Parent = state.Model
					table.insert(enemy.Bolts :: any, { Part = bolt, Dir = aim.Unit, Left = def.Range / def.BoltSpeed })
				end
			end
			-- Bolts fly straight and slowly; a bolt that reaches a player counts as this enemy's hit.
			local bolts = enemy.Bolts :: any
			for i = #bolts, 1, -1 do
				local bolt = bolts[i]
				bolt.Left -= dt
				bolt.Part.Position += bolt.Dir * def.BoltSpeed * speedMult * dt
				local struck: BasePart? = nil
				for _, root in roots do
					if (root.Position - bolt.Part.Position).Magnitude < 3.5 then
						struck = root
					end
				end
				if struck and enemy.Cooling <= 0 and hitHandler then
					enemy.Cooling = Config.Contact.EnemyCooldown
					local away = Vector3.new(bolt.Dir.X, 0, bolt.Dir.Z)
					for member, root in roots do
						if root == struck then
							hitHandler(state, enemy.Id, away, member)
						end
					end
				end
				if bolt.Left <= 0 or struck then
					bolt.Part:Destroy()
					table.remove(bolts, i)
				end
			end
		elseif enemy.Id == "Hollow" then
			-- Drifts toward the nearest player; tiles under its reach rot and fall after a short delay.
			local target = nearest(pos)
			local x, z = EnemyLogic.WispStep(pos.X, pos.Z, target.Position.X, target.Position.Z, def.Speed, dt)
			x, z = outsideHub(runtime, x, z)
			PartUtil.MoveTo(part, Vector3.new(x, pos.Y, z))
			local rot = enemy.Rot :: { [Part]: number }
			for _, tile in solidTiles(state) do
				local tx, tz = horizontal(part.Position, tile.Position)
				if EnemyLogic.InRange(tx, tz, def.Radius) and not tile:GetAttribute("Protected") then
					rot[tile] = (rot[tile] or 0) + dt
					-- Rot is slow, so the warning starts once it is part-way through: the tile flashes for the rest.
					if rot[tile] >= def.RotDelay * Config.TileWarning.HollowFraction then
						TileCrumble.Warn(tile, def.RotDelay - rot[tile])
					end
					if rot[tile] >= def.RotDelay then
						rot[tile] = nil
						TileCrumble.Drop(tile)
					end
				end
			end
		end

		if enemy.Machine then
			setState(part, enemy.Machine.State) -- the client glows and plays the cue off this
		end
		ContactMath.Record(enemy.Trail, now, part.Position.X, part.Position.Y, part.Position.Z)
		if ContactMath.TouchHurts(enemy.Id, part:GetAttribute("State")) then
			enemy.HurtsUntil = now + Config.Contact.LagWindow
		end

		if enemy.Cooling <= 0 and hitHandler then
			for member, root in roots do
				if strikes(root.Position) then
					enemy.Cooling = Config.Contact.EnemyCooldown
					local away = Vector3.new(root.Position.X - part.Position.X, 0, root.Position.Z - part.Position.Z)
					hitHandler(state, enemy.Id, if away.Magnitude > 0.1 then away.Unit else Vector3.xAxis, member)
					break
				end
			end
		end
	end
end

-- A touch the client reported the moment it saw it (EnemyContact remote, wired by PlotService). It only ever hurts the
-- reporter, and still has to hold up: the enemy is on the player's plot, its touch hurt within the last LagWindow and it
-- is not cooling down, and somewhere along the player's recent path it was within reach of somewhere along the enemy's.
function EnemyService.Contact(state, player: Player, part: Instance, trail: ContactMath.Trail)
	local runtime = active[state]
	local root = rootOf(player)
	local now = os.clock()
	if not runtime or runtime.Generation ~= state.GenerationId or not root or not hitHandler or now < runtime.AwakeAt then
		return
	end
	for _, enemy in runtime.Enemies do
		if enemy.Part == part and part.Parent and enemy.Cooling <= 0 and now <= enemy.HurtsUntil then
			local path = table.clone(trail)
			table.insert(path, { now, root.Position.X, root.Position.Y, root.Position.Z })
			for _, seen in enemy.Trail do
				local from = Vector3.new(seen[2], seen[3], seen[4])
				for _, at in path do
					if touches(enemy.Id, from, Vector3.new(at[2], at[3], at[4]), Config.Contact.EnemyLagSlack) then
						enemy.Cooling = Config.Contact.EnemyCooldown
						local away = Vector3.new(root.Position.X - from.X, 0, root.Position.Z - from.Z)
						hitHandler(state, enemy.Id, if away.Magnitude > 0.1 then away.Unit else Vector3.xAxis, player)
						return
					end
				end
			end
			return
		end
	end
end

local started = false

function EnemyService.Start(getStates: () -> { [Player]: any })
	if started then
		return
	end
	started = true
	task.spawn(function()
		while true do
			task.wait(TICK)
			for _, state in getStates() do
				local runtime = active[state]
				if runtime and runtime.Generation == state.GenerationId then
					step(state, runtime, TICK)
				end
			end
		end
	end)
end

return EnemyService
