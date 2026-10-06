-- CameraFeelMath: how far the camera tilts and blurs this frame: a slow idle wobble that fades out as you move, a roll
-- into sideways motion plus a light speed bob, and blur that ramps in at high speed. Angles in radians. Pure: it never
-- touches the camera. Called by CameraFeelController and the tests.

local CameraFeelMath = {}

export type Settings = {
	IdleDeg: number,
	IdleFreq: number,
	IdleFadeSpeed: number,
	RollDeg: number,
	RollSpeed: number,
	BobDeg: number,
	BobFreq: number,
	SwayFullSpeed: number,
	Smoothing: number,
	BlurStartSpeed: number,
	BlurFullSpeed: number,
	BlurMax: number,
}
export type State = { Pitch: number, Roll: number, Blur: number }

function CameraFeelMath.NewState(): State
	return { Pitch = 0, Roll = 0, Blur = 0 }
end

-- Frame-rate independent ease of `current` toward `target`.
function CameraFeelMath.Approach(current: number, target: number, rate: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-rate * dt))
end

-- The targets for time `t`, planar `speed` and `lateral` speed (signed, + = moving to the camera's right).
function CameraFeelMath.Targets(t: number, speed: number, lateral: number, s: Settings): (number, number, number)
	local idle = 1 - math.clamp(speed / s.IdleFadeSpeed, 0, 1)
	local moving = math.clamp(speed / s.SwayFullSpeed, 0, 1)
	local idleRad, bobRad, rollRad = math.rad(s.IdleDeg), math.rad(s.BobDeg), math.rad(s.RollDeg)
	local pitch = math.sin(t * s.IdleFreq) * idleRad * idle + math.sin(t * s.BobFreq) * bobRad * moving
	local roll = math.sin(t * s.IdleFreq * 0.7 + 1.3) * idleRad * idle - math.clamp(lateral / s.RollSpeed, -1, 1) * rollRad
	local span = math.max(1e-6, s.BlurFullSpeed - s.BlurStartSpeed)
	local blur = math.clamp((speed - s.BlurStartSpeed) / span, 0, 1) * s.BlurMax
	return pitch, roll, blur
end

-- Advances `state` one frame toward the targets.
function CameraFeelMath.Step(state: State, t: number, dt: number, speed: number, lateral: number, s: Settings)
	local pitch, roll, blur = CameraFeelMath.Targets(t, speed, lateral, s)
	state.Pitch = CameraFeelMath.Approach(state.Pitch, pitch, s.Smoothing, dt)
	state.Roll = CameraFeelMath.Approach(state.Roll, roll, s.Smoothing, dt)
	state.Blur = CameraFeelMath.Approach(state.Blur, blur, s.Smoothing, dt)
end

return CameraFeelMath
