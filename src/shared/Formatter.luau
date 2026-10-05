-- Formatter: turns BigNums into short, readable text.
-- Suffix mode: 1.23K ... 1.23Vg (1e63), then scientific 1.23e64, then e1.23e6 for huge exponents.

local BigNum = require(script.Parent.BigNum)

local Formatter = {}

local SUFFIXES =
	{ "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc", "Ud", "Dd", "Td", "Qad", "Qid", "Sxd", "Spd", "Ocd", "Nod", "Vg" }
local SCIENTIFIC_LIMIT = 1e6 -- exponents at or above this are written as e<mantissa>e<exponent>
local DECIMALS = 2

local floor, log10 = math.floor, math.log10

local function trimmed(n: number): string
	local text = string.format("%." .. DECIMALS .. "f", n)
	text = string.gsub(text, "%.?0+$", "")
	return text
end

local function roundTo(n: number): number
	local scale = 10 ^ DECIMALS
	return floor(n * scale + 0.5) / scale
end

local function formatPositive(value, mode: string): string
	if value.e < 3 then
		return trimmed(roundTo(BigNum.toNumber(value)))
	end
	if mode ~= "Scientific" and value.e < #SUFFIXES * 3 then
		local tier = floor(value.e / 3)
		local scaled = roundTo(value.m * 10 ^ (value.e - tier * 3))
		if scaled >= 1000 and tier + 2 <= #SUFFIXES then
			tier += 1
			scaled = roundTo(scaled / 1000)
		end
		return trimmed(scaled) .. SUFFIXES[tier + 1]
	end
	if value.e < SCIENTIFIC_LIMIT then
		local mantissa = roundTo(value.m)
		local exponent = value.e
		if mantissa >= 10 then
			mantissa /= 10
			exponent += 1
		end
		return trimmed(mantissa) .. "e" .. string.format("%d", exponent)
	end
	local exponentDigits = floor(log10(value.e))
	return "e" .. trimmed(roundTo(value.e / 10 ^ exponentDigits)) .. "e" .. exponentDigits
end

-- mode: "Suffix" (default) or "Scientific"
function Formatter.format(value, mode: string?): string
	local number = BigNum.new(value)
	local sign = BigNum.sign(number)
	if sign == 0 then
		return "0"
	end
	local text = formatPositive(if sign < 0 then BigNum.negate(number) else number, mode or "Suffix")
	return if sign < 0 then "-" .. text else text
end

return Formatter
