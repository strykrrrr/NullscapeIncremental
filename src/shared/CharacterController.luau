-- CharacterController: this game's own character physics, with no Roblox dependencies so it can be tested.
--
-- Roblox's Humanoid walking is not used at all. The client owns a small kinematic body: horizontal velocity comes from
-- MovementMath (momentum, Surge, Slide), and this module does everything vertical: gravity (a quick rise, a hang at the
-- top while jump is held, a heavier fall), jumping (cut short when released, a short coyote window, optional extra
-- jumps), landing and walking off edges. Ground height is looked up through a callback, so the same code runs against
-- real raycasts in the game and fake floors in tests. Numbers in Config.Jump.

local Config = require(script.Parent.Config)

local CharacterController = {}

export type State = {
	X: number,
	Y: number,
	Z: number,
	VX: number,
	VY: number,
	VZ: number,
	Grounded: boolean,
	Coyote: number, -- seconds left in which a jump is still allowed after leaving the ground
	JumpsLeft: number, -- extra mid-air jumps remaining (Spring Boots)
	Rising: boolean, -- going up from a player jump (can still be cut short by letting go)
}

export type Params = {
	Gravity: number, -- studs/s^2, positive (while rising)
	FallMult: number, -- falling gravity is this much stronger
	ApexHangSpeed: number, -- below this |vertical speed| with jump held, gravity eases off...
	ApexHangMult: number, -- ...to this share
	CutMult: number, -- releasing jump while rising keeps this share of the upward speed
	JumpSpeed: number, -- studs/s upward
	Stand: number, -- how high the root sits above the ground when standing
	Coyote: number,
	ExtraJumps: number,
	MaxFall: number, -- terminal velocity, positive
	GlideCap: number?, -- negative: while set, falling is limited to this speed (Kite's glide)
	SnapDown: number, -- walk down steps up to this height without becoming airborne
}

-- Returns the surface height under (x, z) between `fromY` (start of the probe) and `toY` (end), or nil if none.
export type GroundFn = (x: number, z: number, fromY: number, toY: number) -> number?

function CharacterController.DefaultParams(gravity: number?): Params
	local j = Config.Jump
	return {
		Gravity = gravity or j.Gravity,
		FallMult = j.FallMult,
		ApexHangSpeed = j.ApexHangSpeed,
		ApexHangMult = j.ApexHangMult,
		CutMult = j.CutMult,
		JumpSpeed = j.Speed,
		Stand = 3,
		Coyote = j.Coyote,
		ExtraJumps = 0,
		MaxFall = j.MaxFall,
		GlideCap = nil,
		SnapDown = 1.2,
	}
end

function CharacterController.new(x: number, y: number, z: number): State
	return { X = x, Y = y, Z = z, VX = 0, VY = 0, VZ = 0, Grounded = false, Coyote = 0, JumpsLeft = 0, Rising = false }
end

-- Seconds in the air for a jump launched at `upSpeed` that lands on a surface `rise` studs higher (negative: lower),
-- ignoring the apex hang (so a little conservative). nil if the surface is out of reach.
function CharacterController.AirTime(rise: number, upSpeed: number?, p: Params?): number?
	local params = p or CharacterController.DefaultParams()
	local v = upSpeed or params.JumpSpeed
	local up = v / params.Gravity
	local apex = v * v / (2 * params.Gravity)
	if apex < rise then
		return nil
	end
	return up + math.sqrt(2 * (apex - rise) / (params.Gravity * params.FallMult))
end

-- How far you travel horizontally at `speed` during that jump, or -1 if the surface is out of reach.
function CharacterController.JumpReach(rise: number, speed: number, upSpeed: number?): number
	local t = CharacterController.AirTime(rise, upSpeed)
	return if t then speed * t else -1
end

-- Gravity right now: lighter at the apex while jump is held, heavier while falling.
local function gravityNow(s: State, p: Params, held: boolean): number
	if s.VY < 0 then
		return p.Gravity * p.FallMult
	elseif held and s.VY < p.ApexHangSpeed then
		return p.Gravity * p.ApexHangMult
	end
	return p.Gravity
end

-- Adds upward speed right now (bounce pads, grapples). Leaves the ground.
function CharacterController.Launch(state: State, upSpeed: number)
	state.VY = upSpeed
	state.Grounded = false
	state.Coyote = 0
	state.Rising = false -- pads and grapples can't be cut short
end

-- One step. (vx, vz) is the horizontal velocity decided by MovementMath. `jump` is true while a jump is wanted (the
-- controller keeps it true for the buffer window); `held` is whether the jump button is down (nil counts as held).
-- Returns (landed, jumped) for effects and sounds.
function CharacterController.Step(
	s: State,
	vx: number,
	vz: number,
	dt: number,
	p: Params,
	jump: boolean,
	ground: GroundFn,
	held: boolean?
): (boolean, boolean)
	local holding = held ~= false
	s.VX, s.VZ = vx, vz
	local jumped = false

	if jump then
		if s.Grounded or s.Coyote > 0 then
			s.VY = p.JumpSpeed
			s.Grounded = false
			s.Coyote = 0
			s.JumpsLeft = p.ExtraJumps
			s.Rising = true
			jumped = true
		elseif s.JumpsLeft > 0 then
			s.VY = p.JumpSpeed * 0.9
			s.JumpsLeft -= 1
			s.Rising = true
			jumped = true
		end
	end

	if not s.Grounded then
		if s.Rising and not holding and s.VY > 0 then
			s.VY *= p.CutMult -- let go early: a short hop
			s.Rising = false
		end
		if s.VY <= 0 then
			s.Rising = false
		end
		s.VY = math.max(-p.MaxFall, s.VY - gravityNow(s, p, holding) * dt)
		if p.GlideCap and s.VY < p.GlideCap then
			s.VY = p.GlideCap
		end
	end

	local nx, nz = s.X + vx * dt, s.Z + s.VZ * dt
	local ny = s.Y + (if s.Grounded then 0 else s.VY * dt)
	local landed = false

	-- Probe from just above where we were to a little below where we are going, so a fast fall cannot tunnel through.
	local feetNow = ny - p.Stand
	local top = s.Y - p.Stand + 1
	local bottom = math.min(feetNow, s.Y - p.Stand) - (if s.Grounded then p.SnapDown else 0.5)
	local surface = ground(nx, nz, top, bottom)

	-- While grounded we stay glued to the floor within SnapDown (stepping down, or crouching into a slide, which
	-- lowers `Stand`); in the air we only land once the feet actually reach the surface.
	local reach = if s.Grounded then p.SnapDown else 0.1
	if surface and s.VY <= 0.01 and feetNow <= surface + reach then
		-- Standing on (or landing on, or stepping down onto) a surface.
		ny = surface + p.Stand
		landed = not s.Grounded
		s.Grounded = true
		s.VY = 0
		s.Coyote = p.Coyote
		s.JumpsLeft = p.ExtraJumps
		s.Rising = false
	elseif s.Grounded then
		-- The floor ended under us: start falling, but allow a jump for a moment (coyote time).
		s.Grounded = false
		s.Coyote = p.Coyote
		ny = s.Y
	else
		s.Coyote = math.max(0, s.Coyote - dt)
	end

	s.X, s.Y, s.Z = nx, ny, nz
	return landed, jumped
end

return CharacterController
