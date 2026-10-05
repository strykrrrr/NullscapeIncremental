-- GiftMath: golden gift odds and weighted tile choice for spawns. Pure.

local Config = require(script.Parent.Config)

local GiftMath = {}

-- Chance that a spawned normal gift is golden: 0.5% base, x2 with Golden Touch, +10% per Ignite.
function GiftMath.RareGoldenChance(goldenChanceMult: number, ignites: number): number
	local base = Config.Gifts.RareGoldenChance
	return math.min(1, base * goldenChanceMult * (1 + Config.Gifts.IgniteGoldenBonus * ignites))
end

-- Relative weight of a tile for placing a gift. Ice tiles spawn 50% more normal gifts; gilded tiles are
-- the preferred home of collapse golden gifts.
function GiftMath.TileWeight(tileType: string, golden: boolean): number
	for _, def in Config.TileTypes do
		if def.Id == tileType then
			if golden then
				return if def.GoldenChanceMult then Config.Gifts.GildedCollapseWeight else 1
			end
			return def.SpawnRateMult or 1
		end
	end
	return 1
end

-- Rarer variants of a normal gift. `roll` is in [0, 1). A variant only appears once its Shard node is owned.
-- Returns "Prism", "Void" or nil.
function GiftMath.Variant(roll: number, prismUnlocked: boolean, voidUnlocked: boolean): string?
	local v = Config.GiftVariants
	local acc = 0
	if prismUnlocked then
		acc += v.Prism.Chance
		if roll < acc then
			return "Prism"
		end
	end
	if voidUnlocked then
		acc += v.Void.Chance
		if roll < acc then
			return "Void"
		end
	end
	return nil
end

-- Picks an index from `weights` given roll in [0, 1).
function GiftMath.Pick(weights: { number }, roll: number): number
	local total = 0
	for _, w in weights do
		total += w
	end
	local target, acc = roll * total, 0
	for i, w in weights do
		acc += w
		if target < acc then
			return i
		end
	end
	return #weights
end

return GiftMath
