-- ConfigVFX: tuning data for visual effects (style guide "VFX language"): the shared texture library, the particle
-- budgets and one definition per effect. Colours are VisualStyle.Palette key names, never values. ConfigWorld exposes this
-- as `Config.VFX`. Pure data: it requires nothing. Read by VFXLibrary / VFXController (client) and VFXService (server).
--
-- An effect: Life (seconds before its pooled instance is reused; covers every layer), Max (style-guide particle cap),
-- AllAround (pickups only: random 360 degree bursts allowed), Area (box the Area layers emit across), optional Light
-- { Color, Brightness, Range, Seconds } and Camera { FovPunch } (the local player's own big moments only), and Layers.
-- A layer: Texture (library key), Color (palette key), Count, Lifetime / Speed {min, max}, Size {start, peak, end}
-- (peak at a quarter of the life), Alpha (starting transparency, held for Hold of the life, then fades out), Spread
-- (degrees around up), Drag, Rise (vertical acceleration), LightEmission, optional Orientation "VelocityParallel",
-- Rotation / RotSpeed {min, max}, Delay (seconds after Play), Area (emit across the effect's Area box instead of a
-- point) and Secondary (skipped with Reduce Effects).

local VFX = {}

-- The shared texture library. Engine built-ins stand in until our own set is uploaded; swap the ids here only.
VFX.Textures = {
	SoftDot = "rbxasset://textures/particles/explosion01_core_main.dds",
	HardSpark = "rbxasset://textures/particles/fire_sparks_main.dds",
	Ring = "rbxasset://textures/particles/explosion01_shockwave_main.dds",
	Star = "rbxasset://textures/particles/sparkles_main.dds",
	Puff = "rbxasset://textures/particles/smoke_main.dds",
	Shard = "rbxasset://textures/particles/SquareParticle.png",
}

VFX.Budget = {
	LiveParticles = 1500, -- per client; bursts past this are trimmed
	FullRadius = 80, -- other players' effects play at full count within this many studs of the camera
	FarScale = 0.5, -- and at this share beyond it
	CullRadius = 200, -- and not at all beyond this (the server does not even send them)
	ReduceScale = 0.5, -- Reduce Effects halves counts and skips Secondary layers
}

VFX.PoolPerEffect = 16 -- pooled instances per effect; a burst with none free is skipped, never queued
VFX.HolderSize = 0.2 -- the invisible part an effect is emitted from (Area layers resize it)

VFX.Effects = {}

return VFX
