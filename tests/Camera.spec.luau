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

	test("camera framing: pulls back and widens with speed, low in slides, out to the side on wall runs, above in a skydive", function()
		local Config = require("../shared/Config")
		local f = Config.Camera.Frame
		local still = CameraMath.Framing({ Speed = 0, Top = 24, Flow = 0 })
		local fast = CameraMath.Framing({ Speed = 40, Top = 38, Flow = 1 })
		expect(fast.Distance > still.Distance and fast.Fov > still.Fov + f.SpeedFov, "speed and flow state")
		local slide = CameraMath.Framing({ Speed = 30, Top = 24, Flow = 0, Sliding = true })
		expect(slide.Height < still.Height and slide.Distance < CameraMath.Framing({ Speed = 30, Top = 24, Flow = 0 }).Distance)
		local right = CameraMath.Framing({ Speed = 30, Top = 24, Flow = 0, Move = "WallRun", WallSide = 1 })
		local left = CameraMath.Framing({ Speed = 30, Top = 24, Flow = 0, Move = "WallRun", WallSide = -1 })
		expect(right.Side < 0 and left.Side > 0, "swings away from the wall")
		expect(right.Tilt < 0 and left.Tilt > 0)
		local dive = CameraMath.Framing({ Speed = 20, Top = 24, Flow = 0, Falling = true, AirTime = 3 })
		expect(dive.Pitch <= f.Skydive.Pitch + 1e-9 and dive.Height > still.Height + 5, "above, looking down")
		local short = CameraMath.Framing({ Speed = 20, Top = 24, Flow = 0, Falling = true, AirTime = 0.2 })
		expect(short.Pitch == 0, "a normal jump does not swing the camera")
	end)

	test("camera smoothing is frame-rate independent", function()
		local a, b = 0, 0
		for _ = 1, 60 do
			a = CameraMath.Approach(a, 10, 5, 1 / 60)
		end
		for _ = 1, 240 do
			b = CameraMath.Approach(b, 10, 5, 1 / 240)
		end
		expect(math.abs(a - b) < 1e-9, ("60 fps %.6f vs 240 fps %.6f"):format(a, b))
		local ang = CameraMath.ApproachAngle(3, -3, 1000, 1)
		expect(math.abs(ang - -3) < 1e-6 or math.abs(ang - (-3 + 2 * math.pi)) < 1e-6, "short way round: " .. ang)
	end)
end
