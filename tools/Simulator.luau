-- Economy simulator: a bot that collects every spawned gift, banks every round and always buys the
-- gift upgrade with the best payback. Run with `tools/run-tests.sh --sim` to check early pacing
-- against the design doc (first upgrade ~10 s, first Ignite at 1e10 total Gifts in 10-15 min).
--
-- Assumptions (tune alongside Config.Balance): one gift spawns per spawn interval and the bot
-- collects all of them instantly; no combo, Momentum, tiles or golden gifts yet.

local BigNum = require("../shared/BigNum")
local Config = require("../shared/Config")
local EconomyMath = require("../shared/EconomyMath")
local Formatter = require("../shared/Formatter")
local UpgradeMath = require("../shared/UpgradeMath")

local DT = 0.5
local MAX_SECONDS = 3 * 3600
local EARNERS = { "WrappingPaper", "RibbonPress", "QuickSpawn" } -- upgrades that raise income today
local MILESTONES = { 1e3, 1e6, 1e10 }

local levels: { [string]: number } = {}
local depth, collected = 0, 0
local gifts, total = BigNum.Zero, BigNum.Zero
local pipeline = EconomyMath.BuildGiftPipeline(levels, depth)
local firstBuyAt: number? = nil
local nextMilestone = 1
local report = {}

local function income(lv, pl): number
	-- gifts per second as a plain number is fine here: the sim only runs the first prestige.
	return BigNum.toNumber(EconomyMath.GiftValue(lv, pl)) * EconomyMath.GiftsPerSecond(lv)
end

local function bestPurchase()
	local current = income(levels, pipeline)
	local best, bestPayback, bestCost = nil, math.huge, nil
	for _, id in EARNERS do
		local def = Config.GiftUpgradesById[id]
		if UpgradeMath.Remaining(def, levels[id] or 0) > 0 then
			local cost = UpgradeMath.Cost(def, levels[id] or 0)
			local trial = table.clone(levels)
			trial[id] = (trial[id] or 0) + 1
			local gain = income(trial, EconomyMath.BuildGiftPipeline(trial, depth)) - current
			if gain > 0 then
				local payback = BigNum.toNumber(cost) / gain
				if payback < bestPayback then
					best, bestPayback, bestCost = id, payback, cost
				end
			end
		end
	end
	return best, bestCost
end

local time = 0
while time < MAX_SECONDS and nextMilestone <= #MILESTONES do
	local rate = EconomyMath.GiftsPerSecond(levels)
	local earned = EconomyMath.GiftValue(levels, pipeline) * (rate * DT)
	gifts += earned
	total += earned
	collected += rate * DT
	time += DT

	if collected >= EconomyMath.RoundQuota(depth) then
		collected = 0
		depth += 1
		pipeline = EconomyMath.BuildGiftPipeline(levels, depth)
	end

	local id, cost = bestPurchase()
	while id and BigNum.atLeast(gifts, cost) do
		gifts = BigNum.sub(gifts, cost)
		levels[id] = (levels[id] or 0) + 1
		pipeline = EconomyMath.BuildGiftPipeline(levels, depth)
		firstBuyAt = firstBuyAt or time
		id, cost = bestPurchase()
	end

	if BigNum.toNumber(total) >= MILESTONES[nextMilestone] then
		table.insert(report, string.format("  %-8s total Gifts reached at %6.1f min (Depth %d)", Formatter.format(MILESTONES[nextMilestone]), time / 60, depth))
		nextMilestone += 1
	end
end

print("Economy simulation")
print(string.format("  first upgrade bought at %.1f s (target: under 10 s)", firstBuyAt or -1))
for _, line in report do
	print(line)
end
if nextMilestone <= #MILESTONES then
	print(string.format("  stopped after %.0f min before reaching %s", time / 60, Formatter.format(MILESTONES[nextMilestone])))
end
local parts = {}
for _, def in Config.GiftUpgrades do
	if levels[def.Id] then
		table.insert(parts, def.Name .. " " .. levels[def.Id])
	end
end
print("  final levels: " .. table.concat(parts, ", "))
