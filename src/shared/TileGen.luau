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

-- True when `probe` sits too close to `other` (a piece of another island that it is not linked to): closer than
-- Clearance, or running side by side closer than ParallelClearance (two parallel arms would read as one floor).
local function crowds(probe: Piece, other: Piece): boolean
	local cfg = Config.TileGen
	local gap = gapBetween(probe, other)
	if gap < cfg.Clearance then
		return true
	end
	return gap < cfg.ParallelClearance and TileGeometry.SideOverlap(probe, other) >= cfg.ParallelOverlap
end

local function outOfExtent(p: Piece): boolean
	local x0, x1, z0, z1 = bounds(p)
	return math.max(math.abs(x0), math.abs(x1), math.abs(z0), math.abs(z1)) > Config.TileGen.MaxExtent
end

-- Which of Config.TileGen.Sectors directions around the hub a point lies in.
local function sectorOf(x: number, z: number): number
	local sectors = Config.TileGen.Sectors
	return math.min(sectors, math.floor((math.atan2(z, x) + math.pi) / (2 * math.pi) * sectors) + 1)
end

-- The widest gap a link may have: what a jump (or launch) covers for that rise, less a safety margin (and the half stud a
-- launcher sits in from its tile's edge), never more than GapMax. nil when even GapMin is out of reach.
local function linkGapMax(rise: number, launcher: string?): number?
	local cfg = Config.TileGen
	local reach = TileGeometry.JumpReach(math.abs(rise), TileGeometry.LaunchSpeed(launcher))
	local cap = math.min(cfg.GapMax, reach - cfg.GapSafety - (if launcher then 0.5 else 0))
	return if cap >= cfg.GapMin then cap else nil
end

-- Tries to put `shape` (local pieces) a link gap (up to `gapMax`) away from one of `parents`, facing it, clear of
-- everything placed. Of the valid spots found, prefers ones far out and in directions with few islands (`crowd`).
local function findSpot(rng: Random, shape: { Piece }, parents: { Piece }, placed: { Piece }, gapMax: number, crowd: { number })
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
		local d = DIRS[rng:NextInteger(1, 4)]
		local gap = cfg.GapMin + rng:NextNumber() * (gapMax - cfg.GapMin)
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
			local score = math.sqrt(dx * dx + dz * dz) + rng:NextNumber() * cfg.SpreadJitter - cfg.SectorPenalty * crowd[sectorOf(dx, dz)]
			if score > bestScore then
				bestScore = score
				best = { Dx = dx, Dz = dz, A = a, B = b, BIndex = table.find(shape, b) :: number }
			end
			if found >= cfg.Candidates then
				break
			end
		end
	end
	return best
end

-- Decides the height of a new island relative to its parent anchor and whether a launcher is needed.
-- Returns (rise, launcherType or nil).
local function pickRise(rng: Random, depth: number, forced: number?, allowLift: boolean): (number, string?)
	local cfg = Config.TileGen
	local rise = forced
	if not rise then
		local magnitude
		if depth >= cfg.Unlocks.Bounce and rng:NextNumber() < cfg.LauncherChance then
			magnitude = rng:NextInteger(cfg.JumpRise + 2, cfg.BounceRise)
		elseif rng:NextNumber() < cfg.LevelChance then
			magnitude = 0
		else
			magnitude = rng:NextInteger(cfg.JumpRiseMin, cfg.JumpRise)
		end
		rise = magnitude * (if rng:NextNumber() < 0.5 then 1 else -1)
	end
	local size = math.abs(rise)
	if size <= cfg.JumpRise then
		return rise, nil
	elseif size <= cfg.BounceRise and depth >= cfg.Unlocks.Bounce then
		return rise, "Bounce"
	elseif size <= cfg.LiftRise and allowLift then
		return rise, "Lift"
	end
	return math.sign(rise) * cfg.JumpRise, nil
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
local function finalize(plot: Plot, links: { { Piece } })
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
	local crowd: { number } = table.create(cfg.Sectors, 0) -- islands per direction around the hub
	local plot: Plot = { Seed = seed, Depth = depth, Tiers = tiers, Pieces = pieces, Hub = hub, Links = {}, Radius = 0, Removed = 0 }

	local function islandsOfTier(tier: number): { number }
		local out = {}
		for i = 1, #islands do
			if islandTier[i] == tier then
				table.insert(out, i)
			end
		end
		return out
	end

	-- Registers a new island (and the launcher its link needs, which sits on the lower tile's island).
	local function commit(placed: { Piece }, tier: number, link: { Piece }, launcher: Piece?)
		local index = #islands + 1
		islands[index], islandTier[index] = placed, tier
		for _, p in placed do
			table.insert(pieces, p)
		end
		if launcher then
			table.insert(islands[launcher.Island], launcher)
			table.insert(pieces, launcher)
		end
		table.insert(links, link)
		crowd[sectorOf(placed[1].X, placed[1].Z)] += 1
	end

	-- Puts `shape` a link gap from one of the `parentIslands`. `forced` fixes the rise (starter, tiers). Returns success.
	local function addIsland(shape: { Piece }, parentIslands: { number }, tier: number, forced: number?, allowLift: boolean): boolean
		local parents = {}
		for _, index in parentIslands do
			for _, p in islands[index] do
				if isAnchor(p) then
					table.insert(parents, p)
				end
			end
		end
		local rise, launcher = pickRise(rng, depth, forced, allowLift)
		local gapMax = linkGapMax(rise, launcher)
		if #parents == 0 or not gapMax then
			return false -- nothing on the tier below to link to, or a rise no jump can make
		end
		local spot = findSpot(rng, shape, parents, pieces, gapMax, crowd)
		if not spot then
			return false
		end
		local a, b = spot.A, spot.B
		local childTop = a.TopA + rise - b.TopA -- b is flat, so its local top is the pad's (0)
		if not forced then
			local shift = tier * Config.Vertical.TierHeight
			local low, high = cfg.HubTop + cfg.MinTop + shift, cfg.HubTop + cfg.MaxTop + shift
			if childTop < low or childTop > high then
				childTop, launcher = a.TopA - b.TopA, nil -- out of the height band: stay level with the parent
			end
		end
		local placed = shifted(shape, spot.Dx, spot.Dz, childTop, #islands + 1, tier)
		local childAnchor = placed[spot.BIndex]
		local pad
		if launcher then
			local childIsLower = childAnchor.TopA < a.TopA
			pad = TilePieces.Launcher(if childIsLower then childAnchor else a, if childIsLower then a else childAnchor, launcher)
			if not pad then
				return false -- the lower tile is too small for the launcher this link needs: reject, try another spot
			end
		end
		commit(placed, tier, { a, childAnchor }, pad)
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
						commit({ pad }, 0, { below, pad }, lift)
						below = pad
					end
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
			-- Last resort: a bare pad straight out from the hub, always clear because nothing else is placed yet.
			local pad = TilePieces.Pad(cfg.PadMin, roll())
			pad.X, pad.TopA = hub.SizeX / 2 + cfg.GapMin + cfg.PadMin / 2, hub.TopA - cfg.StarterDrop
			pad.TopB, pad.Island, pad.Group = pad.TopA, 2, 2
			commit({ pad }, 0, { hub, pad }, nil)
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
	finalize(plot, links)
	return plot
end

return TileGen
