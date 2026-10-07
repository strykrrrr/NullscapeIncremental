local Config = require("../shared/Config")
local TileGen = require("../shared/TileGen")
local TileGeometry = require("../shared/TileGeometry")
local TilePieces = require("../shared/TilePieces")
local Random = require("./RandomShim")
local EconomyMath = require("../shared/EconomyMath")
local GiftMath = require("../shared/GiftMath")
local GiftPattern = require("../shared/GiftPattern")

local WIDTHS = { 3, 5, 9, 12 }
local DEPTHS = { 1, 2, 3, 5, 12, 15, 20, 45, 60 }

-- Runs `check(plot, width, depth, tiers, seed, minSpots)` over a spread of plots. Every other seed asks for the round's
-- gift spots (GiftMath.RoundCount), so big plots with extra islands pass every structural check too.
local function forEachPlot(seeds: number, check)
	for _, width in WIDTHS do
		for _, depth in DEPTHS do
			for tiers = 1, 3 do
				for seed = 1, seeds do
					local minSpots = if seed % 2 == 0 then GiftMath.RoundCount(depth) else 0
					local plot = TileGen.Generate(seed * 7919 + width, width, depth, 0, tiers, false, minSpots)
					check(plot, width, depth, tiers, seed, minSpots)
				end
			end
		end
	end
end

-- True when a and b are the two ends of one of the plot's planned links.
local function isLink(plot, a, b): boolean
	for _, link in plot.Links do
		if (link[1] == a.Key and link[2] == b.Key) or (link[1] == b.Key and link[2] == a.Key) then
			return true
		end
	end
	return false
end

-- True when launcher `l` sits on tile `t` (same island, centre inside its rectangle).
local function sitsOn(l, t): boolean
	local x0, x1, z0, z1 = TileGeometry.Bounds(t)
	return l.Island == t.Island and l.X > x0 and l.X < x1 and l.Z > z0 and l.Z < z1
end

-- True when launcher `l` points (Axis, Sign) toward tile `t`.
local function aimsAt(l, t): boolean
	local delta = if l.Axis == "X" then t.X - l.X else t.Z - l.Z
	return delta * l.Sign > 0
end

-- A launcher on tile `from` aimed at tile `to`, if any.
local function launcherToward(plot, from, to)
	for _, p in plot.Pieces do
		if p.Kind == "Launcher" and sitsOn(p, from) and aimsAt(p, to) then
			return p
		end
	end
	return nil
end

-- True when a long piece (Config.TileGen.EndToEndRatio) lies end to end on one line with another long piece on the
-- same axis, or with an island pad.
local function endToEnd(a, b): boolean
	local ratio = Config.TileGen.EndToEndRatio
	local function longAxis(p)
		local long, short = math.max(p.SizeX, p.SizeZ), math.min(p.SizeX, p.SizeZ)
		return if long >= ratio * short then (if p.SizeX > p.SizeZ then "X" else "Z") else nil
	end
	local axis = longAxis(a) or longAxis(b)
	local other = if longAxis(a) then b else a
	if not axis or (longAxis(other) ~= axis and not (longAxis(other) == nil and other.Kind == "Pad")) then
		return false
	end
	local ax0, ax1, az0, az1 = TileGeometry.Bounds(a)
	local bx0, bx1, bz0, bz1 = TileGeometry.Bounds(b)
	local overlapX, overlapZ = math.min(ax1, bx1) - math.max(ax0, bx0), math.min(az1, bz1) - math.max(az0, bz0)
	return if axis == "X" then overlapZ > 0 and overlapX <= 0 else overlapX > 0 and overlapZ <= 0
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
		forEachPlot(10, function(plot, _width, _depth, _tiers, _seed, minSpots)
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
			local limit = if minSpots > 0 then Config.TileGen.MaxExtentCap else Config.TileGen.MaxExtent
			expect(plot.Radius <= limit + 1e-6, "plot reaches too far: " .. plot.Radius)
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

	test("pieces of different islands keep their distance, except links and joined pieces", function()
		local cfg = Config.TileGen
		forEachPlot(4, function(plot)
			for i, a in plot.Pieces do
				for j = i + 1, #plot.Pieces do
					local b = plot.Pieces[j]
					local joined = a.Group == b.Group
						or a.Kind == "Bridge"
						or b.Kind == "Bridge"
						or a.Kind == "Launcher"
						or b.Kind == "Launcher"
						or isLink(plot, a, b)
					if not joined then
						local gap = rectGap(a, b)
						expect(gap >= cfg.Clearance - 1e-6, string.format("%s and %s are %.2f apart", a.Key, b.Key, gap))
						expect(
							gap >= cfg.ParallelClearance - 1e-6 or TileGeometry.SideOverlap(a, b) < cfg.ParallelOverlap,
							string.format("%s and %s run side by side %.2f apart", a.Key, b.Key, gap)
						)
						expect(
							gap >= cfg.EndToEndClearance - 1e-6 or not endToEnd(a, b),
							string.format("%s and %s lie end to end %.2f apart", a.Key, b.Key, gap)
						)
					end
				end
			end
		end)
	end)

	test("every island has one planned link: a jumpable gap, facing, never side by side", function()
		local cfg = Config.TileGen
		forEachPlot(4, function(plot)
			local byKey, linked = {}, {}
			for _, p in plot.Pieces do
				byKey[p.Key] = p
			end
			for _, link in plot.Links do
				local a, b = byKey[link[1]], byKey[link[2]]
				expect(a and b, "link to a missing piece")
				-- Spire tiers (one group) climb diagonally round their core by lift pad; the reachability test covers those.
				-- A gap wider than a plain jump is a far link: a launcher on each end, each aimed at the other tile.
				local gap = rectGap(a, b)
				local farMax = TileGeometry.JumpReach(0, Config.Gifts.BounceVelocity) - cfg.GapSafety - 0.5
				expect(a.Group == b.Group or (gap >= cfg.GapMin - 1e-6 and gap <= farMax + 1e-6), string.format("link gap %.2f", gap))
				if a.Group ~= b.Group and gap > cfg.GapMax + 1e-6 then
					expect(
						launcherToward(plot, a, b) and launcherToward(plot, b, a),
						string.format("far link (%.2f) without a launcher at each end facing the other tile", gap)
					)
				end
				if a.Group ~= b.Group then
					expect(math.abs(a.TopA - b.TopA) >= cfg.JumpRiseMin - 1e-6, "level link: the two tiles read as one floor")
				end
				expect(TileGeometry.SideOverlap(a, b) <= cfg.LinkMaxOverlap + 1e-6, "link tiles lie side by side")
				linked[b.Island] = true
			end
			for _, p in plot.Pieces do
				expect(p.Island == 1 or linked[p.Island], "island " .. p.Island .. " has no link")
			end
		end)
	end)

	test("the hub stands alone and stays the high point", function()
		local cfg = Config.TileGen
		forEachPlot(4, function(plot, _, _, tiers)
			local hubLinked = {}
			for _, link in plot.Links do
				if link[1] == plot.Hub.Key then
					hubLinked[link[2]] = true
				end
			end
			local count = 0
			for _ in hubLinked do
				count += 1
			end
			expect(count <= cfg.HubLinks, "too many islands linked to the hub: " .. count)
			local islandOf = {}
			for _, p in plot.Pieces do
				if hubLinked[p.Key] then
					islandOf[p.Island] = true
				end
			end
			for _, p in plot.Pieces do
				if p.Kind ~= "Hub" and p.Kind ~= "Launcher" and p.Kind ~= "Bridge" and not islandOf[p.Island] then
					expect(rectGap(plot.Hub, p) >= cfg.HubClearance - 1e-6, "a piece crowds the hub: " .. p.Key)
				end
				local spireTier = p.Group ~= p.Island
				if p.Tier == 0 and p.Kind ~= "Hub" and p.Kind ~= "Launcher" and not spireTier and tiers >= 1 then
					expect(math.max(p.TopA, p.TopB) < plot.Hub.TopA, "a ground-tier piece is level with or above the hub")
				end
			end
		end)
	end)

	test("every launcher aims at a tile it is linked to", function()
		forEachPlot(3, function(plot)
			local byKey = {}
			for _, p in plot.Pieces do
				byKey[p.Key] = p
			end
			for _, l in plot.Pieces do
				if l.Kind == "Launcher" then
					local aimed = false
					for _, link in plot.Links do
						local a, b = byKey[link[1]], byKey[link[2]]
						aimed = aimed or (sitsOn(l, a) and aimsAt(l, b)) or (sitsOn(l, b) and aimsAt(l, a))
					end
					expect(aimed, "launcher " .. l.Key .. " does not face the tile it links to")
				end
			end
		end)
	end)

	test("a link never joins two long pieces end to end", function()
		local ratio = Config.TileGen.EndToEndRatio
		local function longAxis(p)
			local long, short = math.max(p.SizeX, p.SizeZ), math.min(p.SizeX, p.SizeZ)
			return if long >= ratio * short then (if p.SizeX > p.SizeZ then "X" else "Z") else nil
		end
		forEachPlot(3, function(plot)
			local byKey = {}
			for _, p in plot.Pieces do
				byKey[p.Key] = p
			end
			for _, link in plot.Links do
				local a, b = byKey[link[1]], byKey[link[2]]
				local ax0, ax1, az0, az1 = TileGeometry.Bounds(a)
				local bx0, bx1, bz0, bz1 = TileGeometry.Bounds(b)
				local apartX = math.max(bx0 - ax1, ax0 - bx1) > 0
				local axis = if apartX then "X" else "Z"
				expect(not (longAxis(a) == axis and longAxis(b) == axis), "long pieces joined end to end")
			end
		end)
	end)

	test("no spine of islands lines up through the hub", function()
		local cfg = Config.TileGen
		forEachPlot(4, function(plot)
			local onX, onZ = 0, 0
			for _, p in plot.Pieces do
				if p.Kind == "Pad" and p.Group == p.Island and p.Tier == 0 then
					onX += if math.abs(p.Z) < cfg.AxisBand then 1 else 0
					onZ += if math.abs(p.X) < cfg.AxisBand then 1 else 0
				end
			end
			expect(onX <= cfg.AxisLineMax and onZ <= cfg.AxisLineMax, string.format("%d / %d islands on the hub's lines", onX, onZ))
		end)
	end)

	test("the hub stays central: islands fill the quarters round it", function()
		for _, case in { { 1, 3 }, { 3, 5 }, { 25, 6 }, { 60, 9 } } do
			local quarters, offset, n = 0, 0, 60
			for seed = 1, n do
				local plot = TileGen.Generate(seed * 13, case[2], case[1], 0, 1, false)
				local sx, sz, pads, seen = 0, 0, 0, {}
				for _, p in plot.Pieces do
					if p.Kind == "Pad" and p.Group == p.Island then
						sx, sz, pads = sx + p.X, sz + p.Z, pads + 1
						seen[(if p.X >= 0 then 1 else 2) + (if p.Z >= 0 then 0 else 2)] = true
					end
				end
				for _ in seen do
					quarters += 1
				end
				offset += math.sqrt((sx / pads) ^ 2 + (sz / pads) ^ 2) / plot.Radius
			end
			expect(quarters / n >= 3.4, string.format("Depth %d: islands use only %.2f quarters", case[1], quarters / n))
			expect(offset / n <= 0.3, string.format("Depth %d: islands sit off to one side (%.2f of the radius)", case[1], offset / n))
		end
	end)

	test("on small plots the second hub link sits opposite the starter", function()
		local cfg = Config.TileGen
		local opposite, plots = 0, 0
		for seed = 1, 200 do
			local plot = TileGen.Generate(seed * 31, cfg.OppositeFirstWidth, 1, 0, 1, false)
			local byKey, sides = {}, {}
			for _, p in plot.Pieces do
				byKey[p.Key] = p
			end
			for _, link in plot.Links do
				local a, b = byKey[link[1]], byKey[link[2]]
				if a.Kind == "Hub" then
					table.insert(sides, if math.abs(b.X) > math.abs(b.Z) then "X" else "Z")
				end
			end
			if #sides >= 2 then
				plots += 1
				opposite += if sides[1] == sides[2] then 1 else 0
			end
		end
		expect(plots > 150 and opposite / plots >= 0.75, string.format("only %d of %d plots link both ways", opposite, plots))
	end)

	test("about half the plots past the unlock get a spire", function()
		for _, case in { { 3, 20 }, { 6, 25 }, { 9, 40 } } do
			local with = 0
			for seed = 1, 200 do
				with += if #TileGen.Generate(seed * 17, case[1], case[2], 0, 1, false).Spires > 0 then 1 else 0
			end
			expect(with >= 70 and with <= 130, string.format("w%d d%d: %d of 200 plots have a spire", case[1], case[2], with))
		end
	end)

	test("no island is tucked inside another island's footprint", function()
		forEachPlot(3, function(plot)
			local groups = {}
			for _, p in plot.Pieces do
				if p.Kind ~= "Bridge" and p.Kind ~= "Launcher" then
					local x0, x1, z0, z1 = TileGeometry.Bounds(p)
					local g = groups[p.Group] or { X0 = x0, X1 = x1, Z0 = z0, Z1 = z1 }
					g.X0, g.X1, g.Z0, g.Z1 = math.min(g.X0, x0), math.max(g.X1, x1), math.min(g.Z0, z0), math.max(g.Z1, z1)
					if not g.Pad and (p.Kind == "Pad" or p.Kind == "Hub") then
						g.Pad = p
					end
					groups[p.Group] = g
				end
			end
			for ga, a in groups do
				for gb, b in groups do
					if ga ~= gb and a.Pad then
						local x, z = a.Pad.X, a.Pad.Z
						expect(not (x > b.X0 and x < b.X1 and z > b.Z0 and z < b.Z1), "island " .. ga .. " sits inside island " .. gb)
					end
				end
			end
		end)
	end)

	test("islands spread around the hub", function()
		local used, plots = 0, 0
		for seed = 1, 60 do
			local seen = {}
			for _, p in TileGen.Generate(seed * 13, 5, 3, 0, 1, false).Pieces do
				if p.Kind == "Pad" then
					seen[math.floor((math.atan2(p.Z, p.X) + math.pi) / (2 * math.pi) * 4) + 1] = true
				end
			end
			for _ in seen do
				used += 1
			end
			plots += 1
		end
		expect(used / plots >= 2.8, string.format("islands use only %.2f of 4 directions on average", used / plots))
	end)

	test("every island shape appears, and gentle ramps carry gifts while steps never do", function()
		local cfg = Config.TileGen
		local seen = { Long = false, Bend = false, Ramp = false }
		for seed = 1, 60 do
			for _, p in TileGen.Generate(seed * 29, 9, 30, 0, 1, false).Pieces do
				if p.Kind == "Pad" and p.SizeX ~= p.SizeZ then
					seen.Long = true
				end
				if p.Style == "Steps" then
					expect(not p.Gifts, "gifts on steps")
				elseif p.Style == "Ramp" and p.Kind == "Arm" then
					local length = if p.Axis == "X" then p.SizeX else p.SizeZ
					expect(p.Gifts == (math.abs(p.TopB - p.TopA) / length <= cfg.GiftSlopeMax), "ramp gift rule")
					seen.Ramp = seen.Ramp or p.Gifts
				end
			end
		end
		for seed = 1, 200 do
			local shape = TilePieces.Island(Random.new(seed), 1, function()
				return "Plain"
			end)
			local arms = 0
			for _, p in shape do
				arms += if p.Kind == "Arm" then 1 else 0
			end
			-- A Bend is the only shape with exactly two arms that do not both touch the pad.
			if arms == 2 and TileGeometry.GapBetween(shape[1], shape[3]) > 0 then
				seen.Bend = true
			end
		end
		for name, ok in seen do
			expect(ok, name .. " never appeared")
		end
	end)

	test("spire tiers spiral around a core next to their base", function()
		local cfg = Config.TileGen
		local spires = 0
		for seed = 1, 40 do
			local plot = TileGen.Generate(seed * 7, 9, 40, 0, 1, false)
			local groups = {}
			for _, p in plot.Pieces do
				if p.Kind == "Pad" then
					groups[p.Group] = groups[p.Group] or {}
					table.insert(groups[p.Group], p)
				end
			end
			for _, pads in groups do
				if #pads == #cfg.SpireTiers then
					spires += 1
					local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
					for _, p in pads do
						local a0, a1, b0, b1 = TileGeometry.Bounds(p)
						x0, x1, z0, z1 = math.min(x0, a0), math.max(x1, a1), math.min(z0, b0), math.max(z1, b1)
					end
					local footprint = 2 * (cfg.SpireCore + cfg.SpireTiers[1]) + 1e-6
					expect(x1 - x0 <= footprint and z1 - z0 <= footprint, "spire spreads out instead of climbing")
				end
			end
		end
		expect(spires > 0, "no spire was ever built")
		local listed = 0
		for seed = 1, 40 do
			listed += #TileGen.Generate(seed * 7, 9, 40, 0, 1, false).Spires
		end
		expect(listed == spires, "every spire is listed for its core column")
	end)

	test("a starter island sits StarterDrop below the hub, one jump (or bounce pad) away", function()
		local cfg = Config.TileGen
		forEachPlot(6, function(plot)
			local nearest, gifts, pad = math.huge, false, false
			for _, p in plot.Pieces do
				if p.Island == 2 then
					nearest = math.min(nearest, rectGap(plot.Hub, p))
					gifts = gifts or p.Gifts
					if p.Kind == "Launcher" then
						pad = pad or aimsAt(p, plot.Hub)
					end
				end
			end
			for _, link in plot.Links do
				if link[1] == plot.Hub.Key then
					for _, p in plot.Pieces do
						if p.Key == link[2] and p.Island == 2 then
							expect(math.abs(plot.Hub.TopA - p.TopA - cfg.StarterDrop) < 1e-6, "starter is not StarterDrop below the hub")
						end
					end
				end
			end
			expect(cfg.StarterDrop <= cfg.JumpRise or pad, "starter has no bounce pad facing the hub")
			expect(nearest <= Config.TileGen.GapMax + 1e-6, "starter island is not next to the hub: " .. nearest)
			for _, p in plot.Pieces do
				if p.Island == 2 and p.Kind == "Pad" then
					expect(p.TopA < plot.Hub.TopA, "the hub must stand above the starter island")
				end
			end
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

	test("side overlap measures pieces lying side by side", function()
		local a = { X = 0, Z = 0, SizeX = 40, SizeZ = 6 }
		expect(TileGeometry.SideOverlap(a, { X = 10, Z = 12, SizeX = 40, SizeZ = 6 }) == 30, "parallel along X")
		expect(TileGeometry.SideOverlap(a, { X = 40, Z = 0, SizeX = 20, SizeZ = 20 }) == 6, "end to end")
		expect(TileGeometry.SideOverlap(a, { X = 40, Z = 40, SizeX = 10, SizeZ = 10 }) == 0, "diagonal")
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
			TileGeometry.JumpReach(Config.TileGen.JumpRise) - Config.TileGen.GapSafety >= Config.TileGen.GapMin,
			"a normal jump up JumpRise still covers the smallest link gap"
		)
		expect(TileGeometry.JumpReach(0) - Config.TileGen.GapSafety >= Config.TileGen.GapMax, "a level jump covers GapMax")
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
		local at1 = TileGen.Unlocks(1)
		expect(#at1 == 1 and at1[1] == "Bounce", "only bounce pads from the start")
		local at20 = TileGen.Unlocks(20)
		expect(table.find(at20, "Spires") and table.find(at20, "Rails") and table.find(at20, "Ramps"))
	end)
	test("tile count scales with the round: the plot holds the round's gifts, up to the island budget", function()
		local short, total = 0, 0
		for _, depth in { 1, 5, 10, 20, 30 } do
			local need = GiftMath.RoundCount(depth)
			for seed = 1, 12 do
				local plot = TileGen.Generate(seed * 104729, 9, depth, 0, 1, false, need)
				local spots = GiftPattern.SpotsOn(plot.Pieces)
				local islands = 0
				for _, p in plot.Pieces do
					islands = math.max(islands, p.Island)
				end
				total += 1
				-- Enough spots, or the island / piece budget stopped it.
				local budget = islands - 1 >= Config.TileGen.MaxIslands
					or #plot.Pieces >= Config.TileGen.MaxPieces - Config.TileGen.PieceReserve
				short += if spots < need and not budget then 1 else 0
				expect(plot.Removed == 0, "a big plot dropped an unreachable island")
				expect(#plot.Pieces <= Config.TileGen.MaxPieces, "over the piece budget: " .. #plot.Pieces)
			end
		end
		-- Placement can run out of room before the budget (crowded rings): allow a few, never most.
		expect(short <= total // 10, string.format("%d of %d big plots held fewer spots than the round needs", short, total))
		local small = TileGen.Generate(7, 9, 1, 0, 1, false, GiftMath.RoundCount(1))
		local plain = TileGen.Generate(7, 9, 1, 0, 1, false)
		expect(#small.Pieces == #plain.Pieces, "a round its Plot Size already covers gets no extra islands")
	end)
end
