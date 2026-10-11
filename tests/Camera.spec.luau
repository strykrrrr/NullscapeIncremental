local CameraMath = require("../shared/CameraMath")

return function(test, expect)
	test("camera: a landing kick dips, then springs back to rest", function()
		local spring = CameraMath.NewSpring()
		CameraMath.Kick(spring, -180)
		local lowest = 0
		for _ = 1, 120 do
			CameraMath.Step(spring, 1 / 60, 170, 16, 1 / 30)
			lowest = math.min(lowest, spring.Angle)
		end
		expect(lowest < -4 and lowest > -10, "dip peak " .. lowest)
		expect(math.abs(spring.Angle) < 0.05 and math.abs(spring.Velocity) < 0.5, "not settled after 2 s")
	end)

	test("camera: a long frame cannot blow the spring up", function()
		local spring = CameraMath.NewSpring()
		CameraMath.Kick(spring, -180)
		for _ = 1, 30 do
			CameraMath.Step(spring, 1, 170, 16, 1 / 30)
		end
		expect(math.abs(spring.Angle) < 10, "spring diverged: " .. spring.Angle)
	end)

	test("camera: shake is trauma squared and the collapse rumble holds a floor", function()
		expect(CameraMath.ShakeAmount(0.5) == 0.25 and CameraMath.ShakeAmount(2) == 1)
		expect(CameraMath.Decay(0.1, 1.6, 1, 0) == 0)
		expect(CameraMath.Decay(0.1, 1.6, 1, 0.3) == 0.3)
		expect(CameraMath.LandStrength(20, 35, 90) == 0 and CameraMath.LandStrength(90, 35, 90) == 1)
	end)
end
