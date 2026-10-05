-- MovementMath: the momentum-based movement step, with no Roblox dependencies so it can be tested.
-- Velocity is a horizontal (x, z) pair. The client runs this every frame and feeds the result to
-- CharacterController (see MovementController); the server never trusts it (it samples positions instead).

local Config = require(script.Parent.Config)

local MovementMath = {}

export type Params = {
	MaxSpeed: number,
	Accel: number,
	Friction: number, -- deceleration (studs/s^2) with no input
	TurnPenalty: number,
	AirControl: number,
	Grounded: boolean,
}

local function length(x: number, z: number): number
	return math.sqrt(x * x + z * z)
end

-- Parameters for the surface under the player. `tileType` may be nil (air or unknown).
-- `surge` adds studs/s of top speed (gifts, see SurgeMath). `sliding` is kept for callers; sliding has its own mover.
function MovementMath.ParamsFor(tileType: string?, stance: string?, grounded: boolean, speedMult: number?, sliding: boolean?, surge: number?): Params
	local m = Config.Movement
	local st = Config.Stances[stance or "Balanced"] or Config.Stances.Balanced
	local friction = m.Friction * m.FrictionScale * st.Friction
	local accel = m.Accel
	local maxSpeed = m.MaxSpeed * (speedMult or 1)
	if tileType == "Ice" then
		friction *= m.IceFriction
		maxSpeed *= m.IceSpeed
	end
	maxSpeed += surge or 0
	return {
		MaxSpeed = maxSpeed,
		Accel = accel,
		Friction = friction,
		TurnPenalty = m.TurnPenalty * st.Turn,
		AirControl = m.AirControl,
		Grounded = grounded,
	}
end

-- Slide state machine. You start a slide while grounded, off cooldown, already moving at StartFraction of top speed.
-- It ends when you let go, leave the ground, or the speed decays below EndSpeed. Returns (sliding, justStarted).
function MovementMath.SlideStep(sliding: boolean, wantSlide: boolean, speed: number, grounded: boolean, ready: boolean?, top: number?): (boolean, boolean)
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
function MovementMath.Step(vx: number, vz: number, dirX: number, dirZ: number, p: Params, dt: number): (number, number)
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
	-- In the air, speed above your normal top speed is carried (slide-hops, dashes): you can steer it a little but it
	-- only fades slowly instead of snapping back.
	if not p.Grounded and speed > p.MaxSpeed then
		local nx, nz = rotateToward(vx, vz, speed, ux, uz, p.AirControl * 3 * dt)
		local keep = math.max(p.MaxSpeed, speed - 1.5 * dt)
		return nx / speed * keep, nz / speed * keep
	end
	if speed > 1e-3 then
		-- Sharp turns bleed speed: ~TurnPenalty at 90 degrees, applied once as the heading swings round.
		local cosA = (vx * ux + vz * uz) / speed
		local turn = math.clamp(1 - cosA, 0, 1)
		local k = 1 - p.TurnPenalty * turn * math.min(1, dt * 10)
		vx, vz = vx * k, vz * k
	end

	local targetX, targetZ = ux * p.MaxSpeed * math.min(1, inputMag), uz * p.MaxSpeed * math.min(1, inputMag)
	local accel = p.Accel * (if p.Grounded then 1 else p.AirControl)
	local dx, dz = targetX - vx, targetZ - vz
	local dist = length(dx, dz)
	local step = accel * dt
	if dist <= step then
		return targetX, targetZ
	end
	return vx + dx / dist * step, vz + dz / dist * step
end

return MovementMath
