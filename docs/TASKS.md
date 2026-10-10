# Task cards

The lead keeps this list. Assists take the top open card marked **assist**, put their branch name on it in their first
commit, and leave everything else alone. Format per card: goal, files, out of scope, done when.

## Open

### T1 · Sound pass by ear (assist)
- **Goal:** replace the five placeholder sounds in `Config.Sounds` (pickup, golden, collapse start, bank, fall) with
  ones that sound good together. Only Roblox licensed library audio (creators `ProSoundEffects`, `APMOfficial`) or
  engine sounds; nothing ripped from other games.
- **Files:** `src/shared/Config.luau` (`Config.Sounds` only), `src/client/SoundController.luau` if a sound needs a new
  rule (e.g. a tile-drop sound).
- **Out of scope:** everything else.
- **Done when:** the user approves by ear in a play-test.

### T2 · Tile kit meshes (lead, in progress)
Bevelled walkway, pad, hub and pillar meshes in `assets/blender/kit.py`, used by `PlotBuilder`.

### T3 · Camera feel (lead, in progress)
Landing and pickup shake, turn tilt, speed FOV, blur pulses on the big moments (`CameraController`).

### T4 · Environment pass (lead, next)
Sky, distant silhouettes, fog layers, cloud floor, so the void has depth.

### T5 · VFX Studio pass (assist, needs the user's PC and Studio; one session at a time)
- **Goal:** rebuild the pickup, golden pickup, collapse and bank effects in the VFX Studio plugin, then port the final
  numbers into `src/shared/ConfigVFX.luau` (effects stay code-driven).
- **Done when:** the user approves a screen recording of each effect.

## Done
- M0-M2 core rebuild, shop, Ignite (lead, 2026-10-10)
- Art kit v1: gifts, golden gift, beacon, hub crest, debris (lead, 2026-10-10)
