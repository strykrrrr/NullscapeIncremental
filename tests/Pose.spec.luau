local PoseMath = require("../shared/PoseMath")

local function input(overrides)
	local i = { Speed = 0, Top = 20, Phase = 0, Time = 0, Grounded = true, VY = 0, Sliding = false, Dead = false }
	for k, v in overrides or {} do
		i[k] = v
	end
	return i
end

return function(test, expect)
	test("every pose defines every joint", function()
		for _, o in
			{ {}, { Speed = 20 }, { Sliding = true }, { Grounded = false, VY = 10 }, { Grounded = false, VY = -10 }, { Dead = true } }
		do
			local pose = PoseMath.Target(input(o))
			for _, joint in PoseMath.Joints do
				expect(pose[joint] and #pose[joint] == 3, "missing " .. joint)
			end
		end
	end)
	test("run cycle: stride grows with speed and legs counter-swing", function()
		local slow = PoseMath.Target(input({ Speed = 5, Phase = math.pi / 2 }))
		local fast = PoseMath.Target(input({ Speed = 20, Phase = math.pi / 2 }))
		expect(math.abs(fast.RightHip[1]) > math.abs(slow.RightHip[1]) + 0.2)
		expect(math.abs(fast.RightHip[1] + fast.LeftHip[1]) < 1e-9, "legs should mirror each other")
		expect(math.abs(fast.RightShoulder[1] + fast.RightHip[1] * 0.9) < 1e-9, "arm opposes the same-side leg")
		expect(fast.Waist[1] < slow.Waist[1], "faster means leaning further forward")
	end)
	test("the cycle repeats once per stride", function()
		local a = PoseMath.Target(input({ Speed = 15, Phase = 0.7 }))
		local b = PoseMath.Target(input({ Speed = 15, Phase = 0.7 + 2 * math.pi }))
		expect(math.abs(a.RightHip[1] - b.RightHip[1]) < 1e-9)
	end)
	test("idle is still, with a slow breath", function()
		local i0 = PoseMath.Target(input({ Time = 0 }))
		local i1 = PoseMath.Target(input({ Time = math.pi / 4 }))
		expect(i0.RightHip[1] == 0 and i0.LeftHip[1] == 0)
		expect(i0.Waist[1] ~= i1.Waist[1], "breathing should move the waist")
	end)
	test("slide pose is unmistakable: leaned back, one leg out, one tucked, arms wide", function()
		local run = PoseMath.Target(input({ Speed = 20, Phase = 1 }))
		local slide = PoseMath.Target(input({ Speed = 26, Sliding = true }))
		expect(slide.Waist[1] > 0.3 and run.Waist[1] < 0, "slide leans back, running leans forward")
		expect(slide.RightHip[1] > 1.2 and slide.LeftKnee[1] < -1.2)
		expect(slide.RightShoulder[3] > 0.8 and slide.LeftShoulder[3] < -0.8)
	end)
	test("air poses differ for rising and falling", function()
		local up = PoseMath.Target(input({ Grounded = false, VY = 30 }))
		local down = PoseMath.Target(input({ Grounded = false, VY = -30 }))
		expect(up.RightShoulder[1] > 1.5, "arms thrown up when rising")
		expect(down.RightShoulder[3] > 1 and down.LeftShoulder[3] < -1, "arms out when falling")
	end)
	test("stride phase advances with distance travelled and wraps", function()
		expect(PoseMath.Advance(0, 0, 1) == 0)
		local p = PoseMath.Advance(0, 20, 0.1) -- 2 studs
		expect(math.abs(p - 1.8) < 1e-9)
		expect(PoseMath.Advance(6.2, 20, 0.1) < 2 * math.pi)
	end)
	test("smoothing eases toward the target without overshooting", function()
		local current = {}
		local target = { Waist = { 1, 0, 0 } }
		PoseMath.Smooth(current, target, 1 / 60)
		expect(current.Waist[1] == 1, "first sight snaps")
		current.Waist[1] = 0
		for _ = 1, 10 do
			PoseMath.Smooth(current, target, 1 / 60)
			expect(current.Waist[1] <= 1)
		end
		expect(current.Waist[1] > 0.5 and current.Waist[1] < 1)
		for _ = 1, 120 do
			PoseMath.Smooth(current, target, 1 / 60)
		end
		expect(math.abs(current.Waist[1] - 1) < 1e-3)
	end)
end
