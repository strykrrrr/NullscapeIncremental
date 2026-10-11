-- PoseMath: which pose state the character is in (idle, moving, air, skydive, land, slide, skid, a parkour move...),
-- from how it is moving. Pure (no instances), unit-tested. PoseController asks it every frame and ClipMath turns the
-- state into a character clip; there are no procedural poses any more (every state plays a clip made in Blender).
-- Numbers in Config.Pose.

local Config = require(script.Parent.Config)

local PoseMath = {}

export type Input = {
	Speed: number, -- horizontal studs/s
	Top: number, -- this player's normal top speed
	Grounded: boolean,
	VY: number, -- vertical speed
	Sliding: boolean,
	SlideTime: number?, -- seconds since the slide began (set while Sliding)
	SlideExit: number?, -- seconds since a slide ended (set for the recovery window after it)
	Dead: boolean,
	AirTime: number?, -- seconds since leaving the ground (set while airborne)
	LandTime: number?, -- seconds since touching down (set for the landing window)
	LandStrength: number?, -- 0..1: how hard that landing was
	Move: string?, -- parkour move in progress ("None", "WallRun", "WallClimb", "WallFlip", "Vault", "Mantle", "Roll", "Stumble")
	MoveTime: number?, -- seconds since it began
	MoveLength: number?, -- seconds it lasts, for moves sized to the world (a vault); 0 or nil otherwise
	WallSide: number?, -- 1: the wall is on the right, -1: on the left
	Skidding: boolean?, -- braking to a stop from a sprint
}

local cfg = Config.Pose

-- 0..1: how hard a landing was, from the downward speed just before touching down.
function PoseMath.LandStrength(fallSpeed: number): number
	return math.clamp((fallSpeed - cfg.LandMinSpeed) / (cfg.LandFullSpeed - cfg.LandMinSpeed), 0, 1)
end

-- How long a landing of this strength stays in the landing state: LandSeconds for a light one, up to LandHardSeconds.
function PoseMath.LandSeconds(strength: number): number
	return cfg.LandSeconds + (cfg.LandHardSeconds - cfg.LandSeconds) * math.clamp(strength, 0, 1)
end

-- Which pose state this input is in.
function PoseMath.State(input: Input): string
	local move = input.Move or "None"
	local landing = input.LandTime ~= nil and (input.LandStrength or 0) > 0
	if input.Dead then
		return "Dead"
	elseif move ~= "None" then
		return move
	elseif input.Sliding then
		return "Slide"
	elseif input.Skidding and input.Grounded then
		return "Skid"
	elseif not input.Grounded then
		local falling = input.VY < -cfg.SkydiveMinFall and (input.AirTime or 0) >= cfg.SkydiveAfter
		return if falling then "Skydive" else "Air"
	elseif landing and (input.LandTime :: number) < PoseMath.LandSeconds(input.LandStrength or 0) then
		return "Land"
	elseif input.SlideExit ~= nil and input.SlideExit < cfg.SlideExitSettleSeconds then
		return "SlideExit"
	elseif input.Speed < 1.5 then
		return "Idle"
	end
	return "Move"
end

return PoseMath
