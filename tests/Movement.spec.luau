local Momentum = require("../shared/Momentum")
local MovementMath = require("../shared/MovementMath")

local function run(vx, vz, dx, dz, p, seconds)
	for _ = 1, seconds * 60 do
		vx, vz = MovementMath.Step(vx, vz, dx, dz, p, 1 / 60)
	end
	return vx, vz
end

return function(test, expect)
	local ground = MovementMath.ParamsFor("Plain", "Balanced", true)

	test("accelerates to max speed and no further", function()
		local vx = run(0, 0, 1, 0, ground, 2)
		expect(math.abs(vx - 20) < 1e-6, tostring(vx))
	end)
	test("thumbstick magnitude scales target speed", function()
		local vx = run(0, 0, 0.5, 0, ground, 2)
		expect(math.abs(vx - 10) < 1e-6)
	end)
	test("friction stops the player; ice slides much longer", function()
		local vx = run(20, 0, 0, 0, ground, 0.08)
		local ice = MovementMath.ParamsFor("Ice", "Balanced", true)
		local ix = run(20, 0, 0, 0, ice, 0.08)
		expect(vx < 20 and ix > vx + 5, vx .. " vs " .. ix)
		expect(run(20, 0, 0, 0, ground, 0.3) == 0) -- snappy: you stop almost at once
	end)
	test("ice raises max speed by 15%", function()
		local ice = MovementMath.ParamsFor("Ice", "Balanced", true)
		expect(math.abs(run(0, 0, 1, 0, ice, 3) - 23) < 1e-6)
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
	test("stance changes friction", function()
		local grip = MovementMath.ParamsFor("Plain", "Grip", true)
		local slide = MovementMath.ParamsFor("Plain", "Slide", true)
		expect(run(20, 0, 0, 0, slide, 0.05) > run(20, 0, 0, 0, grip, 0.05))
	end)

	test("momentum fills when fast and drains when slow", function()
		local s = Momentum.new()
		for _ = 1, 20 do Momentum.Update(s, 0.1, 20, 20) end
		expect(math.abs(s.Value - 50) < 1e-6)
		expect(math.abs(Momentum.Multiplier(s) - 1.5) < 1e-6)
		for _ = 1, 10 do Momentum.Update(s, 0.1, 5, 20) end
		expect(s.Value == 0)
	end)
	test("momentum caps at 100 and cap raises multiplier", function()
		local s = Momentum.new()
		for _ = 1, 100 do Momentum.Update(s, 0.1, 20, 20) end
		expect(s.Value == 100 and Momentum.Multiplier(s) == 2 and Momentum.Multiplier(s, 5) == 5)
	end)
	test("speed cheat resets momentum", function()
		local s = Momentum.new()
		s.Value = 80
		expect(not Momentum.CheckSpeed(s, 25, 20))
		expect(Momentum.CheckSpeed(s, 31, 20))
		expect(s.Value == 0)
	end)
	test("combo grows inside the window, resets outside, caps at x3", function()
		local s = Momentum.new()
		Momentum.Pickup(s, 0)
		Momentum.Pickup(s, 1.5)
		expect(s.Combo == 2)
		Momentum.Pickup(s, 4)
		expect(s.Combo == 1)
		for i = 1, 200 do Momentum.Pickup(s, 4 + i * 0.1) end
		expect(Momentum.ComboMultiplier(s) == 3)
		Momentum.Tick(s, 100)
		expect(s.Combo == 0)
	end)

	test("default movement is snappy: full speed in about a quarter second, stop in a tenth", function()
		local up = run(0, 0, 1, 0, ground, 0.25)
		expect(up >= 19.9, tostring(up))
		expect(run(20, 0, 0, 0, ground, 0.12) == 0)
	end)
	test("sliding keeps your speed and steers lazily", function()
		local sliding = MovementMath.ParamsFor("Plain", "Balanced", true, 1, true)
		local carried = run(20, 0, 0, 0, sliding, 0.3)
		expect(carried > 12, "slide should coast, got " .. carried)
		local lazyX, lazyZ = run(20, 0, 0, 1, sliding, 0.2) -- push sideways
		local snapX, snapZ = run(20, 0, 0, 1, ground, 0.2)
		expect(lazyZ < snapZ * 0.6, "slide steering should lag: " .. lazyZ .. " vs " .. snapZ)
	end)
	test("surge raises top speed", function()
		local surged = MovementMath.ParamsFor("Plain", "Balanced", true, 1, false, 16)
		expect(math.abs(run(0, 0, 1, 0, surged, 1) - 36) < 1e-6)
	end)
	test("slide state machine", function()
		local sliding, started = MovementMath.SlideStep(false, true, 15, true)
		expect(sliding and started)
		expect(not MovementMath.SlideStep(false, true, 8, true)) -- too slow to start
		expect(not MovementMath.SlideStep(false, true, 15, false)) -- must be grounded
		sliding, started = MovementMath.SlideStep(true, true, 10, true)
		expect(sliding and not started)
		expect(not MovementMath.SlideStep(true, false, 10, true)) -- released
		expect(not MovementMath.SlideStep(true, true, 4, true)) -- ran out of speed
		expect(not MovementMath.SlideStep(true, true, 10, false)) -- left the ground
	end)
	test("surge stacks with chained pickups, caps, and fades", function()
		local SurgeMath = require("../shared/SurgeMath")
		local s = SurgeMath.new()
		expect(SurgeMath.Current(s, 0) == 0)
		SurgeMath.Add(s, 0)
		expect(SurgeMath.Current(s, 0) == 5)
		SurgeMath.Add(s, 0.2) -- 5 * (1 - 0.2/1.6) = 4.375, plus 5
		expect(math.abs(SurgeMath.Current(s, 0.2) - 9.375) < 1e-9)
		for i = 1, 20 do SurgeMath.Add(s, 0.2 + i * 0.1) end
		expect(SurgeMath.Current(s, 2.2) == 16) -- capped
		expect(math.abs(SurgeMath.Current(s, 2.2 + 0.8) - 8) < 1e-6) -- half-way through the fade
		expect(SurgeMath.Current(s, 10) == 0)
		SurgeMath.Reset(s)
		expect(SurgeMath.Current(s, 2.2) == 0)
	end)
	test("death lockout grows per streak and resets after a quiet spell", function()
		local DeathLogic = require("../shared/DeathLogic")
		expect(DeathLogic.Lockout(1) == 3 and DeathLogic.Lockout(2) == 4 and DeathLogic.Lockout(4) == 6)
		expect(DeathLogic.Lockout(50) == 8)
		expect(DeathLogic.NextStreak(0, 0) == 1)
		expect(DeathLogic.NextStreak(2, 10) == 3)
		expect(DeathLogic.NextStreak(5, 31) == 1)
	end)
	test("death costs round progress only while gathering, and dazes", function()
		local DeathLogic = require("../shared/DeathLogic")
		expect(DeathLogic.QuotaLoss(20, true) == 3) -- 15% of 20
		expect(DeathLogic.QuotaLoss(2, true) == 1) -- always lose at least one
		expect(DeathLogic.QuotaLoss(0, true) == 0)
		expect(DeathLogic.QuotaLoss(20, false) == 0) -- beacon lit: progress is safe
		expect(DeathLogic.DazeMult(0) == 0.6 and DeathLogic.DazeMult(3.9) == 0.6 and DeathLogic.DazeMult(4) == 1)
		expect(DeathLogic.DazeMult(-1) == 1)
	end)
end
