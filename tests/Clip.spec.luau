local Config = require("../shared/Config")
local ClipMath = require("../shared/ClipMath")
local PoseMath = require("../shared/PoseMath")

local cfg = Config.Clips

local function input(overrides)
	local i = { Speed = 0, Top = 24, Phase = 0, BreathPhase = 0, Time = 0, Frame = 0, Grounded = true, VY = 0 }
	for k, v in overrides or {} do
		i[k] = v
	end
	return i
end

return function(test, expect)
	test("every clip ClipMath can choose has an asset id", function()
		for _, case in
			{
				{ "Idle", {} },
				{ "Move", { Speed = 5 } },
				{ "Move", { Speed = 30 } },
				{ "Air", { VY = 10 } },
				{ "Air", { VY = -10 } },
				{ "Skydive", {} },
				{ "Land", { LandStrength = 0.5 } },
				{ "Roll", {} },
				{ "Slide", { SlideTime = 0 } },
				{ "Slide", { SlideTime = 1 } },
				{ "SlideExit", { Speed = 20 } },
				{ "Skid", { Speed = 20 } },
				{ "WallRun", { WallSide = 1 } },
				{ "WallRun", { WallSide = -1 } },
				{ "WallFlip", {} },
				{ "Vault", {} },
			}
		do
			local choice = ClipMath.Choose(case[1], input(case[2]))
			expect(choice ~= nil and cfg.Ids[choice.Name] ~= nil, case[1] .. " has no clip")
		end
	end)

	test("moves without their own clip borrow the nearest one", function()
		local borrowed = { Mantle = "Vault", WallClimb = "Run", Stumble = "Land", Dead = "Fall" }
		for state, clip in borrowed do
			expect(ClipMath.Choose(state, input()).Name == clip, state .. " should play " .. clip)
		end
	end)

	test("walk below the threshold, run above, playback within limits", function()
		local slow = ClipMath.Choose("Move", input({ Speed = cfg.WalkRunSpeed - 1 })) :: ClipMath.Choice
		local fast = ClipMath.Choose("Move", input({ Speed = 100 })) :: ClipMath.Choice
		local crawl = ClipMath.Choose("Move", input({ Speed = 1 })) :: ClipMath.Choice
		expect(slow.Name == "Walk" and fast.Name == "Run", "walk/run split")
		expect(fast.Rate == cfg.MaxRate and crawl.Rate == cfg.MinRate, "rate clamped")
	end)

	test("rising plays the jump, falling the fall loop", function()
		expect((ClipMath.Choose("Air", input({ VY = 20 })) :: ClipMath.Choice).Name == "Jump")
		expect((ClipMath.Choose("Air", input({ VY = -5 })) :: ClipMath.Choice).Name == "Fall")
	end)

	test("a harder landing plays the landing clip over a longer time", function()
		local light = ClipMath.Choose("Land", input({ LandStrength = 0.1 })) :: ClipMath.Choice
		local hard = ClipMath.Choose("Land", input({ LandStrength = 1 })) :: ClipMath.Choice
		expect((hard.Seconds :: number) > (light.Seconds :: number), "hard landing lasts longer")
		expect(hard.Seconds == PoseMath.LandSeconds(1), "matches the landing state's length")
	end)
end
