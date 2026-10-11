-- ParkourMath: the rules of the parkour moves (docs/REWORK.md, "Moves"), with no Roblox dependencies so they are tested.
-- MovementController measures the world (wall hits, ledge heights, time to touchdown) and asks this module what happens:
-- whether a wall blocks, is run along, vaulted or mantled; what a wall run does to your velocity; and how you land.
-- Vectors are flat (x, z) pairs; a wall normal points out of the wall, toward you. Numbers in Config.Parkour.

local Config = require(script.Parent.Config)

local ParkourMath = {}

local cfg = Config.Parkour

local function length(x: number, z: number): number
	return math.sqrt(x * x + z * z)
end

-- Removes the part of (vx, vz) that goes into a wall with normal (nx, nz): you slide along it instead of stopping dead.
function ParkourMath.SlideAlong(vx: number, vz: number, nx: number, nz: number): (number, number)
	local into = vx * nx + vz * nz
	if into >= 0 then
		return vx, vz
	end
	return vx - nx * into, vz - nz * into
end

-- Root height through a vault at `t` (0..1 of its length): it climbs to `peakY` by `tUp` (the body reaching the
-- obstacle's near edge), stays at the peak while over the obstacle, and comes down to `toY` from `tDown` (past its far
-- edge), easing in and out, so the body never dips into the obstacle the way a single arc through both ends did.
function ParkourMath.VaultY(t: number, fromY: number, peakY: number, toY: number, tUp: number, tDown: number): number
	local function ease(x: number): number
		return x * x * (3 - 2 * x)
	end
	if t < tUp then
		return fromY + (peakY - fromY) * ease(t / tUp)
	elseif t <= tDown then
		return peakY
	end
	return peakY + (toY - peakY) * ease((t - tDown) / math.max(1 - tDown, 1e-3))
end

-- (vx, vz) with `amount` studs/s added along its heading (a clean roll or vault pays out speed).
function ParkourMath.Boost(vx: number, vz: number, amount: number): (number, number)
	local speed = math.sqrt(vx * vx + vz * vz)
	if speed < 1e-3 then
		return vx, vz
	end
	local boosted = speed + amount
	return vx / speed * boosted, vz / speed * boosted
end

-- What an obstacle in front of you is, from its top's height above your feet (math.huge for a wall you can't see the
-- top of): "Step", "Vault", "Mantle" or "Wall". Anything waist-high taken at speed is a vault: over it when it is
-- thin, onto it when it is a deep platform (ParkourController measures the depth and decides where to land).
function ParkourMath.Classify(topAboveFeet: number, speed: number): string
	if topAboveFeet <= cfg.StepHeight then
		return "Step"
	elseif topAboveFeet <= cfg.Vault.MaxHeight and speed >= cfg.Vault.MinSpeed then
		return "Vault"
	elseif topAboveFeet <= cfg.Mantle.MaxHeight then
		return "Mantle"
	end
	return "Wall"
end

-- True when a wall with normal (nx, nz) beside you can be run along: airborne, fast enough, heading roughly along it.
function ParkourMath.CanWallRun(grounded: boolean, vx: number, vz: number, nx: number, nz: number): boolean
	local speed = length(vx, vz)
	if grounded or speed < cfg.WallRun.MinSpeed then
		return false
	end
	local into = math.abs(vx * nx + vz * nz) / speed -- sine of the angle between heading and wall
	return into <= math.sin(math.rad(cfg.WallRun.MaxAngle))
end

-- Velocity while running a wall: turned to run along it, keeping the speed you had.
function ParkourMath.WallRunVelocity(vx: number, vz: number, nx: number, nz: number): (number, number)
	local speed = length(vx, vz)
	local into = vx * nx + vz * nz
	local tx, tz = vx - nx * into, vz - nz * into
	local along = length(tx, tz)
	if along < 1e-6 then
		return 0, 0
	end
	return tx / along * speed, tz / along * speed
end

-- Vertical speed after dt on the wall: reduced gravity, capped sink.
function ParkourMath.WallRunVY(vy: number, gravity: number, dt: number): number
	return math.max(cfg.WallRun.SinkCap, vy - gravity * cfg.WallRun.Gravity * dt)
end

-- Jumping off a wall: keep the run's speed along it, push out from it, and jump up. Returns (vx, vz, vy).
function ParkourMath.WallJump(vx: number, vz: number, nx: number, nz: number): (number, number, number)
	local ax, az = ParkourMath.WallRunVelocity(vx, vz, nx, nz)
	return ax + nx * cfg.WallRun.JumpOut, az + nz * cfg.WallRun.JumpOut, cfg.WallRun.JumpUp
end

-- True when running into a wall with normal (nx, nz) should run you up it: fast enough and heading nearly straight in.
function ParkourMath.CanWallClimb(vx: number, vz: number, nx: number, nz: number): boolean
	local speed = length(vx, vz)
	if speed < cfg.WallClimb.MinSpeed then
		return false
	end
	local into = -(vx * nx + vz * nz) / speed -- cosine of the angle between heading and straight into the wall
	return into >= math.cos(math.rad(cfg.WallClimb.MaxAngle))
end

-- Kicking off a wall you are climbing: out along its normal and up. Returns (vx, vz, vy).
function ParkourMath.WallFlip(nx: number, nz: number): (number, number, number)
	return nx * cfg.WallFlip.Out, nz * cfg.WallFlip.Out, cfg.WallFlip.Up
end

-- How a touchdown goes: "Roll" (slide pressed in the window before a hard landing), "Stumble" (a hard landing without
-- one) or "Land". `sinceRollPress` is seconds since the slide key was pressed (math.huge if never).
function ParkourMath.Landing(fallSpeed: number, sinceRollPress: number): string
	if fallSpeed < cfg.Roll.MinFall then
		return "Land"
	elseif sinceRollPress <= cfg.Roll.Window then
		return "Roll"
	end
	return "Stumble"
end

return ParkourMath
