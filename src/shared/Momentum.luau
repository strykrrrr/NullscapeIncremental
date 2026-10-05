-- Momentum + Combo: the two skill meters that multiply gift value. Pure state machines.
-- The server runs these from sampled positions (it never trusts client-reported meters).

local Config = require(script.Parent.Config)

local M = Config.Movement

local Momentum = {}

export type State = { Value: number, Combo: number, LastPickup: number }

function Momentum.new(): State
	return { Value = 0, Combo = 0, LastPickup = -math.huge }
end

-- Advance Momentum by dt. `speed` is horizontal studs/s; `maxSpeed` this player's possible max.
-- gainMult: stance / tile / class multiplier on the fill rate.
function Momentum.Update(state: State, dt: number, speed: number, maxSpeed: number, gainMult: number?)
	if speed >= maxSpeed * M.MomentumThreshold then
		state.Value = math.min(100, state.Value + M.MomentumFill * (gainMult or 1) * dt)
	else
		state.Value = math.max(0, state.Value - M.MomentumDrain * dt)
	end
end

function Momentum.Reset(state: State)
	state.Value = 0
end

-- Gift value multiplier from Momentum: x1 at 0, x(maxMult) at 100. maxMult grows with Ember/Shard nodes.
function Momentum.Multiplier(state: State, maxMult: number?): number
	return 1 + ((maxMult or M.MomentumMax) - 1) * state.Value / 100
end

-- Anti-cheat: speeds beyond SpeedCheat x the possible max reset Momentum. Returns true when flagged.
function Momentum.CheckSpeed(state: State, speed: number, possibleMax: number): boolean
	if speed > possibleMax * M.SpeedCheat then
		state.Value = 0
		return true
	end
	return false
end

-- Register a pickup at time `now`. Returns the combo multiplier to apply to that gift.
function Momentum.Pickup(state: State, now: number): number
	if now - state.LastPickup <= M.ComboWindow then
		state.Combo += 1
	else
		state.Combo = 1
	end
	state.LastPickup = now
	return Momentum.ComboMultiplier(state)
end

function Momentum.ComboMultiplier(state: State, cap: number?): number
	return math.min(cap or M.ComboCap, 1 + M.ComboStep * state.Combo)
end

-- Combo expires on its own if no pickup lands in the window; call each tick.
function Momentum.Tick(state: State, now: number)
	if state.Combo > 0 and now - state.LastPickup > M.ComboWindow then
		state.Combo = 0
	end
end

function Momentum.BreakCombo(state: State)
	state.Combo = 0
end

return Momentum
