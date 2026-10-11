local Config = require("../shared/Config")
local MovementMath = require("../shared/MovementMath")

local function run(vx, vz, dx, dz, p, seconds)
	for _ = 1, seconds * 60 do
		vx, vz = MovementMath.Step(vx, vz, dx, dz, p, 1 / 60)
	end
	return vx, vz
end

return function(test, expect)
	local ground = MovementMath.ParamsFor("Plain", "Balanced", true)
	local RUN = Config.Movement.MaxSpeed
	local STOP = Config.Movement.Friction * Config.Movement.FrictionScale

	test("accelerates to max speed and no further", function()
		local vx = run(0, 0, 1, 0, ground, 2)
		expect(math.abs(vx - RUN) < 1e-6, tostring(vx))
	end)
	test("thumbstick magnitude scales target speed", function()
		local vx = run(0, 0, 0.5, 0, ground, 2)
		expect(math.abs(vx - RUN / 2) < 1e-6)
	end)
	test("friction stops the player; ice slides much longer", function()
		local vx = run(RUN, 0, 0, 0, ground, 0.08)
		local ice = MovementMath.ParamsFor("Ice", "Balanced", true)
		local ix = run(RUN, 0, 0, 0, ice, 0.08)
		expect(vx < RUN and ix > vx + 2, vx .. " vs " .. ix)
		expect(run(RUN, 0, 0, 0, ground, RUN / STOP + 0.05) == 0) -- a short visible skid, then stopped
	end)
	test("ice raises max speed by 15%", function()
		local ice = MovementMath.ParamsFor("Ice", "Balanced", true)
		expect(math.abs(run(0, 0, 1, 0, ice, 3) - RUN * 1.15) < 1e-6)
	end)
	test("a 90 degree turn costs speed", function()
		local vx, vz = 20, 0
		local before = 20
		vx, vz = MovementMath.Step(vx, vz, 0, 1, ground, 1 / 60)
		local mid = math.sqrt(vx * vx + vz * vz)
		expect(mid < before, tostring(mid))
		local fx, fz = run(20, 0, 0, 1, ground, 0.15)
		expect(math.abs(fz) > 0 and fx < 20)
	end)
	test("no input in the air keeps velocity; air control is weaker", function()
		local air = MovementMath.ParamsFor("Plain", "Balanced", false)
		local vx = run(10, 0, 0, 0, air, 1)
		expect(vx == 10)
		local a = run(0, 0, 1, 0, air, 0.2)
		local g = run(0, 0, 1, 0, ground, 0.2)
		expect(a < g)
	end)
	test("running speed in about a fifth of a second; stopping takes about a quarter", function()
		local up = run(0, 0, 1, 0, ground, 0.22)
		expect(up >= RUN - 0.1, tostring(up))
		local stopTime = RUN / STOP
		expect(stopTime > 0.2 and stopTime < 0.35, "stop time " .. stopTime)
	end)
	test("surge and flow raise top speed, and speed past a run is earned slowly", function()
		local surged = MovementMath.ParamsFor("Plain", "Balanced", true, 1, 16)
		expect(math.abs(run(0, 0, 1, 0, surged, 3) - (RUN + 16)) < 1e-6)
		local early = run(0, 0, 1, 0, surged, 0.4)
		expect(early < RUN + 6, "climbing past a run takes time: " .. early)
		local flowing = MovementMath.ParamsFor("Plain", "Balanced", true, 1, 0, 1)
		local top = RUN * (1 + Config.Movement.FlowSpeedBonus)
		expect(math.abs(run(0, 0, 1, 0, flowing, 3) - top) < 1e-6, "full flow top speed")
	end)
	test("carried speed above top fades slowly on the ground instead of snapping back", function()
		local vx = run(RUN + 10, 0, 1, 0, ground, 0.25)
		expect(vx > RUN + 6, "kept most of it: " .. vx)
	end)
	test("the body turns to face its heading at a limited rate", function()
		local yaw = MovementMath.Face(0, 20, 0, true, 1 / 60) -- moving +x wants yaw -pi/2
		expect(yaw < 0 and yaw > -0.3, "one frame turns only a little: " .. yaw)
		local y = 0
		for _ = 1, 30 do
			y = MovementMath.Face(y, 20, 0, true, 1 / 60)
		end
		expect(math.abs(y + math.pi / 2) < 1e-6, "faces the heading after half a second")
		expect(MovementMath.Face(1, 0.5, 0, true, 1 / 60) == 1, "standing still keeps the facing")
	end)
	test("slide state machine: needs speed, ground and no cooldown; ends on release, air or decay", function()
		local top = 20
		local sliding, started = MovementMath.SlideStep(false, true, 20, true, true, top)
		expect(sliding and started)
		expect(not MovementMath.SlideStep(false, true, 10, true, true, top), "too slow to start (needs 70% of top)")
		expect(not MovementMath.SlideStep(false, true, 20, false, true, top), "must be grounded")
		expect(not MovementMath.SlideStep(false, true, 20, true, false, top), "cooldown")
		expect(not MovementMath.SlideStep(false, false, 20, true, true, top), "must be held")
		sliding, started = MovementMath.SlideStep(true, true, 15, true, true, top)
		expect(sliding and not started)
		expect(not MovementMath.SlideStep(true, false, 15, true, true, top), "released")
		expect(not MovementMath.SlideStep(true, true, 7, true, true, top), "decayed below EndSpeed")
		expect(not MovementMath.SlideStep(true, true, 15, false, true, top), "left the ground")
	end)
	test("starting a slide is a burst: faster than running, same heading", function()
		local vx, vz = MovementMath.SlideBoost(0, -20, 20)
		expect(math.abs(vx) < 1e-9 and math.abs(vz + 26) < 1e-9, string.format("%.2f, %.2f", vx, vz)) -- 1.3 x 20
		-- a surge-boosted runner gets +Boost at least, capped at 1.6 x top
		local sx, sz = MovementMath.SlideBoost(25, 0, 20)
		expect(math.abs(sx - 29) < 1e-9 and sz == 0)
		local cx = MovementMath.SlideBoost(60, 0, 20)
		expect(math.abs(cx - 32) < 1e-9, "capped at 1.6x top")
	end)
	test("a slide beats running: more distance over the same time", function()
		local top = RUN
		local groundP = MovementMath.ParamsFor("Plain", "Balanced", true)
		-- run flat out for 1.5 s
		local rx, rz, runDist = 0, 0, 0
		for _ = 1, 90 do
			rx, rz = MovementMath.Step(rx, rz, 0, -1, groundP, 1 / 60)
			runDist += math.sqrt(rx * rx + rz * rz) / 60
		end
		-- reach full speed, slide for 1.5 s
		local vx, vz = 0, -RUN
		vx, vz = MovementMath.SlideBoost(vx, vz, top)
		local slideDist = 0
		for _ = 1, 90 do
			vx, vz = MovementMath.SlideMove(vx, vz, 0, -1, 1 / 60)
			slideDist += math.sqrt(vx * vx + vz * vz) / 60
		end
		expect(slideDist > runDist * 1.15, string.format("slide %.1f vs run %.1f", slideDist, runDist))
	end)
	test("slide speed bleeds off slowly and ends the slide eventually", function()
		local vx, vz = 0, -26
		local t = 0
		while math.sqrt(vx * vx + vz * vz) >= Config.Slide.EndSpeed and t < 20 do
			vx, vz = MovementMath.SlideMove(vx, vz, 0, 0, 1 / 60)
			t += 1 / 60
		end
		expect(t > 4 and t < 6.5, "a full slide should last about 4-6 s, got " .. t)
	end)
	test("carving: steering turns the heading without bleeding speed", function()
		local vx, vz = 0, -26 -- heading -z
		local before = math.sqrt(vx * vx + vz * vz)
		for _ = 1, 30 do
			vx, vz = MovementMath.SlideMove(vx, vz, 1, 0, 1 / 60) -- steer toward +x
		end
		local after = math.sqrt(vx * vx + vz * vz)
		expect(vx > 5, "heading should swing toward +x, vx=" .. vx)
		expect(before - after < 3.5 * 0.5 + 0.2, "carving should cost only the normal decay")
		-- the turn rate is limited: 0.5 s at 2.4 rad/s cannot flip you around
		expect(vz < -3, "should still be mostly heading forward, vz=" .. vz)
	end)
	test("pushing straight back against a slide brakes hard", function()
		local vx, vz = 0, -26
		for _ = 1, 30 do
			vx, vz = MovementMath.SlideMove(vx, vz, 0, 1, 1 / 60)
		end
		local speed = math.sqrt(vx * vx + vz * vz)
		expect(speed < 26 - 5, "braking should shed speed quickly, got " .. speed)
	end)
	test("gifts mid-slide give speed back, up to the cap", function()
		local vx, vz = MovementMath.SlidePickup(0, -20, 20)
		expect(math.abs(vz + 22.5) < 1e-9)
		local cx = MovementMath.SlidePickup(31, 0, 20)
		expect(math.abs(cx - 32) < 1e-9)
	end)
	test("slide-hop: speed above top speed survives a jump", function()
		local airP = MovementMath.ParamsFor("Plain", "Balanced", false)
		local vx, vz = 0, -28
		for _ = 1, 30 do -- half a second in the air with the stick held forward
			vx, vz = MovementMath.Step(vx, vz, 0, -1, airP, 1 / 60)
		end
		local speed = math.sqrt(vx * vx + vz * vz)
		expect(speed > 26, "carried speed should barely fade in the air, got " .. speed)
		-- and releasing the stick in the air keeps it too
		vx, vz = 0, -28
		for _ = 1, 30 do
			vx, vz = MovementMath.Step(vx, vz, 0, 0, airP, 1 / 60)
		end
		expect(math.sqrt(vx * vx + vz * vz) == 28)
	end)
	test("surge stacks with chained pickups, caps, and fades", function()
		local SurgeMath = require("../shared/SurgeMath")
		local s = SurgeMath.new()
		expect(SurgeMath.Current(s, 0) == 0)
		SurgeMath.Add(s, 0)
		expect(SurgeMath.Current(s, 0) == 5)
		SurgeMath.Add(s, 0.2) -- 5 * (1 - 0.2/1.6) = 4.375, plus 5
		expect(math.abs(SurgeMath.Current(s, 0.2) - 9.375) < 1e-9)
		for i = 1, 20 do
			SurgeMath.Add(s, 0.2 + i * 0.1)
		end
		expect(SurgeMath.Current(s, 2.2) == 16) -- capped
		expect(math.abs(SurgeMath.Current(s, 2.2 + 0.8) - 8) < 1e-6) -- half-way through the fade
		expect(SurgeMath.Current(s, 10) == 0)
		SurgeMath.Reset(s)
		expect(SurgeMath.Current(s, 2.2) == 0)
	end)
	test("walking caps top speed at WalkSpeed; sprinting reaches running speed", function()
		local MovementMath = require("../shared/MovementMath")
		local Config = require("../shared/Config")
		local m = Config.Movement
		local walk = MovementMath.Walking(MovementMath.ParamsFor(nil, nil, true, 1, 0, 0), 1)
		local sprint = MovementMath.ParamsFor(nil, nil, true, 1, 0, 0)
		expect(walk.MaxSpeed == m.WalkSpeed and walk.RunSpeed == m.WalkSpeed, "walk capped")
		expect(sprint.MaxSpeed == m.MaxSpeed, "sprint at running speed")
		local vx, vz = 0, 0
		for _ = 1, 120 do
			vx, vz = MovementMath.Step(vx, vz, 1, 0, walk, 1 / 60)
		end
		expect(math.abs(math.sqrt(vx * vx + vz * vz) - m.WalkSpeed) < 0.5, "walks at walking speed")
	end)
	test("letting go or pressing back at sprint speed skids until nearly stopped; walking never skids", function()
		local MovementMath = require("../shared/MovementMath")
		local m = require("../shared/Config").Movement
		local v = m.SkidMinSpeed
		expect(MovementMath.SkidStep(false, v, 0, 0, 0, true, false), "letting go skids")
		expect(MovementMath.SkidStep(false, v, 0, -1, 0, true, false), "pressing back skids")
		expect(not MovementMath.SkidStep(false, v, 0, 0, 1, true, false), "pressing sideways turns instead")
		expect(not MovementMath.SkidStep(false, m.WalkSpeed, 0, 0, 0, true, false), "walking does not skid")
		expect(MovementMath.SkidStep(true, m.SkidEndSpeed + 1, 0, 0, 0, true, false), "keeps skidding")
		expect(not MovementMath.SkidStep(true, 20, 0, 1, 0, true, false), "pressing forward ends it")
		expect(not MovementMath.SkidStep(true, 20, 0, 0, 0, false, false), "leaving the ground ends it")
	end)
end
