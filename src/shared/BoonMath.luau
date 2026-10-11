-- BoonMath: run upgrades without the build going wacky (docs/REWORK.md, "Boons"). One slot per move; a boon for a
-- filled slot replaces what is there, or levels it up if it is the same boon (up to Config.BoonMaxLevel). Offers are 3
-- different boons weighted by rarity, never one that is already maxed. Pure, so it is tested. Data in Config.Boons.
-- Called by the run service (server, authoritative) and the client (offer cards).

local Config = require(script.Parent.Config)

local BoonMath = {}

export type Owned = { Id: string, Level: number }
export type Slots = { [string]: Owned } -- slot name -> the boon in it
export type Offer = { Id: string, Level: number, Replaces: string? } -- Level is what it would become

function BoonMath.NewSlots(): Slots
	return {}
end

-- What taking boon `id` would do: the level it would reach, and the boon it would replace (if any).
function BoonMath.Preview(slots: Slots, id: string): Offer
	local def = Config.Boons[id]
	local owned = slots[def.Slot]
	if owned and owned.Id == id then
		return { Id = id, Level = math.min(owned.Level + 1, Config.BoonMaxLevel), Replaces = nil }
	end
	return { Id = id, Level = 1, Replaces = if owned then owned.Id else nil }
end

-- Takes boon `id`: fills its slot (new), levels it (same boon) or swaps it (other boon). Returns "New", "LevelUp" or
-- "Replace", or nil if it was already maxed (nothing changes).
function BoonMath.Take(slots: Slots, id: string): string?
	local def = Config.Boons[id]
	if not def then
		return nil
	end
	local owned = slots[def.Slot]
	if owned and owned.Id == id then
		if owned.Level >= Config.BoonMaxLevel then
			return nil
		end
		owned.Level += 1
		return "LevelUp"
	end
	slots[def.Slot] = { Id = id, Level = 1 }
	return if owned then "Replace" else "New"
end

-- The current number for boon `id` (its level's Value), or nil if not taken.
function BoonMath.Value(slots: Slots, id: string): number?
	local def = Config.Boons[id]
	local owned = def and slots[def.Slot]
	if not owned or owned.Id ~= id then
		return nil
	end
	return def.Value[owned.Level]
end

local function sortedIds(): { string }
	local ids = {}
	for id in Config.Boons do
		table.insert(ids, id)
	end
	table.sort(ids) -- table order is not stable across runs; sorting keeps offers deterministic per seed
	return ids
end

-- `count` different boons to choose from, weighted by rarity, skipping maxed ones and rarities below `minRarity`
-- ("Rare" for an elite gate). `rand` returns 0..1. Returns fewer if the pool runs dry.
function BoonMath.Offer(slots: Slots, rand: () -> number, count: number?, minRarity: string?): { Offer }
	local rank = { Common = 1, Rare = 2, Legendary = 3 }
	local floor = rank[minRarity or "Common"]
	local candidates = {}
	for _, id in sortedIds() do
		local def = Config.Boons[id]
		local owned = slots[def.Slot]
		local maxed = owned and owned.Id == id and owned.Level >= Config.BoonMaxLevel
		if not maxed and rank[def.Rarity] >= floor then
			table.insert(candidates, { Id = id, Weight = Config.BoonRarity[def.Rarity] })
		end
	end
	local offers = {}
	for _ = 1, count or Config.BoonOffer do
		local total = 0
		for _, c in candidates do
			total += c.Weight
		end
		if total <= 0 then
			break
		end
		local roll = rand() * total
		for i, c in candidates do
			roll -= c.Weight
			if roll <= 0 or i == #candidates then
				table.insert(offers, BoonMath.Preview(slots, c.Id))
				table.remove(candidates, i)
				break
			end
		end
	end
	return offers
end

-- Fills a boon's text with its number at `level`.
function BoonMath.Text(id: string, level: number): string
	local def = Config.Boons[id]
	return (string.gsub(def.Text, "{value}", tostring(def.Value[level])))
end

return BoonMath
