-- GiftLayout: where a round's gifts go. Gifts sit on the centre lines of walkways (along a tile's long axis, a plus on
-- square pads), Config.Round.GiftSpacing apart, and the round's gift count is spread evenly over every candidate spot on
-- the plot so the whole plot is worth sweeping. Pure: tiles come in as plain sizes, spots go out as (u, v) in -0.5..0.5
-- across the tile (PlotBuilder.GiftSpot turns them into positions). Deterministic for the same input.
-- Called by GiftService.

local Config = require(script.Parent.Config)

local GiftLayout = {}

export type Tile = { SizeX: number, SizeZ: number }
export type Spot = { Tile: number, U: number, V: number }

local SQUARE_RATIO = 1.35 -- tiles closer to square than this get a plus instead of one line

-- Evenly spaced points along a line of usable `length`, as fractions -0.5..0.5 (one point in the middle if it is short).
local function along(length: number, spacing: number): { number }
	local count = math.max(1, math.floor(length / spacing) + 1)
	if count == 1 then
		return { 0 }
	end
	local out = {}
	for i = 0, count - 1 do
		table.insert(out, -0.5 + i / (count - 1))
	end
	return out
end

-- Every candidate spot on one tile.
function GiftLayout.TileSpots(tile: Tile, index: number): { Spot }
	local margin = Config.Props.Gift.EdgeMargin
	local spacing = Config.Round.GiftSpacing
	local spots = {}
	local long, short = math.max(tile.SizeX, tile.SizeZ), math.min(tile.SizeX, tile.SizeZ)
	local alongX = tile.SizeX >= tile.SizeZ
	for _, t in along(long - margin, spacing) do
		if alongX then
			table.insert(spots, { Tile = index, U = t, V = 0 })
		else
			table.insert(spots, { Tile = index, U = 0, V = t })
		end
	end
	if long / math.max(short, 1) < SQUARE_RATIO then
		-- A pad: the cross line too, skipping the centre (already used).
		for _, t in along(short - margin, spacing) do
			if math.abs(t) > 1e-6 then
				if alongX then
					table.insert(spots, { Tile = index, U = 0, V = t })
				else
					table.insert(spots, { Tile = index, U = t, V = 0 })
				end
			end
		end
	end
	return spots
end

-- Picks `count` spots spread evenly over all tiles' candidates (every candidate if there are fewer).
function GiftLayout.Plan(tiles: { Tile }, count: number): { Spot }
	local candidates = {}
	for index, tile in tiles do
		for _, spot in GiftLayout.TileSpots(tile, index) do
			table.insert(candidates, spot)
		end
	end
	if #candidates <= count then
		return candidates
	end
	local chosen = {}
	local step = #candidates / count
	for i = 0, count - 1 do
		table.insert(chosen, candidates[math.floor(i * step) + 1])
	end
	return chosen
end

return GiftLayout
