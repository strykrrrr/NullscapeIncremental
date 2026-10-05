-- BigNum: numbers of any size stored as mantissa * 10^exponent.
-- The exponent is a regular double, so values reach roughly 10^(1.8e308).
-- Values are immutable; every operation returns a new BigNum.

local BigNum = {}
BigNum.__index = BigNum

local MAX_PRECISION_GAP = 17 -- exponent gap beyond which the smaller addend cannot change the result
local EXACT_EXPONENT = 15 -- below this exponent the value still fits a double exactly enough to floor/convert

local floor, log10, abs = math.floor, math.log10, math.abs

local ZERO

local function make(m: number, e: number)
	return setmetatable({ m = m, e = e }, BigNum)
end

local function normalize(m: number, e: number)
	if m == 0 or m ~= m then
		return ZERO
	end
	assert(m ~= math.huge and m ~= -math.huge, "BigNum: mantissa overflow")
	local shift = floor(log10(abs(m)))
	-- Multiply for negative shifts: dividing by 0.1, 0.01... adds floating error.
	m = if shift >= 0 then m / 10 ^ shift else m * 10 ^ -shift
	e = e + shift
	-- Correct floating error at the boundaries (e.g. 9.9999999999 or 0.99999999).
	if abs(m) >= 10 then
		m /= 10
		e += 1
	elseif abs(m) < 1 then
		m *= 10
		e -= 1
	end
	return make(m, e)
end

ZERO = make(0, 0)
BigNum.Zero = ZERO
BigNum.One = make(1, 0)

function BigNum.isBigNum(value): boolean
	return type(value) == "table" and getmetatable(value) == BigNum
end

function BigNum.fromLog10(lg: number)
	local e = floor(lg)
	return normalize(10 ^ (lg - e), e)
end

-- Accepts "m;e" (save format), plain numbers in text ("123", "1.5e400"), or "e<exponent>".
function BigNum.fromString(text: string)
	local m, e = string.match(text, "^([^;]+);(.+)$")
	if m then
		return normalize(assert(tonumber(m), "BigNum: bad mantissa"), assert(tonumber(e), "BigNum: bad exponent"))
	end
	local mantissa, exponent = string.match(text, "^([%-%d%.]*)[eE](.+)$")
	if mantissa then
		local mNum = if mantissa == "" then 1 else assert(tonumber(mantissa), "BigNum: bad mantissa")
		return normalize(mNum, assert(tonumber(exponent), "BigNum: bad exponent"))
	end
	return normalize(assert(tonumber(text), "BigNum: cannot parse " .. text), 0)
end

function BigNum.new(value)
	if BigNum.isBigNum(value) then
		return value
	elseif type(value) == "number" then
		return normalize(value, 0)
	elseif type(value) == "string" then
		return BigNum.fromString(value)
	elseif type(value) == "table" and type(value.m) == "number" and type(value.e) == "number" then
		return make(value.m, value.e) -- a BigNum that crossed a BindableEvent, which strips metatables
	end
	error("BigNum.new: unsupported value " .. typeof(value))
end

local new = BigNum.new

function BigNum.toString(a): string
	a = new(a)
	return string.format("%.17g;%.17g", a.m, a.e)
end

function BigNum.toNumber(a): number
	a = new(a)
	if a.e > 308 then
		return if a.m > 0 then math.huge else -math.huge
	end
	return a.m * 10 ^ a.e
end

function BigNum.log10(a): number
	a = new(a)
	assert(a.m > 0, "BigNum.log10: value must be positive")
	return a.e + log10(a.m)
end

function BigNum.sign(a): number
	a = new(a)
	return if a.m > 0 then 1 elseif a.m < 0 then -1 else 0
end

function BigNum.add(a, b)
	a, b = new(a), new(b)
	if a.m == 0 then
		return b
	end
	if b.m == 0 then
		return a
	end
	if a.e < b.e then
		a, b = b, a
	end
	local gap = a.e - b.e
	if gap > MAX_PRECISION_GAP then
		return a
	end
	return normalize(a.m + b.m / 10 ^ gap, a.e)
end

function BigNum.negate(a)
	a = new(a)
	return if a.m == 0 then ZERO else make(-a.m, a.e)
end

function BigNum.sub(a, b)
	return BigNum.add(a, BigNum.negate(b))
end

function BigNum.mul(a, b)
	a, b = new(a), new(b)
	if a.m == 0 or b.m == 0 then
		return ZERO
	end
	return normalize(a.m * b.m, a.e + b.e)
end

function BigNum.div(a, b)
	a, b = new(a), new(b)
	assert(b.m ~= 0, "BigNum.div: division by zero")
	if a.m == 0 then
		return ZERO
	end
	return normalize(a.m / b.m, a.e - b.e)
end

-- Raises a positive BigNum to a plain number power.
function BigNum.pow(a, power: number)
	a = new(a)
	if power == 0 then
		return BigNum.One
	end
	if a.m == 0 then
		return ZERO
	end
	assert(a.m > 0, "BigNum.pow: base must be positive")
	return BigNum.fromLog10(BigNum.log10(a) * power)
end

function BigNum.compare(a, b): number
	a, b = new(a), new(b)
	local sa, sb = BigNum.sign(a), BigNum.sign(b)
	if sa ~= sb then
		return if sa < sb then -1 else 1
	end
	if sa == 0 then
		return 0
	end
	if a.e ~= b.e then
		-- Larger exponent means larger magnitude, so reverse for negatives.
		return (if a.e < b.e then -1 else 1) * sa
	end
	-- Equal exponents: the signed mantissas order correctly as they are.
	return if a.m < b.m then -1 elseif a.m > b.m then 1 else 0
end

function BigNum.max(a, b)
	return if BigNum.compare(a, b) >= 0 then new(a) else new(b)
end

function BigNum.min(a, b)
	return if BigNum.compare(a, b) <= 0 then new(a) else new(b)
end

function BigNum.floor(a)
	a = new(a)
	if a.e >= EXACT_EXPONENT then
		return a -- already beyond fractional precision
	end
	return normalize(floor(a.m * 10 ^ a.e), 0)
end

-- Rounds to the nearest whole number. Values beyond double precision are already whole.
function BigNum.round(a)
	a = new(a)
	if a.e >= EXACT_EXPONENT then
		return a
	end
	return normalize(floor(a.m * 10 ^ a.e + 0.5), 0)
end

local AFFORD_TOLERANCE = 1e-12 -- relative; absorbs float error such as 0.99999999999 vs 1

-- True when a >= b, treating values within float noise of b as equal.
-- Use this (not compare) for "can the player afford it" checks.
function BigNum.atLeast(a, b): boolean
	a, b = new(a), new(b)
	if BigNum.compare(a, b) >= 0 then
		return true
	end
	if a.m <= 0 or b.m <= 0 then
		return false
	end
	-- Mantissa rounding can leave equal values with exponents one apart (9.9999999999e9 vs 1e10).
	if a.e == b.e then
		return a.m >= b.m * (1 - AFFORD_TOLERANCE)
	elseif a.e == b.e - 1 then
		return a.m >= b.m * 10 * (1 - AFFORD_TOLERANCE)
	end
	return false
end

BigNum.__add = function(a, b)
	return BigNum.add(a, b)
end
BigNum.__sub = function(a, b)
	return BigNum.sub(a, b)
end
BigNum.__mul = function(a, b)
	return BigNum.mul(a, b)
end
BigNum.__div = function(a, b)
	return BigNum.div(a, b)
end
BigNum.__unm = function(a)
	return BigNum.negate(a)
end
BigNum.__pow = function(a, p)
	return BigNum.pow(a, p)
end
BigNum.__eq = function(a, b)
	return BigNum.compare(a, b) == 0
end
BigNum.__lt = function(a, b)
	return BigNum.compare(a, b) < 0
end
BigNum.__le = function(a, b)
	return BigNum.compare(a, b) <= 0
end
BigNum.__tostring = function(a)
	return BigNum.toString(a)
end

return BigNum
