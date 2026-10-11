-- ParkourController: the parkour moves inside the local character controller (docs/REWORK.md, "Moves"). It measures the
-- world with raycasts (walls ahead, walls beside you, a ledge's top and depth) and lets ParkourMath decide: walls block and
-- slide you along them, low obstacles are vaulted at speed, ledges are mantled, side walls are run along, hard landings
-- roll or stumble. It only adjusts the body MovementController owns (velocity, vertical speed, position for a mantle);
-- it never touches the server, which checks positions as before.
-- Moves: WallRun, WallClimb (run straight up a tall wall, then mantle or flip off), WallFlip, Vault, Mantle, Roll,
-- Stumble. Called by MovementController every physics step; PoseController and CameraController read the move through
-- MovementController.Snapshot (Move, MoveTime, WallSide).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CharacterController = require(Shared.CharacterController)
local Config = require(Shared.Config)
local ParkourMath = require(Shared.ParkourMath)

local ParkourController = {}

local cfg = Config.Parkour
local UP = Vector3.new(0, 1, 0)
local TIMED = { Roll = cfg.Roll.Seconds, WallFlip = cfg.WallFlip.Seconds } -- moves that end after their time

export type Ctx = {
	Character: Model,
	Params: RaycastParams,
	Move: string, -- "None", "WallRun", "WallClimb", "WallFlip", "Vault", "Mantle", "Roll" or "Stumble"
	Started: number, -- os.clock() when Move began
	WallNormal: Vector3?, -- flat, pointing out of the wall being run
	WallPart: BasePart?,
	WallSide: number, -- 1 when the wall is on your right, -1 on your left
	RegrabPart: BasePart?,
	RegrabUntil: number,
	MantleFrom: Vector3?,
	MantleTo: Vector3?,
	VaultFrom: Vector3?, -- root positions at the start and end of a vault, its highest root height, and its length
	VaultTo: Vector3?,
	VaultPeak: number,
	VaultUp: number, -- share of the vault spent climbing to the peak...
	VaultDown: number, -- ...and where the descent starts (past the far edge)
	MoveLength: number, -- seconds the current move lasts when it has a set length (vault), else 0
	SlidePressedAt: number,
}

-- What one physics step should do, returned to MovementController.
export type Result = {
	VX: number,
	VZ: number,
	UsedJump: boolean, -- the jump went into a parkour move (wall jump): do not jump normally
	Kinematic: boolean, -- the position was set here (mantle): skip the normal body step
	GravityScale: number,
	FallCap: number?, -- negative: fall no faster than this
}

function ParkourController.new(character: Model): Ctx
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true -- decoration and Sparks never count as walls
	return {
		Character = character,
		Params = params,
		Move = "None",
		Started = 0,
		WallNormal = nil,
		WallPart = nil,
		WallSide = 0,
		RegrabPart = nil,
		RegrabUntil = 0,
		MantleFrom = nil,
		MantleTo = nil,
		VaultFrom = nil,
		VaultTo = nil,
		VaultPeak = 0,
		VaultUp = 0,
		VaultDown = 1,
		MoveLength = 0,
		SlidePressedAt = -math.huge,
	}
end

function ParkourController.SlidePressed(ctx: Ctx, now: number)
	ctx.SlidePressedAt = now
end

-- True while a move owns the body (no slide may start).
function ParkourController.Busy(ctx: Ctx): boolean
	return ctx.Move ~= "None"
end

local function begin(ctx: Ctx, move: string, now: number)
	ctx.Move, ctx.Started, ctx.MoveLength = move, now, 0
end

local function solid(result: RaycastResult?): boolean
	return result ~= nil and result.Instance:GetAttribute("Solid") ~= false
end

local function flat(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1e-4 then f.Unit else Vector3.zero
end

-- ===== Probes =====

-- The lowest wall straight ahead along `dir` that the body would reach this step: (result, probe height above the feet).
local function wallAhead(ctx: Ctx, feet: Vector3, dir: Vector3, reach: number): (RaycastResult?, number)
	for _, height in cfg.ProbeHeights do
		local hit = Workspace:Raycast(feet + UP * height, dir * reach, ctx.Params)
		if solid(hit) and math.abs((hit :: RaycastResult).Normal.Y) < 0.5 then
			return hit, height
		end
	end
	return nil, 0
end

-- The top of an obstacle hit at `hit` (moving along `dir`), above the feet (math.huge: a wall).
local function measureObstacle(ctx: Ctx, feet: Vector3, dir: Vector3, hit: RaycastResult, hitHeight: number): number
	local inside = Vector3.new(hit.Position.X, 0, hit.Position.Z) + dir * 0.4
	local from = Vector3.new(inside.X, feet.Y + cfg.Mantle.MaxHeight + 0.5, inside.Z)
	local top = Workspace:Raycast(from, -UP * (cfg.Mantle.MaxHeight + 0.5), ctx.Params)
	if not solid(top) then
		return math.huge
	end
	local topAbove = (top :: RaycastResult).Position.Y - feet.Y
	if topAbove < hitHeight - 0.2 then
		return math.huge -- the probe started inside a taller wall and found the floor: it is a wall
	end
	return topAbove
end

-- How far the obstacle's top (at `topY`) runs on along `dir` past `start`, probing down every half stud.
local function topDepth(ctx: Ctx, start: Vector3, dir: Vector3, topY: number): number
	local depth = 0
	while depth < cfg.Vault.MaxDepth do
		local probe = Vector3.new(start.X, topY + 0.5, start.Z) + dir * (depth + 0.5)
		local hit = Workspace:Raycast(probe, -UP * 1, ctx.Params)
		if not solid(hit) then
			return depth
		end
		depth += 0.5
	end
	return depth
end

-- A wall beside the body that can be run along: (result, side) with side 1 = right, -1 = left.
local function wallBeside(ctx: Ctx, feet: Vector3, dir: Vector3): (RaycastResult?, number)
	local right = Vector3.new(-dir.Z, 0, dir.X)
	for _, side in { 1, -1 } do
		local hit = Workspace:Raycast(feet + UP * cfg.ProbeHeights[2], right * side * cfg.WallRun.Reach, ctx.Params)
		if solid(hit) and math.abs((hit :: RaycastResult).Normal.Y) < 0.3 then
			return hit, side
		end
	end
	return nil, 0
end

-- ===== Moves =====

local function startMantle(ctx: Ctx, state: CharacterController.State, feet: Vector3, dir: Vector3, top: number, now: number)
	ctx.MantleFrom = Vector3.new(state.X, state.Y, state.Z)
	local onto = feet + dir * (cfg.BodyRadius + 1.2)
	ctx.MantleTo = Vector3.new(onto.X, feet.Y + top + (state.Y - feet.Y), onto.Z)
	state.VY = 0
	begin(ctx, "Mantle", now)
end

local function stepMantle(ctx: Ctx, state: CharacterController.State, now: number): boolean
	local t = math.clamp((now - ctx.Started) / cfg.Mantle.Seconds, 0, 1)
	local from, to = ctx.MantleFrom :: Vector3, ctx.MantleTo :: Vector3
	-- Up first, then over: the body rises to the ledge in the first 60%, then moves onto it.
	local rise = math.clamp(t / 0.6, 0, 1)
	local over = math.clamp((t - 0.4) / 0.6, 0, 1)
	state.X = from.X + (to.X - from.X) * over
	state.Z = from.Z + (to.Z - from.Z) * over
	state.Y = from.Y + (to.Y - from.Y) * (1 - (1 - rise) * (1 - rise))
	state.VY = 0
	if t >= 1 then
		state.Grounded, state.Coyote = true, 0
		begin(ctx, "None", now)
	end
	return true
end

-- A vault carries the body over the whole obstacle along a fixed arc, from where it took off to the floor past the far
-- edge, so touching the obstacle's top never ends it early; a deep platform (its top runs on past Vault.MaxDepth) is
-- vaulted onto instead, landing on its top just past the edge. The body climbs before it reaches the near edge and
-- stays up until past the far edge (ParkourMath.VaultY), so it never passes through the obstacle. Horizontal speed is
-- kept (the landing is at least as far as full speed carries you in Vault.Seconds) and Vault.Boost added at the end.
local function startVault(
	ctx: Ctx,
	state: CharacterController.State,
	feet: Vector3,
	dir: Vector3,
	hit: RaycastResult,
	top: number,
	speed: number,
	now: number
)
	local stand = state.Y - feet.Y
	local edge = Vector3.new(hit.Position.X, feet.Y, hit.Position.Z)
	local depth = topDepth(ctx, edge, dir, feet.Y + top)
	local onto = depth >= cfg.Vault.MaxDepth
	-- Land past the obstacle, and never closer than full speed would carry you in the vault's time: a vault keeps all
	-- your speed (then adds Vault.Boost), so it is never slower than jumping over.
	local reach = math.max(speed * cfg.Vault.Seconds - (Vector3.new(state.X, feet.Y, state.Z) - edge).Magnitude, 0)
	local land = edge + dir * math.max(if onto then cfg.BodyRadius + 1 else depth + cfg.BodyRadius + 0.3, reach)
	local below = Workspace:Raycast(Vector3.new(land.X, feet.Y + top + 1, land.Z), -UP * (top + 12), ctx.Params)
	local toY = if solid(below) then (below :: RaycastResult).Position.Y + stand else state.Y
	ctx.VaultFrom = Vector3.new(state.X, state.Y, state.Z)
	ctx.VaultTo = Vector3.new(land.X, toY, land.Z)
	-- The legs tuck and one hand goes down on the top, so the root passes low over it (the Vault clip is built for this).
	ctx.VaultPeak = feet.Y + top + cfg.Vault.Clear + stand * cfg.Vault.PeakStand
	local start = Vector3.new(state.X, 0, state.Z)
	local distance = (Vector3.new(land.X, 0, land.Z) - start).Magnitude
	local toEdge = (Vector3.new(edge.X, 0, edge.Z) - start).Magnitude
	local overEnd = if onto then distance else toEdge + depth + cfg.BodyRadius -- where the body is past the far edge
	ctx.VaultUp = math.clamp((toEdge - cfg.BodyRadius) / math.max(distance, 1e-3), cfg.Vault.MinRise, 0.5)
	ctx.VaultDown = math.clamp(overEnd / math.max(distance, 1e-3), ctx.VaultUp, 1)
	begin(ctx, "Vault", now)
	ctx.MoveLength = distance / math.max(speed, cfg.Vault.MinSpeed) -- the body crosses at its own speed
	state.VY = 0
	state.Grounded, state.Coyote = false, 0
end

local function stepVault(ctx: Ctx, state: CharacterController.State, now: number): boolean
	local t = math.clamp((now - ctx.Started) / ctx.MoveLength, 0, 1)
	local from, to = ctx.VaultFrom :: Vector3, ctx.VaultTo :: Vector3
	state.X = from.X + (to.X - from.X) * t
	state.Z = from.Z + (to.Z - from.Z) * t
	state.Y = ParkourMath.VaultY(t, from.Y, math.max(ctx.VaultPeak, from.Y, to.Y), to.Y, ctx.VaultUp, ctx.VaultDown)
	state.VY = 0
	if t >= 1 then
		begin(ctx, "None", now) -- the body step takes over: grounded if there was floor, else it falls
	end
	return true
end

local function endWallRun(ctx: Ctx, now: number)
	ctx.RegrabPart, ctx.RegrabUntil = ctx.WallPart, now + cfg.WallRun.Regrab
	ctx.WallPart, ctx.WallNormal, ctx.WallSide = nil, nil, 0
	begin(ctx, "None", now)
end

local function stepWallRun(
	ctx: Ctx,
	state: CharacterController.State,
	r: Result,
	feet: Vector3,
	moving: boolean,
	jump: boolean,
	now: number
)
	local normal = ctx.WallNormal :: Vector3
	local still = Workspace:Raycast(feet + UP * cfg.ProbeHeights[2], -normal * (cfg.WallRun.Reach + 0.5), ctx.Params)
	local over = now - ctx.Started > cfg.WallRun.MaxSeconds
	if jump then
		local vx, vz, vy = ParkourMath.WallJump(r.VX, r.VZ, normal.X, normal.Z)
		r.VX, r.VZ, r.UsedJump = vx, vz, true
		state.VY = vy
		endWallRun(ctx, now)
		return
	end
	if not solid(still) or over or state.Grounded or not moving then
		endWallRun(ctx, now)
		return
	end
	r.VX, r.VZ = ParkourMath.WallRunVelocity(r.VX, r.VZ, normal.X, normal.Z)
	r.GravityScale, r.FallCap = cfg.WallRun.Gravity, cfg.WallRun.SinkCap
end

-- Running up a wall: rise for WallClimb.Seconds; a ledge in reach is mantled, a jump kicks off with a flip, and running
-- out of time drops you off it.
local function stepWallClimb(ctx: Ctx, state: CharacterController.State, r: Result, feet: Vector3, jump: boolean, now: number)
	local normal = ctx.WallNormal :: Vector3
	r.VX, r.VZ = 0, 0
	if jump then
		local vx, vz, vy = ParkourMath.WallFlip(normal.X, normal.Z)
		r.VX, r.VZ, r.UsedJump = vx, vz, true
		state.VY = vy
		ctx.RegrabPart, ctx.RegrabUntil = ctx.WallPart, now + cfg.WallClimb.Regrab
		ctx.WallNormal, ctx.WallPart = nil, nil
		begin(ctx, "WallFlip", now)
		return
	end
	local into = -normal
	local hit, height = wallAhead(ctx, feet, into, cfg.BodyRadius + 1)
	if hit then
		local top = measureObstacle(ctx, feet, into, hit :: RaycastResult, height)
		if top <= cfg.Mantle.MaxHeight then
			ctx.WallNormal, ctx.WallPart = nil, nil
			startMantle(ctx, state, feet, into, top, now)
			return
		end
	end
	if not hit or now - ctx.Started > cfg.WallClimb.Seconds then
		ctx.RegrabPart, ctx.RegrabUntil = ctx.WallPart, now + cfg.WallClimb.Regrab
		ctx.WallNormal, ctx.WallPart = nil, nil
		begin(ctx, "None", now)
		return
	end
	state.VY = cfg.WallClimb.Speed
	state.Grounded = false
	r.GravityScale = 0
end

-- A wall ahead: vault it, mantle it, climb it, or slide along it.
local function handleAhead(ctx: Ctx, state: CharacterController.State, r: Result, feet: Vector3, dt: number, jump: boolean, now: number)
	local speed = math.sqrt(r.VX * r.VX + r.VZ * r.VZ)
	local dir = flat(Vector3.new(r.VX, 0, r.VZ))
	if dir == Vector3.zero then
		return
	end
	local hit, height = wallAhead(ctx, feet, dir, cfg.BodyRadius + speed * dt + cfg.Lookahead)
	if not hit then
		return
	end
	local normal = flat((hit :: RaycastResult).Normal)
	local top = measureObstacle(ctx, feet, dir, hit :: RaycastResult, height)
	local kind = ParkourMath.Classify(top, speed)
	if kind == "Vault" and ctx.Move == "None" then
		startVault(ctx, state, feet, dir, hit :: RaycastResult, top, speed, now)
	elseif kind == "Mantle" and ctx.Move == "None" then
		startMantle(ctx, state, feet, dir, top, now)
	elseif
		kind == "Wall"
		and ctx.Move == "None"
		and (jump or not state.Grounded)
		and not (hit.Instance == ctx.RegrabPart and now < ctx.RegrabUntil)
		and ParkourMath.CanWallClimb(r.VX, r.VZ, normal.X, normal.Z)
	then
		ctx.WallNormal, ctx.WallPart = normal, hit.Instance :: BasePart
		r.UsedJump = jump
		begin(ctx, "WallClimb", now)
		stepWallClimb(ctx, state, r, feet, false, now)
	elseif kind ~= "Step" and ctx.Move ~= "Vault" then
		r.VX, r.VZ = ParkourMath.SlideAlong(r.VX, r.VZ, normal.X, normal.Z)
	end
end

-- One physics step, before the body moves. `moving`: the player is holding a direction; `jump`: a jump was asked for.
function ParkourController.Before(
	ctx: Ctx,
	state: CharacterController.State,
	vx: number,
	vz: number,
	dt: number,
	stand: number,
	moving: boolean,
	jump: boolean,
	now: number
): Result
	local r: Result = { VX = vx, VZ = vz, UsedJump = false, Kinematic = false, GravityScale = 1, FallCap = nil }
	local feet = Vector3.new(state.X, state.Y - stand, state.Z)

	if ctx.Move == "Mantle" then
		r.VX, r.VZ, r.Kinematic = vx * 0.5, vz * 0.5, stepMantle(ctx, state, now)
		return r
	elseif ctx.Move == "Vault" then
		r.Kinematic = stepVault(ctx, state, now)
		if ctx.Move == "None" then
			r.VX, r.VZ = ParkourMath.Boost(vx, vz, cfg.Vault.Boost) -- a clean vault pays out speed
		end
		return r
	elseif TIMED[ctx.Move] and now - ctx.Started > TIMED[ctx.Move] then
		begin(ctx, "None", now) -- a vault or roll has run its course
	elseif ctx.Move == "Stumble" then
		if now - ctx.Started > cfg.Stumble.Seconds then
			begin(ctx, "None", now)
		else
			r.VX, r.VZ = vx * cfg.Stumble.SpeedMult, vz * cfg.Stumble.SpeedMult
		end
	end

	if ctx.Move == "WallClimb" then
		stepWallClimb(ctx, state, r, feet, jump, now)
		if ctx.Move == "Mantle" then
			r.Kinematic = stepMantle(ctx, state, now)
		end
		return r
	elseif ctx.Move == "WallRun" then
		stepWallRun(ctx, state, r, feet, moving, jump, now)
	elseif ctx.Move == "None" and not state.Grounded and moving then
		local hit, side = wallBeside(ctx, feet, flat(Vector3.new(vx, 0, vz)))
		if hit then
			local normal = flat((hit :: RaycastResult).Normal)
			local part = (hit :: RaycastResult).Instance :: BasePart
			local regrab = part == ctx.RegrabPart and now < ctx.RegrabUntil
			if not regrab and ParkourMath.CanWallRun(false, vx, vz, normal.X, normal.Z) then
				ctx.WallNormal, ctx.WallPart, ctx.WallSide = normal, part, side
				state.VY = math.max(state.VY, cfg.WallRun.StartLift)
				begin(ctx, "WallRun", now)
				stepWallRun(ctx, state, r, feet, moving, false, now)
			end
		end
	end

	if ctx.Move ~= "WallRun" then
		handleAhead(ctx, state, r, feet, dt, jump, now)
	end
	return r
end

-- The body touched down after falling at `fallSpeed`: roll, stumble or just land. Returns the horizontal velocity to use.
function ParkourController.Landed(ctx: Ctx, fallSpeed: number, vx: number, vz: number, now: number): (number, number)
	local landing = ParkourMath.Landing(fallSpeed, now - ctx.SlidePressedAt)
	if ctx.Move == "WallRun" then
		endWallRun(ctx, now)
	end
	if landing == "Roll" then
		begin(ctx, "Roll", now)
		return ParkourMath.Boost(vx, vz, cfg.Roll.Boost)
	elseif landing == "Stumble" then
		begin(ctx, "Stumble", now)
		return vx * cfg.Stumble.SpeedMult, vz * cfg.Stumble.SpeedMult
	end
	return vx, vz
end

return ParkourController
