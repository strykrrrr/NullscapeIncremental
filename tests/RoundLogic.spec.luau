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
	test("collapse order falls edges first and covers every piece", function()
		local pieces = {}
		for index, spot in { { 0, 0 }, { 30, 0 }, { 0, 45 }, { -12, 12 }, { 60, 5 } } do
			table.insert(pieces, { Key = "p" .. index, X = spot[1], Z = spot[2] })
		end
		table.insert(pieces, { Key = "twin", X = 0, Z = 30 }) -- same distance as p2: the tie-break decides
		local order = RoundLogic.CollapseOrder(pieces, function(key)
			return if key == "twin" then 0 else 1
		end)
		expect(#order == #pieces)
		expect(order[1].Key == "p5" and order[#order].Key == "p1", "furthest first, hub-most last")
		for i = 2, #order do
			expect(order[i - 1].Distance >= order[i].Distance)
		end
		expect(order[3].Key == "twin" and order[4].Key == "p2", "ties follow the tie-break")
	end)
end
