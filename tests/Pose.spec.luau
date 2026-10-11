local Config = require("../shared/Config")
local PoseMath = require("../shared/PoseMath")

local cfg = Config.Pose
local rad = math.rad
local EPS = 1e-9

local function input(overrides)
	local i = {
		Speed = 0,
		Top = 20,
		Phase = 0,
		BreathPhase = 0,
		Time = 0,
		Frame = 0,
		Grounded = true,
		VY = 0,
		Sliding = false,
		SlideTime = nil,
		SlideExit = nil,
		Turn = 0,
		Dead = false,
	}
	for k, v in overrides or {} do
		i[k] = v
	end
	return i
end

return function(test, expect)
	test("every state defines every joint", function()
		for _, o in
			{
				{},
				{ Speed = 20 },
				{ Speed = 5 },
				{ Sliding = true, SlideTime = 0 },
				{ Sliding = true, SlideTime = 0.1 },
				{ Sliding = true, SlideTime = 1 },
				{ SlideExit = 0.1, Speed = 10 },
				{ SlideExit = 0.4, Speed = 10 },
				{ Grounded = false, VY = 10 },
				{ Grounded = false, VY = -10 },
				{ Grounded = false, VY = -60, AirTime = 0.5 },
				{ Grounded = false, VY = -60, AirTime = 2 },
				{ Speed = 15, LandTime = 0.02, LandStrength = 1 },
				{ LandTime = 0.2, LandStrength = 0.5 },
				{ Move = "WallRun", MoveTime = 0.3, WallSide = 1 },
				{ Move = "WallRun", MoveTime = 0.3, WallSide = -1, Frame = 1 },
				{ Move = "Vault", MoveTime = 0.15 },
				{ Move = "Mantle", MoveTime = 0.1 },
				{ Move = "Mantle", MoveTime = 0.3 },
				{ Move = "Roll", MoveTime = 0.2 },
				{ Move = "Stumble", MoveTime = 0.2, Speed = 10 },
				{ Dead = true },
			}
		do
			local pose = PoseMath.Target(input(o))
			for _, joint in PoseMath.Joints do
				expect(pose[joint] and #pose[joint] == 3, "missing " .. joint)
			end
		end
	end)

	test("walk and run are one pose: torso pitch 18 degrees at a walk, 40 at top speed", function()
		local walk = PoseMath.Target(input({ Speed = cfg.WalkSpeed }))
		local run = PoseMath.Target(input({ Speed = 20 }))
		expect(math.abs(walk.Waist[1] + rad(cfg.LeanWalkDeg)) < EPS, "walk lean")
		expect(math.abs(run.Waist[1] + rad(cfg.LeanRunDeg)) < EPS, "run lean")
		local mid = PoseMath.Target(input({ Speed = (cfg.WalkSpeed + 20) / 2 }))
		expect(mid.Waist[1] < walk.Waist[1] and mid.Waist[1] > run.Waist[1], "the lean blends with speed")
		local slow = PoseMath.Target(input({ Speed = cfg.WalkSpeed / 2 }))
		expect(slow.Waist[1] > walk.Waist[1] and slow.Waist[1] < 0, "below a walk the lean fades toward standing")
	end)

	test("the head counter-pitches so the eyes stay level", function()
		for _, speed in { 3, 7, 12, 20, 30 } do
			for _, breath in { 0, 1, 2, 4 } do
				local pose = PoseMath.Target(input({ Speed = speed, BreathPhase = breath }))
				expect(math.abs(pose.Waist[1] + pose.Neck[1]) < EPS, "neck cancels the waist at speed " .. speed)
			end
		end
	end)

	test("breathing moves the torso by exactly 3 degrees either way", function()
		local base = PoseMath.Target(input({ Speed = 10, BreathPhase = 0 }))
		local up = PoseMath.Target(input({ Speed = 10, BreathPhase = math.pi / 2 }))
		local down = PoseMath.Target(input({ Speed = 10, BreathPhase = 3 * math.pi / 2 }))
		expect(math.abs(base.Waist[1] - up.Waist[1] - rad(cfg.BreathDeg)) < 1e-9)
		expect(math.abs(down.Waist[1] - base.Waist[1] - rad(cfg.BreathDeg)) < 1e-9)
	end)

	test("the breathing cycle is 0.9 s at a walk and 0.75 s at top speed", function()
		local function after(seconds: number, speed: number): number
			local phase, dt = 0, 0.005
			for _ = 1, math.floor(seconds / dt + 0.5) do
				phase = PoseMath.AdvanceBreath(phase, speed, 20, dt)
			end
			return phase
		end
		local function wrapped(phase: number): number
			return math.min(phase, 2 * math.pi - phase) -- distance from a whole cycle
		end
		expect(wrapped(after(cfg.BreathWalkSeconds, cfg.WalkSpeed)) < 0.05, "one cycle in 0.9 s at a walk")
		expect(wrapped(after(cfg.BreathRunSeconds, 20)) < 0.05, "one cycle in 0.75 s at top speed")
	end)

	test("arms sweep back and out, 50 degrees at a walk to 80 at a run, with a slight sway", function()
		local walk = PoseMath.Target(input({ Speed = cfg.WalkSpeed, Phase = 0 }))
		local run = PoseMath.Target(input({ Speed = 20, Phase = 0 }))
		expect(
			math.abs(walk.RightShoulder[1] + rad(cfg.ArmBackWalkDeg)) < EPS
				and math.abs(walk.LeftShoulder[1] + rad(cfg.ArmBackWalkDeg)) < EPS
		)
		expect(math.abs(run.RightShoulder[1] + rad(cfg.ArmBackRunDeg)) < EPS)
		expect(
			run.RightShoulder[3] > 0 and run.LeftShoulder[3] < 0 and run.RightShoulder[3] > walk.RightShoulder[3],
			"arms go out, a little more when running"
		)
		local swayed = PoseMath.Target(input({ Speed = 20, Phase = math.pi / 2 }))
		expect(math.abs(swayed.RightShoulder[1] - run.RightShoulder[1] - rad(cfg.ArmSwayDeg)) < EPS, "sway is +/- 4 degrees")
		expect(
			math.abs(swayed.RightShoulder[1] + swayed.LeftShoulder[1] + 2 * rad(cfg.ArmBackRunDeg)) < EPS,
			"the arms sway in opposite directions"
		)
	end)

	test("legs stay close together: a small mirrored sway, no big stepping", function()
		local pose = PoseMath.Target(input({ Speed = 20, Phase = math.pi / 2 }))
		expect(
			math.abs(pose.RightHip[1] - rad(cfg.LegSwayDeg)) < EPS and math.abs(pose.LeftHip[1] + rad(cfg.LegSwayDeg)) < EPS,
			"hips swing 8 degrees, mirrored"
		)
		for _, phase in { 0, 0.7, 1.9, 3.3, 5 } do
			local p = PoseMath.Target(input({ Speed = 20, Phase = phase }))
			expect(math.abs(p.RightHip[1]) <= rad(cfg.LegSwayDeg) + EPS, "never a big stride")
			expect(math.abs(p.RightHip[1] + p.LeftHip[1]) < EPS, "mirrored")
			expect(p.RightHip[3] == 0 and p.LeftHip[3] == 0, "legs do not splay")
			expect(p.RightKnee[1] <= 0 and p.RightKnee[1] > -rad(cfg.KneeBendDeg) * 2, "a shallow knee bend")
		end
	end)

	test("the cycle repeats once per stride", function()
		local a = PoseMath.Target(input({ Speed = 15, Phase = 0.7 }))
		local b = PoseMath.Target(input({ Speed = 15, Phase = 0.7 + 2 * math.pi }))
		expect(math.abs(a.RightHip[1] - b.RightHip[1]) < EPS)
	end)

	test("idle is still, with a slow breath", function()
		local i0 = PoseMath.Target(input({ Time = 0 }))
		local i1 = PoseMath.Target(input({ Time = math.pi / 4 }))
		expect(i0.RightHip[1] == 0 and i0.LeftHip[1] == 0)
		expect(i0.Waist[1] ~= i1.Waist[1], "breathing should move the waist")
	end)

	test("turning leans the body up to 15 degrees into the turn, and no further", function()
		local straight = PoseMath.Target(input({ Speed = 20, Turn = 0 }))
		local left = PoseMath.Target(input({ Speed = 20, Turn = 1 }))
		local right = PoseMath.Target(input({ Speed = 20, Turn = -1 }))
		local mad = PoseMath.Target(input({ Speed = 20, Turn = 5 }))
		expect(straight.Waist[3] == 0)
		expect(math.abs(left.Waist[3] - rad(cfg.TurnLeanDeg)) < EPS and math.abs(right.Waist[3] + rad(cfg.TurnLeanDeg)) < EPS)
		expect(math.abs(mad.Waist[3] - rad(cfg.TurnLeanDeg)) < EPS, "clamped at 15 degrees")
		expect(
			math.abs(PoseMath.Target(input({ Speed = 20, Turn = 0.5 })).Waist[3] - rad(cfg.TurnLeanDeg) / 2) < EPS,
			"proportional in between"
		)
	end)

	test("slide timeline: crouch, snap, then the hold", function()
		local crouch = PoseMath.Target(input({ Sliding = true, SlideTime = cfg.SlideCrouchSeconds / 2 }))
		local snap = PoseMath.Target(input({ Sliding = true, SlideTime = (cfg.SlideCrouchSeconds + cfg.SlideSnapSeconds) / 2 }))
		local hold = PoseMath.Target(input({ Sliding = true, SlideTime = cfg.SlideSnapSeconds + 0.1 }))
		expect(
			crouch.RightKnee[1] < -1.3 and crouch.LeftKnee[1] < -1.3 and crouch.Waist[1] < 0,
			"a quick crouch first, knees deep, leaning forward"
		)
		expect(snap.Waist[1] > crouch.Waist[1] and snap.Waist[1] < hold.Waist[1], "the snap is half-way between crouch and slide")
		expect(math.abs(hold.Waist[1] - rad(cfg.SlideLeanBackDeg)) <= rad(cfg.SlideJitterDeg) + EPS, "torso leaned back 25 degrees")
		expect(hold.RightHip[1] > 1.2 and hold.RightKnee[1] > -0.5, "lead leg out")
		expect(hold.LeftHip[1] < hold.RightHip[1] and hold.LeftKnee[1] < -1.2, "rear leg tucked")
		expect(hold.RightShoulder[1] > 1 and hold.LeftShoulder[1] < -1, "one arm forward, one trailing")
	end)

	test("the held slide jitters a tiny amount, alternating each step", function()
		local a = PoseMath.Target(input({ Sliding = true, SlideTime = 1, Frame = 0 }))
		local b = PoseMath.Target(input({ Sliding = true, SlideTime = 1, Frame = 1 }))
		local gap = math.abs(a.Waist[1] - b.Waist[1])
		expect(gap > 0 and gap <= 2 * rad(cfg.SlideJitterDeg) + EPS, "jitter is at most +/- 1.5 degrees")
	end)

	test("cancelling a slide pops up through a crouch, then settles into the walk lean", function()
		local run = PoseMath.Target(input({ Speed = 14 }))
		local pop, settle = cfg.SlideExitCrouchSeconds, cfg.SlideExitSettleSeconds
		local early = PoseMath.Target(input({ Speed = 14, SlideExit = pop / 6 }))
		local rising = PoseMath.Target(input({ Speed = 14, SlideExit = pop / 2 }))
		local settling = PoseMath.Target(input({ Speed = 14, SlideExit = (pop + settle) / 2 }))
		local done = PoseMath.Target(input({ Speed = 14, SlideExit = settle + 0.1 }))
		expect(early.RightKnee[1] < -1.3, "starts crouched")
		expect(rising.RightKnee[1] > early.RightKnee[1] and rising.RightKnee[1] < run.RightKnee[1], "rising out of the crouch")
		expect(settling.Waist[1] < run.Waist[1], "a little extra forward lean while settling")
		expect(math.abs(done.Waist[1] - run.Waist[1]) < EPS, "back to the plain walk lean once settled")
		expect(
			PoseMath.State(input({ Speed = 14, SlideExit = (pop + settle) / 2 })) == "SlideExit"
				and PoseMath.State(input({ Speed = 14, SlideExit = settle + 0.1 })) == "Move"
		)
	end)

	test("states are classified so the controller can blend between them", function()
		expect(PoseMath.State(input({})) == "Idle")
		expect(PoseMath.State(input({ Speed = 12 })) == "Move")
		expect(PoseMath.State(input({ Sliding = true })) == "Slide")
		expect(PoseMath.State(input({ Grounded = false })) == "Air")
		expect(PoseMath.State(input({ Dead = true, Sliding = true })) == "Dead")
	end)

	test("air poses differ for rising and falling", function()
		local up = PoseMath.Target(input({ Grounded = false, VY = 30 }))
		local down = PoseMath.Target(input({ Grounded = false, VY = -30 }))
		expect(up.RightShoulder[1] > 1.5, "arms thrown up when rising")
		expect(down.RightShoulder[3] > 1 and down.LeftShoulder[3] < -1, "arms out when falling")
	end)

	test("blending between poses is linear and exact at the ends", function()
		local a = PoseMath.Target(input({}))
		local b = PoseMath.Target(input({ Speed = 20 }))
		local zero, one, half = PoseMath.Blend(a, b, 0), PoseMath.Blend(a, b, 1), PoseMath.Blend(a, b, 0.5)
		for _, joint in PoseMath.Joints do
			for i = 1, 3 do
				expect(zero[joint][i] == a[joint][i] and one[joint][i] == b[joint][i])
				expect(math.abs(half[joint][i] - (a[joint][i] + b[joint][i]) / 2) < EPS)
			end
		end
		expect(a.Waist ~= zero.Waist, "blending returns a new pose, never the input")
	end)

	test("the animation is stepped at 12 fps and blends only briefly between states", function()
		expect(cfg.StepsPerSecond == 12 and cfg.BlendSeconds <= 0.1)
		expect(cfg.SlideSnapSeconds <= 1 / cfg.StepsPerSecond, "the slide pose must be in by the second pose step")
		expect(math.abs(1 / cfg.StepsPerSecond - 0.083) < 0.001)
	end)

	test("stride phase advances with distance travelled and wraps", function()
		expect(PoseMath.Advance(0, 0, 1) == 0)
		local p = PoseMath.Advance(0, 20, 0.1) -- 2 studs
		expect(math.abs(p - 1.8) < 1e-9)
		expect(PoseMath.Advance(6.2, 20, 0.1) < 2 * math.pi)
	end)

	test("landing: a hard landing crouches deepest first, then recovers into the run", function()
		local impact = PoseMath.Target(input({ Speed = 15, LandTime = 0.02, LandStrength = 1 }))
		local later = PoseMath.Target(input({ Speed = 15, LandTime = cfg.LandSeconds * 0.8, LandStrength = 1 }))
		expect(PoseMath.State(input({ Speed = 15, LandTime = 0.02, LandStrength = 1 })) == "Land")
		expect(impact.RightKnee[1] < later.RightKnee[1] - 0.2, "impact should bend the knees most")
		expect(PoseMath.State(input({ Speed = 15, LandTime = 0.02, LandStrength = 0 })) == "Move", "soft landings skip it")
		expect(PoseMath.LandStrength(cfg.LandMinSpeed) == 0 and PoseMath.LandStrength(cfg.LandFullSpeed) == 1)
	end)

	test("skydive: only a long fast fall tips the body flat, ramping in", function()
		expect(PoseMath.State(input({ Grounded = false, VY = -60, AirTime = 0.1 })) == "Air")
		expect(PoseMath.State(input({ Grounded = false, VY = -10, AirTime = 2 })) == "Air")
		local start = PoseMath.Target(input({ Grounded = false, VY = -60, AirTime = cfg.SkydiveAfter }))
		local full = PoseMath.Target(input({ Grounded = false, VY = -60, AirTime = 3 }))
		expect(math.abs(start.Root[1]) < EPS, "the tip should start from upright")
		expect(math.abs(full.Root[1] + rad(cfg.SkydivePitchDeg)) < EPS, "full tip")
		expect(full.RightShoulder[3] > 1 and full.LeftShoulder[3] < -1, "arms spread")
	end)

	test("parkour: a move overrides locomotion, and the wall run tilts away from the wall", function()
		expect(PoseMath.State(input({ Move = "Roll", Speed = 20, Sliding = true })) == "Roll")
		local right = PoseMath.Target(input({ Move = "WallRun", WallSide = 1 }))
		local left = PoseMath.Target(input({ Move = "WallRun", WallSide = -1 }))
		expect(right.Root[3] > 0 and left.Root[3] < 0, "tilt away from the wall")
		local roll = PoseMath.Target(input({ Move = "Roll", MoveTime = Config.Parkour.Roll.Seconds / 2 }))
		expect(math.abs(roll.Root[1] + math.pi) < EPS, "half a turn at half the roll")
	end)
end
