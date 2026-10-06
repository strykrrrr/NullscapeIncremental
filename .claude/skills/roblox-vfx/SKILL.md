---
name: roblox-vfx
description: Design and implement visual effects for this game (gift pickups, golden bursts, collapse, tile breaks, beacon, bank, Ignite, enemy telegraphs, hits, shields, class abilities, curses) as timed, pooled, performant ParticleEmitter/Beam/Trail/Light effects. Use this whenever adding or changing any effect, particle, trail, flash, glow or camera shake, or when the user says effects look weak, spammy, laggy or messy.
---

# VFX

Read `docs/style-guide.md` (VFX language) first.

## Brief before building
One sentence goal, then a timeline: **anticipation → buildup → release → impact → dissipation** with times in seconds; components (core, sparks, ring, trail, light, camera); colour source family (reward amber/gold, player teal, enemy red, curse plum, neutral white — never mix two); direction and motion curve; particle budget.

## Rules
- Bright near-white core, larger softer palette-coloured secondary layers that fade sooner.
- Particles inherit the action's direction (`VelocityParallel`, SpreadAngle ≤ 30° for directional effects). Random 360° bursts only for pickups.
- Fast start, quick deceleration (Drag 4–8). Size grows fast then shrinks; transparency opaque briefly then fades. Never constant speed.
- Use `:Emit(n)` bursts. No permanent high-rate emitters (only golden/prism gifts idle-sparkle, Rate ≤ 3).
- Textures from the shared library (soft dot, hard spark, ring, 4-point star, soft puff, gradient strip, shard, ribbon curl). Add to the library rather than one-off textures.
- Camera feedback only for the local player's own big moments, ≤ 4° FOV punch or ≤ 0.15 s shake, off with Reduce Effects.

## Architecture
- One client `VFXController.Play(name, cframe, params)`; templates in `ReplicatedStorage/VFX`, pooled and reused.
- The server never creates VFX instances: it fires one `PlayVFX` remote (effect id + position) to relevant players; the local player's own actions play instantly client-side.
- Every effect has a fixed lifetime, returns to the pool, leaves no connections. Safe to trigger repeatedly and by 8 players at once.
- Budgets: ~1,500 live particles per client; other plots' effects at 50% beyond 80 studs, skipped beyond 200. Reduce Effects halves counts and skips secondary layers.

## Verifying (phase freeze)
A burst lasts under a second, so a random screenshot proves nothing. In a Studio-only test: trigger the effect, wait to an exact phase time, freeze particles (set `TimeScale` to 0 on emitters), capture; repeat for start, peak and end. Review the three frames with `roblox-visual-verify`. Also trigger it 20 times rapidly and confirm the pool and particle count stay bounded.

## Lessons (append here when something goes wrong, with the reason)
- Effect definitions live in `ConfigVFX`, which the standalone Luau tests load: no Roblox types there (`Vector3`, `Color3`). Use number tables (`Area = { x, y, z }`) and palette key names; the client converts them.
- The integration harness runs the real client scripts, so new Roblox types or methods used by VFX code (sequences, `Clone`, `Emit`) must be added to `tools/harness/Mock.luau`, or the controller silently fails to start (it only warns).
- Stock engine particle textures are not what their names say: `explosion01_core` is orange fire and `fire_sparks` is nearly invisible (checked in Studio with a texture grid). Preview any texture on a neutral white particle before using it; the neutral soft dot is `explosion01_implosion`.
- `Squash` on a VelocityParallel particle: negative values stretch it along its flight (streaks), positive values flatten it into a bar across it.
- A Beam without a texture is a flat, hard-edged strip; stacking a narrow bright core and a wider glow reads as light, but a third very transparent layer turns muddy brown on the dark void. Soft edges need a gradient texture.
