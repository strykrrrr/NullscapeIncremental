-- ClipMath: which character clip shows for a pose state, how fast it plays and how quickly it fades in. Pure (no
-- instances): PoseController asks every frame and hands the answer to ClipPlayer. Every state has a clip; moves
-- without one of their own yet borrow the nearest (mantle: vault, wall climb: run, stumble: land, dead: fall).
-- Numbers in Config.Clips.
-- Must not touch instances or know about tracks: a clip's length is applied by ClipPlayer (Seconds -> playback rate).

local Config = require(script.Parent.Config)
local PoseMath = require(script.Parent.PoseMath)

local ClipMath = {}

export type Choice = {
	Name: string, -- key in Config.Clips.Ids
	Rate: number?, -- playback speed; or...
	Seconds: number?, -- ...play the whole clip over this many seconds
	Fade: number, -- crossfade in, seconds
}

local cfg = Config.Clips

-- Walk or run, played faster the faster you move so the stride keeps up (within MinRate..MaxRate).
local function locomotion(speed: number): Choice
	local name = if speed < cfg.WalkRunSpeed then "Walk" else "Run"
	local reference = if name == "Walk" then cfg.WalkRateSpeed else cfg.RunRateSpeed
	return { Name = name, Rate = math.clamp(speed / reference, cfg.MinRate, cfg.MaxRate), Fade = cfg.FadeSeconds }
end

function ClipMath.Choose(state: string, input: PoseMath.Input): Choice
	if state == "Idle" then
		return { Name = "Idle", Rate = 1, Fade = cfg.FadeSeconds }
	elseif state == "Move" then
		return locomotion(input.Speed)
	elseif state == "Air" then
		-- Rising: the takeoff (it ends on Fall's first pose); coming down, or walking off an edge: the fall loop.
		if input.VY > 0 then
			return { Name = "Jump", Seconds = cfg.JumpSeconds, Fade = cfg.ImpactFadeSeconds }
		end
		return { Name = "Fall", Rate = 1, Fade = cfg.FadeSeconds }
	elseif state == "Skydive" then
		return { Name = "Skydive", Rate = 1, Fade = Config.Pose.SkydiveRampSeconds }
	elseif state == "Land" then
		if input.Speed >= cfg.WalkRunSpeed then
			return locomotion(input.Speed) -- landing on the run: keep running, the crouch is for standing landings
		end
		local seconds = PoseMath.LandSeconds(input.LandStrength or 0)
		return { Name = "Land", Seconds = seconds, Fade = cfg.ImpactFadeSeconds }
	elseif state == "Roll" then
		return { Name = "Roll", Seconds = Config.Parkour.Roll.Seconds, Fade = cfg.ImpactFadeSeconds }
	elseif state == "Slide" then
		-- Entry (drop into the slide) for its first moments, then the held slide.
		if (input.SlideTime or 0) < cfg.SlideInSeconds then
			return { Name = "SlideIn", Seconds = cfg.SlideInSeconds, Fade = cfg.ImpactFadeSeconds }
		end
		return { Name = "Slide", Rate = 1, Fade = cfg.ImpactFadeSeconds }
	elseif state == "SlideExit" then
		-- Recovery: plant a foot, hips up, back into a sprint-ready stance over the settle window.
		return { Name = "SlideOut", Seconds = Config.Pose.SlideExitSettleSeconds, Fade = cfg.ImpactFadeSeconds }
	elseif state == "Skid" then
		return { Name = "Skid", Rate = 1, Fade = cfg.ImpactFadeSeconds }
	elseif state == "WallRun" then
		local name = if (input.WallSide or 1) >= 0 then "WallRunR" else "WallRunL"
		return { Name = name, Rate = 1, Fade = cfg.ImpactFadeSeconds }
	elseif state == "WallFlip" then
		return { Name = "WallFlip", Seconds = Config.Parkour.WallFlip.Seconds, Fade = cfg.ImpactFadeSeconds }
	elseif state == "Vault" then
		local seconds = if (input.MoveLength or 0) > 0 then input.MoveLength :: number else Config.Parkour.Vault.Seconds
		return { Name = "Vault", Seconds = seconds, Fade = cfg.ImpactFadeSeconds }
	elseif state == "Mantle" then
		return { Name = "Vault", Seconds = Config.Parkour.Mantle.Seconds, Fade = cfg.ImpactFadeSeconds }
	elseif state == "WallClimb" then
		return { Name = "Run", Rate = cfg.WallClimbRate, Fade = cfg.ImpactFadeSeconds }
	elseif state == "Stumble" then
		return { Name = "Land", Seconds = Config.Parkour.Stumble.Seconds, Fade = cfg.ImpactFadeSeconds }
	elseif state == "Dead" then
		return { Name = "Fall", Rate = 1, Fade = cfg.FadeSeconds }
	end
	return locomotion(input.Speed)
end

return ClipMath
