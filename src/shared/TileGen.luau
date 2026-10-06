-- TileGen: deterministic plot layouts. The same (seed, width, depth, rareBonus, tiers, arena) always gives the same plot.
--
-- A plot is a spawn HUB (a raised square, where the beacon rises) surrounded by ISLANDS: a centre pad with arms in one of
-- several shapes (TilePieces: plus, T, L, bend, long platform). Islands are NOT connected: each one is LINKED to the plot by
-- one planned jump (a gap sized to the jump's rise) and keeps its distance from everything else, so the plot reads as
-- separate islands at mixed heights. Islands spread around the hub in every direction. A link that rises too much for a
-- plain jump gets a launcher pad (bounce, or lift for big rises) on the lower tile. Later Depths add ramps and steps
-- (sloped arms), beams and rails (narrow bridges over wide gaps) and spires (pads spiralling up around an empty core).
-- Everything is a PIECE: an axis-aligned rectangle with a surface height.
--
-- Guarantees (checked by TileGeometry.Reachability, which uses the movement numbers in Config):
--   * the hub is piece 1
--   * every piece can be reached from the hub with base movement (no Surge, no double jump) and can get back to it
--   * pieces of different islands are at least Config.TileGen.Clearance apart (ParallelClearance when side by side),
--     except a link's two pieces, launchers on their tile, bridges at their ends and the tiers of one spire
-- Heights are relative to the plot origin; X and Z are offsets from the hub.
-- Shapes live in TilePieces; geometry and reachability queries on a finished plot live in TileGeometry.

local Config = require(script.Parent.Config)
local TileGeometry = require(script.Parent.TileGeometry)
local TilePieces = require(script.Parent.TilePieces)

local TileGen = {}

export type Piece = TileGeometry.Piece
export type Plot = TileGeometry.Plot

local bounds, gapBetween = TileGeometry.Bounds, TileGeometry.GapBetween

local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

-- ===== Tile types =====

-- Probability of each rolled tile type at a Depth (sums to 1). rareBonus (Better Odds) shifts plain share into rare
-- types. Bounce pads are launchers placed on purpose, never rolled.
function TileGen.TypeWeights(depth: number, rareBonus: number?): { [string]: number }
	local cfg = Config.TileGen
	local t = math.clamp((depth - 1) / (cfg.PlainFloorDepth - 1), 0, 1)
	local plain = cfg.PlainShareAtDepth1 + (cfg.PlainShareFloor - cfg.PlainShareAtDepth1) * t
	local rare = {}
	for _, tile in Config.TileTypes do
		if tile.Id ~= "Plain" and tile.Id ~= "Bounce" and depth >= tile.UnlockDepth then
			table.insert(rare, tile.Id)
		end
	end
	local weights = {}
	if #rare == 0 then
		weights.Plain = 1
		return weights
	end
	plain = math.max(0, plain - (rareBonus or 0))
	weights.Plain = plain
	for _, id in rare do
		weights[id] = (1 - plain) / #rare
	end
	return weights
end

local function rollType(rng: Random, weights: { [string]: number }): string
	local roll, acc = rng:NextNumber(), 0
	for _, tile in Config.TileTypes do -- fixed order keeps results deterministic
		local w = weights[tile.Id]
		if w then
			acc += w
			if roll < acc then
				return tile.Id
			end
		end
	end
	return "Plain"
end

-- ===== Placement rules =====

local function shifted(pieces: { Piece }, dx: number, dz: number, dTop: number, island: number, tier: number): { Piece }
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

local function isAnchor(p: Piece): boolean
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

-- True when two long pieces lie end to end on one line (same long axis, apart along it, overlapping across it).
local function endToEnd(a: Piece, b: Piece): boolean
	local axis = longAxis(a)
	if not axis or axis ~= longAxis(b) then
		return false
	end
	local ax0, ax1, az0, az1 = bounds(a)
	local bx0, bx1, bz0, bz1 = bounds(b)
	local overlapX, overlapZ = math.min(ax1, bx1) - math.max(ax0, bx0), math.min(az1, bz1) - math.max(az0, bz0)
	return if axis == "X" then overlapZ > 0 and overlapX <= 0 else overlapX > 0 and overlapZ <= 0
end

-- True when `probe` sits too close to `other` (a piece of another island that it is not linked to): closer than
-- Clearance (HubClearance to the hub, so it stands alone), running side by side closer than ParallelClearance (two
-- parallel arms would read as one floor), or lying end to end with it closer than EndToEndClearance (one strip).
local function crowds(probe: Piece, other: Piece): boolean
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

local function outOfExtent(p: Piece): boolean
	local x0, x1, z0, z1 = bounds(p)
	return math.max(math.abs(x0), math.abs(x1), math.abs(z0), math.abs(z1)) > Config.TileGen.MaxExtent
end

-- How islands are spread so far: per direction around the hub (Crowd), the hub sides used by links (HubSides) and how
-- many island pads sit on each line through the hub (Lines.X: along X, near z = 0; Lines.Z: along Z, near x = 0).
type Spread = { Crowd: { number }, HubSides: { [number]: boolean }, Lines: { X: number, Z: number } }

-- True when a pad centred at (x, z) would join a line through the hub that already holds AxisLineMax pads.
local function lineFull(spread: Spread, x: number, z: number): boolean
	local cfg = Config.TileGen
	return (math.abs(z) < cfg.AxisBand and spread.Lines.X >= cfg.AxisLineMax)
		or (math.abs(x) < cfg.AxisBand and spread.Lines.Z >= cfg.AxisLineMax)
end

-- Which of Config.TileGen.Sectors directions around the hub a point lies in.
local function sectorOf(x: number, z: number): number
	local sectors = Config.TileGen.Sectors
	return math.min(sectors, math.floor((math.atan2(z, x) + math.pi) / (2 * math.pi) * sectors) + 1)
end

-- How an island joins the plot: its rise, the launcher it needs, whether a launcher sits at both ends (a far link across
-- a wide gap) and the gap range. Every gap is what the jump (or launch) covers for that rise at base movement, less
-- GapSafety and the half stud a launcher sits in from its tile's edge. nil when no jump can make the link.
type LinkPlan = { Rise: number, Launcher: string?, BothEnds: boolean, GapMin: number, GapMax: number }

local function planLink(rng: Random, depth: number, forced: number?, allowLift: boolean): LinkPlan?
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

-- Tries to put `shape` (local pieces) a link gap (from `plan`) away from one of `parents`, facing it, clear of everything
-- placed. A link never joins two long pieces end to end, uses a side of the hub at most once, and the new pad never
-- joins a full line through the hub (`spread`). Of the valid spots found, prefers ones far out and in directions with
-- few islands.
local function findSpot(rng: Random, shape: { Piece }, parents: { Piece }, placed: { Piece }, plan: LinkPlan, spread: Spread)
	local cfg = Config.TileGen
	local best, bestScore, found = nil, -math.huge, 0
	local shapeAnchors = {}
	for _, p in shape do
		if isAnchor(p) then
			table.insert(shapeAnchors, p)
		end
	end
	for _ = 1, cfg.PlaceTries do
		local a = parents[rng:NextInteger(1, #parents)]
		local b = shapeAnchors[rng:NextInteger(1, #shapeAnchors)]
		local side = rng:NextInteger(1, 4)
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
		local clear = true
		for _, mine in shape do
			local probe = table.clone(mine)
			probe.X += dx
			probe.Z += dz
			if outOfExtent(probe) then
				clear = false
				break
			end
			for _, other in placed do
				if not (mine == b and other == a) and crowds(probe, other) then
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
				- cfg.SectorPenalty * spread.Crowd[sectorOf(dx, dz)]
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

-- ===== Generation =====

function TileGen.Unlocks(depth: number): { string }
	local out = {}
	for id, at in Config.TileGen.Unlocks do
		if depth >= at then
			table.insert(out, id)
		end
	end
	table.sort(out)
	return out
end

-- Removes islands the movement rules cannot reach (or get back from), numbers the pieces and writes the links as keys.
-- With the construction in Generate this never removes anything; tests assert that, and it keeps a bad roll from ever
-- stranding a player.
local function finalize(plot: Plot, links: { { Piece } }, spires: { { Base: Piece, X: number, Z: number, Top: number } })
	plot.Removed = 0
	for _ = 1, 6 do
		for index, p in plot.Pieces do
			p.Key = "p" .. index
		end
		local ok, bad = TileGeometry.Reachability(plot)
		if ok then
			break
		end
		local badIslands = {}
		for _, key in bad do
			for _, p in plot.Pieces do
				if p.Key == key and p.Island > 1 then
					badIslands[p.Island] = true
				end
			end
		end
		local kept = { plot.Hub }
		for i = 2, #plot.Pieces do
			if not badIslands[plot.Pieces[i].Island] then
				table.insert(kept, plot.Pieces[i])
			end
		end
		for _ in badIslands do
			plot.Removed += 1
		end
		plot.Pieces = kept
	end
	local radius, present = 0, {}
	for index, p in plot.Pieces do
		p.Key = "p" .. index
		present[p] = true
		local x0, x1, z0, z1 = bounds(p)
		radius = math.max(radius, math.abs(x0), math.abs(x1), math.abs(z0), math.abs(z1))
	end
	plot.Radius = radius
	for _, link in links do
		if present[link[1]] and present[link[2]] then
			table.insert(plot.Links, { link[1].Key, link[2].Key })
		end
	end
	for _, spire in spires do
		if present[spire.Base] then
			table.insert(plot.Spires, { Base = spire.Base.Key, X = spire.X, Z = spire.Z, Top = spire.Top })
		end
	end
end

-- width: Plot Size grid width (3-9, plus party members); it sets the number of islands. tiers: Rupture tiers (>= 1).
-- arena: a single big flat hub (Warden fights).
function TileGen.Generate(seed: number, width: number, depth: number, rareBonus: number?, tiersWanted: number?, arena: boolean?): Plot
	assert(width >= 1, "TileGen: width must be >= 1")
	local cfg = Config.TileGen
	local rng = Random.new(seed)
	local weights = TileGen.TypeWeights(depth, rareBonus)
	local tiers = math.max(1, tiersWanted or 1)
	local function roll(): string
		return rollType(rng, weights)
	end

	local hubSize = if arena then cfg.ArenaSize else cfg.HubSize
	local hub = TilePieces.New("Hub", "Flat", 0, 0, hubSize, hubSize, cfg.HubTop)
	hub.Island, hub.Group = 1, 1
	local pieces: { Piece } = { hub }
	local islands: { { Piece } } = { { hub } } -- islands[i] = the pieces of island i
	local islandTier: { number } = { 0 }
	local links: { { Piece } } = {} -- { parent anchor, child anchor } per planned jump
	local spread: Spread = { Crowd = table.create(cfg.Sectors, 0), HubSides = {}, Lines = { X = 0, Z = 0 } }
	local hubLinks = 0
	local spires = {} -- { Base, X, Z, Top } per spire, for its core column
	local plot: Plot = {
		Seed = seed,
		Depth = depth,
		Tiers = tiers,
		Pieces = pieces,
		Hub = hub,
		Links = {},
		Spires = {},
		Radius = 0,
		Removed = 0,
	}

	local function islandsOfTier(tier: number): { number }
		local out = {}
		for i = 1, #islands do
			if islandTier[i] == tier then
				table.insert(out, i)
			end
		end
		return out
	end

	-- Registers a new island and the launchers its link needs (each sits on its own tile's island).
	local function commit(placed: { Piece }, tier: number, link: { Piece }, launchers: { Piece })
		local index = #islands + 1
		islands[index], islandTier[index] = placed, tier
		for _, p in placed do
			table.insert(pieces, p)
		end
		for _, launcher in launchers do
			table.insert(islands[launcher.Island], launcher)
			table.insert(pieces, launcher)
		end
		table.insert(links, link)
		local pad = placed[1]
		spread.Crowd[sectorOf(pad.X, pad.Z)] += 1
		if pad.Group == pad.Island then -- spire tiers cluster round their base and do not count as a line
			spread.Lines.X += if math.abs(pad.Z) < cfg.AxisBand then 1 else 0
			spread.Lines.Z += if math.abs(pad.X) < cfg.AxisBand then 1 else 0
		end
	end

	-- Puts `shape` a link gap from one of the `parentIslands`. `forced` fixes the rise (starter, tiers). Returns success.
	local function addIsland(shape: { Piece }, parentIslands: { number }, tier: number, forced: number?, allowLift: boolean): boolean
		local parents = {}
		for _, index in parentIslands do
			for _, p in islands[index] do
				if isAnchor(p) and (p.Kind ~= "Hub" or hubLinks < cfg.HubLinks) then
					table.insert(parents, p)
				end
			end
		end
		local plan = planLink(rng, depth, forced, allowLift)
		if #parents == 0 or not plan then
			return false -- nothing on the tier below to link to, or a rise no jump can make
		end
		local spot = findSpot(rng, shape, parents, pieces, plan, spread)
		if not spot then
			return false
		end
		local a, b = spot.A, spot.B
		local childTop = a.TopA + plan.Rise - b.TopA -- b is flat, so its local top is the pad's (0)
		-- The whole island (sloped arms included) must sit in its tier's height band, below the hub. Out of the band, an
		-- unforced link takes the same step the other way (a level link would read as one floor); otherwise it is rejected.
		local lowest, highest = 0, 0
		for _, p in shape do
			lowest, highest = math.min(lowest, p.TopA, p.TopB), math.max(highest, p.TopA, p.TopB)
		end
		local shift = tier * Config.Vertical.TierHeight
		local function inBand(top: number): boolean
			return top + lowest >= cfg.HubTop + cfg.MinTop + shift and top + highest <= cfg.HubTop + cfg.MaxTop + shift
		end
		if not inBand(childTop) and not forced then
			childTop = a.TopA - plan.Rise - b.TopA
		end
		if not inBand(childTop) then
			return false
		end
		local placed = shifted(shape, spot.Dx, spot.Dz, childTop, #islands + 1, tier)
		local childAnchor = placed[spot.BIndex]
		local pads = {}
		if plan.Launcher then
			local childIsLower = childAnchor.TopA < a.TopA
			local lower, higher = if childIsLower then childAnchor else a, if childIsLower then a else childAnchor
			local up = TilePieces.Launcher(lower, higher, plan.Launcher)
			local down = if plan.BothEnds then TilePieces.Launcher(higher, lower, plan.Launcher) else nil
			if not up or (plan.BothEnds and not down) then
				return false -- a tile is too small for the launcher this link needs: reject, try another spot
			end
			pads = { up, down }
		end
		if a.Kind == "Hub" then
			spread.HubSides[spot.Side], hubLinks = true, hubLinks + 1
		end
		commit(placed, tier, { a, childAnchor }, pads)
		return true
	end

	-- A spire: tiers spiralling up around an empty core next to the `base` pad, each a lift-pad climb above the last.
	-- Tries each start side and turning direction; the tiers keep Clearance from everything outside the spire.
	local function addSpire(base: Piece)
		local around = TilePieces.Around
		for k0 = 1, 4 do
			for _, turn in { 1, -1 } do
				local reach = cfg.SpireCore + base.SizeX / 2
				local cx, cz = base.X - around[k0][1] * reach, base.Z - around[k0][2] * reach
				local tierPads = {}
				for step = 2, #cfg.SpireTiers do
					local d, size = around[(k0 - 1 + turn * (step - 1)) % 4 + 1], cfg.SpireTiers[step]
					local pad = TilePieces.Pad(size, roll())
					pad.X, pad.Z = cx + d[1] * (cfg.SpireCore + size / 2), cz + d[2] * (cfg.SpireCore + size / 2)
					pad.TopA = base.TopA + (step - 1) * cfg.SpireTierRise
					pad.TopB, pad.Group = pad.TopA, base.Group
					local clear = not outOfExtent(pad)
					for _, other in pieces do
						if clear and other.Group ~= base.Group and crowds(pad, other) then
							clear = false
						end
					end
					if not clear then
						break
					end
					table.insert(tierPads, pad)
				end
				if #tierPads == #cfg.SpireTiers - 1 then
					local below = base
					for _, pad in tierPads do
						pad.Island = #islands + 1
						local lift = TilePieces.Launcher(below, pad, "Lift")
						if not lift then
							return -- the tier below is too small for a lift pad: the spire stops here
						end
						commit({ pad }, 0, { below, pad }, { lift })
						below = pad
					end
					table.insert(spires, { Base = base, X = cx, Z = cz, Top = below.TopA })
					return
				end
			end
		end
	end

	if not arena then
		local count = math.max(1, math.floor(width * cfg.IslandsPerWidth))
		-- A starter island always sits next to the hub, a plain jump below it, so every plot has gifts to collect.
		local starter = false
		for _ = 1, cfg.ShapeRetries do
			starter = addIsland(TilePieces.Island(rng, depth, roll), { 1 }, 0, -cfg.StarterDrop, false)
			if starter then
				break
			end
		end
		if not starter then
			-- Last resort: a bare pad straight out from the hub, always clear because nothing else is placed yet, with a
			-- launcher back up when the drop is more than a plain jump.
			local pad = TilePieces.Pad(cfg.PadMin, roll())
			pad.X, pad.TopA = hub.SizeX / 2 + cfg.GapMin + cfg.PadMin / 2, hub.TopA - cfg.StarterDrop
			pad.TopB, pad.Island, pad.Group = pad.TopA, 2, 2
			local back = if cfg.StarterDrop > cfg.JumpRise then TilePieces.Launcher(pad, hub, "Bounce") else nil
			spread.HubSides[1], hubLinks = true, 1 -- DIRS[1] is +X
			commit({ pad }, 0, { hub, pad }, { back })
		end
		for _ = 2, count do
			-- Link to a tier-0 island: sometimes the newest (so the plot winds outward), otherwise any.
			for _ = 1, cfg.ShapeRetries do
				local parents = islandsOfTier(0)
				if rng:NextNumber() < cfg.ChainChance then
					parents = { parents[#parents] }
				end
				if addIsland(TilePieces.Island(rng, depth, roll), parents, 0, nil, false) then
					break
				end
			end
		end

		-- Rupture tiers: extra islands high above, each reached by a lift pad on the tier below.
		for tier = 1, tiers - 1 do
			for _ = 1, math.max(1, math.ceil(count / 3)) do
				-- A tier island needs a lift pad on a big enough tile below it, so a few tries (new shape, new parent) are normal.
				for _ = 1, cfg.ShapeRetries * 2 do
					local shape = TilePieces.Island(rng, depth, roll)
					if addIsland(shape, islandsOfTier(tier - 1), tier, Config.Vertical.TierHeight, true) then
						break
					end
				end
			end
		end

		-- Spires: a base pad linked like any island, then the tiers spiralling up beside it.
		if depth >= cfg.Unlocks.Spires then
			for _ = 1, math.min(cfg.MaxSpires, 1 + (depth - cfg.Unlocks.Spires) // cfg.SpiresPerDepth) do
				if addIsland({ TilePieces.Pad(cfg.SpireTiers[1], roll()) }, islandsOfTier(0), 0, nil, false) then
					addSpire(islands[#islands][1])
				end
			end
		end

		-- Beams and rails: narrow walkways across gaps too wide to jump, giving loops and winding routes.
		if depth >= cfg.Unlocks.Beams then
			local rail = depth >= cfg.Unlocks.Rails
			for _ = 1, math.max(1, #islands // cfg.BridgesPerIslands) do
				for _ = 1, 40 do
					local a, b = pieces[rng:NextInteger(1, #pieces)], pieces[rng:NextInteger(1, #pieces)]
					local bridge = if a.Group ~= b.Group and isAnchor(a) and isAnchor(b) then TilePieces.Bridge(a, b, rail) else nil
					if bridge then
						local clear = true
						for _, other in pieces do
							if other ~= a and other ~= b and gapBetween(bridge, other) < 1 then
								clear = false
								break
							end
						end
						if clear then
							table.insert(pieces, bridge)
							break
						end
					end
				end
			end
		end
	end

	plot.Pieces = pieces
	finalize(plot, links, spires)
	return plot
end

return TileGen
