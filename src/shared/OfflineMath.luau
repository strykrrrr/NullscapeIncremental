-- OfflineMath: offline earnings. Pays 25% of the saved idle rate for the time away, capped by the
-- player's offline-hours limit (8 h base, 12 h Long Nap, 24 h gamepass). Pure.

local BigNum = require(script.Parent.BigNum)
local Config = require(script.Parent.Config)

local OfflineMath = {}

local O = Config.Offline

-- Idle gifts per second: sprites collecting at ValueMult of gift value. Zero without auto-bank,
-- because without it nothing would bank the rounds while away.
function OfflineMath.IdleRate(giftValue, sprites: number, autoBank: boolean, spriteValue: number?)
	if sprites <= 0 or not autoBank then
		return BigNum.Zero
	end
	return BigNum.mul(giftValue, sprites * Config.Sprites.RatePerSprite * (spriteValue or Config.Sprites.ValueMult))
end

function OfflineMath.CapSeconds(offlineHours: number, hasGamepass: boolean): number
	return math.max(offlineHours, if hasGamepass then O.GamepassHours else 0) * 3600
end

-- Returns (amount, secondsPaid). Nothing below MinSeconds away or with no idle rate.
function OfflineMath.Earnings(idleRate, secondsAway: number, capSeconds: number)
	if secondsAway < O.MinSeconds or BigNum.sign(idleRate) <= 0 then
		return BigNum.Zero, 0
	end
	local paid = math.min(secondsAway, capSeconds)
	return BigNum.mul(idleRate, paid * O.Fraction), paid
end

return OfflineMath
