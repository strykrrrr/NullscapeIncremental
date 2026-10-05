-- AltarLogic: shrine tile altars (design doc "Altars"). One shrine per round at most, 25% chance from Depth 10.
-- Each altar is a choice the player can ignore. Pure: the service applies the effects.

local BigNum = require(script.Parent.BigNum)
local Config = require(script.Parent.Config)

local AltarLogic = {}

-- Does this round have a shrine, and which altar? `rng` is a Random, `depth` the round's Depth.
function AltarLogic.Roll(rng, depth: number, lastAltar: string): string?
	local rules = Config.AltarRules
	if depth < rules.MinDepth or rng:NextNumber() >= rules.Chance then
		return nil
	end
	local pool = {}
	for _, id in Config.AltarOrder do
		if id ~= "Mirror" or lastAltar ~= "" then
			table.insert(pool, id)
		end
	end
	return pool[rng:NextInteger(1, #pool)]
end

-- Gold cost of an altar. `gold` = current Gold, `goldenValue` = one golden gift's Gold value now.
function AltarLogic.Cost(altar: string, gold, goldenValue, depth: number)
	local rules = Config.AltarRules
	if altar == "Greed" then
		return BigNum.mul(gold, rules.GreedGoldFraction)
	elseif altar == "Passage" then
		return BigNum.mul(goldenValue, rules.PassageGoldenGifts * (1 + math.floor(depth / 25)))
	elseif altar == "Ward" then
		return BigNum.mul(goldenValue, rules.WardGoldenGifts * (1 + math.floor(depth / 25)))
	elseif altar == "Cleansing" then
		return BigNum.mul(goldenValue, rules.CleansingGoldenGifts)
	end
	return BigNum.Zero
end

-- The curse a Cleansing removes: the heaviest one (ties: the first listed).
function AltarLogic.CurseToCleanse(active: { string }): string?
	local best, bestWeight = nil, -1
	for _, id in active do
		local w = Config.Curses[id].Weight
		if w > bestWeight then
			best, bestWeight = id, w
		end
	end
	return best
end

-- Resolves Mirror into the altar it repeats (never Mirror itself).
function AltarLogic.Resolve(altar: string, lastAltar: string): string?
	if altar ~= "Mirror" then
		return altar
	end
	return if lastAltar ~= "" and lastAltar ~= "Mirror" then lastAltar else nil
end

function AltarLogic.FortuneOutcome(rng): string
	local list = Config.AltarRules.FortuneOutcomes
	return list[rng:NextInteger(1, #list)]
end

return AltarLogic
