-- TileGen: deterministic plot layouts. The same (seed, width, depth, rareBonus, tiers, arena) always gives the same plot.
--
-- A plot is a spawn HUB (a raised square, where the beacon rises) surrounded by plus-shaped ISLANDS: a centre pad with
-- 2-4 arms of varying length, wide or narrow. Islands are NOT connected: they sit a jumpable gap apart at mixed
-- heights. A link that rises too much for a plain jump gets a launcher pad (bounce, or lift for big rises) on the lower
-- tile. Later Depths add ramps and steps (sloped arms), beams and rails (narrow bridges over wide gaps) and spires
-- (towers of pads climbed with lift pads). Everything is a PIECE: an axis-aligned rectangle with a surface height.
--
-- Guarantees (checked by TileGen.Reachability, which uses the movement numbers in Config):
--   * the hub is piece 1
--   * every piece can be reached from the hub with base movement (no Surge, no double jump) and can get back to it
--   * no two pieces are closer than Config.TileGen.Clearance unless they are deliberately joined (arms of one island,
--     launchers on their tile, bridges at their ends)
-- Heights are relative to the plot origin; X and Z are offsets from the hub.

local Config = require(script.Parent.Config)
local CharacterController = require(script.Parent.CharacterController)

local TileGen = {}

export type Piece = {
	Key: string,
	Island: number,
	Kind: string, -- Hub | Pad | Arm | Launcher | Bridge
	Style: string, -- Flat | Ramp | Steps | Beam | Rail
	X: number,
	Z: number,
	SizeX: number,
	SizeZ: number,
	TopA: number, -- surface height at the start of the piece (its near end for slopes)
	TopB: number, -- surface height at the far end (same as TopA when flat)
	Axis: string, -- "X" or "Z": the way a slope runs
	Sign: number, -- +1 or -1: which way along Axis the surface goes from TopA to TopB
	Type: string, -- tile type (Plain, Rich, Brittle, Ice, Gilded, Bounce, Lift)
	Gifts: boolean, -- gifts, enemies and altars may stand here
	Tier: number,
}
export type Plot = {
	Seed: number,
	Depth: number,
	Tiers: number,
	Pieces: { Piece },
	Hub: Piece,
	Radius: number, -- furthest any piece corner is from the hub
	Removed: number, -- islands the reachability check had to drop (always 0 in practice; tests assert it)
}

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

-- ===== Geometry =====

-- True when every number is a real, finite value (NaN fails x ~= x; infinities fail the range test).
local function isFinite(...: number): boolean
	for _, x in { ... } do
		if x ~= x or x == math.huge or x == -math.huge then
			return false
		end
	end
	return true
end

local function bounds(p): (number, number, number, number)
	return p.X - p.SizeX / 2, p.X + p.SizeX / 2, p.Z - p.SizeZ / 2, p.Z + p.SizeZ / 2
end

-- Nearest points of two 1D intervals (the middle of the overlap when they overlap).
local function nearest1d(a0: number, a1: number, b0: number, b1: number): (number, number)
	if a1 < b0 then
		return a1, b0
	elseif b1 < a0 then
		return a0, b1
	end
	local mid = (math.max(a0, b0) + math.min(a1, b1)) / 2
	return mid, mid
end

-- Distance between the rectangles of two pieces (0 when they touch or overlap).
local function gapBetween(a: Piece, b: Piece): number
	local ax0, ax1, az0, az1 = bounds(a)
	local bx0, bx1, bz0, bz1 = bounds(b)
	local dx = math.max(0, bx0 - ax1, ax0 - bx1)
	local dz = math.max(0, bz0 - az1, az0 - bz1)
	return math.sqrt(dx * dx + dz * dz)
end

-- Surface height of a piece at a point (flat pieces are constant; slopes run from TopA to TopB along their axis).
function TileGen.SurfaceY(p: Piece, x: number, z: number): number
	if p.TopA == p.TopB then
		return p.TopA
	end
	local along, size = if p.Axis == "X" then x - p.X else z - p.Z, if p.Axis == "X" then p.SizeX else p.SizeZ
	local t = math.clamp((along * p.Sign + size / 2) / size, 0, 1)
	return p.TopA + (p.TopB - p.TopA) * t
end

-- The piece under (x, z) whose surface is at most `maxSurface`, the highest such one. `isSolid` skips fallen pieces.
function TileGen.PieceAt(plot: Plot, x: number, z: number, maxSurface: number, isSolid: ((Piece) -> boolean)?): (Piece?, number?)
	local best, bestY = nil, nil
	for _, p in plot.Pieces do
		local x0, x1, z0, z1 = bounds(p)
		if x >= x0 and x <= x1 and z >= z0 and z <= z1 and (not isSolid or isSolid(p)) then
			local y = TileGen.SurfaceY(p, x, z)
			if y <= maxSurface and (not bestY or y > bestY) then
				best, bestY = p, y
			end
		end
	end
	return best, bestY
end

-- ===== Reachability (movement numbers come from Config) =====

local function launchSpeedOf(p: Piece): number?
	if p.Type == "Bounce" then
		return Config.Gifts.BounceVelocity
	elseif p.Type == "Lift" then
		return Config.Vertical.PadVelocity
	end
	return nil
end

-- How far you travel horizontally while a jump (or launch) takes you from a surface to one `rise` higher, at base speed.
-- Negative when the surface is out of reach.
function TileGen.JumpReach(rise: number, launchSpeed: number?): number
	local params = CharacterController.DefaultParams()
	local v = math.max(params.JumpSpeed, launchSpeed or 0)
	local disc = v * v - 2 * params.Gravity * rise
	if disc < 0 then
		return -1
	end
	return Config.Movement.MaxSpeed * (v + math.sqrt(disc)) / params.Gravity * Config.TileGen.ReachMargin
end

local function canHop(p: Piece, q: Piece): boolean
	local px0, px1, pz0, pz1 = bounds(p)
	local qx0, qx1, qz0, qz1 = bounds(q)
	local ax, bx = nearest1d(px0, px1, qx0, qx1)
	local az, bz = nearest1d(pz0, pz1, qz0, qz1)
	local d = math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2)
	local rise = TileGen.SurfaceY(q, bx, bz) - TileGen.SurfaceY(p, ax, az)
	return TileGen.JumpReach(rise, launchSpeedOf(p)) >= d
end

-- Returns (ok, keys of pieces that cannot be reached from the hub or cannot get back to it).
function TileGen.Reachability(plot: Plot): (boolean, { string })
	local pieces = plot.Pieces
	local n = #pieces
	local forward, backward = {}, {}
	for i = 1, n do
		forward[i], backward[i] = {}, {}
	end
	for i = 1, n do
		for j = 1, n do
			if i ~= j and canHop(pieces[i], pieces[j]) then
				table.insert(forward[i], j)
				table.insert(backward[j], i)
			end
		end
	end
	local function flood(adjacent): { [number]: boolean }
		local seen, queue, head = { [1] = true }, { 1 }, 1
		while head <= #queue do
			local cur = queue[head]
			head += 1
			for _, nxt in adjacent[cur] do
				if not seen[nxt] then
					seen[nxt] = true
					table.insert(queue, nxt)
				end
			end
		end
		return seen
	end
	local out, back = flood(forward), flood(backward)
	local bad = {}
	for i = 1, n do
		if not out[i] or not back[i] then
			table.insert(bad, pieces[i].Key)
		end
	end
	return #bad == 0, bad
end

-- ===== Islands =====

local function newPiece(kind: string, style: string, x: number, z: number, sx: number, sz: number, top: number): Piece
	return {
		Key = "",
		Island = 0,
		Kind = kind,
		Style = style,
		X = x,
		Z = z,
		SizeX = sx,
		SizeZ = sz,
		TopA = top,
		TopB = top,
		Axis = "X",
		Sign = 1,
		Type = "Plain",
		Gifts = false,
		Tier = 0,
	}
end

local function shuffled(rng: Random, n: number): { number }
	local list = {}
	for i = 1, n do
		list[i] = i
	end
	for i = n, 2, -1 do
		local j = rng:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
	return list
end

-- A plus-shaped island in local coordinates: a pad at (0, 0), top 0, with arms. Sloped arms (ramps / steps) only from
-- the unlock Depth; they never carry gifts and are never the anchor of a link.
local function makeIsland(rng: Random, depth: number, weights: { [string]: number }, padSize: number?): { Piece }
	local cfg = Config.TileGen
	local wide = rng:NextNumber() < 0.5
	local size = padSize or (if wide then cfg.PadWide else cfg.PadNarrow)
	local pad = newPiece("Pad", "Flat", 0, 0, size, size, 0)
	pad.Type, pad.Gifts = rollType(rng, weights), true
	local pieces = { pad }
	if padSize then
		return pieces -- spire tiers are single pads
	end
	local order = shuffled(rng, 4)
	for k = 1, rng:NextInteger(cfg.ArmsMin, cfg.ArmsMax) do
		local d = DIRS[order[k]]
		local length = rng:NextInteger(cfg.ArmMin, cfg.ArmMax)
		local width = if wide and rng:NextNumber() < 0.7 then cfg.ArmWide else cfg.ArmNarrow
		local alongX = d[1] ~= 0
		local centre = size / 2 + length / 2
		local arm =
			newPiece("Arm", "Flat", d[1] * centre, d[2] * centre, if alongX then length else width, if alongX then width else length, 0)
		arm.Axis, arm.Sign = if alongX then "X" else "Z", d[1] + d[2]
		if depth >= cfg.Unlocks.Ramps and length >= cfg.SlopeMinLength and rng:NextNumber() < cfg.SlopeChance then
			arm.Style = if rng:NextNumber() < 0.5 then "Ramp" else "Steps"
			arm.TopB = rng:NextInteger(cfg.SlopeRiseMin, cfg.SlopeRiseMax) * (if rng:NextNumber() < 0.5 then 1 else -1)
		else
			arm.Type, arm.Gifts = rollType(rng, weights), true
		end
		table.insert(pieces, arm)
	end
	return pieces
end

local function shifted(pieces: { Piece }, dx: number, dz: number, dTop: number, island: number, tier: number): { Piece }
	local out = {}
	for _, p in pieces do
		local copy = table.clone(p)
		copy.X += dx
		copy.Z += dz
		copy.TopA += dTop
		copy.TopB += dTop
		copy.Island, copy.Tier = island, tier
		table.insert(out, copy)
	end
	return out
end

local function isAnchor(p: Piece): boolean
	return p.Style == "Flat" and (p.Kind == "Hub" or p.Kind == "Pad" or p.Kind == "Arm")
end

-- Tries to put `shape` (local pieces) a jumpable gap away from one of `parents`, facing it, clear of everything placed.
-- Returns the placement or nil. `placed` is every piece so far.
local function findSpot(rng: Random, shape: { Piece }, parents: { Piece }, placed: { Piece })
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
		local gap = cfg.GapMin + rng:NextNumber() * (cfg.GapMax - cfg.GapMin)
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
		-- Clear of everything already placed, and inside the plot's extent.
		local clear, extent = true, 0
		for _, mine in shape do
			local probe = table.clone(mine)
			probe.X += dx
			probe.Z += dz
			local x0, x1, z0, z1 = bounds(probe)
			extent = math.max(extent, math.abs(x0), math.abs(x1), math.abs(z0), math.abs(z1))
			for _, other in placed do
				if gapBetween(probe, other) < cfg.Clearance then
					clear = false
					break
				end
			end
			if not clear then
				break
			end
		end
		if clear and extent <= cfg.MaxExtent then
			found += 1
			local score = math.sqrt(dx * dx + dz * dz) + rng:NextNumber() * cfg.SpreadJitter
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
		else
			magnitude = rng:NextInteger(0, cfg.JumpRise)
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

-- A launcher pad sitting on the tip of `lower`, on the edge facing `higher`. Returns nil when the lower tile is too small
-- to hold one with room to spare: that link cannot be made, so the caller rejects the placement (nothing is clamped around).
local function makeLauncher(lower: Piece, higher: Piece, kind: string): Piece?
	local cfg = Config.TileGen
	local lx0, lx1, lz0, lz1 = bounds(lower)
	local hx0, hx1, hz0, hz1 = bounds(higher)
	-- 3 studs smaller than the tile in each direction: 0.5 inset each side plus 2 studs of slack, so the pad's range is never empty.
	local size = math.min(cfg.LauncherSize, lower.SizeX - cfg.LauncherSlack, lower.SizeZ - cfg.LauncherSlack)
	assert(
		isFinite(lx0, lx1, lz0, lz1, hx0, hx1, hz0, hz1, size),
		string.format(
			"TileGen.makeLauncher: non-finite input lower=%s(%s %s %s %s top %s) higher=%s(%s %s %s %s top %s) size=%s",
			lower.Kind,
			tostring(lower.X),
			tostring(lower.Z),
			tostring(lower.SizeX),
			tostring(lower.SizeZ),
			tostring(lower.TopA),
			higher.Kind,
			tostring(higher.X),
			tostring(higher.Z),
			tostring(higher.SizeX),
			tostring(higher.SizeZ),
			tostring(higher.TopA),
			tostring(size)
		)
	)
	if size < cfg.LauncherMin then
		return nil
	end
	local half = size / 2 + 0.5
	local ax, bx = nearest1d(lx0, lx1, hx0, hx1)
	local az, bz = nearest1d(lz0, lz1, hz0, hz1)
	local px, pz
	if math.abs(ax - bx) > math.abs(az - bz) then -- the other tile is along X
		px = if bx > ax then lx1 - half else lx0 + half
		pz = math.clamp(az, lz0 + half, lz1 - half)
	else
		pz = if bz > az then lz1 - half else lz0 + half
		px = math.clamp(ax, lx0 + half, lx1 - half)
	end
	local pad = newPiece("Launcher", "Flat", px, pz, size, size, lower.TopA + 0.25)
	pad.Type, pad.Island, pad.Tier = kind, lower.Island, lower.Tier
	return pad
end

-- A narrow walkway across the gap between two pieces whose facing edges line up, or nil if they do not.
local function makeBridge(a: Piece, b: Piece, rail: boolean): Piece?
	local cfg = Config.TileGen
	local width = if rail then cfg.RailWidth else cfg.BridgeWidth
	local ax0, ax1, az0, az1 = bounds(a)
	local bx0, bx1, bz0, bz1 = bounds(b)
	local overlapX, overlapZ = math.min(ax1, bx1) - math.max(ax0, bx0), math.min(az1, bz1) - math.max(az0, bz0)
	local style = if rail then "Rail" else "Beam"
	local bridge
	if overlapZ >= width + 3 and overlapX < 0 and -overlapX >= cfg.BridgeMinGap and -overlapX <= cfg.BridgeMaxGap then
		local low, high = if a.X < b.X then a else b, if a.X < b.X then b else a
		local x0, x1 = low.X + low.SizeX / 2, high.X - high.SizeX / 2
		bridge = newPiece("Bridge", style, (x0 + x1) / 2, (math.max(az0, bz0) + math.min(az1, bz1)) / 2, x1 - x0, width, low.TopA)
		bridge.Axis, bridge.TopB = "X", high.TopA
	elseif overlapX >= width + 3 and overlapZ < 0 and -overlapZ >= cfg.BridgeMinGap and -overlapZ <= cfg.BridgeMaxGap then
		local low, high = if a.Z < b.Z then a else b, if a.Z < b.Z then b else a
		local z0, z1 = low.Z + low.SizeZ / 2, high.Z - high.SizeZ / 2
		bridge = newPiece("Bridge", style, (math.max(ax0, bx0) + math.min(ax1, bx1)) / 2, (z0 + z1) / 2, width, z1 - z0, low.TopA)
		bridge.Axis, bridge.TopB = "Z", high.TopA
	end
	if not bridge then
		return nil
	end
	local length = if bridge.Axis == "X" then bridge.SizeX else bridge.SizeZ
	if math.abs(bridge.TopB - bridge.TopA) > length * cfg.BridgeMaxSlope then
		return nil
	end
	bridge.Type = if rail then "Ice" else "Plain" -- rails are fast lanes
	bridge.Island = a.Island
	return bridge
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

-- Removes islands the movement rules cannot reach (or get back from) and numbers the pieces. With the construction in
-- Generate this never removes anything; tests assert that, and it keeps a bad roll from ever stranding a player.
local function finalize(plot: Plot)
	plot.Removed = 0
	for _ = 1, 6 do
		for index, p in plot.Pieces do
			p.Key = "p" .. index
		end
		local ok, bad = TileGen.Reachability(plot)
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
	local radius = 0
	for index, p in plot.Pieces do
		p.Key = "p" .. index
		local x0, x1, z0, z1 = bounds(p)
		radius = math.max(radius, math.abs(x0), math.abs(x1), math.abs(z0), math.abs(z1))
	end
	plot.Radius = radius
end

-- Last resort for the starter island: a bare pad straight out from the hub, always clear because nothing else is placed yet.
local function addStarterFallback(
	rng: Random,
	weights: { [string]: number },
	hub: Piece,
	islands: { { Piece } },
	islandTier: { number },
	pieces: { Piece }
)
	local cfg = Config.TileGen
	local size = cfg.PadNarrow
	local pad = newPiece("Pad", "Flat", hub.SizeX / 2 + cfg.GapMin + size / 2, 0, size, size, hub.TopA)
	pad.Type, pad.Gifts, pad.Island = rollType(rng, weights), true, #islands + 1
	table.insert(islands, { pad })
	table.insert(islandTier, 0)
	table.insert(pieces, pad)
end

-- width: Plot Size grid width (3-9, plus party members); it sets the number of islands. tiers: Rupture tiers (>= 1).
-- arena: a single big flat hub (Warden fights).
function TileGen.Generate(seed: number, width: number, depth: number, rareBonus: number?, tiersWanted: number?, arena: boolean?): Plot
	assert(width >= 1, "TileGen: width must be >= 1")
	local cfg = Config.TileGen
	local rng = Random.new(seed)
	local weights = TileGen.TypeWeights(depth, rareBonus)
	local tiers = math.max(1, tiersWanted or 1)

	local hubSize = if arena then cfg.ArenaSize else cfg.HubSize
	local hub = newPiece("Hub", "Flat", 0, 0, hubSize, hubSize, cfg.HubTop)
	hub.Island = 1
	local pieces: { Piece } = { hub }
	local islands: { { Piece } } = { { hub } } -- islands[i] = the pieces of island i
	local islandTier: { number } = { 0 }
	local plot: Plot = { Seed = seed, Depth = depth, Tiers = tiers, Pieces = pieces, Hub = hub, Radius = 0, Removed = 0 }

	local function islandsOfTier(tier: number): { number }
		local out = {}
		for i = 1, #islands do
			if islandTier[i] == tier then
				table.insert(out, i)
			end
		end
		return out
	end

	-- Puts `shape` a jumpable gap from one of the `parentIslands`. `forced` fixes the rise (tiers, spires). Returns success.
	local function addIsland(shape: { Piece }, parentIslands: { number }, tier: number, forced: number?, allowLift: boolean): boolean
		local parents = {}
		for _, index in parentIslands do
			for _, p in islands[index] do
				if isAnchor(p) then
					table.insert(parents, p)
				end
			end
		end
		if #parents == 0 then
			return false -- nothing on the tier below to link to
		end
		local spot = findSpot(rng, shape, parents, pieces)
		if not spot then
			return false
		end
		local a, b = spot.A, spot.B
		local rise, launcher = pickRise(rng, depth, forced, allowLift)
		local childTop = a.TopA + rise - b.TopA -- b is flat, so its local top is the pad's (0)
		if not forced then
			local shift = tier * Config.Vertical.TierHeight
			local low, high = cfg.HubTop + cfg.MinTop + shift, cfg.HubTop + cfg.MaxTop + shift
			if childTop < low or childTop > high then
				childTop, launcher = a.TopA - b.TopA, nil -- out of the height band: stay level with the parent
			end
		end
		local index = #islands + 1
		local placed = shifted(shape, spot.Dx, spot.Dz, childTop, index, tier)
		local pad, padHost
		if launcher then
			local childAnchor = placed[spot.BIndex]
			local childIsLower = childAnchor.TopA < a.TopA
			local lower, higher = if childIsLower then childAnchor else a, if childIsLower then a else childAnchor
			pad, padHost = makeLauncher(lower, higher, launcher), lower
			if not pad then
				return false -- the lower tile is too small for the launcher this link needs: reject, try another spot
			end
		end
		islands[index], islandTier[index] = placed, tier
		for _, p in placed do
			table.insert(pieces, p)
		end
		if pad then
			table.insert(islands[padHost.Island], pad)
			table.insert(pieces, pad)
		end
		return true
	end

	if not arena then
		local count = math.max(1, math.floor(width * cfg.IslandsPerWidth))
		-- A starter island always sits next to the hub, a plain jump away, so every plot has gifts to collect.
		if not addIsland(makeIsland(rng, depth, weights), { 1 }, 0, 0, false) then
			addStarterFallback(rng, weights, hub, islands, islandTier, pieces)
		end
		for _ = 2, count do
			-- Link to a tier-0 island: half the time the newest (so the plot winds outward), otherwise any.
			for _ = 1, cfg.ShapeRetries do
				local parents = islandsOfTier(0)
				if rng:NextNumber() < 0.5 then
					parents = { parents[#parents] }
				end
				if addIsland(makeIsland(rng, depth, weights), parents, 0, nil, false) then
					break
				end
			end
		end

		-- Rupture tiers: extra islands high above, each reached by a lift pad on the tier below.
		for tier = 1, tiers - 1 do
			for _ = 1, math.max(1, math.ceil(count / 3)) do
				-- A tier island needs a lift pad on a big enough tile below it, so a few tries (new shape, new parent) are normal.
				for _ = 1, cfg.ShapeRetries * 2 do
					if addIsland(makeIsland(rng, depth, weights), islandsOfTier(tier - 1), tier, Config.Vertical.TierHeight, true) then
						break
					end
				end
			end
		end

		-- Spires: towers of single pads, each tier a lift-pad climb above the last.
		if depth >= cfg.Unlocks.Spires then
			for _ = 1, math.min(cfg.MaxSpires, 1 + (depth - cfg.Unlocks.Spires) // cfg.SpiresPerDepth) do
				if addIsland(makeIsland(rng, depth, weights, cfg.SpireTiers[1]), islandsOfTier(0), 0, nil, false) then
					for step = 2, #cfg.SpireTiers do
						if
							not addIsland(makeIsland(rng, depth, weights, cfg.SpireTiers[step]), { #islands }, 0, cfg.SpireTierRise, true)
						then
							break
						end
					end
				end
			end
		end

		-- Beams and rails: narrow walkways across gaps too wide to jump, giving loops and winding routes.
		if depth >= cfg.Unlocks.Beams then
			local rail = depth >= cfg.Unlocks.Rails
			for _ = 1, math.max(1, #islands // cfg.BridgesPerIslands) do
				for _ = 1, 40 do
					local a, b = pieces[rng:NextInteger(1, #pieces)], pieces[rng:NextInteger(1, #pieces)]
					local bridge = if a.Island ~= b.Island and isAnchor(a) and isAnchor(b) then makeBridge(a, b, rail) else nil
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
	finalize(plot)
	return plot
end

return TileGen
