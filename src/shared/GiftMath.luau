-- GiftMath: how many gifts a round has and how they arrive (count, start pile, spawn pace), golden gift odds and the
-- weighted tile choice for spawns. Pure: no Instances. Called by RoundLogic, GiftService, PlotService and the tests.

local Config = require(script.Parent.Config)

local GiftMath = {}

local Count = Config.GiftCount

-- Gifts in a round: base(depth) + perExtraPlayer(depth) x (players - 1), rounded up and capped.
function GiftMath.RoundCount(depth: number, players: number?): number
	local steps = math.max(0, depth - 1)
	local base = Count.BaseStart + Count.BaseScale * steps ^ Count.BaseCurve
	local perExtra = Count.PerPlayerStart + Count.PerPlayerPerDepth * steps
	local extra = math.max(0, (players or 1) - 1)
	return math.min(Count.Cap, math.ceil(base + perExtra * extra))
end

-- Gifts already waiting when a round begins: a share of the count plus `extra` (Bigger Piles), never above the count.
function GiftMath.StartCount(count: number, extra: number): number
	return math.min(count, math.floor(count * Count.StartShare) + extra)
end

-- How much faster than the upgraded interval the rest of a big round spawns (x1 for small rounds).
function GiftMath.SpawnRateScale(count: number): number
	return math.max(1, count / Count.SpawnRefCount)
end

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
