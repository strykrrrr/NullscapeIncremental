-- OfferLogic: when offers happen and what they contain. Pure and seeded so results are reproducible.
-- Curse offer: every 5 Depth, pick one of three (or skip). Enemy offer: every 10 Depth, pick one of two.

local Config = require(script.Parent.Config)
local EnemyLogic = require(script.Parent.EnemyLogic)

local OfferLogic = {}

export type Offer = { Kind: string, Options: { string }, Skippable: boolean, Depth: number }

local function shuffled(list: { string }, rng: Random): { string }
	local copy = table.clone(list)
	for i = #copy, 2, -1 do
		local j = rng:NextInteger(1, i)
		copy[i], copy[j] = copy[j], copy[i]
	end
	return copy
end

local function take(list: { string }, n: number): { string }
	local out = {}
	for i = 1, math.min(n, #list) do
		out[i] = list[i]
	end
	return out
end

-- Curse offer for this Depth if one is due. `data` is the saved Curses table. Never offers an active curse.
function OfferLogic.CurseOffer(data, depth: number, seed: number, options: number?): Offer?
	if depth < data.NextOfferDepth then
		return nil
	end
	local pool = {}
	for _, id in Config.CurseOrder do
		if not table.find(data.Active, id) then
			table.insert(pool, id)
		end
	end
	if #pool == 0 then
		return nil
	end
	return { Kind = "Curse", Options = take(shuffled(pool, Random.new(seed)), options or 3), Skippable = true, Depth = depth }
end

-- Greater Curse offer: every 25 Depth, all three options (minus any already active). Skipping costs Gold.
function OfferLogic.GreaterOffer(data, depth: number): Offer?
	if depth < (data.NextGreaterDepth or Config.GreaterOfferEvery) then
		return nil
	end
	local options = {}
	for _, id in Config.GreaterOrder do
		if not table.find(data.Active, id) then
			table.insert(options, id)
		end
	end
	if #options == 0 then
		return nil
	end
	return { Kind = "Greater", Options = options, Skippable = true, Depth = depth }
end

function OfferLogic.NextGreaterDepth(depth: number): number
	return depth + Config.GreaterOfferEvery
end

function OfferLogic.EnemyOffer(data, depth: number, seed: number): Offer?
	if depth < data.NextOfferDepth then
		return nil
	end
	local pool = {}
	for _, id in EnemyLogic.Available(depth) do
		if not table.find(data.Active, id) then
			table.insert(pool, id)
		end
	end
	if #pool == 0 then
		return nil
	end
	return { Kind = "Enemy", Options = take(shuffled(pool, Random.new(seed)), 2), Skippable = false, Depth = depth }
end

-- Depth of the next offer after this one is resolved (picked or skipped).
function OfferLogic.NextCurseDepth(depth: number): number
	return depth + Config.CurseOfferEvery
end

function OfferLogic.NextEnemyDepth(depth: number): number
	return depth + Config.EnemyOfferEvery
end

-- True when `choice` is a legal answer to `offer` (nil = skip).
function OfferLogic.IsValidChoice(offer: Offer, choice: string?): boolean
	if choice == nil then
		return offer.Skippable
	end
	return table.find(offer.Options, choice) ~= nil
end

return OfferLogic
