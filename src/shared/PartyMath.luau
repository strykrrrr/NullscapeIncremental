-- PartyMath: party plot rules (design doc "Co-op and servers"). Pure.

local Config = require(script.Parent.Config)

local PartyMath = {}

local P = Config.Party

-- x1.25 per extra member to Gifts and Gold: 1, 1.25, 1.5, 1.75.
function PartyMath.BonusMult(members: number): number
	return 1 + P.BonusPerExtra * (members - 1)
end

-- Round quota scales x1.6 per extra member.
function PartyMath.QuotaMult(members: number): number
	return P.QuotaPerExtra ^ (members - 1)
end

-- +50% golden gifts per extra member.
function PartyMath.GoldenMult(members: number): number
	return 1 + P.GoldenPerExtra * (members - 1)
end

-- The plot grows by one tile of width per extra member (capped by the 9x9 maximum elsewhere).
function PartyMath.ExtraWidth(members: number): number
	return members - 1
end

-- Guests only gain Depth on their own save if the host's Depth is within the window of theirs.
function PartyMath.GuestGainsDepth(hostDepth: number, guestDepth: number): boolean
	return math.abs(hostDepth - guestDepth) <= P.DepthWindow
end

-- Collapse Gold from a fallen member is restored if a teammate reaches their marker in time.
PartyMath.ReviveWindow = 8

function PartyMath.CanRevive(secondsSinceFall: number): boolean
	return secondsSinceFall <= PartyMath.ReviveWindow
end

function PartyMath.CanJoin(currentMembers: number): boolean
	return currentMembers < P.MaxMembers
end

return PartyMath
