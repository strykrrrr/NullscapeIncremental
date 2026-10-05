-- SurgeMath: the Surge meter. Collecting a gift adds a burst of top speed that fades over ~1.6 s, and pickups
-- stack up to a cap, so chaining gifts keeps you fast. Server and client run the same function on the same
-- pickup times, so the server knows how fast you are allowed to be without trusting the client.

local Config = require(script.Parent.Config)

local SurgeMath = {}

local S = Config.Surge

export type State = { Value: number, At: number }

function SurgeMath.new(): State
	return { Value = 0, At = -math.huge }
end

-- Studs/s of extra top speed right now (fades linearly to zero).
function SurgeMath.Current(state: State, now: number): number
	local left = 1 - (now - state.At) / S.Seconds
	if left <= 0 then
		return 0
	end
	return state.Value * left
end

-- A gift was collected at `now`: stack the burst on whatever is left, up to the cap.
function SurgeMath.Add(state: State, now: number)
	state.Value = math.min(S.Cap, SurgeMath.Current(state, now) + S.PerGift)
	state.At = now
end

function SurgeMath.Reset(state: State)
	state.Value, state.At = 0, -math.huge
end

return SurgeMath
