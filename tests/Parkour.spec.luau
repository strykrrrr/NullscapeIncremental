local Config = require("../shared/Config")
local ParkourMath = require("../shared/ParkourMath")

local cfg = Config.Parkour

return function(test, expect)
	test("parkour: walls slide you along them instead of stopping you", function()
		local vx, vz = ParkourMath.SlideAlong(10, -10, 0, 1) -- running +x and into a wall that faces +z
		expect(vx == 10 and vz == 0, "slid " .. vx .. "," .. vz)
		local ax, az = ParkourMath.SlideAlong(10, 5, 0, 1) -- moving away from it: untouched
		expect(ax == 10 and az == 5)
	end)

	test("parkour: obstacles are stepped, vaulted, mantled or walls by height, depth and speed", function()
		expect(ParkourMath.Classify(1, 2, 20) == "Step")
		expect(ParkourMath.Classify(3, 2, 20) == "Vault")
		expect(ParkourMath.Classify(3, 2, 2) == "Mantle", "too slow to vault: climb it")
		expect(ParkourMath.Classify(3, 20, 20) == "Mantle", "too deep to vault: a platform")
		expect(ParkourMath.Classify(6, math.huge, 20) == "Mantle")
		expect(ParkourMath.Classify(cfg.Mantle.MaxHeight + 1, math.huge, 20) == "Wall")
	end)

	test("parkour: wall runs need air, speed and a glancing angle, and keep your speed along the wall", function()
		expect(ParkourMath.CanWallRun(false, 20, 0, 0, 1), "glancing along a wall at speed")
		expect(not ParkourMath.CanWallRun(true, 20, 0, 0, 1), "grounded")
		expect(not ParkourMath.CanWallRun(false, 5, 0, 0, 1), "too slow")
		expect(not ParkourMath.CanWallRun(false, 0, -20, 0, 1), "straight into it")
		local vx, vz = ParkourMath.WallRunVelocity(16, -12, 0, 1)
		expect(math.abs(vx - 20) < 1e-9 and vz == 0, "turned along the wall at full speed")
		local jx, jz, jy = ParkourMath.WallJump(20, 0, 0, 1)
		expect(jx == 20 and jz == cfg.WallRun.JumpOut and jy == cfg.WallRun.JumpUp)
		expect(ParkourMath.WallRunVY(0, 196.2, 10) == cfg.WallRun.SinkCap, "sink is capped")
	end)

	test("parkour: hard landings need a timed roll, soft ones don't", function()
		expect(ParkourMath.Landing(20, math.huge) == "Land")
		expect(ParkourMath.Landing(80, 0.1) == "Roll")
		expect(ParkourMath.Landing(80, 1) == "Stumble")
		expect(math.abs(ParkourMath.HopSpeed(2, 196.2) - math.sqrt(784.8)) < 1e-9)
	end)

	test("parkour: running straight at a tall wall climbs it; a glancing run does not; flips kick out and up", function()
		expect(ParkourMath.CanWallClimb(0, -20, 0, 1), "straight in")
		expect(not ParkourMath.CanWallClimb(20, -5, 0, 1), "glancing: that is a wall run")
		expect(not ParkourMath.CanWallClimb(0, -5, 0, 1), "too slow")
		local fx, fz, fy = ParkourMath.WallFlip(0, 1)
		expect(fx == 0 and fz == cfg.WallFlip.Out and fy == cfg.WallFlip.Up)
	end)
end
