local BigNum = require("../shared/BigNum")
local EconomyMath = require("../shared/EconomyMath")

return function(test, expect)
	test("fresh player earns 1 gift per gift at depth 1", function()
		local levels = {}
		local pipeline = EconomyMath.BuildGiftPipeline(levels, 0)
		expect(EconomyMath.GiftValue(levels, pipeline) == BigNum.new(1))
	end)
	test("wrapping paper and ribbon press stack", function()
		local levels = { WrappingPaper = 4, RibbonPress = 2 }
		local pipeline = EconomyMath.BuildGiftPipeline(levels, 0)
		expect(EconomyMath.GiftValue(levels, pipeline) == BigNum.new(11)) -- 5 * 1.5^2 = 11.25
	end)
	test("depth scaling is 1.08^depth", function()
		local pipeline = EconomyMath.BuildGiftPipeline({}, 100)
		local v = EconomyMath.GiftValue({}, pipeline)
		expect(math.abs(BigNum.toNumber(v) - 2200) < 100, tostring(BigNum.toNumber(v))) -- doc: ~x2,200
	end)
	test("spawn interval floors at 0.1s", function()
		expect(math.abs(EconomyMath.SpawnInterval({}) - 1.5) < 1e-9)
		expect(EconomyMath.SpawnInterval({ QuickSpawn = 53 }) == 0.1)
	end)
	test("plot width caps at 9 and quota caps at 300", function()
		expect(EconomyMath.PlotWidth({ PlotSize = 6 }) == 9)
		expect(EconomyMath.PlotWidth({ PlotSize = 99 }) == 9)
		expect(EconomyMath.RoundQuota(1) == 12)
		expect(EconomyMath.RoundQuota(1000) == 300)
	end)
end
