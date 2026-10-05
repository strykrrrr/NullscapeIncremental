local RoundLogic = require("../shared/RoundLogic")

return function(test, expect)
	test("collapse length and golden count follow the balance table", function()
		expect(RoundLogic.CollapseLength(0) == 15)
		expect(math.abs(RoundLogic.CollapseLength(50) - 20) < 1e-9)
		expect(RoundLogic.CollapseLength(1000) == 25)
		expect(RoundLogic.GoldenCount(1) == 5)
		expect(RoundLogic.GoldenCount(100) == 25)
		expect(RoundLogic.GoldenCount(10000) == 40)
	end)
	test("quota lights the beacon exactly once", function()
		local r = RoundLogic.NewRound(1)
		expect(r.Quota == 12)
		expect(not RoundLogic.AddCollected(r, 11))
		expect(RoundLogic.AddCollected(r, 1))
		expect(r.Phase == "BeaconLit")
		expect(not RoundLogic.AddCollected(r, 5)) -- no more normal gifts counted
		expect(r.Collected == 12)
	end)
	test("cannot collapse or bank before the beacon is lit", function()
		local r = RoundLogic.NewRound(3)
		expect(not RoundLogic.StartCollapse(r))
		expect(RoundLogic.Bank(r) == nil)
	end)
	test("bank straight away advances depth", function()
		local r = RoundLogic.NewRound(3)
		RoundLogic.AddCollected(r, r.Quota)
		expect(RoundLogic.Bank(r) == 4)
		expect(r.Phase == "Banked")
		expect(RoundLogic.Bank(r) == nil) -- cannot bank twice
	end)
	test("collapse spawns golden gifts then banks", function()
		local r = RoundLogic.NewRound(10)
		RoundLogic.AddCollected(r, r.Quota)
		expect(RoundLogic.StartCollapse(r))
		expect(r.GoldenSpawned == 7)
		expect(not RoundLogic.StartCollapse(r))
		expect(RoundLogic.Bank(r) == 11)
	end)
	test("collect validation is server-side radius + slack", function()
		expect(RoundLogic.CanCollect(true, 9))
		expect(RoundLogic.CanCollect(true, 10))
		expect(not RoundLogic.CanCollect(true, 10.5))
		expect(not RoundLogic.CanCollect(false, 0))
		expect(RoundLogic.CanCollect(true, 12, 8)) -- bigger Lodestone radius
	end)
	test("collapse order falls edges first and covers every solid tile", function()
		local solid = {}
		local count = 0
		for x = 1, 5 do
			for z = 1, 5 do
				solid[x .. "," .. z] = true
				count += 1
			end
		end
		local order = RoundLogic.CollapseOrder(5, solid, function(x, z) return x * 7 + z end)
		expect(#order == count)
		expect(order[1].Ring == 2 and order[#order].Ring == 0)
		for i = 2, #order do
			expect(order[i - 1].Ring >= order[i].Ring)
		end
	end)
end
