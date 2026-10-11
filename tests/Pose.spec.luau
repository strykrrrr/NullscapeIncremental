local Config = require("../shared/Config")
local PoseMath = require("../shared/PoseMath")

local cfg = Config.Pose

local function input(overrides)
	local i = { Speed = 0, Top = 24, Grounded = true, VY = 0, Sliding = false, Dead = false }
	for k, v in overrides or {} do
		i[k] = v
	end
	return i
end

return function(test, expect)
	test("pose states from how the body moves", function()
		expect(PoseMath.State(input()) == "Idle")
		expect(PoseMath.State(input({ Speed = 10 })) == "Move")
		expect(PoseMath.State(input({ Grounded = false, VY = 10 })) == "Air")
		expect(PoseMath.State(input({ Grounded = false, VY = -60, AirTime = 0.1 })) == "Air", "too soon to skydive")
		expect(PoseMath.State(input({ Grounded = false, VY = -60, AirTime = 1 })) == "Skydive")
		expect(PoseMath.State(input({ Sliding = true, SlideTime = 0 })) == "Slide")
		expect(PoseMath.State(input({ SlideExit = 0.1, Speed = 10 })) == "SlideExit")
		expect(PoseMath.State(input({ Skidding = true, Speed = 20 })) == "Skid")
		expect(PoseMath.State(input({ Move = "Vault", Speed = 20 })) == "Vault", "a parkour move wins")
		expect(PoseMath.State(input({ Dead = true, Move = "Vault" })) == "Dead", "dead wins over everything")
	end)

	test("a harder landing holds the landing state longer", function()
		local light, hard = PoseMath.LandSeconds(0), PoseMath.LandSeconds(1)
		expect(light == cfg.LandSeconds and hard == cfg.LandHardSeconds)
		expect(PoseMath.State(input({ LandTime = light + 0.01, LandStrength = 1 })) == "Land")
		expect(PoseMath.State(input({ LandTime = light + 0.01, LandStrength = 0.001 })) == "Idle")
		expect(PoseMath.State(input({ LandTime = 0, LandStrength = 0 })) == "Idle", "a soft touchdown has no landing")
		expect(PoseMath.LandStrength(cfg.LandMinSpeed) == 0 and PoseMath.LandStrength(cfg.LandFullSpeed) == 1)
	end)
end
