-- RoundLogic: pure rules for one round, as docs/REWORK.md specifies it. Owns no Roblox state, so RoundService stays an
-- orchestrator and every rule here is unit-tested.
--
--   Intro -> Gathering -> Collapsing -> Banked   (touched the beacon: Depth + 1)
--                                    -> Failed   (fell during the collapse: same Depth again)
--
-- All gifts are placed at the start; the collapse starts once Quota of them are collected. Golden gifts appear at the
-- collapse and are worth Gold, held at risk until you bank.
-- Called by RoundService, GiftService and HazardService (server) and the HUD (client, for display rules only).

local Config = require(script.Parent.Config)

local RoundLogic = {}

export type Phase = "Intro" | "Gathering" | "Collapsing" | "Banked" | "Failed"
export type Round = {
	Depth: number,
	Phase: Phase,
	Total: number, -- gifts placed on the plot
	Quota: number, -- gifts needed to start the collapse
	Collected: number,
	GoldenTotal: number,
	GoldenCollected: number,
}

local cfg = Config.Round

function RoundLogic.GiftCount(depth: number): number
	return math.min(cfg.GiftsMax, cfg.GiftsBase + cfg.GiftsPerDepth * math.max(1, depth))
end

function RoundLogic.Quota(total: number): number
	return math.max(1, math.ceil(total * cfg.QuotaShare))
end

function RoundLogic.GoldenCount(depth: number): number
	return math.min(cfg.GoldenMax, cfg.GoldenBase + depth // cfg.GoldenPerDepth)
end

-- TileGen grid width: the plot grows one step every PlotWidthEvery Depth.
function RoundLogic.PlotWidth(depth: number): number
	return math.min(cfg.PlotWidthMax, cfg.PlotWidthBase + (math.max(1, depth) - 1) // cfg.PlotWidthEvery)
end

-- A new round in its Intro. `total` is how many gifts were actually placed (a small plot may hold fewer than asked).
function RoundLogic.NewRound(depth: number, total: number): Round
	return {
		Depth = depth,
		Phase = "Intro",
		Total = total,
		Quota = RoundLogic.Quota(total),
		Collected = 0,
		GoldenTotal = 0,
		GoldenCollected = 0,
	}
end

function RoundLogic.StartGathering(round: Round): boolean
	if round.Phase ~= "Intro" then
		return false
	end
	round.Phase = "Gathering"
	return true
end

-- Counts collected gifts. Returns true exactly once: on the pickup that fills the quota while gathering.
function RoundLogic.AddCollected(round: Round, count: number): boolean
	if round.Phase ~= "Gathering" and round.Phase ~= "Collapsing" then
		return false
	end
	local before = round.Collected
	round.Collected = math.min(round.Total, before + count)
	return round.Phase == "Gathering" and before < round.Quota and round.Collected >= round.Quota
end

function RoundLogic.StartCollapse(round: Round, golden: number): boolean
	if round.Phase ~= "Gathering" then
		return false
	end
	round.Phase = "Collapsing"
	round.GoldenTotal = golden
	return true
end

function RoundLogic.AddGolden(round: Round): boolean
	if round.Phase ~= "Collapsing" then
		return false
	end
	round.GoldenCollected += 1
	return true
end

-- Touching the beacon during the collapse. Returns the next Depth, or nil if banking is not possible now.
function RoundLogic.Bank(round: Round): number?
	if round.Phase ~= "Collapsing" then
		return nil
	end
	round.Phase = "Banked"
	return round.Depth + 1
end

-- Falling during the collapse ends the round with no Depth gain.
function RoundLogic.Fail(round: Round): boolean
	if round.Phase ~= "Collapsing" then
		return false
	end
	round.Phase = "Failed"
	return true
end

-- Order in which tile pieces fall during a collapse: furthest from the hub first, so arm tips go before the pads they
-- hang off. `pieces` is { Key, X, Z } (offsets from the hub); ties are broken by `tieBreak(key)` (a seeded shuffle).
function RoundLogic.CollapseOrder(pieces: { { Key: string, X: number, Z: number } }, tieBreak: (string) -> number)
	local order = {}
	for _, piece in pieces do
		table.insert(order, { Key = piece.Key, Distance = math.sqrt(piece.X * piece.X + piece.Z * piece.Z), Tie = tieBreak(piece.Key) })
	end
	table.sort(order, function(a, b)
		if a.Distance ~= b.Distance then
			return a.Distance > b.Distance
		end
		return a.Tie < b.Tie
	end)
	return order
end

-- Seconds between tile drops so the whole plot (except the hub) has fallen by the end of the collapse.
function RoundLogic.DropInterval(tileCount: number): number
	return cfg.CollapseSeconds / math.max(1, tileCount)
end

-- Which positions in a collapse order of `tileCount` tiles get the `golden` golden gifts: spread evenly over the
-- GoldenBand of the order, so they are far out (worth the risk) but don't fall in the first seconds. 1-based indices.
function RoundLogic.GoldenSlots(tileCount: number, golden: number): { number }
	local slots = {}
	if tileCount <= 0 or golden <= 0 then
		return slots
	end
	local from = math.max(1, math.floor(tileCount * cfg.GoldenBand[1]) + 1)
	local to = math.max(from, math.min(tileCount, math.ceil(tileCount * cfg.GoldenBand[2])))
	local span = to - from + 1
	for i = 1, golden do
		local index = from + math.floor((i - 0.5) * span / golden)
		table.insert(slots, math.clamp(index, 1, tileCount))
	end
	return slots
end

return RoundLogic
