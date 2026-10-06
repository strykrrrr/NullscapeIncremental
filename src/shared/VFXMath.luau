-- VFXMath: the rules for how much of an effect plays: distance falloff, Reduce Effects, the live-particle budget and
-- effect-definition queries. **Pure**: no instances, no services. Called by VFXController (client) and the VFX tests.
-- It never decides what an effect looks like; that is ConfigVFX.

local VFXMath = {}

export type Budget = {
	LiveParticles: number,
	FullRadius: number,
	FarScale: number,
	CullRadius: number,
	ReduceScale: number,
}

-- Share of an effect's particle counts to play: 1 near (or for your own effects, distance 0), FarScale far away, 0 past
-- the cull radius; Reduce Effects multiplies it by ReduceScale.
function VFXMath.Scale(distance: number, reduce: boolean, budget: Budget): number
	if distance > budget.CullRadius then
		return 0
	end
	local scale = if distance > budget.FullRadius then budget.FarScale else 1
	if reduce then
		scale *= budget.ReduceScale
	end
	return scale
end

-- A layer's count at that scale: rounded, never below 1 while the effect plays at all (a core never vanishes).
function VFXMath.Count(count: number, scale: number): number
	if scale <= 0 or count <= 0 then
		return 0
	end
	return math.max(1, math.floor(count * scale + 0.5))
end

-- How many of `count` particles fit in the budget with `live` already alive.
function VFXMath.Fit(count: number, live: number, cap: number): number
	return math.clamp(cap - live, 0, count)
end

-- Reduce Effects skips the secondary (outer, softer) layers and keeps the core.
function VFXMath.LayerOn(layer: { Secondary: boolean? }, reduce: boolean): boolean
	return not (reduce and layer.Secondary == true)
end

-- Total particles of one full-scale play.
function VFXMath.Total(effect: { Layers: { { Count: number } } }): number
	local total = 0
	for _, layer in effect.Layers do
		total += layer.Count
	end
	return total
end

-- When the last particle of an effect dies, counted from Play.
function VFXMath.LastParticle(effect: { Layers: { { Lifetime: { number }, Delay: number? } } }): number
	local last = 0
	for _, layer in effect.Layers do
		last = math.max(last, (layer.Delay or 0) + layer.Lifetime[2])
	end
	return last
end

return VFXMath
