-- MovementMath: the momentum-based movement step, with no Roblox dependencies so it can be tested.
-- Velocity is a horizontal (x, z) pair. The client runs this every frame and feeds the result to
-- CharacterController (see MovementController); the server never trusts it (it samples positions instead).

local Config = require(script.Parent.Config)

local MovementMath = {}

export type Params = {
	MaxSpeed: number, -- top speed right now (running speed raised by flow and Surge)
	RunSpeed: number, -- plain running speed: accelerating past it is slower (FlowAccel)
	Accel: number,
	Friction: number, -- deceleration (studs/s^2) with no input
	TurnPenalty: number,
	AirControl: number,
	Grounded: boolean,
}

local function length(x: number, z: number): number
	return math.sqrt(x * x + z * z)
end

-- Top speed for a flow meter share (0..1): running speed raised by up to FlowSpeedBonus.
function MovementMath.TopSpeed(flowShare: number, speedMult: number?): number
	local m = Config.Movement
	return m.MaxSpeed * (speedMult or 1) * (1 + m.FlowSpeedBonus * math.clamp(flowShare, 0, 1))
end

-- Not holding sprint: top speed is capped at walking speed (anything faster, from sprinting or a move, eases down
-- through the normal overspeed decay). Returns the same table, changed.
function MovementMath.Walking(p: Params, speedMult: number?): Params
	local walk = Config.Movement.WalkSpeed * (speedMult or 1)
	p.MaxSpeed = math.min(p.MaxSpeed, walk)
	p.RunSpeed = math.min(p.RunSpeed, walk)
	return p
end

-- Skid: letting go of every direction, or pressing back against your heading, while sprinting fast on the ground
-- brakes into a skid (SkidDecel) until nearly stopped; then you turn. Pressing forward or sideways, sliding or leaving
-- the ground ends it. (vx, vz): velocity; (ix, iz): input.
function MovementMath.SkidStep(
	skidding: boolean,
	vx: number,
	vz: number,
	ix: number,
	iz: number,
	grounded: boolean,
	sliding: boolean
): boolean
	local m = Config.Movement
	local speed, inputMag = length(vx, vz), length(ix, iz)
	if sliding or not grounded or speed < 1e-3 then
		return false
	end
	local against = inputMag > 0.1 and (vx * ix + vz * iz) / (speed * inputMag) < m.SkidReverse
	if inputMag > 0.1 and not against then
		return false
	end
	return if skidding then speed > m.SkidEndSpeed else speed >= m.SkidMinSpeed
end

-- Parameters for the surface under the player. `tileType` may be nil (air or unknown).
-- `surge` adds studs/s of top speed (gifts, see SurgeMath), `flowShare` (0..1) raises it with the flow meter.
-- Sliding has its own mover (SlideStep).
function MovementMath.ParamsFor(
	tileType: string?,
	stance: string?,
	grounded: boolean,
	speedMult: number?,
	surge: number?,
	flowShare: number?
): Params
	local m = Config.Movement
	local st = Config.Stances[stance or "Balanced"] or Config.Stances.Balanced
	local friction = m.Friction * m.FrictionScale * st.Friction
	local accel = m.Accel
	local runSpeed = m.MaxSpeed * (speedMult or 1)
	local maxSpeed = MovementMath.TopSpeed(flowShare or 0, speedMult)
	if tileType == "Ice" then
		friction *= m.IceFriction
		maxSpeed *= m.IceSpeed
	end
	maxSpeed += surge or 0
	return {
		MaxSpeed = maxSpeed,
		RunSpeed = runSpeed,
		Accel = accel,
		Friction = friction,
		TurnPenalty = m.TurnPenalty * st.Turn,
		AirControl = m.AirControl,
		Grounded = grounded,
	}
end

-- Slide state machine. You start a slide while grounded, off cooldown, already moving at StartFraction of top speed.
-- It ends when you let go, leave the ground, or the speed decays below EndSpeed. Returns (sliding, justStarted).
function MovementMath.SlideStep(
	sliding: boolean,
	wantSlide: boolean,
	speed: number,
	grounded: boolean,
	ready: boolean?,
	top: number?
): (boolean, boolean)
	local slide = Config.Slide
	if sliding then
		if not wantSlide or not grounded or speed < slide.EndSpeed then
			return false, false
		end
		return true, false
	end
	local needed = math.max(slide.EndSpeed + 1, slide.StartFraction * (top or Config.Movement.MaxSpeed))
	if wantSlide and grounded and ready ~= false and speed >= needed then
		return true, true
	end
	return false, false
end

local function rotateToward(vx: number, vz: number, speed: number, dirX: number, dirZ: number, maxTurn: number): (number, number, number)
	-- Turns the heading of (vx, vz) toward the direction (dirX, dirZ) by at most maxTurn radians. Returns the new
	-- velocity and the absolute angle between the old heading and the wanted one.
	local heading = math.atan2(vz, vx)
	local wanted = math.atan2(dirZ, dirX)
	local diff = (wanted - heading + math.pi) % (2 * math.pi) - math.pi
	local turn = math.clamp(diff, -maxTurn, maxTurn)
	local newHeading = heading + turn
	return math.cos(newHeading) * speed, math.sin(newHeading) * speed, math.abs(diff)
end

-- The burst when a slide begins: speed jumps to at least BoostMult x top speed (or +Boost), same heading.
function MovementMath.SlideBoost(vx: number, vz: number, top: number): (number, number)
	local speed = length(vx, vz)
	if speed < 1e-3 then
		return vx, vz
	end
	local slide = Config.Slide
	local target = math.min(slide.CapMult * top, math.max(speed + slide.Boost, slide.BoostMult * top))
	return vx / speed * target, vz / speed * target
end

-- One frame of sliding. Steering swings your heading (a carve) instead of pushing against your speed, so turning costs
-- almost nothing, but hard reversals brake you. Speed otherwise bleeds off slowly. No input: you just coast.
function MovementMath.SlideMove(vx: number, vz: number, dirX: number, dirZ: number, dt: number): (number, number)
	local speed = length(vx, vz)
	if speed < 1e-3 then
		return 0, 0
	end
	local slide = Config.Slide
	local inputMag = length(dirX, dirZ)
	local braking = 0
	if inputMag > 0.1 then
		local turned
		vx, vz, turned = rotateToward(vx, vz, speed, dirX / inputMag, dirZ / inputMag, slide.TurnRate * math.min(1, inputMag) * dt)
		if turned > 2.2 then
			braking = slide.BrakeDecay -- pushing straight back against the slide
		end
	end
	local newSpeed = math.max(0, speed - (slide.Decay + braking) * dt)
	local k = newSpeed / speed
	return vx * k, vz * k
end

-- A gift collected mid-slide gives a little speed back.
function MovementMath.SlidePickup(vx: number, vz: number, top: number): (number, number)
	local speed = length(vx, vz)
	if speed < 1e-3 then
		return vx, vz
	end
	local slide = Config.Slide
	local target = math.min(slide.CapMult * top, speed + slide.PickupBoost)
	return vx / speed * target, vz / speed * target
end

-- One frame. (dirX, dirZ) is the unit-or-shorter input direction (thumbstick magnitude scales speed).
-- Momentum rules: you reach running speed quickly, climb past it slowly (FlowAccel) as flow raises your top speed, and
-- speed above your current top (a slide, a roll, a launch) is carried and only fades slowly, on the ground or in the air.
function MovementMath.Step(vx: number, vz: number, dirX: number, dirZ: number, p: Params, dt: number): (number, number)
	local m = Config.Movement
	local inputMag = length(dirX, dirZ)
	local speed = length(vx, vz)

	if inputMag < 1e-3 then
		-- No input: friction only works on the ground.
		if not p.Grounded or speed == 0 then
			return vx, vz
		end
		local newSpeed = math.max(0, speed - p.Friction * dt)
		local k = newSpeed / speed
		return vx * k, vz * k
	end

	local ux, uz = dirX / inputMag, dirZ / inputMag
	local top = p.MaxSpeed * math.min(1, inputMag)
	if speed > top + 0.5 then
		-- Carried speed: steer it, and let it fade slowly instead of snapping back to the run.
		local turnRate = (if p.Grounded then m.OverspeedTurn else p.AirControl * 3) * dt
		local nx, nz = rotateToward(vx, vz, speed, ux, uz, turnRate)
		local keep = math.max(top, speed - (if p.Grounded then m.OverspeedDecay else m.OverspeedDecayAir) * dt)
		return nx / speed * keep, nz / speed * keep
	end
	if speed > 1e-3 then
		-- Sharp turns bleed speed: ~TurnPenalty at 90 degrees, applied once as the heading swings round.
		local cosA = (vx * ux + vz * uz) / speed
		local turn = math.clamp(1 - cosA, 0, 1)
		local k = 1 - p.TurnPenalty * turn * math.min(1, dt * 10)
		vx, vz = vx * k, vz * k
	end

	local targetX, targetZ = ux * top, uz * top
	local accel = (if speed >= (p.RunSpeed or p.MaxSpeed) - 0.5 then m.FlowAccel else p.Accel) * (if p.Grounded then 1 else p.AirControl)
	local dx, dz = targetX - vx, targetZ - vz
	local dist = length(dx, dz)
	local step = accel * dt
	if dist <= step then
		return targetX, targetZ
	end
	return vx + dx / dist * step, vz + dz / dist * step
end

-- The angle the body should face this frame: turns toward the movement heading at a limited rate (no snapping).
function MovementMath.Face(yaw: number, vx: number, vz: number, grounded: boolean, dt: number): number
	if length(vx, vz) < 2 then
		return yaw
	end
	local wanted = math.atan2(-vx, -vz)
	local diff = (wanted - yaw + math.pi) % (2 * math.pi) - math.pi
	local rate = (if grounded then Config.Movement.FaceTurnRate else Config.Movement.FaceTurnRateAir) * dt
	return yaw + math.clamp(diff, -rate, rate)
end

return MovementMath
