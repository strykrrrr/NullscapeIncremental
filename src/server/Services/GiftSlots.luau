-- GiftSlots: where gifts may stand on a plot. Built once per plot from each tile's fixed GiftPattern (seeded by the plot
-- seed and the tile, so a tile always shows the same layout). Hands out free spots (weighted by tile type, skipping fallen
-- tiles and spots still waiting out Config.GiftPattern.RefillDelay), the whole-tile fill order for a round's starting
-- gifts, and takes spots back. Never spawns or pays anything: GiftService owns gifts and calls this.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local GiftMath = require(Shared.GiftMath)
local GiftPattern = require(Shared.GiftPattern)
local PlotBuilder = require(script.Parent.PlotBuilder)

local GiftSlots = {}

export type Slot = { Tile: BasePart, Position: Vector3, TileType: string, Gift: number?, FreeAt: number }
export type Set = { Slots: { Slot }, Tiles: { { Slot } } } -- Tiles: each tile's spots in pattern order

function GiftSlots.Empty(): Set
	return { Slots = {}, Tiles = {} }
end

-- Every spot on a freshly built plot (`parts` from PlotBuilder.Build), in a stable order.
function GiftSlots.Build(plotSeed: number, parts: { [string]: BasePart }): Set
	local keys = {}
	for key, part in parts do
		if part:GetAttribute("GiftSpot") then
			table.insert(keys, key)
		end
	end
	table.sort(keys)
	local set = GiftSlots.Empty()
	for _, key in keys do
		local tile = parts[key]
		local rng = Random.new(GiftPattern.Seed(plotSeed, key))
		local layout = GiftPattern.Layout(tile.Size.X, tile.Size.Z, rng:NextNumber(), rng:NextNumber(), rng:NextNumber())
		local spots = {}
		for _, spot in layout do
			local slot: Slot = {
				Tile = tile,
				Position = PlotBuilder.GiftSpot(tile, spot.U, spot.V),
				TileType = tile:GetAttribute("TileType") or "Plain",
				Gift = nil,
				FreeAt = 0,
			}
			table.insert(spots, slot)
			table.insert(set.Slots, slot)
		end
		table.insert(set.Tiles, spots)
	end
	return set
end

local function standing(tile: BasePart): boolean
	return tile.Parent ~= nil and tile:GetAttribute("Solid") == true
end

-- A spot that may take a gift now.
function GiftSlots.Usable(slot: Slot, now: number): boolean
	return slot.Gift == nil and now >= slot.FreeAt and standing(slot.Tile)
end

-- A free spot, weighted by its tile (GiftMath.TileWeight; `goldenCollapse` favours gilded tiles). Nil when none is free.
function GiftSlots.Pick(set: Set, goldenCollapse: boolean, now: number, roll: number): Slot?
	local candidates, weights = {}, {}
	for _, slot in set.Slots do
		if GiftSlots.Usable(slot, now) then
			table.insert(candidates, slot)
			table.insert(weights, GiftMath.TileWeight(slot.TileType, goldenCollapse))
		end
	end
	if #candidates == 0 then
		return nil
	end
	return candidates[GiftMath.Pick(weights, roll)]
end

-- The spots a round's starting gifts fill, whole tiles at a time in a shuffled tile order, so patterns read complete.
function GiftSlots.StartOrder(set: Set, rng: Random): { Slot }
	local tiles = table.clone(set.Tiles)
	for i = #tiles, 2, -1 do
		local j = rng:NextInteger(1, i)
		tiles[i], tiles[j] = tiles[j], tiles[i]
	end
	local order = {}
	for _, spots in tiles do
		for _, slot in spots do
			table.insert(order, slot)
		end
	end
	return order
end

function GiftSlots.Take(slot: Slot, giftId: number)
	slot.Gift = giftId
end

-- The gift on `slot` is gone; the spot refills after Config.GiftPattern.RefillDelay.
function GiftSlots.Release(slot: Slot, now: number)
	slot.Gift = nil
	slot.FreeAt = now + Config.GiftPattern.RefillDelay
end

-- Every spot free at once (all gifts were cleared).
function GiftSlots.Reset(set: Set)
	for _, slot in set.Slots do
		slot.Gift, slot.FreeAt = nil, 0
	end
end

return GiftSlots
