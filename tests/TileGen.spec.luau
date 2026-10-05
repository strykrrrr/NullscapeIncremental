local Config = require("../shared/Config")
local TileGen = require("../shared/TileGen")

return function(test, expect)
	test("same seed gives same layout", function()
		local a, b = TileGen.Generate(42, 5, 10), TileGen.Generate(42, 5, 10)
		for x = 1, 5 do
			for z = 1, 5 do
				expect(a.Tiles[x][z].Void == b.Tiles[x][z].Void and a.Tiles[x][z].Type == b.Tiles[x][z].Type)
			end
		end
		expect(a.Beacon.X == b.Beacon.X and a.Beacon.Z == b.Beacon.Z)
	end)
	test("layout invariants over many seeds and sizes", function()
		for width = 3, 9 do
			for seed = 1, 150 do
				local p = TileGen.Generate(seed, width, (seed % 30) + 1)
				expect(not p.Tiles[p.Spawn.X][p.Spawn.Z].Void, "spawn void")
				expect(not p.Tiles[p.Beacon.X][p.Beacon.Z].Void, "beacon void")
				expect(p.Beacon.X ~= p.Spawn.X or p.Beacon.Z ~= p.Spawn.Z or width == 1, "beacon on spawn")
				local voidNeighbours = 0
				for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
					local t = p.Tiles[p.Beacon.X + d[1]] and p.Tiles[p.Beacon.X + d[1]][p.Beacon.Z + d[2]]
					if t and t.Void then
						voidNeighbours += 1
					end
				end
				expect(voidNeighbours <= 1, "two void tiles beside beacon")
			end
		end
	end)
	test("route from spawn to beacon always exists", function()
		for seed = 1, 300 do
			local p = TileGen.Generate(seed, 7, 5)
			-- flood fill
			local seen, stack = { [p.Spawn.X * 100 + p.Spawn.Z] = true }, { p.Spawn }
			local found = false
			while #stack > 0 do
				local c = table.remove(stack)
				if c.X == p.Beacon.X and c.Z == p.Beacon.Z then
					found = true
				end
				for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
					local x, z = c.X + d[1], c.Z + d[2]
					if p.Tiles[x] and p.Tiles[x][z] and not p.Tiles[x][z].Void and not seen[x * 100 + z] then
						seen[x * 100 + z] = true
						table.insert(stack, { X = x, Z = z })
					end
				end
			end
			expect(found, "no route for seed " .. seed)
		end
	end)
	test("tile types unlock by depth", function()
		local early = TileGen.TypeWeights(1)
		expect(early.Plain == 1)
		local w = TileGen.TypeWeights(5)
		expect(w.Bounce and w.Rich and not w.Brittle and not w.Ice)
		expect(TileGen.TypeWeights(15).Gilded ~= nil)
	end)
	test("plain share falls to the floor and weights sum to 1", function()
		for _, depth in { 1, 3, 8, 12, 20, 60 } do
			local sum = 0
			for _, v in TileGen.TypeWeights(depth) do
				sum += v
			end
			expect(math.abs(sum - 1) < 1e-9, "sum at depth " .. depth)
		end
		expect(math.abs(TileGen.TypeWeights(60).Plain - Config.TileGen.PlainShareFloor) < 1e-9)
		expect(TileGen.TypeWeights(15, 0.1).Plain < TileGen.TypeWeights(15).Plain) -- Better Odds
	end)

	test("spawn and beacon tiles are always plain", function()
		for seed = 1, 200 do
			local p = TileGen.Generate(seed, 5, 30) -- deep enough that every tile type is in play
			expect(p.Tiles[p.Spawn.X][p.Spawn.Z].Type == "Plain", "spawn tile was " .. p.Tiles[p.Spawn.X][p.Spawn.Z].Type)
			expect(p.Tiles[p.Beacon.X][p.Beacon.Z].Type == "Plain")
		end
	end)

	test("flat plots are unchanged by the vertical option", function()
		local flat = TileGen.Generate(7, 9, 20, 0, 1)
		expect(flat.Tiers == 1)
		for x = 1, 9 do
			for z = 1, 9 do
				expect(flat.Tiles[x][z].Tier == 0 and flat.Tiles[x][z].Type ~= "Lift")
			end
		end
	end)
	test("small plots stay flat even if tiers are requested", function()
		expect(TileGen.Generate(7, 3, 20, 0, 3).Tiers == 1)
	end)
	test("tiered plots: spawn low, beacon on top, lift strips between tiers, route exists", function()
		for tiers = 2, 3 do
			for seed = 1, 120 do
				local p = TileGen.Generate(seed, 9, 25, 0, tiers)
				expect(p.Tiers == tiers, "tiers " .. p.Tiers)
				expect(p.Tiles[p.Spawn.X][p.Spawn.Z].Tier == 0 and not p.Tiles[p.Spawn.X][p.Spawn.Z].Void)
				expect(p.Tiles[p.Beacon.X][p.Beacon.Z].Tier == tiers - 1, "beacon must be on the top tier")
				-- every tier boundary is crossed by a full strip of solid lift pads
				for z = 1, 8 do
					local lower, upper = p.Tiles[1][z].Tier, p.Tiles[1][z + 1].Tier
					if lower < upper then
						for x = 1, 9 do
							expect(p.Tiles[x][z].Type == "Lift" and not p.Tiles[x][z].Void, "boundary row " .. z .. " must be solid lift pads")
							expect(p.Tiles[x][z + 1].Tier == upper)
						end
					end
				end
				-- tiers rise monotonically with the row
				for x = 1, 9 do
					for z = 2, 9 do
						expect(p.Tiles[x][z].Tier >= p.Tiles[x][z - 1].Tier)
					end
				end
				-- flood fill over solid tiles reaches the beacon (pads connect the bands)
				local seen, stack, found = { [p.Spawn.X * 100 + p.Spawn.Z] = true }, { p.Spawn }, false
				while #stack > 0 do
					local c = table.remove(stack)
					if c.X == p.Beacon.X and c.Z == p.Beacon.Z then found = true end
					for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
						local nx, nz = c.X + d[1], c.Z + d[2]
						if p.Tiles[nx] and p.Tiles[nx][nz] and not p.Tiles[nx][nz].Void and not seen[nx * 100 + nz] then
							seen[nx * 100 + nz] = true
							table.insert(stack, { X = nx, Z = nz })
						end
					end
				end
				expect(found, "no route to the beacon, seed " .. seed)
			end
		end
	end)
	test("tier heights and plot tiers from ruptures", function()
		local EconomyMath = require("../shared/EconomyMath")
		expect(TileGen.TierHeight(0) == 0 and TileGen.TierHeight(2) == 44)
		expect(EconomyMath.PlotTiers(0, 9) == 1 and EconomyMath.PlotTiers(1, 9) == 2 and EconomyMath.PlotTiers(2, 9) == 3)
		expect(EconomyMath.PlotTiers(9, 9) == 3, "capped at MaxTiers")
		expect(EconomyMath.PlotTiers(2, 3) == 1, "narrow plots stay flat")
	end)
end
