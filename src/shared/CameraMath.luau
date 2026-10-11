-- CameraMath: the pure maths behind camera feel (no Instances). A damped spring for camera kicks (a landing dips the view,
-- then it springs back) and the trauma curve for shake. Called by CameraController and tests.

local CameraMath = {}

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
