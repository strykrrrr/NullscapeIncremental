-- CharacterController: this game's own character physics, with no Roblox dependencies so it can be tested.
--
-- Roblox's Humanoid walking is not used at all. The client owns a small kinematic body: horizontal velocity comes from
-- MovementMath (snappy ground, Surge, Slide), and this module does everything vertical: gravity, jumping (with a short
-- coyote window and optional extra jumps), landing and walking off edges. Ground height is looked up through a
-- callback, so the same code runs against real raycasts in the game and fake floors in tests.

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
}

export type Params = {
	Gravity: number, -- studs/s^2, positive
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
	return {
		Gravity = gravity or 196.2,
		JumpSpeed = 54,
		Stand = 3,
		Coyote = 0.12,
		ExtraJumps = 0,
		MaxFall = 260,
		GlideCap = nil,
		SnapDown = 1.2,
	}
end

function CharacterController.new(x: number, y: number, z: number): State
	return { X = x, Y = y, Z = z, VX = 0, VY = 0, VZ = 0, Grounded = false, Coyote = 0, JumpsLeft = 0 }
end

-- Adds upward speed right now (bounce pads, grapples). Leaves the ground.
function CharacterController.Launch(state: State, upSpeed: number)
	state.VY = upSpeed
	state.Grounded = false
	state.Coyote = 0
end

-- One step. (vx, vz) is the horizontal velocity decided by MovementMath. `jump` is true on the frame a jump is requested.
-- Returns (landed, jumped) for effects and sounds.
function CharacterController.Step(
	s: State,
	vx: number,
	vz: number,
	dt: number,
	p: Params,
	jump: boolean,
	ground: GroundFn
): (boolean, boolean)
	s.VX, s.VZ = vx, vz
	local jumped = false

	if jump then
		if s.Grounded or s.Coyote > 0 then
			s.VY = p.JumpSpeed
			s.Grounded = false
			s.Coyote = 0
			s.JumpsLeft = p.ExtraJumps
			jumped = true
		elseif s.JumpsLeft > 0 then
			s.VY = p.JumpSpeed * 0.9
			s.JumpsLeft -= 1
			jumped = true
		end
	end

	if not s.Grounded then
		s.VY = math.max(-p.MaxFall, s.VY - p.Gravity * dt)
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
