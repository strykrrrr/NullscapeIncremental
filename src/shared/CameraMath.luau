-- CameraMath: the pure maths behind the camera (no Instances): the framing for what the player is doing ("it shows you
-- the move", docs/REWORK.md), frame-rate independent smoothing, a damped spring for kicks (a landing dips the view, then
-- it springs back) and the trauma curve for shake. Numbers in Config.Camera. Called by CameraController and tests.

local Config = require(script.Parent.Config)

local CameraMath = {}

-- What the camera should look like right now. `ctx` is { Speed, Top, Flow, Sliding, Move, WallSide, Falling, AirTime }.
export type Framing = {
	Distance: number, -- studs behind the pivot
	Height: number, -- studs the pivot sits above the root
	Side: number, -- studs to the right of the pivot (negative: left)
	Pitch: number, -- degrees added to the player's pitch (negative looks down)
	Fov: number,
	Tilt: number, -- degrees of roll
}

function CameraMath.Framing(ctx): Framing
	local f = Config.Camera.Frame
	local speedShare = math.clamp((ctx.Speed - f.SpeedFrom) / math.max(f.SpeedTo - f.SpeedFrom, 1), 0, 1)
	local frame: Framing = {
		Distance = f.Distance + f.SpeedDistance * speedShare,
		Height = f.Height,
		Side = f.Shoulder,
		Pitch = 0,
		Fov = f.Fov + f.SpeedFov * speedShare + (if (ctx.Flow or 0) >= f.FlowStateAt then f.FlowStateFov else 0),
		Tilt = 0,
	}
	if ctx.Sliding then
		-- Low and close: the ground rushes past.
		frame.Distance += f.Slide.Distance
		frame.Height += f.Slide.Height
		frame.Fov += f.Slide.Fov
	end
	if ctx.Move == "WallRun" and ctx.WallSide and ctx.WallSide ~= 0 then
		-- Swing out away from the wall so you see the wall and the gap ahead, rolled away from it.
		frame.Side = -ctx.WallSide * f.WallRun.Side
		frame.Distance += f.WallRun.Distance
		frame.Tilt = -ctx.WallSide * f.WallRun.Tilt
	elseif ctx.Move == "WallClimb" then
		frame.Distance += f.WallClimb.Distance
		frame.Pitch += f.WallClimb.Pitch
	end
	if ctx.Falling and (ctx.AirTime or 0) >= f.Skydive.After then
		-- Skydive: rise above and look down at where you are falling.
		local t = math.clamp(((ctx.AirTime or 0) - f.Skydive.After) / f.Skydive.Ramp, 0, 1)
		frame.Height += f.Skydive.Height * t
		frame.Distance += f.Skydive.Distance * t
		frame.Pitch += f.Skydive.Pitch * t
		frame.Fov += f.Skydive.Fov * t
	end
	return frame
end

-- Moves `current` toward `target` by a share that is the same whatever the frame rate (rate: 1/s, higher is snappier).
function CameraMath.Approach(current: number, target: number, rate: number, dt: number): number
	return target + (current - target) * math.exp(-rate * dt)
end

-- The same for an angle in radians, taking the short way round.
function CameraMath.ApproachAngle(current: number, target: number, rate: number, dt: number): number
	local diff = (target - current + math.pi) % (2 * math.pi) - math.pi
	return current + diff * (1 - math.exp(-rate * dt))
end

export type Spring = { Angle: number, Velocity: number }

function CameraMath.NewSpring(): Spring
	return { Angle = 0, Velocity = 0 }
end

-- Adds an instant kick (degrees per second) to the spring.
function CameraMath.Kick(spring: Spring, velocity: number)
	spring.Velocity += velocity
end

-- Advances the spring by dt (semi-implicit Euler, stable for the frame rates Roblox runs at; dt is capped).
function CameraMath.Step(spring: Spring, dt: number, stiffness: number, damping: number, maxDt: number)
	local step = math.min(dt, maxDt)
	local accel = -stiffness * spring.Angle - damping * spring.Velocity
	spring.Velocity += accel * step
	spring.Angle += spring.Velocity * step
end

-- Shake strength from trauma: squared, so small knocks stay subtle and big ones hit hard.
function CameraMath.ShakeAmount(trauma: number): number
	local t = math.clamp(trauma, 0, 1)
	return t * t
end

-- Trauma after decay, never below `floor` (a held rumble, e.g. while the plot collapses).
function CameraMath.Decay(trauma: number, rate: number, dt: number, floor: number): number
	return math.max(floor, trauma - rate * dt)
end

-- How strong a landing is (0 to 1) from the downward speed just before touching down.
function CameraMath.LandStrength(fallSpeed: number, minSpeed: number, fullSpeed: number): number
	return math.clamp((fallSpeed - minSpeed) / (fullSpeed - minSpeed), 0, 1)
end

return CameraMath
