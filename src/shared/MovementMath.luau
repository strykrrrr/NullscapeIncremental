-- MovementMath: the momentum-based movement step, with no Roblox dependencies so it can be tested.
-- Velocity is a horizontal (x, z) pair. The client runs this every frame and applies the result to a
-- LinearVelocity in Plane mode; the server never trusts it (it samples positions instead).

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
function MovementMath.ParamsFor(tileType: string?, stance: string?, grounded: boolean, speedMult: number?): Params
	local m = Config.Movement
	local st = Config.Stances[stance or "Balanced"] or Config.Stances.Balanced
	local friction = m.Friction * m.FrictionScale * st.Friction
	local maxSpeed = m.MaxSpeed * (speedMult or 1)
	if tileType == "Ice" then
		friction *= m.IceFriction
		maxSpeed *= m.IceSpeed
	end
	return {
		MaxSpeed = maxSpeed,
		Accel = m.Accel,
		Friction = friction,
		TurnPenalty = m.TurnPenalty * st.Turn,
		AirControl = m.AirControl,
		Grounded = grounded,
	}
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
