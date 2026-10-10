-- EconomyMath: pure gift-economy formulas shared by the server, the client UI and the simulator.
-- Never reads player state itself; callers pass in upgrade levels and Depth.

local BigNum = require(script.Parent.BigNum)
local Config = require(script.Parent.Config)
local Multipliers = require(script.Parent.Multipliers)

local Balance = Config.Balance

local EconomyMath = {}

local function level(levels: { [string]: number }, id: string): number
	return levels[id] or 0
end

-- Registers every upgrade and Depth source on a fresh pipeline. Later systems (tiles, classes,
-- curses, prestige) call SetMult/SetPow on the same pipeline instead of touching this file.
-- extras: optional { Mults = { [source] = number | BigNum }, Pows = { [source] = number } } for systems
-- that feed the pipeline from saved data (class, mastery, curses, prestige, passes).
function EconomyMath.BuildGiftPipeline(levels: { [string]: number }, depth: number, extras: { Mults: any?, Pows: any? }?)
	local pipeline = Multipliers.new()
	if extras then
		for source, value in extras.Mults or {} do
			pipeline:SetMult(source, value)
		end
		for source, value in extras.Pows or {} do
			pipeline:SetPow(source, value)
		end
	end
	pipeline:SetMult("Depth", BigNum.fromLog10(math.max(0, depth) * math.log10(Balance.GiftValuePerDepth)))
	pipeline:SetMult("RibbonPress", BigNum.fromLog10(level(levels, "RibbonPress") * math.log10(1.5)))
	return pipeline
end

-- Wrapping Paper: +1 base gift value per level.
function EconomyMath.BaseGiftValue(levels: { [string]: number })
	return BigNum.new(Balance.GiftValueBase + level(levels, "WrappingPaper"))
end

function EconomyMath.GiftValue(levels: { [string]: number }, pipeline)
	return BigNum.round(pipeline:Apply(EconomyMath.BaseGiftValue(levels)))
end

-- Quick Spawn: -5% refill interval per level, floored at SpawnIntervalMin. Every round's gifts are placed at once; the
-- interval only paces refills of gifts lost mid-round (broken by a curse, dropped with a tile).
function EconomyMath.SpawnInterval(levels: { [string]: number }): number
	return math.max(Balance.SpawnIntervalMin, Balance.SpawnIntervalStart * 0.95 ^ level(levels, "QuickSpawn"))
end

-- Bigger Piles: gifts pack closer in every tile's pattern (more gifts per round, more income). 1 = base density.
function EconomyMath.GiftDensity(levels: { [string]: number }): number
	local P = Config.GiftPattern
	return math.min(P.MaxDensity, 1 + P.BiggerPilesDensity * level(levels, "BiggerPiles"))
end

-- Better Odds: +2% rare tile chance per level.
function EconomyMath.RareTileBonus(levels: { [string]: number }): number
	return 0.02 * level(levels, "BetterOdds")
end

-- Plot width: +1 grid width per Plot Size level and per DepthPerPlotWidth Depth, capped at MaxPlotWidth. Deeper plots are
-- bigger even without the upgrade.
function EconomyMath.PlotWidth(levels: { [string]: number }, depth: number?): number
	local fromDepth = math.floor((depth or 0) / Balance.DepthPerPlotWidth)
	return math.min(Balance.MaxPlotWidth, Balance.StartPlotWidth + level(levels, "PlotSize") + fromDepth)
end

-- Vertical tiers: one extra tier per Rupture (max Config.Vertical.MaxTiers), only on plots wide enough to hold them.
function EconomyMath.PlotTiers(ruptures: number, width: number): number
	if width < Config.Vertical.MinWidth then
		return 1
	end
	return 1 + math.min(Config.Vertical.MaxTiers - 1, math.max(0, ruptures))
end

-- Gifts needed to finish a round (a count, not a value).
function EconomyMath.RoundQuota(depth: number): number
	return math.min(Balance.QuotaCap, math.ceil(Balance.QuotaBase * Balance.QuotaPerDepth ^ depth))
end

-- Expected gifts per second from spawning alone (single spawner, no collecting delay).
function EconomyMath.GiftsPerSecond(levels: { [string]: number }): number
	return 1 / EconomyMath.SpawnInterval(levels)
end

return EconomyMath
