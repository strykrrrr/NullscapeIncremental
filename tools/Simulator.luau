-- Economy simulator: a bot that collects every spawned gift, banks every round, buys the gift upgrade with the
-- best payback and Ignites as soon as it can, spending Embers on the cheapest tree node it is allowed to buy.
-- Run with `tools/run-tests.sh --sim` to check pacing against the design doc:
--   * first upgrade ~10 s, first Ignite in 10-15 min, and every later run at least 2x faster than the last.
--
-- Assumptions (tune alongside Config.Balance): one gift spawns per spawn interval and the bot collects all of them
-- instantly; no combo, Momentum, tile bonuses, golden gifts, sprites or items yet, so the numbers are a floor for an
-- active player, not a forecast. Ignite is taken at 1e10 total Gifts (the first point it gives an Ember).

local BigNum = require("../shared/BigNum")
local Config = require("../shared/Config")
local EconomyMath = require("../shared/EconomyMath")
local Formatter = require("../shared/Formatter")
local GiftMath = require("../shared/GiftMath")
local PrestigeMath = require("../shared/PrestigeMath")
local UpgradeMath = require("../shared/UpgradeMath")

local DT = 0.5
local MAX_RUN_SECONDS = 3 * 3600
local RUNS = 4
local IGNITE_AT = 1e10
local EARNERS = { "WrappingPaper", "RibbonPress", "QuickSpawn" } -- upgrades that raise income today

local embers = BigNum.Zero
local owned: { [string]: number } = {} -- Ember tree nodes
local nodeOrder = {}
for _, node in Config.EmberTree do
	table.insert(nodeOrder, node.Id)
end
table.sort(nodeOrder, function(a, b)
	return Config.EmberTreeById[a].Cost < Config.EmberTreeById[b].Cost
end)

local function treeMult()
	local fx = PrestigeMath.TreeEffects(owned, embers)
	return BigNum.mul(fx.GiftMult, PrestigeMath.EmberMult(embers)), fx
end

local function extras()
	local mult = treeMult()
	return { Mults = { Prestige = mult } }
end

local function income(levels, pipeline): number
	-- Gifts per second as a plain number is fine here: a run only reaches about 1e10.
	return BigNum.toNumber(EconomyMath.GiftValue(levels, pipeline)) * EconomyMath.GiftsPerSecond(levels)
end

local function spendEmbers()
	local bought = true
	while bought do
		bought = false
		for _, id in nodeOrder do
			if PrestigeMath.CanBuyNode(id, owned, embers) then
				embers = BigNum.sub(embers, PrestigeMath.NodeCost(id, owned))
				owned[id] = 1
				bought = true
				break
			end
		end
	end
end

local function runOnce(): (number, number, number?)
	local levels: { [string]: number } = {}
	local _, fx = treeMult()
	local depth, collected = fx.StartDepth, 0
	local gifts, total = BigNum.Zero, BigNum.Zero
	local pipeline = EconomyMath.BuildGiftPipeline(levels, depth, extras())
	local firstBuyAt: number? = nil
	local time = 0

	local function bestPurchase()
		local current = income(levels, pipeline)
		local best, bestPayback, bestCost = nil, math.huge, nil
		for _, id in EARNERS do
			local def = Config.GiftUpgradesById[id]
			if UpgradeMath.Remaining(def, levels[id] or 0) > 0 then
				local cost = UpgradeMath.Cost(def, levels[id] or 0)
				local trial = table.clone(levels)
				trial[id] = (trial[id] or 0) + 1
				local gain = income(trial, EconomyMath.BuildGiftPipeline(trial, depth, extras())) - current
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

	while time < MAX_RUN_SECONDS and BigNum.toNumber(total) < IGNITE_AT do
		local rate = EconomyMath.GiftsPerSecond(levels)
		local earned = EconomyMath.GiftValue(levels, pipeline) * (rate * DT)
		gifts += earned
		total += earned
		collected += rate * DT
		time += DT

		if collected >= GiftMath.RoundCount(depth) then
			collected = 0
			depth += 1
			pipeline = EconomyMath.BuildGiftPipeline(levels, depth, extras())
		end

		local id, cost = bestPurchase()
		while id and BigNum.atLeast(gifts, cost) do
			gifts = BigNum.sub(gifts, cost)
			levels[id] = (levels[id] or 0) + 1
			pipeline = EconomyMath.BuildGiftPipeline(levels, depth, extras())
			firstBuyAt = firstBuyAt or time
			id, cost = bestPurchase()
		end
	end
	return time, depth, firstBuyAt
end

print("Economy simulation (collects every gift, banks every round, Ignites at 1e10 total Gifts)")
local previous: number? = nil
for run = 1, RUNS do
	local seconds, depth, firstBuy = runOnce()
	local gain = PrestigeMath.EmbersGain(BigNum.new(IGNITE_AT))
	local reached = seconds < MAX_RUN_SECONDS
	local note = ""
	if previous and reached then
		note = string.format("  (%.1fx the previous run)", previous / seconds)
	end
	print(
		string.format(
			"  run %d: %s in %.1f min, Depth %d, +%s Embers%s",
			run,
			if reached then "ignite" else "gave up",
			seconds / 60,
			depth,
			Formatter.format(gain),
			note
		)
	)
	if run == 1 and firstBuy then
		print(string.format("         first upgrade bought at %.1f s (target: under 10 s)", firstBuy))
	end
	if not reached then
		break
	end
	embers = BigNum.add(embers, gain)
	spendEmbers()
	previous = seconds
end
local parts = {}
for _, id in nodeOrder do
	if owned[id] then
		table.insert(parts, Config.EmberTreeById[id].Name)
	end
end
print("  Ember tree bought: " .. (if #parts > 0 then table.concat(parts, ", ") else "nothing"))
print("  Embers left: " .. Formatter.format(embers))
