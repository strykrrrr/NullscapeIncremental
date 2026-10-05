-- RoundLogic: pure rules for one round (Gather -> BeaconLit -> Collapse -> Banked) and gift collection.
-- BeaconLit is a hand-off state: the quota just filled and PlotService immediately starts the collapse (or banks, with
-- Auto-Bank). It only lasts, as the state a Warden fight ends in, until the beacon is touched.
-- Owns no Roblox state, so PlotService stays thin and everything here is unit-tested.

local Config = require(script.Parent.Config)
local EconomyMath = require(script.Parent.EconomyMath)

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

function RoundLogic.NewRound(depth: number): Round
	return {
		Phase = "Gathering",
		Depth = depth,
		Quota = EconomyMath.RoundQuota(depth),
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

-- Order in which solid tiles fall during a collapse: edges first, then inward (outermost ring first).
-- Ties within a ring are broken by a seeded shuffle supplied as `tieBreak` (x, z) -> number.
function RoundLogic.CollapseOrder(width: number, solid: { [string]: boolean }, tieBreak: (number, number) -> number)
	local centre = (width + 1) / 2
	local cells = {}
	for x = 1, width do
		for z = 1, width do
			if solid[x .. "," .. z] then
				local ring = math.max(math.abs(x - centre), math.abs(z - centre))
				table.insert(cells, { X = x, Z = z, Ring = ring, Tie = tieBreak(x, z) })
			end
		end
	end
	table.sort(cells, function(a, b)
		if a.Ring ~= b.Ring then
			return a.Ring > b.Ring
		end
		return a.Tie < b.Tie
	end)
	return cells
end

-- Seconds between tile drops so every tile except the spawn/beacon route finishes inside the collapse.
function RoundLogic.DropInterval(depth: number, tileCount: number): number
	return RoundLogic.CollapseLength(depth) / math.max(1, tileCount)
end

return RoundLogic
