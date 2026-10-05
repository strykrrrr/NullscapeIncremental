-- EnemyService: spawns and runs plot hazards. Enemies are server-side parts driven by the small state
-- machines in EnemyLogic; hits are decided by server distance checks every 0.1 s (no Touched exploits).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local CurseMath = require(Shared.CurseMath)
local EnemyLogic = require(Shared.EnemyLogic)
local VisualStyle = require(Shared.VisualStyle)
local DataService = require(script.Parent.DataService)
local TileCrumble = require(script.Parent.TileCrumble)

local EnemyService = {}

local TICK = 0.1
local TILE_TOP = 1 -- tiles are 2 studs thick, centred on their CFrame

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
}

local active: { [any]: { Enemies: { Enemy }, Generation: number } } = {} -- keyed by plot state
local hitHandler: ((any, string, Vector3, Player) -> ())? = nil

-- PlotService registers how a hit is applied (shield, combo, respawn, knockback).
function EnemyService.SetHitHandler(handler: (any, string, Vector3, Player) -> ())
	hitHandler = handler
end

local function newPart(state, id: string, position: Vector3): Part
	local def = Config.Enemies[id]
	local part = Instance.new("Part")
	part.Name = id
	part.Shape = if id == "Mine" then Enum.PartType.Cylinder else Enum.PartType.Ball
	part.Size = if id == "Mine" then Vector3.new(1, 4, 4) else Vector3.new(4, 4, 4)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.Color = VisualStyle.Palette[def.Color] or VisualStyle.Palette.SignalRed
	part.Material = VisualStyle.Materials.Emissive
	part.Position = position
	part.Parent = state.Model
	return part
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
	local pos = tile.Position + Vector3.new(0, TILE_TOP + 2, 0)
	local enemy: Enemy = { Id = id, Part = newPart(state, id, pos), Born = os.clock(), Cooling = 0 }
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

-- Called by PlotService right after a plot is (re)built for a new round.
function EnemyService.OnRoundStart(state)
	local profile = DataService.GetProfile(state.Player)
	if not profile or state.Round.Phase == "Warden" then
		return -- the Warden is the only hazard in a boss round
	end
	local data = profile.Data
	local list: { Enemy } = {}
	active[state] = { Enemies = list, Generation = state.GenerationId }

	local tiles = solidTiles(state)
	local spawnTile = state.TileParts[state.Plot.Hub.Key]
	local function randomTile(): Part?
		for _ = 1, 20 do
			local t = tiles[math.random(#tiles)]
			-- Keep the spawn and beacon tiles free so a round never starts with a hit.
			if t ~= spawnTile and not t:GetAttribute("Protected") then
				return t
			end
		end
		return nil
	end

	local types = data.Enemies.Active
	if #types > 0 then
		local count = EnemyLogic.Count(state.Round.Depth, 0, CurseMath.EnemyCountMult(data.Curses.Active))
		for i = 1, count do
			local tile = randomTile()
			if tile then
				spawnEnemy(state, list, types[(i - 1) % #types + 1], tile)
			end
		end
	end

	-- Minefield: mines on 20% of tiles, whether or not Mine is an active enemy type.
	local share = CurseMath.MineShare(data.Curses.Active)
	if share > 0 then
		for _, tile in tiles do
			if not tile:GetAttribute("Protected") and math.random() < share then
				spawnEnemy(state, list, "Mine", tile)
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
	local tiles = solidTiles(state)
	if #tiles == 0 then
		return
	end
	local id = if #types > 0 then types[math.random(#types)] else "Mine"
	spawnEnemy(state, runtime.Enemies, id, tiles[math.random(#tiles)])
end

function EnemyService.OnRoundEnd(state)
	active[state] = nil
end

local function horizontal(a: Vector3, b: Vector3): (number, number)
	return b.X - a.X, b.Z - a.Z
end

local function rootOf(player: Player): BasePart?
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function step(state, runtime, dt: number)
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
		enemy.Cooling = math.max(0, enemy.Cooling - dt)
		local pos = part.Position
		-- `strikes(root)` says whether this enemy currently hits a given player; set per type below.
		local strikes: (BasePart) -> boolean = function()
			return false
		end

		if enemy.Id == "Wisp" then
			local target = nearest(pos)
			local x, z = EnemyLogic.WispStep(pos.X, pos.Z, target.Position.X, target.Position.Z, def.Speed * speedMult, dt)
			part.Position = Vector3.new(x, pos.Y, z)
			strikes = function(root)
				local dx, dz = horizontal(part.Position, root.Position)
				return EnemyLogic.InRange(dx, dz, def.Radius) and math.abs(root.Position.Y - pos.Y) < 6
			end
		elseif enemy.Id == "Mine" then
			local armed = EnemyLogic.MineArmed(now - enemy.Born)
			part.Transparency = if armed then 0 else 0.6
			strikes = function(root)
				local dx, dz = horizontal(pos, root.Position)
				return armed and EnemyLogic.InRange(dx, dz, def.Radius) and math.abs(root.Position.Y - pos.Y) < 6
			end
		elseif enemy.Id == "Echo" then
			-- Echo retraces the host's path (or the nearest member's) a few seconds behind.
			local followed = roots[state.Player] or anyRoot
			local rec = enemy.Recorder :: EnemyLogic.Recorder
			EnemyLogic.Record(rec, now, followed.Position.X, followed.Position.Z)
			local x, z = EnemyLogic.Replay(rec, now)
			if x and z then
				part.Position = Vector3.new(x, pos.Y, z)
				strikes = function(root)
					local dx, dz = horizontal(part.Position, root.Position)
					return EnemyLogic.InRange(dx, dz, def.Radius)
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
					if d < bestDist then
						best, bestDist = tile, d
					end
				end
				enemy.Target = if best then best.Position + Vector3.new(0, TILE_TOP + 2, 0) else nil
				part.Transparency = 0.4
			elseif changed == "Act" and enemy.Target then
				part.Position = enemy.Target
				part.Transparency = 0
				-- Landing shockwave: only this frame counts.
				strikes = function(root)
					local sx, sz = horizontal(part.Position, root.Position)
					return EnemyLogic.InRange(sx, sz, def.Radius)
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
				enemy.Target = Vector3.new(target.Position.X + ahead.X, pos.Y, target.Position.Z + ahead.Z)
				part.Transparency = 0.5
				part.Position = enemy.Target
			elseif changed == "Act" then
				part.Transparency = 0
				strikes = function(root)
					local sx, sz = horizontal(part.Position, root.Position)
					return EnemyLogic.InRange(sx, sz, def.Radius)
				end
			end
		elseif enemy.Id == "Sentry" then
			local machine = enemy.Machine :: EnemyLogic.Machine
			local target = nearest(pos)
			local dx, dz = horizontal(pos, target.Position)
			local inRange = EnemyLogic.InRange(dx, dz, def.Range)
			-- Plots have no walls yet, so "line of sight" is just range; real cover comes with vertical plots.
			local changed = EnemyLogic.Update(machine, dt, inRange)
			if changed == "Telegraph" then
				part.Transparency = 0.4
			elseif changed == "Act" then
				part.Transparency = 0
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
					enemy.Cooling = 1.5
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
			part.Position = Vector3.new(x, pos.Y, z)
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

		if enemy.Cooling <= 0 and hitHandler then
			for member, root in roots do
				if strikes(root) then
					enemy.Cooling = 1.5
					local away = Vector3.new(root.Position.X - part.Position.X, 0, root.Position.Z - part.Position.Z)
					hitHandler(state, enemy.Id, if away.Magnitude > 0.1 then away.Unit else Vector3.xAxis, member)
					break
				end
			end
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
