local Config = require("../shared/Config")
local FlowMath = require("../shared/FlowMath")

local cfg = Config.Flow

return function(test, expect)
	test("flow: moves fill the meter and chains fill it faster", function()
		local m = FlowMath.New()
		expect(FlowMath.Move(m, "Vault", 0) == cfg.Gain.Vault, "first move, no chain")
		local chained = FlowMath.Move(m, "Roll", 1)
		expect(chained == cfg.Gain.Roll * (1 + cfg.ChainBonus), "chained roll " .. chained)
		local late = FlowMath.Move(m, "Vault", 1 + cfg.ChainWindow + 0.1)
		expect(late == cfg.Gain.Vault, "chain broken")
		expect(FlowMath.Move(m, "Nope", 5) == 0)
	end)

	test("flow: held moves fill per second, slowing down drains after a moment", function()
		local m = FlowMath.New()
		FlowMath.Step(m, "WallRun", 20, 1, 1)
		expect(math.abs(m.Value - cfg.GainPerSecond.WallRun) < 1e-9)
		local before = m.Value
		FlowMath.Step(m, nil, 0, cfg.IdleDelay * 0.5, 2)
		expect(m.Value == before, "grace before the drain")
		FlowMath.Step(m, nil, 0, 1, 3)
		expect(m.Value < before, "drains when slow")
		FlowMath.Step(m, nil, 20, 1, 4)
		expect(m.SlowFor == 0, "moving again resets the idle timer")
	end)

	test("flow: the meter is clamped; stumbles hurt, falls empty it", function()
		local m = FlowMath.New()
		for i = 1, 40 do
			FlowMath.Move(m, "Roll", i * 0.5)
		end
		expect(m.Value == cfg.Max, "capped at max")
		FlowMath.Stumble(m)
		expect(m.Value == cfg.Max - cfg.Stumble)
		FlowMath.Fall(m)
		expect(m.Value == 0)
		FlowMath.Stumble(m)
		expect(m.Value == 0, "never negative")
	end)

	test("flow: tiers multiply Sparks, and a full meter is Flow State", function()
		local _, mult0 = FlowMath.Tier(0)
		local i, mult, name = FlowMath.Tier(cfg.Max)
		expect(mult0 == 1 and i == #cfg.Tiers and name == "Flow State" and mult >= 8)
		local _, mid = FlowMath.Tier(60)
		expect(mid == 3)
	end)

	test("flow: sprinting builds flow only up to the sprint cap", function()
		local m = FlowMath.New()
		for i = 1, 600 do
			FlowMath.Step(m, "Sprint", 30, 1 / 30, i / 30)
		end
		expect(math.abs(m.Value - cfg.SprintCap) < 0.5, "capped at " .. m.Value)
		FlowMath.Move(m, "Vault", 100)
		expect(m.Value > cfg.SprintCap, "moves go past it")
	end)
end
