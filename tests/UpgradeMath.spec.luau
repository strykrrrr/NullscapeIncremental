local BigNum = require("../shared/BigNum")
local Config = require("../shared/Config")
local UpgradeMath = require("../shared/UpgradeMath")

return function(test, expect)
	local paper = Config.GiftUpgradesById.WrappingPaper
	local press = Config.GiftUpgradesById.RibbonPress

	test("base cost and scaling", function()
		expect(UpgradeMath.Cost(paper, 0) == BigNum.new(10))
		expect(UpgradeMath.Cost(paper, 1) == BigNum.new(12)) -- 11.5 rounds to 12
		expect(UpgradeMath.Cost(press, 2) == BigNum.new(2250))
	end)
	test("bulk cost matches summing single buys", function()
		for _, def in Config.GiftUpgrades do
			for _, start in { 0, 7, 150 } do
				local sum = BigNum.Zero
				local n = math.min(40, UpgradeMath.Remaining(def, start))
				for i = 0, n - 1 do
					sum += UpgradeMath.Cost(def, start + i)
				end
				if n > 0 then
					local bulk = UpgradeMath.BulkCost(def, start, n)
					local diff = math.abs(BigNum.log10(bulk) - BigNum.log10(sum))
					expect(diff < 1e-3, def.Id .. " start " .. start .. " diff " .. diff)
				end
			end
		end
	end)
	test("softcap accelerates cost", function()
		local d = { BaseCost = 10, Scale = 1.15, Softcap = 100 }
		local at = BigNum.log10(UpgradeMath.Cost(d, 100))
		local past = BigNum.log10(UpgradeMath.Cost(d, 130))
		local uncapped = at + 30 * math.log10(1.15)
		expect(past > uncapped + 1, "no acceleration")
	end)
	test("max affordable never overspends and is maximal", function()
		for _, def in Config.GiftUpgrades do
			for _, budget in { "50", "5e3", "1e9", "1e40", "1e250" } do
				local n = UpgradeMath.MaxAffordable(def, 3, budget)
				expect(BigNum.atLeast(budget, UpgradeMath.BulkCost(def, 3, n)), def.Id .. " overspends")
				if n < UpgradeMath.Remaining(def, 3) then
					expect(not BigNum.atLeast(budget, UpgradeMath.BulkCost(def, 3, n + 1)), def.Id .. " not maximal " .. budget)
				end
			end
		end
	end)
	test("max level is respected", function()
		local size = Config.GiftUpgradesById.PlotSize
		expect(UpgradeMath.MaxAffordable(size, 0, "1e300") == 6)
		expect(UpgradeMath.MaxAffordable(size, 6, "1e300") == 0)
		expect(UpgradeMath.BulkCost(size, 6, 5) == BigNum.Zero)
	end)
	test("cannot afford returns 0", function()
		expect(UpgradeMath.MaxAffordable(paper, 0, 9) == 0)
		expect(UpgradeMath.MaxAffordable(paper, 0, 10) == 1)
	end)
end
