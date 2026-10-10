local Config = require("../shared/Config")
local GiftPattern = require("../shared/GiftPattern")

local P = Config.GiftPattern

local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-9
end

return function(test, expect)
	test("long tiles: a weaving line, straight in the middle, mirrored ends", function()
		local spots = GiftPattern.ForTile({ SizeX = 60, SizeZ = 12, Type = "Plain" }, 1)
		expect(#spots >= 5, "a 60-stud arm holds a line of gifts")
		for i, spot in spots do
			local mirror = spots[#spots + 1 - i]
			expect(near(spot.U, -mirror.U) and near(spot.V, mirror.V), "the two ends mirror each other")
			expect(spot.U >= -0.5 - 1e-9 and spot.U <= 0.5 + 1e-9 and math.abs(spot.V) <= 0.5, "inside the tile")
			if math.abs(spot.U) * 2 <= P.StraightMiddle then
				expect(near(spot.V, 0), "the middle runs straight")
			end
		end
		expect(spots[1].V ~= 0 and math.sign(spots[1].V) ~= math.sign(spots[2].V), "the ends weave left and right")
	end)
	test("long tiles along Z put the line on Z", function()
		local spots = GiftPattern.ForTile({ SizeX = 12, SizeZ = 60 }, 1)
		expect(near(spots[1].V, -0.5) and near(spots[#spots].V, 0.5), "runs end to end along Z")
	end)
	test("square tiles: a symmetric plus, centre first", function()
		local spots = GiftPattern.ForTile({ SizeX = 30, SizeZ = 30 }, 1)
		expect(near(spots[1].U, 0) and near(spots[1].V, 0), "centre first")
		expect((#spots - 1) % 4 == 0, "four arms of equal length")
		local sumU, sumV = 0, 0
		for _, spot in spots do
			sumU += spot.U
			sumV += spot.V
			expect(near(spot.U, 0) or near(spot.V, 0), "every gift on the plus")
		end
		expect(near(sumU, 0) and near(sumV, 0), "balanced about the centre")
	end)
	test("bigger, richer and denser tiles hold more gifts", function()
		local short = #GiftPattern.ForTile({ SizeX = 30, SizeZ = 12 }, 1)
		local long = #GiftPattern.ForTile({ SizeX = 80, SizeZ = 12 }, 1)
		local rich = #GiftPattern.ForTile({ SizeX = 80, SizeZ = 12, Type = "Rich" }, 1)
		local dense = #GiftPattern.ForTile({ SizeX = 80, SizeZ = 12 }, 1.5)
		expect(long > short and rich > long and dense > long)
		expect(GiftPattern.Spacing(nil, 100) == P.MinSpacing, "never packed tighter than MinSpacing")
	end)
	test("a round's plan shrinks to fit the cap without emptying tiles", function()
		local tiles = {}
		for i = 1, 40 do
			tiles[i] = { SizeX = 80, SizeZ = 12 }
		end
		local loose, looseTotal = GiftPattern.Plan(tiles, 1, 10000)
		local plan, total = GiftPattern.Plan(tiles, 1, 200)
		expect(looseTotal > 200 and total <= 200, string.format("fits the cap (%d -> %d)", looseTotal, total))
		for i = 1, 40 do
			expect(#plan[i] >= P.MinPerLongTile and #plan[i] <= #loose[i], "every tile keeps its pattern")
		end
	end)
end
