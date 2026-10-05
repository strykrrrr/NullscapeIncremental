-- Multipliers: the single pipeline every source of power registers with.
--   value = (base * product(mult_i)) ^ product(pow_j)
-- mult sources: upgrades, tile, Depth, class, mastery, curses, Embers tree, passes.
-- pow sources (late game only): Void Shard tree, Trials, Void gifts.
-- The total is cached and only recomputed after a source changes.

local BigNum = require(script.Parent.BigNum)

local Multipliers = {}
Multipliers.__index = Multipliers

export type Pipeline = typeof(setmetatable(
	{} :: { mults: { [string]: any }, pows: { [string]: number }, dirty: boolean, cachedMult: any, cachedPow: number },
	Multipliers
))

function Multipliers.new(): Pipeline
	return setmetatable({
		mults = {},
		pows = {},
		dirty = true,
		cachedMult = BigNum.One,
		cachedPow = 1,
	}, Multipliers)
end

-- Registers or replaces a multiplicative source. Setting 1 removes its effect.
function Multipliers.SetMult(self: Pipeline, source: string, value)
	local number = BigNum.new(value)
	assert(BigNum.sign(number) > 0, "Multipliers: multiplier must be positive: " .. source)
	self.mults[source] = number
	self.dirty = true
end

-- Registers or replaces an exponent source (late game).
function Multipliers.SetPow(self: Pipeline, source: string, value: number)
	assert(value > 0, "Multipliers: power must be positive: " .. source)
	self.pows[source] = value
	self.dirty = true
end

function Multipliers.Remove(self: Pipeline, source: string)
	self.mults[source] = nil
	self.pows[source] = nil
	self.dirty = true
end

local function refresh(self: Pipeline)
	if not self.dirty then
		return
	end
	local mult = BigNum.One
	for _, value in self.mults do
		mult = BigNum.mul(mult, value)
	end
	local pow = 1
	for _, value in self.pows do
		pow *= value
	end
	self.cachedMult, self.cachedPow, self.dirty = mult, pow, false
end

function Multipliers.TotalMult(self: Pipeline)
	refresh(self)
	return self.cachedMult
end

function Multipliers.TotalPow(self: Pipeline): number
	refresh(self)
	return self.cachedPow
end

-- Final value for a base amount: (base * mults) ^ pows.
function Multipliers.Apply(self: Pipeline, base)
	refresh(self)
	local value = BigNum.mul(base, self.cachedMult)
	if self.cachedPow ~= 1 and BigNum.sign(value) > 0 then
		value = BigNum.pow(value, self.cachedPow)
	end
	return value
end

-- Source names and values, for debug UIs ("1.2e45 -> 1.8e45, x1.5").
function Multipliers.Breakdown(self: Pipeline): { [string]: any }
	local out = {}
	for source, value in self.mults do
		out[source] = value
	end
	return out
end

return Multipliers
