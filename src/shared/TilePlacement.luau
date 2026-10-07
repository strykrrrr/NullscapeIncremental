-- TilePlacement: the rules for where an island may go, as pure functions. Spacing between pieces of different islands
-- (Clearance, side by side, end to end, the hub's own clearance), the plot's extent, the lines and directions around the
-- hub, how a link is planned (rise, launcher, gap range) and the search for a spot that satisfies all of it.
-- It never builds a plot or decides the generation order: that is TileGen, its only caller. Shapes are TilePieces;
-- rectangles, reach and reachability are TileGeometry.

local Config = require(script.Parent.Config)
local TileGeometry = require(script.Parent.TileGeometry)

local TilePlacement = {}

type Piece = TileGeometry.Piece

local bounds, gapBetween = TileGeometry.Bounds, TileGeometry.GapBetween

local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
TilePlacement.Dirs = DIRS

-- The index in Dirs of the direction opposite `side` (+X and -X, +Z and -Z are neighbours).
function TilePlacement.Opposite(side: number): number
	return if side % 2 == 1 then side + 1 else side - 1
end

function TilePlacement.Shifted(pieces: { Piece }, dx: number, dz: number, dTop: number, island: number, tier: number): { Piece }
	local out = {}
	for _, p in pieces do
		local copy = table.clone(p)
		copy.X += dx
		copy.Z += dz
		copy.TopA += dTop
		copy.TopB += dTop
		copy.Island, copy.Group, copy.Tier = island, island, tier
		table.insert(out, copy)
	end
	return out
end

function TilePlacement.IsAnchor(p: Piece): boolean
	return p.Style == "Flat" and (p.Kind == "Hub" or p.Kind == "Pad" or p.Kind == "Arm")
end

-- The long axis ("X" / "Z") of a piece at least EndToEndRatio times longer than wide, or nil for squarish pieces.
local function longAxis(p: Piece): string?
	local long, short = math.max(p.SizeX, p.SizeZ), math.min(p.SizeX, p.SizeZ)
	if long < Config.TileGen.EndToEndRatio * short then
		return nil
	end
	return if p.SizeX > p.SizeZ then "X" else "Z"
end

-- True when a long piece lies end to end on one line (apart along its long axis, overlapping across it) with another
-- long piece on the same axis or with an island pad (a pad straight off an arm's tip reads as the arm going on).
local function endToEnd(a: Piece, b: Piece): boolean
	local axis = longAxis(a) or longAxis(b)
	local other = if longAxis(a) then b else a
	local otherAxis = longAxis(other)
	if not axis or (otherAxis ~= axis and not (otherAxis == nil and other.Kind == "Pad")) then
		return false
	end
	local ax0, ax1, az0, az1 = bounds(a)
	local bx0, bx1, bz0, bz1 = bounds(b)
	local overlapX, overlapZ = math.min(ax1, bx1) - math.max(ax0, bx0), math.min(az1, bz1) - math.max(az0, bz0)
	return if axis == "X" then overlapZ > 0 and overlapX <= 0 else overlapX > 0 and overlapZ <= 0
end

-- True when `probe` sits too close to `other` (a piece of another island that it is not linked to): closer than
-- Clearance (HubClearance to the hub, so it stands alone), running side by side closer than ParallelClearance (two
-- parallel arms would read as one floor), or lying end to end with it closer than EndToEndClearance (one strip; a pad
-- lined up with an arm counts too).
function TilePlacement.Crowds(probe: Piece, other: Piece): boolean
	local cfg = Config.TileGen
	local gap = gapBetween(probe, other)
	if gap < (if other.Kind == "Hub" then cfg.HubClearance else cfg.Clearance) then
		return true
	end
	if gap < cfg.EndToEndClearance and endToEnd(probe, other) then
		return true
	end
	return gap < cfg.ParallelClearance and TileGeometry.SideOverlap(probe, other) >= cfg.ParallelOverlap
end

-- How far a plot may reach: Config.TileGen.MaxExtent for `baseCount` islands; when `minSpots` gift spots need more islands
-- than that (about SpotsPerIsland each), the reach grows with the square root of the island count (the same area per
-- island), up to MaxExtentCap.
function TilePlacement.Extent(baseCount: number, minSpots: number): number
	local cfg = Config.TileGen
	local wanted = math.min(cfg.MaxIslands, math.ceil(minSpots / cfg.SpotsPerIsland))
	return math.min(cfg.MaxExtentCap, cfg.MaxExtent * math.sqrt(math.max(1, wanted / math.max(1, baseCount))))
end

-- Whether `p` reaches further than `extent` from the hub (Config.TileGen.MaxExtent by default).
function TilePlacement.OutOfExtent(p: Piece, extent: number?): boolean
	local x0, x1, z0, z1 = bounds(p)
	return math.max(math.abs(x0), math.abs(x1), math.abs(z0), math.abs(z1)) > (extent or Config.TileGen.MaxExtent)
end

-- How islands are spread so far: per direction around the hub (Crowd), the hub sides used by links (HubSides) and how
-- many island pads sit on each line through the hub (Lines.X: along X, near z = 0; Lines.Z: along Z, near x = 0).
export type Spread = {
	Crowd: { number },
	HubSides: { [number]: boolean },
	Lines: { X: number, Z: number },
	Quarters: { number }, -- island pads per quarter round the hub (TilePlacement.QuarterOf)
	Extent: number?, -- how far this plot may reach (grows for extra islands; Config.TileGen.MaxExtent by default)
}

-- True when a pad centred at (x, z) would join a line through the hub that already holds AxisLineMax pads.
local function lineFull(spread: Spread, x: number, z: number): boolean
	local cfg = Config.TileGen
	return (math.abs(z) < cfg.AxisBand and spread.Lines.X >= cfg.AxisLineMax)
		or (math.abs(x) < cfg.AxisBand and spread.Lines.Z >= cfg.AxisLineMax)
end

-- Which of Config.TileGen.Sectors directions around the hub a point lies in.
-- Which quarter round the hub (1-4, split along the hub's X and Z lines) a point lies in.
function TilePlacement.QuarterOf(x: number, z: number): number
	return (if x >= 0 then 1 else 2) + (if z >= 0 then 0 else 2)
end

function TilePlacement.SectorOf(x: number, z: number): number
	local sectors = Config.TileGen.Sectors
	return math.min(sectors, math.floor((math.atan2(z, x) + math.pi) / (2 * math.pi) * sectors) + 1)
end

-- How an island joins the plot: its rise, the launcher it needs, whether a launcher sits at both ends (a far link across
-- a wide gap) and the gap range. Every gap is what the jump (or launch) covers for that rise at base movement, less
-- GapSafety and the half stud a launcher sits in from its tile's edge. nil when no jump can make the link.
-- Side and Quarter, when set, pin where the island goes: Side is the direction (TilePlacement.Dirs) from its parent,
-- Quarter the quarter round the hub its pad must land in.
export type LinkPlan = {
	Rise: number,
	Launcher: string?,
	BothEnds: boolean,
	GapMin: number,
	GapMax: number,
	Side: number?,
	Quarter: number?,
}

function TilePlacement.PlanLink(rng: Random, depth: number, forced: number?, allowLift: boolean): LinkPlan?
	local cfg = Config.TileGen
	local bounce = depth >= cfg.Unlocks.Bounce
	local sign = if rng:NextNumber() < 0.5 then 1 else -1
	local rise = forced
		or sign
			* if bounce and rng:NextNumber() < cfg.LauncherChance
				then rng:NextInteger(cfg.JumpRise + 2, cfg.BounceRise)
				else rng:NextInteger(cfg.JumpRiseMin, cfg.JumpRise)
	local size, launcher = math.abs(rise), nil
	if size > cfg.JumpRise then
		if size <= cfg.BounceRise and bounce then
			launcher = "Bounce"
		elseif size <= cfg.LiftRise and allowLift then
			launcher = "Lift"
		else
			rise, size = math.sign(rise) * cfg.JumpRise, cfg.JumpRise
		end
	end
	if not forced and not launcher and bounce and rng:NextNumber() < cfg.FarChance then
		local far = TileGeometry.JumpReach(size, TileGeometry.LaunchSpeed("Bounce")) - cfg.GapSafety - 0.5
		if far >= cfg.FarGapMin then
			return { Rise = rise, Launcher = "Bounce", BothEnds = true, GapMin = cfg.FarGapMin, GapMax = far }
		end
	end
	local reach = TileGeometry.JumpReach(size, TileGeometry.LaunchSpeed(launcher))
	local cap = math.min(cfg.GapMax, reach - cfg.GapSafety - (if launcher then 0.5 else 0))
	if cap < cfg.GapMin then
		return nil
	end
	return { Rise = rise, Launcher = launcher, BothEnds = false, GapMin = cfg.GapMin, GapMax = cap }
end

-- The footprint (x0, x1, z0, z1) and pad centre of each island group among `placed` (bridges and launchers left out).
local function footprints(placed: { Piece })
	local out = {}
	for _, p in placed do
		if p.Kind ~= "Bridge" and p.Kind ~= "Launcher" then
			local x0, x1, z0, z1 = bounds(p)
			local f = out[p.Group]
			if not f then
				f = { X0 = x0, X1 = x1, Z0 = z0, Z1 = z1 }
				out[p.Group] = f
			end
			f.X0, f.X1, f.Z0, f.Z1 = math.min(f.X0, x0), math.max(f.X1, x1), math.min(f.Z0, z0), math.max(f.Z1, z1)
			if not f.Pad and (p.Kind == "Pad" or p.Kind == "Hub") then
				f.Pad = { p.X, p.Z }
			end
		end
	end
	return out
end

local function inside(f, x: number, z: number): boolean
	return x > f.X0 and x < f.X1 and z > f.Z0 and z < f.Z1
end

-- True when the new island (footprint `mine`, pad centre (x, z)) would sit tucked inside another island's footprint, or
-- wrap its own footprint round another island's centre: the two would read as one tangled island.
local function tucked(mine, x: number, z: number, others): boolean
	for _, f in others do
		if inside(f, x, z) or (f.Pad and inside(mine, f.Pad[1], f.Pad[2])) then
			return true
		end
	end
	return false
end

-- Tries to put `shape` (local pieces) a link gap (from `plan`) away from one of `parents`, facing it, clear of everything
-- placed. A link never joins two long pieces end to end, uses a side of the hub at most once, the new pad never joins a
-- full line through the hub (`spread`), and islands never tuck into each other's footprints. `plan.Side` / `plan.Quarter`
-- pin the direction or the quarter. Of the valid spots found, prefers ones far out and in directions with few islands.
function TilePlacement.FindSpot(rng: Random, shape: { Piece }, parents: { Piece }, placed: { Piece }, plan: LinkPlan, spread: Spread)
	local cfg = Config.TileGen
	local best, bestScore, found = nil, -math.huge, 0
	local others = footprints(placed)
	local shapeAnchors = {}
	for _, p in shape do
		if TilePlacement.IsAnchor(p) then
			table.insert(shapeAnchors, p)
		end
	end
	for _ = 1, cfg.PlaceTries do
		local a = parents[rng:NextInteger(1, #parents)]
		local b = shapeAnchors[rng:NextInteger(1, #shapeAnchors)]
		local side = plan.Side or rng:NextInteger(1, 4)
		local d = DIRS[side]
		local gap = plan.GapMin + rng:NextNumber() * (plan.GapMax - plan.GapMin)
		if a.Kind == "Hub" and spread.HubSides[side] then
			continue
		end
		local ax0, ax1, az0, az1 = bounds(a)
		local bx0, bx1, bz0, bz1 = bounds(b)
		local dx, dz
		if d[1] ~= 0 then
			dx = if d[1] > 0 then (ax1 + gap) - bx0 else (ax0 - gap) - bx1
			local lo, hi = (az0 + cfg.MinOverlap) - bz1, (az1 - cfg.MinOverlap) - bz0
			if hi < lo then
				continue
			end
			dz = lo + rng:NextNumber() * (hi - lo)
		else
			dz = if d[2] > 0 then (az1 + gap) - bz0 else (az0 - gap) - bz1
			local lo, hi = (ax0 + cfg.MinOverlap) - bx1, (ax1 - cfg.MinOverlap) - bx0
			if hi < lo then
				continue
			end
			dx = lo + rng:NextNumber() * (hi - lo)
		end
		local linked = table.clone(b)
		linked.X += dx
		linked.Z += dz
		if TileGeometry.SideOverlap(a, linked) > cfg.LinkMaxOverlap then
			continue -- the two tiles would lie side by side: not a jump
		end
		local axis = if d[1] ~= 0 then "X" else "Z"
		if longAxis(a) == axis and longAxis(linked) == axis then
			continue -- two long pieces end to end along the jump read as one strip
		end
		if lineFull(spread, dx, dz) then
			continue -- a spine of islands through the hub
		end
		if plan.Quarter and TilePlacement.QuarterOf(dx, dz) ~= plan.Quarter then
			continue
		end
		local footprint = { X0 = math.huge, X1 = -math.huge, Z0 = math.huge, Z1 = -math.huge }
		for _, p in shape do
			local x0, x1, z0, z1 = bounds(p)
			footprint.X0, footprint.X1 = math.min(footprint.X0, x0 + dx), math.max(footprint.X1, x1 + dx)
			footprint.Z0, footprint.Z1 = math.min(footprint.Z0, z0 + dz), math.max(footprint.Z1, z1 + dz)
		end
		if tucked(footprint, dx, dz, others) then
			continue
		end
		local clear = true
		for _, mine in shape do
			local probe = table.clone(mine)
			probe.X += dx
			probe.Z += dz
			if TilePlacement.OutOfExtent(probe, spread.Extent) then
				clear = false
				break
			end
			for _, other in placed do
				if not (mine == b and other == a) and TilePlacement.Crowds(probe, other) then
					clear = false
					break
				end
			end
			if not clear then
				break
			end
		end
		if clear then
			found += 1
			local score = math.sqrt(dx * dx + dz * dz)
				+ rng:NextNumber() * cfg.SpreadJitter
				- cfg.SectorPenalty * spread.Crowd[TilePlacement.SectorOf(dx, dz)]
			if score > bestScore then
				bestScore = score
				best = { Dx = dx, Dz = dz, A = a, B = b, BIndex = table.find(shape, b) :: number, Side = side }
			end
			if found >= cfg.Candidates then
				break
			end
		end
	end
	return best
end

return TilePlacement
