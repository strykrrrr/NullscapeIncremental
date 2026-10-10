local BigNum = require("../shared/BigNum")
local Config = require("../shared/Config")
local EconomyMath = require("../shared/EconomyMath")
local GiftLayout = require("../shared/GiftLayout")
local RoundLogic = require("../shared/RoundLogic")

return function(test, expect)
	local cfg = Config.Round

	test("round: gift count grows with Depth and is capped", function()
		expect(RoundLogic.GiftCount(1) == cfg.GiftsBase + cfg.GiftsPerDepth)
		expect(RoundLogic.GiftCount(5) == cfg.GiftsBase + 5 * cfg.GiftsPerDepth)
		expect(RoundLogic.GiftCount(1000) == cfg.GiftsMax)
	end)

	test("round: quota is a share of the gifts placed, at least one", function()
		expect(RoundLogic.Quota(24) == math.ceil(24 * cfg.QuotaShare))
		expect(RoundLogic.Quota(1) == 1 and RoundLogic.Quota(0) == 1)
	end)

	test("round: phases only move forward along the spec", function()
		local round = RoundLogic.NewRound(3, 10)
		expect(round.Phase == "Intro" and round.Quota == 8)
		expect(not RoundLogic.AddCollected(round, 1), "no collecting in the intro")
		expect(round.Collected == 0)
		expect(not RoundLogic.StartCollapse(round, 3), "no collapse from the intro")
		expect(RoundLogic.StartGathering(round) and not RoundLogic.StartGathering(round))
		for _ = 1, 7 do
			expect(not RoundLogic.AddCollected(round, 1))
		end
		expect(RoundLogic.AddCollected(round, 1), "the 8th gift fills the quota")
		expect(not RoundLogic.AddCollected(round, 1), "quota fires once")
		expect(RoundLogic.Bank(round) == nil, "no banking while gathering")
		expect(RoundLogic.StartCollapse(round, 4) and round.GoldenTotal == 4)
		expect(not RoundLogic.StartCollapse(round, 4))
		expect(RoundLogic.AddGolden(round) and round.GoldenCollected == 1)
		expect(RoundLogic.Bank(round) == 4 and round.Phase == "Banked")
		expect(not RoundLogic.Fail(round), "a banked round cannot fail")
	end)

	test("round: a fall in the collapse fails the round, a fall while gathering does not", function()
		local round = RoundLogic.NewRound(2, 5)
		RoundLogic.StartGathering(round)
		expect(not RoundLogic.Fail(round))
		RoundLogic.AddCollected(round, 5)
		RoundLogic.StartCollapse(round, 3)
		expect(RoundLogic.Fail(round) and round.Phase == "Failed")
		expect(RoundLogic.Bank(round) == nil)
	end)

	test("round: collected never exceeds the gifts placed", function()
		local round = RoundLogic.NewRound(1, 3)
		RoundLogic.StartGathering(round)
		RoundLogic.AddCollected(round, 10)
		expect(round.Collected == 3)
	end)

	test("round: golden count, plot width and drop interval", function()
		expect(RoundLogic.GoldenCount(1) == cfg.GoldenBase)
		expect(RoundLogic.GoldenCount(10) == cfg.GoldenBase + 2)
		expect(RoundLogic.GoldenCount(999) == cfg.GoldenMax)
		expect(RoundLogic.PlotWidth(1) == cfg.PlotWidthBase)
		expect(RoundLogic.PlotWidth(1 + cfg.PlotWidthEvery) == cfg.PlotWidthBase + 1)
		expect(RoundLogic.PlotWidth(9999) == cfg.PlotWidthMax)
		expect(math.abs(RoundLogic.DropInterval(50) * 50 - cfg.CollapseSeconds) < 1e-9)
	end)

	test("round: golden gifts sit in the band of the collapse order, spread out", function()
		local slots = RoundLogic.GoldenSlots(40, 4)
		expect(#slots == 4)
		for i, index in slots do
			expect(index > 40 * cfg.GoldenBand[1] and index <= math.ceil(40 * cfg.GoldenBand[2]), "slot " .. index)
			if i > 1 then
				expect(index > slots[i - 1], "slots in order and distinct")
			end
		end
		expect(#RoundLogic.GoldenSlots(0, 3) == 0)
		for _, index in RoundLogic.GoldenSlots(2, 5) do
			expect(index >= 1 and index <= 2, "small plots still get valid slots")
		end
	end)

	test("round: collapse order goes from the far edges inward", function()
		local order = RoundLogic.CollapseOrder({
			{ Key = "near", X = 5, Z = 0 },
			{ Key = "far", X = 0, Z = 90 },
			{ Key = "mid", X = 30, Z = 30 },
		}, function()
			return 0
		end)
		expect(order[1].Key == "far" and order[2].Key == "mid" and order[3].Key == "near")
	end)

	test("gift layout: gifts follow a walkway's long axis, a plus on pads", function()
		local arm = GiftLayout.TileSpots({ SizeX = 40, SizeZ = 12 }, 1)
		expect(#arm >= 5, "a 40 stud arm holds several gifts")
		for _, spot in arm do
			expect(spot.V == 0 and spot.U >= -0.5 and spot.U <= 0.5, "on the centre line")
		end
		local pad = GiftLayout.TileSpots({ SizeX = 16, SizeZ = 16 }, 2)
		local crossing = 0
		for _, spot in pad do
			if spot.U == 0 and spot.V ~= 0 then
				crossing += 1
			end
		end
		expect(crossing > 0, "a pad gets the cross line too")
	end)

	test("gift layout: the plan takes the count asked for, spread over every tile", function()
		local tiles = {}
		for i = 1, 6 do
			tiles[i] = { SizeX = 36, SizeZ = 12 }
		end
		local plan = GiftLayout.Plan(tiles, 12)
		expect(#plan == 12)
		local seen = {}
		for _, spot in plan do
			seen[spot.Tile] = true
		end
		for i = 1, 6 do
			expect(seen[i], "tile " .. i .. " got no gift")
		end
		expect(#GiftLayout.Plan({ { SizeX = 8, SizeZ = 8 } }, 50) >= 1, "fewer spots than asked: use them all")
	end)

	test("economy: gifts pay whole numbers that grow with Depth and upgrades", function()
		local v1 = EconomyMath.GiftValue(1, {}, 0, 0)
		expect(v1 == BigNum.new(1), "Depth 1 pays 1, not 1.15")
		local v10 = BigNum.toNumber(EconomyMath.GiftValue(10, {}, 0, 0))
		expect(v10 == math.floor(1.15 ^ 10 + 0.5), "Depth 10: " .. v10)
		local upgraded = BigNum.toNumber(EconomyMath.GiftValue(10, { GiftValue = 4 }, 0, 0))
		expect(upgraded > v10 and upgraded == math.floor(upgraded), "upgrades raise value, still whole")
		local gold = BigNum.toNumber(EconomyMath.GiftValue(10, {}, 100, 0))
		expect(gold == math.floor(1.15 ^ 10 * 2 + 0.5), "100 Gold doubles gift value")
		local deep = EconomyMath.GiftValue(400, { GiftValue = 200 }, "1e6", 50)
		expect(BigNum.log10(deep) > 30, "big numbers stay BigNum")
	end)

	test("economy: Gold per golden gift, speed, reach and Embers", function()
		expect(EconomyMath.GoldPerGolden(1) == Config.Economy.GoldPerGolden)
		expect(EconomyMath.GoldPerGolden(25) == Config.Economy.GoldPerGolden + 2)
		expect(math.abs(EconomyMath.SpeedMult({ Stride = 5 }) - 1.2) < 1e-9)
		expect(EconomyMath.CollectRadius({ Magnet = 4 }) == Config.Collect.Radius + 2)
		expect(EconomyMath.EmbersFor(BigNum.Zero) == 0)
		expect(EconomyMath.EmbersFor(BigNum.new(Config.Ignite.EmberDivisor * 100)) == 10)
		expect(EconomyMath.EmbersFor(BigNum.new(10)) == 0)
	end)
end
