# Reference material (study only — never ship)

Everything here comes from Nullscape or other games and is used **only to study feel, scale, layout and timing**.
Nothing in this folder may be copied into the game: no textures, sprites, models, animations, sounds, names or colour schemes.
The game's own look is defined by `docs/style-guide.md` ("Lanterns in the Void"). When reference and style guide disagree on looks, the style guide wins.

## What to take from each folder

### gameplay/ — frame grids from two Nullscape clips (1 frame per second, timestamps top-left)
`c1_*` = early-mid game, `c2_*` = late game. Use for **layout, scale and traversal**, not colours.
- Tiles are plus-shaped: a centre with 2–4 arms of varying length, each on its own tall pillar into the void.
- Tiles are NOT connected by default. Big height differences and gaps, crossed by jumping, floating jump pads, grappling, occasional truss walkways and rails.
- Tiles are large relative to the character (arms several character-lengths long) and spread far apart.
- The spawn hub is a distinct raised square with an emblem; during the collapse a huge light-pillar beacon rises there.
- Collapse (c1 1:07–1:30): tiles glow yellow-white, crack into lattice patterns, then fall; golden gifts appear; reaching the beacon ends the level.
- Late game (c2): ramps and pyramid mounds, wide plazas, winding paths, high-rise towers, rails, many more gifts.
- Gift counts per level: ~45–62 early, ~1,600 late.

### animations/ — R6 KeyframeSequences (.rbxmx), our game is R15 + procedural
Use for **timing and pose language** only. Measured style:
- ~90% of poses use Constant (stepped) easing, keys every 0.083 s = 12 fps.
- Walk/Run: legs barely step (close together, mirrored, ±5–15° sway) — the character glides. Torso lean carries speed: ~20–27° walk, ~32–46° run, breathing a few degrees per cycle. Head counter-rotates to keep eyes level. Arms swept back and out ~55–60° walk, ~72–83° run. Cycle ~0.9 s walk, ~0.8 s run.
- SlideCancel: starts as a near-horizontal dive (torso ~88°, arms overhead), recovers to upright with arms spread over ~0.75 s.
- DiveStart: 3 stepped poses in 0.25 s, arms snap overhead (~178°), torso pitches ~90°.
- Exaggerated poses (arms 120–145°, full torso flips) read clearly at gameplay distance.

### wiki/ — screenshots of the Nullscape wiki
Use for **UI and icon conventions** only: category colour-coding (red enemies, magenta curses, orange greater curses), sticker-style icons with thick outlines, tall display title + short italic tagline. Our versions use our own palette, shapes and icons.

### vfx/ — three Roblox VFX showcase clips (contact sheets), the user's quality bar for effects
Use for **layering, timing and impact frames** only. Breakdown and how each maps to our moments: `vfx-references.md`.

## Audio (not included, analysed earlier)
SFX are short with sharp attacks (footsteps ~6 ms, tiles/explosions < 50 ms) and many variations per sound; mastered very hot (often clipping) with long 2–4 s tails. Copy the punch and variation; fix the flaw: keep SFX ~6 dB under music, peaks below 0 dB, tails ~1 s.
