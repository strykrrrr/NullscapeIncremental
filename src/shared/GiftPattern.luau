-- GiftPattern: where a round's gifts sit on each tile. Every gift is placed at round start in a designed, symmetrical
-- pattern instead of at random spots, and a tile's gift count comes from its size and type (so a bigger plot holds more).
--   Long tiles (arms, bridges, long pads): a line down the long axis. Near each end the gifts weave left and right,
--   through the middle they run straight, and the two ends mirror each other.
--   Square tiles (pads): a plus that echoes the island's shape, centre first.
-- Pure: no Roblox instances. Spots are in the tile's own normalised frame, -0.5..0.5 on each axis (what
-- PlotBuilder.GiftSpot takes). Called by GiftService; must not decide anything about collection or value.

local Config = require(script.Parent.Config)

local P = Config.GiftPattern

local GiftPattern = {}

export type Tile = { SizeX: number, SizeZ: number, Type: string? }
export type Spot = { U: number, V: number } -- U along X, V along Z

-- Studs between neighbouring gifts on this tile type at this density (Rich and other dense types pack gifts closer).
function GiftPattern.Spacing(tileType: string?, density: number): number
	local typeDensity = (tileType and P.TypeDensity[tileType]) or 1
	return math.max(P.MinSpacing, P.Spacing / (typeDensity * math.max(density, 1e-6)))
end

-- How far a gift strays sideways at position t (-0.5..0.5 along the tile): nothing in the straight middle, rising to full
-- weave at the ends. Symmetric in t, so both ends weave alike.
local function weave(t: number): number
	local fromMiddle = math.abs(t) * 2
	local straight = P.StraightMiddle
	if fromMiddle <= straight then
		return 0
	end
	local f = math.min(1, (fromMiddle - straight) / (1 - straight))
	return f * f * (3 - 2 * f) -- smoothstep: eases out of the straight part
end

-- Gifts along a line of `count`, weaving near the ends. `sideways` is the lateral reach in the normalised frame.
local function line(count: number, sideways: number): { { Along: number, Across: number } }
	local out = {}
	for i = 0, count - 1 do
		local t = if count == 1 then 0 else -0.5 + i / (count - 1)
		-- Step index from the nearer end: mirror positions get the same side, so the two ends match.
		local fromEnd = math.min(i, count - 1 - i)
		local side = if fromEnd % 2 == 0 then 1 else -1
		table.insert(out, { Along = t, Across = side * sideways * weave(t) })
	end
	return out
end

local function usable(size: number): number
	return math.max(0, size - Config.Props.Gift.EdgeMargin)
end

-- The pattern for one tile. `density` scales how tightly gifts pack (Bigger Piles; 1 = base).
function GiftPattern.ForTile(tile: Tile, density: number): { Spot }
	local spacing = GiftPattern.Spacing(tile.Type, density)
	local alongX = tile.SizeX >= tile.SizeZ
	local length, width = if alongX then tile.SizeX else tile.SizeZ, if alongX then tile.SizeZ else tile.SizeX
	local spots: { Spot } = {}
	local function add(along: number, across: number)
		table.insert(spots, if alongX then { U = along, V = across } else { U = across, V = along })
	end

	if length >= width * P.LongRatio then
		local count = math.max(P.MinPerLongTile, math.floor(usable(length) / spacing) + 1)
		for _, gift in line(count, P.WeaveAmplitude) do
			add(gift.Along, gift.Across)
		end
		return spots
	end

	-- Square-ish: a plus, centre first, arms out to the usable edge in both axes, `reach` gifts per arm.
	local reach = math.min(P.MaxPlusReach, math.floor(usable(width) / 2 / spacing))
	add(0, 0)
	for step = 1, reach do
		local d = 0.5 * step / reach
		add(d, 0)
		add(-d, 0)
		add(0, d)
		add(0, -d)
	end
	return spots
end

-- Every tile's pattern for one round. If the total would pass `cap` (plot part budget), the density is lowered until it
-- fits, so patterns stay whole instead of some tiles going empty. Returns one spot list per tile, in `tiles` order.
function GiftPattern.Plan(tiles: { Tile }, density: number, cap: number): ({ { Spot } }, number)
	local plan, total
	for _ = 1, P.FitAttempts do
		plan, total = {}, 0
		for i, tile in tiles do
			plan[i] = GiftPattern.ForTile(tile, density)
			total += #plan[i]
		end
		if total <= cap then
			break
		end
		density *= cap / total
	end
	return plan, total
end

return GiftPattern
