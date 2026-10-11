-- EdgeMath: which stretches of a flat tile's four edges face the void (pure maths, no Instances).
-- A stretch is covered when another piece at the same height reaches across that edge (touching or overlapping it,
-- as TileGen arms do where they meet a pad), or when a launcher disc sits on the edge band. Only the open stretches
-- get trim rails, and only corners where both edges are open get a cap, so dressing never pokes through a walkway.
-- Pieces are TileGen pieces ({ X, Z, SizeX, SizeZ, TopA, TopB, Kind }). Called by TileDressing (server) and tests.

local EdgeMath = {}

export type Segment = { From: number, To: number } -- along the edge's side axis, in plot coordinates
export type Rules = { Snap: number, MinOverlap: number, Band: number, MinSegment: number }

-- Outward direction of each edge as (x, z). South is +Z.
EdgeMath.Edges = {
	East = { 1, 0 },
	West = { -1, 0 },
	South = { 0, 1 },
	North = { 0, -1 },
}
EdgeMath.Corners = { { "North", "East" }, { "East", "South" }, { "South", "West" }, { "West", "North" } }

local function span(piece, axis: string): (number, number)
	local centre = if axis == "X" then piece.X else piece.Z
	local half = (if axis == "X" then piece.SizeX else piece.SizeZ) / 2
	return centre - half, centre + half
end

local function axes(dir): (string, string, boolean)
	local normal = if dir[1] ~= 0 then "X" else "Z"
	return normal, if normal == "X" then "Z" else "X", dir[1] + dir[2] > 0
end

local function sameHeight(piece, other, rules: Rules): boolean
	return math.abs(other.TopA - piece.TopA) <= rules.Snap or math.abs(other.TopB - piece.TopA) <= rules.Snap
end

-- The part of `piece`'s edge (facing `dir`) that `other` covers, along the side axis, or nil.
local function coverBy(piece, other, dir, rules: Rules): (number?, number?)
	local normal, side, positive = axes(dir)
	local lo, hi = span(piece, normal)
	local otherLo, otherHi = span(other, normal)
	local edge = if positive then hi else lo
	local reaches
	if other.Kind == "Launcher" then
		-- A disc on the tile: covers the rail band where its footprint overlaps it.
		local bandLo = if positive then edge - rules.Band else edge
		local bandHi = if positive then edge else edge + rules.Band
		reaches = otherHi > bandLo and otherLo < bandHi
	else
		-- A walkway across the edge: starts at or inside it and continues outward.
		reaches = sameHeight(piece, other, rules)
			and (
				if positive
					then otherLo <= edge + rules.Snap and otherHi > edge + rules.Snap
					else otherHi >= edge - rules.Snap and otherLo < edge - rules.Snap
			)
	end
	if not reaches then
		return nil, nil
	end
	local a, b = span(piece, side)
	local c, d = span(other, side)
	local from, to = math.max(a, c), math.min(b, d)
	if to - from < (if other.Kind == "Launcher" then 0 else rules.MinOverlap) then
		return nil, nil
	end
	return from, to
end

-- Removes the covered intervals from [a, b]; drops leftovers shorter than MinSegment.
local function subtract(a: number, b: number, covers: { { number } }, rules: Rules): { Segment }
	table.sort(covers, function(x, y)
		return x[1] < y[1]
	end)
	local segments, cursor = {}, a
	for _, cover in covers do
		if cover[1] - cursor >= rules.MinSegment then
			table.insert(segments, { From = cursor, To = cover[1] })
		end
		cursor = math.max(cursor, cover[2])
	end
	if b - cursor >= rules.MinSegment then
		table.insert(segments, { From = cursor, To = b })
	end
	return segments
end

-- Edge name -> the open stretches of that edge.
function EdgeMath.OpenSegments(piece, pieces, rules: Rules): { [string]: { Segment } }
	local result = {}
	for name, dir in EdgeMath.Edges do
		local _, side = axes(dir)
		local covers = {}
		for _, other in pieces do
			if other ~= piece then
				local from, to = coverBy(piece, other, dir, rules)
				if from then
					table.insert(covers, { from :: number, to :: number })
				end
			end
		end
		local a, b = span(piece, side)
		result[name] = subtract(a, b, covers, rules)
	end
	return result
end

-- Is the end of `edge` at side coordinate `at` open (an open stretch reaches it)?
function EdgeMath.EndOpen(segments: { Segment }, at: number, rules: Rules): boolean
	for _, segment in segments do
		if math.abs(segment.From - at) <= rules.Snap or math.abs(segment.To - at) <= rules.Snap then
			return true
		end
	end
	return false
end

-- Where corner (edgeA, edgeB) sits on each edge's side axis: the shared end of the two edges.
function EdgeMath.CornerEnds(piece, edgeA: string, edgeB: string): (number, number)
	local dirA, dirB = EdgeMath.Edges[edgeA], EdgeMath.Edges[edgeB]
	-- edge A runs along B's normal axis, so the corner on A is B's outward end, and vice versa.
	local function endOf(dir): number
		local normal, _, positive = axes(dir)
		local lo, hi = span(piece, normal)
		return if positive then hi else lo
	end
	return endOf(dirB), endOf(dirA)
end

return EdgeMath
