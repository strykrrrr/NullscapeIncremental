-- GiftPattern: the fixed gift layout of a tile. Every tile with gifts gets one straight line along its long side, a gift
-- every Config.GiftPattern.Spacing studs. Some tiles nudge their end gifts sideways: the first ones one way and the last
-- ones the other way by the same amount, so the tile reads the same from either end (turned 180 degrees). Pure: rolls
-- come in as numbers. Called by GiftSlots (server), TileGen (how many spots a plot holds), ScreenshotRig and the tests.

local Config = require(script.Parent.Config)

local GiftPattern = {}

local P = Config.GiftPattern
local MARGIN = Config.Props.Gift.EdgeMargin -- PlotBuilder.GiftSpot keeps gifts this far in from the edges

export type Spot = { U: number, V: number } -- -0.5..0.5 across the tile's X and Z (PlotBuilder.GiftSpot)

-- A stable number for a tile, so the same plot seed and tile always roll the same pattern.
function GiftPattern.Seed(plotSeed: number, key: string): number
	local h = 5381
	for i = 1, #key do
		h = (h * 33 + string.byte(key, i)) % 2147483647
	end
	return (plotSeed * 31 + h) % 2147483647
end

-- Sideways nudges for `count` gifts in a row: zero in the middle; with `ends` > 0 the first `ends` gifts lean to one side
-- (the outermost by `offset`, each next one by half the last) and the last `ends` mirror them on the other side.
function GiftPattern.EndOffsets(count: number, ends: number, offset: number): { number }
	local offsets = table.create(count, 0)
	if ends <= 0 or count < 2 * ends + 1 then
		return offsets -- too short for a straight middle: keep it straight
	end
	local nudge = offset
	for i = 1, ends do
		offsets[i] = -nudge
		offsets[count + 1 - i] = nudge
		nudge /= 2
	end
	return offsets
end

-- How many gifts a tile `sizeX` by `sizeZ` studs holds (its line's length; the rolls never change it).
function GiftPattern.Count(sizeX: number, sizeZ: number): number
	return math.floor(math.max(0, math.max(sizeX, sizeZ) - MARGIN) / P.Spacing) + 1
end

-- Gift spots on every gift-capable piece in `pieces` (TileGeometry pieces: SizeX, SizeZ, Gifts).
function GiftPattern.SpotsOn(pieces: { { SizeX: number, SizeZ: number, Gifts: boolean } }): number
	local total = 0
	for _, p in pieces do
		if p.Gifts then
			total += GiftPattern.Count(p.SizeX, p.SizeZ)
		end
	end
	return total
end

-- The layout for a tile `sizeX` by `sizeZ` studs. `axisRoll` picks the line's direction on a square tile, `endsRoll`
-- decides whether the ends are nudged (Config.GiftPattern.EndsChance) and `countRoll` how many gifts at each end.
function GiftPattern.Layout(sizeX: number, sizeZ: number, axisRoll: number, endsRoll: number, countRoll: number): { Spot }
	local alongX = if math.abs(sizeX - sizeZ) < 1e-6 then axisRoll < 0.5 else sizeX > sizeZ
	local across = math.max(0, (if alongX then sizeZ else sizeX) - MARGIN)
	local count = GiftPattern.Count(sizeX, sizeZ)
	local ends = if endsRoll < P.EndsChance then 1 + math.floor(countRoll * P.EndGiftsMax) else 0
	-- The nudge in tile units (GiftSpot scales by the usable width), never past the edge margin.
	local offset = if across > 0 then math.min(0.5, P.EndOffset / across) else 0
	local offsets = GiftPattern.EndOffsets(count, ends, offset)
	local spots = table.create(count)
	for i = 1, count do
		local t = if count == 1 then 0 else (i - 1) / (count - 1) - 0.5
		spots[i] = if alongX then { U = t, V = offsets[i] } else { U = offsets[i], V = t }
	end
	return spots
end

return GiftPattern
