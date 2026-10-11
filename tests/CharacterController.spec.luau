local CharacterController = require("../shared/CharacterController")

-- A flat floor at y = 0 that exists only between x = -50 and x = 50.
local function floor(x, z, fromY, toY)
	if x < -50 or x > 50 then
		return nil
	end
	if fromY >= 0 and toY <= 0 then
		return 0
	end
	return nil
end

local function run(s, p, seconds, vx, jumpAt)
	local landedAt, jumps = nil, 0
	local steps = math.floor(seconds * 60)
	for i = 1, steps do
		local jump = jumpAt ~= nil and i == jumpAt
		local landed, jumped = CharacterController.Step(s, vx or 0, 0, 1 / 60, p, jump, floor)
		if landed and not landedAt then
			landedAt = i / 60
		end
		if jumped then
			jumps += 1
		end
	end
	return landedAt, jumps
end

return function(test, expect)
	local p = CharacterController.DefaultParams()

	test("falls under gravity and lands on the floor", function()
		local s = CharacterController.new(0, 20, 0)
		local landedAt = run(s, p, 2)
		expect(landedAt ~= nil, "never landed")
		expect(s.Grounded and math.abs(s.Y - 3) < 1e-6 and s.VY == 0, "should stand 3 studs above the floor: " .. s.Y)
		-- free fall of 17 studs at the falling gravity
		local expected = math.sqrt(2 * 17 / (p.Gravity * p.FallMult))
		expect(math.abs(landedAt - expected) < 0.05, tostring(landedAt) .. " vs " .. expected)
	end)

	test("does not tunnel through the floor at terminal speed", function()
		local s = CharacterController.new(0, 5000, 0)
		run(s, p, 30)
		expect(s.Grounded and math.abs(s.Y - 3) < 1e-6, "ended at " .. s.Y)
	end)

	test("jump reaches a sensible height and lands again", function()
		local s = CharacterController.new(0, 3, 0)
		run(s, p, 0.2)
		expect(s.Grounded)
		local peak = 0
		CharacterController.Step(s, 0, 0, 1 / 60, p, true, floor)
		for _ = 1, 120 do
			CharacterController.Step(s, 0, 0, 1 / 60, p, false, floor)
			peak = math.max(peak, s.Y - 3)
		end
		-- v^2 / 2g (plus a little from the hang at the top while held)
		local plain = p.JumpSpeed ^ 2 / (2 * p.Gravity)
		expect(peak > plain - 0.5 and peak < plain + 0.6, "peak " .. peak)
		expect(s.Grounded and math.abs(s.Y - 3) < 1e-6)
	end)

	test("cannot jump in mid-air, but can with extra jumps", function()
		local s = CharacterController.new(0, 30, 0)
		local _, jumps = run(s, p, 0.1, 0, 3)
		expect(jumps == 0, "jumped without ground")
		local boots = CharacterController.DefaultParams()
		boots.ExtraJumps = 1
		local b = CharacterController.new(0, 3, 0)
		run(b, boots, 0.1)
		CharacterController.Step(b, 0, 0, 1 / 60, boots, true, floor) -- ground jump
		run(b, boots, 0.2)
		local before = b.VY
		local _, jumped = CharacterController.Step(b, 0, 0, 1 / 60, boots, true, floor) -- double jump
		expect(jumped and b.VY > before, "double jump failed")
		local _, third = CharacterController.Step(b, 0, 0, 1 / 60, boots, true, floor)
		expect(not third, "should only get one extra jump")
	end)

	test("walking off the edge starts a fall, with a short coyote jump window", function()
		local s = CharacterController.new(49, 3, 0)
		run(s, p, 0.1)
		expect(s.Grounded)
		-- walk +x past the edge at 20 studs/s
		for _ = 1, 5 do
			CharacterController.Step(s, 20, 0, 1 / 60, p, false, floor)
		end
		expect(not s.Grounded and s.X > 50, "should have walked off")
		-- a jump right after leaving still works (coyote)
		local _, jumped = CharacterController.Step(s, 20, 0, 1 / 60, p, true, floor)
		expect(jumped, "coyote jump should be allowed")
		-- but a late jump does not
		local late = CharacterController.new(60, 20, 0)
		run(late, p, 0.3)
		local _, lateJump = CharacterController.Step(late, 0, 0, 1 / 60, p, true, floor)
		expect(not lateJump)
	end)

	test("keeps falling past the edge (void)", function()
		local s = CharacterController.new(60, 3, 0)
		run(s, p, 2)
		expect(not s.Grounded and s.Y < -100)
	end)

	test("glide caps the fall speed", function()
		local g = CharacterController.DefaultParams()
		g.GlideCap = -10
		local s = CharacterController.new(0, 500, 0)
		run(s, g, 1)
		expect(math.abs(s.VY + 10) < 1e-6, tostring(s.VY))
	end)

	test("launch (bounce pad / grapple) leaves the ground upward", function()
		local s = CharacterController.new(0, 3, 0)
		run(s, p, 0.1)
		CharacterController.Launch(s, 70)
		CharacterController.Step(s, 0, 0, 1 / 60, p, false, floor)
		expect(not s.Grounded and s.Y > 3)
	end)

	test("horizontal velocity moves the body at exactly that speed", function()
		local s = CharacterController.new(0, 3, 0)
		run(s, p, 0.1)
		run(s, p, 1, 20)
		expect(math.abs(s.X - 20) < 0.05, tostring(s.X))
	end)

	test("steps down small ledges without becoming airborne", function()
		local ledge = function(x, z, fromY, toY)
			local h = if x < 5 then 0.8 else 0
			return if fromY >= h and toY <= h then h else nil
		end
		local s = CharacterController.new(0, 3.8, 0)
		for _ = 1, 30 do
			CharacterController.Step(s, 20, 0, 1 / 60, p, false, ledge)
		end
		expect(s.Grounded and math.abs(s.Y - 3) < 1e-6 and s.X > 5)
	end)

	test("lowering the stand height (crouching into a slide) keeps you grounded", function()
		local s = CharacterController.new(0, 3, 0)
		run(s, p, 0.1)
		local crouch = CharacterController.DefaultParams()
		crouch.Stand = 2.2
		for _ = 1, 10 do
			CharacterController.Step(s, 10, 0, 1 / 60, crouch, false, floor)
			expect(s.Grounded, "lost the floor while crouching")
		end
		expect(math.abs(s.Y - 2.2) < 1e-6, tostring(s.Y))
		-- and standing back up works too
		for _ = 1, 10 do
			CharacterController.Step(s, 10, 0, 1 / 60, p, false, floor)
			expect(s.Grounded)
		end
		expect(math.abs(s.Y - 3) < 1e-6)
	end)

	test("tapping jump gives a short hop; holding gives the full jump", function()
		local function peakOf(holdFrames)
			local s = CharacterController.new(0, 3, 0)
			run(s, p, 0.1)
			local peak = 0
			for i = 1, 120 do
				CharacterController.Step(s, 0, 0, 1 / 60, p, i == 1, floor, i <= holdFrames)
				peak = math.max(peak, s.Y - 3)
			end
			return peak
		end
		local tap, full = peakOf(2), peakOf(120)
		expect(tap < full * 0.5, ("tap %.2f full %.2f"):format(tap, full))
	end)

	test("falling is faster than rising, and AirTime matches the simulation", function()
		local s = CharacterController.new(0, 3, 0)
		run(s, p, 0.1)
		local t = 0
		CharacterController.Step(s, 0, 0, 1 / 60, p, true, floor, false)
		s.VY = p.JumpSpeed -- undo the cut, measure a plain jump
		s.Rising = false
		repeat
			CharacterController.Step(s, 0, 0, 1 / 60, p, false, floor, false)
			t += 1 / 60
		until s.Grounded or t > 3
		local predicted = CharacterController.AirTime(0)
		expect(math.abs(t - predicted) < 0.05, ("sim %.3f predicted %.3f"):format(t, predicted))
		expect(CharacterController.AirTime(100) == nil, "out of reach")
		expect(p.JumpSpeed / p.Gravity > predicted / 2, "the rise takes longer than the fall")
	end)
end
