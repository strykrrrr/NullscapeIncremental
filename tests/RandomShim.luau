-- The standalone Luau CLI has no Roblox `Random`; this deterministic stand-in is enough for the tests.
-- tools/run-tests.sh prepends a require of this to modules that use Random.
local R = {}
R.__index = R

function R.new(seed: number)
	return setmetatable({ state = (seed * 2654435761 + 12345) % 4294967296 }, R)
end

function R:NextNumber(): number
	self.state = (self.state * 1664525 + 1013904223) % 4294967296
	return self.state / 4294967296
end

function R:NextInteger(lo: number, hi: number): number
	return lo + math.floor(self:NextNumber() * (hi - lo + 1))
end

return R
