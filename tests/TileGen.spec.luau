local Config = require("../shared/Config")
local TileGen = require("../shared/TileGen")
local TileGeometry = require("../shared/TileGeometry")
local EconomyMath = require("../shared/EconomyMath")

local WIDTHS = { 3, 5, 9, 12 }
local DEPTHS = { 1, 2, 3, 5, 12, 15, 20, 45, 60 }

-- Runs `check(plot, width, depth, tiers, seed)` over a spread of plots.
local function forEachPlot(seeds: number, check)
	for _, width in WIDTHS do
		for _, depth in DEPTHS do
			for tiers = 1, 3 do
				for seed = 1, seeds do
					check(TileGen.Generate(seed * 7919 + width, width, depth, 0, tiers, false), width, depth, tiers, seed)
				end
			end
		end
	end
end

local function rectGap(a, b): number
	local dx = math.max(0, (b.X - b.SizeX / 2) - (a.X + a.SizeX / 2), (a.X - a.SizeX / 2) - (b.X + b.SizeX / 2))
	local dz = math.max(0, (b.Z - b.SizeZ / 2) - (a.Z + a.SizeZ / 2), (a.Z - a.SizeZ / 2) - (b.Z + b.SizeZ / 2))
	return math.sqrt(dx * dx + dz * dz)
end

return function(test, expect)
	test("same seed gives the same plot", function()
		local a, b = TileGen.Generate(42, 6, 20, 0, 2, false), TileGen.Generate(42, 6, 20, 0, 2, false)
		expect(#a.Pieces == #b.Pieces)
		for i, p in a.Pieces do
			local q = b.Pieces[i]
			expect(
				p.Key == q.Key
					and p.X == q.X
					and p.Z == q.Z
					and p.TopA == q.TopA
					and p.TopB == q.TopB
					and p.Type == q.Type
					and p.Kind == q.Kind
			)
		end
		expect(TileGen.Generate(43, 6, 20, 0, 2, false).Radius ~= a.Radius or #TileGen.Generate(43, 6, 20, 0, 2, false).Pieces ~= #a.Pieces)
	end)

	test("every plot generates: hub first, gifts to collect, inside the part budget and the extent", function()
		local plots = 0
		forEachPlot(10, function(plot)
			plots += 1
			expect(plot.Pieces[1].Kind == "Hub" and plot.Hub == plot.Pieces[1], "hub must be piece 1")
			local gifts = 0
			for _, p in plot.Pieces do
				if p.Gifts then
					gifts += 1
				end
			end
			expect(gifts > 0, "plot without a single gift tile")
			expect(#plot.Pieces <= Config.TileGen.MaxPieces, "over the piece budget: " .. #plot.Pieces)
			expect(plot.Radius <= Config.TileGen.MaxExtent + 1e-6, "plot reaches too far: " .. plot.Radius)
		end)
		expect(plots == #WIDTHS * #DEPTHS * 3 * 10)
	end)

	test("every piece is reachable from the hub and can get back, with base movement", function()
		forEachPlot(10, function(plot, width, depth, tiers, seed)
			local ok, bad = TileGeometry.Reachability(plot)
			expect(ok, string.format("w%d d%d t%d s%d unreachable: %s", width, depth, tiers, seed, table.concat(bad, ",")))
			expect(
				plot.Removed == 0,
				string.format("w%d d%d t%d s%d: the safety net dropped %d islands", width, depth, tiers, seed, plot.Removed)
			)
		end)
	end)

	test("islands are never closer than the clearance, except joined pieces", function()
		forEachPlot(4, function(plot)
			for i, a in plot.Pieces do
				for j = i + 1, #plot.Pieces do
					local b = plot.Pieces[j]
					local joined = a.Island == b.Island
						or a.Kind == "Bridge"
						or b.Kind == "Bridge"
						or a.Kind == "Launcher"
						or b.Kind == "Launcher"
					if not joined then
						expect(
							rectGap(a, b) >= Config.TileGen.Clearance - 1e-6,
							string.format("%s and %s are %.2f apart", a.Key, b.Key, rectGap(a, b))
						)
					end
				end
			end
		end)
	end)

	test("a starter island is always a plain jump from the hub", function()
		forEachPlot(6, function(plot)
			local nearest, gifts = math.huge, false
			for _, p in plot.Pieces do
				if p.Island == 2 then
					nearest = math.min(nearest, rectGap(plot.Hub, p))
					gifts = gifts or p.Gifts
					if p.Kind ~= "Launcher" and p.TopA == p.TopB then
						expect(math.abs(p.TopA - plot.Hub.TopA) <= Config.TileGen.JumpRise + 1e-6, "starter needs more than a plain jump")
					end
				end
			end
			expect(nearest <= Config.TileGen.GapMax + 1e-6, "starter island is not next to the hub: " .. nearest)
			expect(gifts, "starter island has no gift tile")
		end)
	end)

	test("features unlock by depth", function()
		forEachPlot(6, function(plot, _, depth, tiers)
			for _, p in plot.Pieces do
				if depth < Config.TileGen.Unlocks.Ramps then
					expect(p.TopA == p.TopB or p.Kind == "Bridge", "slope before ramps unlock")
				end
				if depth < Config.TileGen.Unlocks.Bounce then
					expect(p.Type ~= "Bounce", "bounce pad before the unlock")
				end
				if depth < Config.TileGen.Unlocks.Beams then
					expect(p.Kind ~= "Bridge", "bridge before beams unlock")
				end
				if depth < Config.TileGen.Unlocks.Rails then
					expect(p.Style ~= "Rail", "rail before the unlock")
				end
				if depth < Config.TileGen.Unlocks.Ice then
					expect(p.Type ~= "Ice", "ice before the unlock")
				end
				if depth < Config.TileGen.Unlocks.Spires and tiers == 1 then
					expect(p.Type ~= "Lift", "lift pad outside spires and tiers")
				end
			end
		end)
	end)

	test("deeper plots actually use the new features", function()
		local seen = { Ramp = false, Steps = false, Bounce = false, Beam = false, Rail = false, Lift = false, Ice = false }
		for seed = 1, 60 do
			for _, p in TileGen.Generate(seed * 31, 9, 60, 0, 1, false).Pieces do
				seen[p.Style] = true
				seen[p.Type] = true
			end
			for _, p in TileGen.Generate(seed * 17, 9, 5, 0, 1, false).Pieces do
				seen.Beam = seen.Beam or p.Style == "Beam" -- rails replace beams once they unlock
			end
		end
		for name, used in seen do
			expect(used, name .. " never appeared on deep plots")
		end
	end)

	test("Rupture tiers add higher islands reached by lift pads", function()
		local highest = 0
		for seed = 1, 40 do
			local plot = TileGen.Generate(seed * 13, 9, 10, 0, 3, false)
			expect(plot.Tiers == 3)
			for _, p in plot.Pieces do
				highest = math.max(highest, p.Tier)
				if p.Tier > 0 then
					expect(
						p.TopA >= Config.TileGen.HubTop + Config.TileGen.MinTop + Config.Vertical.TierHeight - 1e-6,
						"upper tier island sits too low"
					)
				end
			end
		end
		expect(highest == 2, "tier 3 islands never appeared")
	end)

	test("a Warden arena is just one big flat hub", function()
		local arena = TileGen.Generate(5, 9, 100, 0, 1, true)
		expect(#arena.Pieces == 1 and arena.Hub.SizeX == Config.TileGen.ArenaSize and arena.Hub.TopA == arena.Hub.TopB)
	end)

	test("plot size adds islands", function()
		local function islands(width)
			local total = 0
			for seed = 1, 20 do
				local seen, n = {}, 0
				for _, p in TileGen.Generate(seed, width, 1, 0, 1, false).Pieces do
					if not seen[p.Island] then
						seen[p.Island] = true
						n += 1
					end
				end
				total += n
			end
			return total
		end
		expect(islands(3) < islands(6) and islands(6) < islands(9), "more Plot Size must mean more islands")
	end)

	test("surface height follows slopes and PieceAt picks the highest piece below the limit", function()
		local ramp = { X = 0, Z = 0, SizeX = 20, SizeZ = 8, TopA = 0, TopB = 4, Axis = "X", Sign = 1 }
		expect(
			TileGeometry.SurfaceY(ramp, -10, 0) == 0 and TileGeometry.SurfaceY(ramp, 10, 0) == 4 and TileGeometry.SurfaceY(ramp, 0, 0) == 2
		)
		local back = { X = 0, Z = 0, SizeX = 20, SizeZ = 8, TopA = 0, TopB = 4, Axis = "X", Sign = -1 }
		expect(TileGeometry.SurfaceY(back, 10, 0) == 0 and TileGeometry.SurfaceY(back, -10, 0) == 4)
		local low = { Key = "low", X = 0, Z = 0, SizeX = 10, SizeZ = 10, TopA = 0, TopB = 0, Axis = "X", Sign = 1 }
		local high = { Key = "high", X = 0, Z = 0, SizeX = 10, SizeZ = 10, TopA = 8, TopB = 8, Axis = "X", Sign = 1 }
		local plot = { Pieces = { low, high } }
		expect(TileGeometry.PieceAt(plot, 0, 0, 20).Key == "high")
		expect(TileGeometry.PieceAt(plot, 0, 0, 5).Key == "low", "a piece above the limit is not underfoot")
		expect(TileGeometry.PieceAt(plot, 0, 0, 20, function(p)
			return p.Key ~= "high"
		end).Key == "low", "fallen pieces are skipped")
		expect(TileGeometry.PieceAt(plot, 50, 0, 20) == nil)
	end)

	test("jump reach shrinks with height and is out of reach above the apex", function()
		local flat, up, down = TileGeometry.JumpReach(0), TileGeometry.JumpReach(4), TileGeometry.JumpReach(-8)
		expect(flat > up and down > flat, "reach: down > flat > up")
		expect(
			TileGeometry.JumpReach(Config.TileGen.JumpRise) >= Config.TileGen.GapMax + 0.5,
			"a normal jump covers the biggest placed gap"
		)
		expect(TileGeometry.JumpReach(30) < 0, "above the apex is out of reach")
		expect(
			TileGeometry.JumpReach(Config.TileGen.BounceRise, Config.Gifts.BounceVelocity) >= Config.TileGen.GapMax + 0.5,
			"a bounce pad clears its rise"
		)
		expect(
			TileGeometry.JumpReach(Config.Vertical.TierHeight, Config.Vertical.PadVelocity) >= Config.TileGen.GapMax + 0.5,
			"a lift pad clears a tier"
		)
	end)

	test("reachability reports an island that is too far to jump to", function()
		local plot = TileGen.Generate(9, 3, 1, 0, 1, false)
		local stray = table.clone(plot.Pieces[2])
		stray.Key, stray.Island, stray.X, stray.Z, stray.Kind = "stray", 99, 900, 900, "Pad"
		table.insert(plot.Pieces, stray)
		local ok, bad = TileGeometry.Reachability(plot)
		expect(not ok and table.find(bad, "stray") ~= nil)
	end)

	test("tile types: bounce is placed on purpose, never rolled", function()
		for _, depth in { 1, 5, 20 } do
			expect(TileGen.TypeWeights(depth).Bounce == nil)
		end
		expect(TileGen.TypeWeights(1).Plain == 1)
		expect(TileGen.TypeWeights(5).Rich and not TileGen.TypeWeights(5).Brittle and not TileGen.TypeWeights(5).Ice)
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

	test("plot tiers from Ruptures", function()
		expect(EconomyMath.PlotTiers(0, 9) == 1 and EconomyMath.PlotTiers(1, 9) == 2 and EconomyMath.PlotTiers(2, 9) == 3)
		expect(EconomyMath.PlotTiers(9, 9) == 3, "capped at MaxTiers")
		expect(EconomyMath.PlotTiers(2, 3) == 1, "narrow plots stay flat")
	end)

	test("unlock list follows the depth", function()
		expect(#TileGen.Unlocks(1) == 0)
		local at20 = TileGen.Unlocks(20)
		expect(table.find(at20, "Spires") and table.find(at20, "Rails") and table.find(at20, "Ramps"))
	end)
end
