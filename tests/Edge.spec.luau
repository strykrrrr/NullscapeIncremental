local EdgeMath = require("../shared/EdgeMath")

local RULES = { Snap = 0.05, MinOverlap = 1, Band = 1, MinSegment = 1.5 }

local function pad(x, z, sx, sz, top, kind)
	return { X = x, Z = z, SizeX = sx, SizeZ = sz, TopA = top or 0, TopB = top or 0, Kind = kind or "Pad" }
end

local function total(segments)
	local sum = 0
	for _, s in segments do
		sum += s.To - s.From
	end
	return sum
end

return function(test, expect)
	test("edges: a lone pad is open all round, with caps on every corner", function()
		local p = pad(0, 0, 18, 18)
		local open = EdgeMath.OpenSegments(p, { p }, RULES)
		for _, name in { "East", "West", "North", "South" } do
			expect(#open[name] == 1 and math.abs(total(open[name]) - 18) < 1e-6, name .. " not fully open")
		end
		local a, b = EdgeMath.CornerEnds(p, "North", "East")
		expect(EdgeMath.EndOpen(open.North, a, RULES) and EdgeMath.EndOpen(open.East, b, RULES), "corner closed")
	end)

	test("edges: an arm overlapping a pad by half a stud covers that stretch (no rail through the walkway)", function()
		local p = pad(0, 0, 18, 18)
		local arm = pad(0, -32.75, 12, 47.5, 0, "Arm") -- reaches z = -9 + 0.5 = -8.5, inside the pad's north edge
		local open = EdgeMath.OpenSegments(p, { p, arm }, RULES)
		expect(#open.North == 2 and math.abs(total(open.North) - 6) < 1e-6, "north should keep 3 + 3 studs open")
		local armOpen = EdgeMath.OpenSegments(arm, { p, arm }, RULES)
		expect(#armOpen.South == 0, "the arm's end inside the pad must not get a rail")
	end)

	test("edges: a lower neighbour does not cover an edge, a launcher on the band does", function()
		local p = pad(0, 0, 18, 18)
		local low = pad(18, 0, 18, 18, -4)
		local disc = pad(0, 7.5, 6, 6, 0, "Launcher")
		local open = EdgeMath.OpenSegments(p, { p, low, disc }, RULES)
		expect(math.abs(total(open.East) - 18) < 1e-6, "a lower pad should leave the edge open")
		expect(math.abs(total(open.South) - 12) < 1e-6, "the disc should cut 6 studs out of the south rail")
	end)
end
