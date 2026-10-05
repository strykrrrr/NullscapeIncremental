-- TileGen: deterministic plot layouts. Same (seed, width, depth, rareBonus) always gives the same grid.
-- Grid is width x width; each cell is { X, Z, Void, Type }. Guarantees:
--   * the spawn tile is the centre cell and is never void
--   * the beacon is on the (non-void) tile farthest from spawn
--   * no two void tiles are adjacent to the beacon, and spawn connects to the beacon over solid tiles

local Config = require(script.Parent.Config)

local TileGen = {}

export type Tile = { X: number, Z: number, Void: boolean, Type: string, Tier: number }
export type Plot = {
	Width: number,
	Seed: number,
	Tiers: number,
	Tiles: { { Tile } }, -- Tiles[x][z], 1-based
	Spawn: { X: number, Z: number },
	Beacon: { X: number, Z: number },
}

local NEIGHBOURS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

-- Probability of each tile type at a Depth (sums to 1). rareBonus (Better Odds) shifts plain share into rare types.
function TileGen.TypeWeights(depth: number, rareBonus: number?): { [string]: number }
	local cfg = Config.TileGen
	local t = math.clamp((depth - 1) / (cfg.PlainFloorDepth - 1), 0, 1)
	local plain = cfg.PlainShareAtDepth1 + (cfg.PlainShareFloor - cfg.PlainShareAtDepth1) * t
	local rare = {}
	for _, tile in Config.TileTypes do
		if tile.Id ~= "Plain" and depth >= tile.UnlockDepth then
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

local function inBounds(width: number, x: number, z: number): boolean
	return x >= 1 and x <= width and z >= 1 and z <= width
end

local function connected(tiles, width: number, from, to): boolean
	local seen = { [from.X * 1000 + from.Z] = true }
	local queue, head = { from }, 1
	while head <= #queue do
		local cur = queue[head]
		head += 1
		if cur.X == to.X and cur.Z == to.Z then
			return true
		end
		for _, d in NEIGHBOURS do
			local x, z = cur.X + d[1], cur.Z + d[2]
			if inBounds(width, x, z) and not tiles[x][z].Void and not seen[x * 1000 + z] then
				seen[x * 1000 + z] = true
				table.insert(queue, { X = x, Z = z })
			end
		end
	end
	return false
end

function TileGen.Generate(seed: number, width: number, depth: number, rareBonus: number?, tiersWanted: number?): Plot
	assert(width >= 1, "TileGen: width must be >= 1")
	local rng = Random.new(seed)
	local weights = TileGen.TypeWeights(depth, rareBonus)
	local centre = math.ceil(width / 2)
	local spawn = { X = centre, Z = centre }

	local tiles = {}
	for x = 1, width do
		tiles[x] = {}
		for z = 1, width do
			local isVoid = rng:NextNumber() < Config.TileGen.EmptyChance
			if x == spawn.X and z == spawn.Z then
				isVoid = false
			end
			tiles[x][z] = { X = x, Z = z, Void = isVoid, Type = rollType(rng, weights), Tier = 0 }
		end
	end

	-- Vertical tiers: rows above the spawn row are split into bands at increasing heights. The last row of each lower band
	-- is a full strip of Lift pads (so you can cross anywhere), and the beacon lives on the top tier.
	local tiers = 1
	if (tiersWanted or 1) > 1 and width >= Config.Vertical.MinWidth then
		local firstHigh = centre + 2 -- row 1 above the pad row that ends the spawn band
		local remaining = width - (centre + 1)
		tiers = math.min(tiersWanted :: number, 1 + remaining) -- every higher band needs at least one row
		local perBand = math.max(1, remaining // (tiers - 1))
		local function bandOf(z: number): number
			if z <= centre + 1 then
				return 0
			end
			return math.min(tiers - 1, 1 + (z - firstHigh) // perBand)
		end
		for x = 1, width do
			for z = 1, width do
				tiles[x][z].Tier = bandOf(z)
			end
		end
		-- Pad rows: the last row of each band except the top one.
		for x = 1, width do
			for z = 1, width - 1 do
				if bandOf(z) < bandOf(z + 1) then
					tiles[x][z].Void = false
					tiles[x][z].Type = "Lift"
				end
			end
		end
	end

	-- Beacon: farthest tile from spawn on the top tier. Ties are broken by scan order, so it stays deterministic.
	local beacon, bestDist = spawn, -1
	for x = 1, width do
		for z = 1, width do
			if tiles[x][z].Tier == tiers - 1 then
				local dist = (x - spawn.X) ^ 2 + (z - spawn.Z) ^ 2
				if dist > bestDist then
					beacon, bestDist = { X = x, Z = z }, dist
				end
			end
		end
	end
	tiles[beacon.X][beacon.Z].Void = false
	tiles[beacon.X][beacon.Z].Type = "Plain"
	-- The spawn tile is always plain too: a bounce pad or brittle tile under your feet at the start of a round is just
	-- unfair (you would be launched or start falling the moment you land).
	tiles[spawn.X][spawn.Z].Type = "Plain"

	-- Never two void tiles next to the beacon.
	local voidNext = {}
	for _, d in NEIGHBOURS do
		local x, z = beacon.X + d[1], beacon.Z + d[2]
		if inBounds(width, x, z) and tiles[x][z].Void then
			table.insert(voidNext, tiles[x][z])
		end
	end
	for i = 2, #voidNext do
		voidNext[i].Void = false
	end

	-- Guarantee a walkable route: carve a straight L-shaped path if the roll blocked it.
	if not connected(tiles, width, spawn, beacon) then
		local x, z = spawn.X, spawn.Z
		while x ~= beacon.X do
			x += if beacon.X > x then 1 else -1
			tiles[x][z].Void = false
		end
		while z ~= beacon.Z do
			z += if beacon.Z > z then 1 else -1
			tiles[x][z].Void = false
		end
	end

	return { Width = width, Seed = seed, Tiers = tiers, Tiles = tiles, Spawn = spawn, Beacon = beacon }
end

-- Height of a tier above the base tier, in studs.
function TileGen.TierHeight(tier: number): number
	return tier * Config.Vertical.TierHeight
end

-- World-space centre of a tile relative to the plot centre (Y = 0), in studs.
function TileGen.TileOffset(plot: Plot, x: number, z: number): (number, number)
	local size = Config.TileGen.TileSize
	local half = (plot.Width + 1) / 2
	return (x - half) * size, (z - half) * size
end

return TileGen
