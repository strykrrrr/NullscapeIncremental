-- FlowMath: the flow meter (docs/REWORK.md, "Flow"), pure maths so it is tested. Moves fill it, chaining moves fills
-- it faster, slowing down drains it, a stumble knocks it down and a fall empties it. Its tier multiplies every Spark.
-- Numbers in Config.Flow. Called by the client (HUD, immediate feedback) and the server (payout), which keep the
-- same meter from the same events.

local Config = require(script.Parent.Config)

local FlowMath = {}

local cfg = Config.Flow

export type Meter = {
	Value: number, -- 0 to Config.Flow.Max
	LastMove: number, -- time of the last move (for chains)
	SlowFor: number, -- seconds spent below SlowSpeed
}

function FlowMath.New(): Meter
	return { Value = 0, LastMove = -math.huge, SlowFor = 0 }
end

local function add(meter: Meter, points: number)
	meter.Value = math.clamp(meter.Value + points, 0, cfg.Max)
end

-- A one-off move ("Vault", "Mantle", "Roll", "WallJump", "Spark") at time `now`. Chained moves gain ChainBonus extra.
-- Returns the points added.
function FlowMath.Move(meter: Meter, move: string, now: number): number
	local base = cfg.Gain[move]
	if not base then
		return 0
	end
	local chained = move ~= "Spark" and now - meter.LastMove <= cfg.ChainWindow
	local points = base * (if chained then 1 + cfg.ChainBonus else 1)
	if move ~= "Spark" then
		meter.LastMove = now
	end
	local before = meter.Value
	add(meter, points)
	return meter.Value - before
end

-- One step of continuous flow. `doing` is the held move ("WallRun", "Slide", "Air" or nil), `speed` the horizontal
-- speed. Holding a move fills the meter (and keeps a chain alive); going slow for longer than IdleDelay drains it.
function FlowMath.Step(meter: Meter, doing: string?, speed: number, dt: number, now: number)
	local rate = if doing then cfg.GainPerSecond[doing] else nil
	if doing == "Sprint" and meter.Value >= cfg.SprintCap then
		rate = nil -- plain running only takes you so far
	end
	if rate then
		add(meter, rate * dt)
		meter.LastMove = now
	end
	if speed < cfg.SlowSpeed then
		meter.SlowFor += dt
		if meter.SlowFor > cfg.IdleDelay then
			add(meter, -cfg.SlowDrain * dt)
		end
	else
		meter.SlowFor = 0
	end
end

function FlowMath.Stumble(meter: Meter)
	add(meter, -cfg.Stumble)
end

function FlowMath.Fall(meter: Meter)
	add(meter, -meter.Value * cfg.Fall)
end

-- The tier the meter is in: (index, multiplier, name).
function FlowMath.Tier(value: number): (number, number, string)
	local index = 1
	for i, tier in cfg.Tiers do
		if value >= tier.Min then
			index = i
		end
	end
	local tier = cfg.Tiers[index]
	return index, tier.Mult, tier.Name
end

return FlowMath
