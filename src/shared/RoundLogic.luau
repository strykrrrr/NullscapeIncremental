-- RoundLogic: pure rules for one round (Gather -> BeaconLit -> Collapse -> Banked) and gift collection.
-- BeaconLit is a hand-off state: the quota just filled and PlotService immediately starts the collapse (or banks, with
-- Auto-Bank). It only lasts, as the state a Warden fight ends in, until the beacon is touched.
-- Owns no Roblox state, so PlotService stays thin and everything here is unit-tested.

local Config = require(script.Parent.Config)
local GiftMath = require(script.Parent.GiftMath)

local Balance = Config.Balance

local RoundLogic = {}

export type Phase = "Gathering" | "BeaconLit" | "Collapsing" | "Banked"
export type Round = {
	Phase: Phase,
	Depth: number,
	Quota: number,
	Collected: number,
	GoldenSpawned: number,
	CollapseGold: boolean, -- true once collapse Gold is at risk
}

function RoundLogic.CollapseLength(depth: number): number
	return math.min(Balance.CollapseMax, Balance.CollapseBase + Balance.CollapsePerDepth * depth)
end

function RoundLogic.GoldenCount(depth: number): number
	return math.min(Balance.GoldenMax, Balance.GoldenBase + math.floor(depth / Balance.GoldenPerDepthDivisor))
end

-- `players`: everyone playing on the plot (party plots need more gifts).
function RoundLogic.NewRound(depth: number, players: number?): Round
	return {
		Phase = "Gathering",
		Depth = depth,
		Quota = GiftMath.RoundCount(depth, players),
		Collected = 0,
		GoldenSpawned = 0,
		CollapseGold = false,
	}
end

-- Counts a collected normal gift. Lights the beacon when the quota fills. Returns true if it just lit.
function RoundLogic.AddCollected(round: Round, count: number): boolean
	if round.Phase ~= "Gathering" then
		return false
	end
	round.Collected += count
	if round.Collected >= round.Quota then
		round.Phase = "BeaconLit"
		return true
	end
	return false
end

-- The collapse (golden gifts, falling tiles, rising beacon). Only legal right after the quota fills.
function RoundLogic.StartCollapse(round: Round): boolean
	if round.Phase ~= "BeaconLit" then
		return false
	end
	round.Phase = "Collapsing"
	round.GoldenSpawned = RoundLogic.GoldenCount(round.Depth)
	return true
end

-- Banking is legal once the beacon is lit, with or without a collapse. Returns the next Depth.
-- Banking always advances Depth, so a player can never be walled by skill.
function RoundLogic.Bank(round: Round): number?
	if round.Phase ~= "BeaconLit" and round.Phase ~= "Collapsing" then
		return nil
	end
	round.Phase = "Banked"
	return round.Depth + 1
end

-- Server-side collect check: the gift must exist and the player be within radius + slack.
function RoundLogic.CanCollect(giftExists: boolean, distance: number, radius: number?): boolean
	return giftExists and distance <= (radius or Balance.CollectRadius) + Balance.CollectSlack
end

-- Order in which tile pieces fall during a collapse: edges first, then inward (furthest from the hub first), so the arm
-- tips go before the pads they hang off. `pieces` is { Key, X, Z } (offsets from the hub); ties between equally distant
-- pieces are broken by a seeded shuffle supplied as `tieBreak` (key) -> number.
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

-- Seconds between tile drops so every tile except the spawn/beacon route finishes inside the collapse.
function RoundLogic.DropInterval(depth: number, tileCount: number): number
	return RoundLogic.CollapseLength(depth) / math.max(1, tileCount)
end

return RoundLogic
