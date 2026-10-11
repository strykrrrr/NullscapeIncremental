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

### T3 · Camera feel (lead, waiting on the user's play-test)
Landing and pickup shake, turn tilt, speed FOV, blur pulses on the big moments (`CameraController`, numbers in
`Config.Camera`). Built and running; needs tuning by feel, so the user plays and says what is too much or too little.

### T5 · VFX Studio pass (assist, needs the user's PC and Studio; one session at a time)
2026-10-10 lead pass in code: white cores shrunk so bank / golden / collapse read gold and ember, flat ground shockwave
on collapse. Still open for a hands-on pass in the plugin (the user sits at the PC for it).
- **Goal:** rebuild the pickup, golden pickup, collapse and bank effects in the VFX Studio plugin, then port the final
  numbers into `src/shared/ConfigVFX.luau` (effects stay code-driven).
- **Done when:** the user approves a screen recording of each effect.

## Done
- M0-M2 core rebuild, shop, Ignite (lead, 2026-10-10)
- Art kit v1: gifts, golden gift, beacon, hub crest, debris (lead, 2026-10-10)
- T2 tile kit in game: trim rails on open edges, corner caps with violet gems, rock undersides and pillars
  (`TileDressing`); `tools/art/assetids.py` regenerates `AssetIds.luau` (lead, 2026-10-10)
- Clipping fix: rails and caps only on the open stretches of an edge (`EdgeMath`, tested), none through overlapping
  arms or launcher discs; a row of rocks under long pieces (lead, 2026-10-10)
- T4 environment: kit skybox (cloud sea, horizon glow), daytime clock and a thin atmosphere so the sky shows, far
  island silhouettes (persistent streaming), drifting motes around the player (lead, 2026-10-10).
  To change the sky: edit `assets/sky/skybox.py`, run it, upload the PNGs with `tools/art/upload.py` (Decal), read each
  decal's image id in Studio (`InsertService:LoadAsset(id)` -> Decal.Texture), put them under `"sky"` in
  `assets/blender/out/mesh_ids.json`, run `python3 tools/art/assetids.py`. Note: Roblox darkens skyboxes at night, and
  an Atmosphere denser than ~0.1 paints over everything below the horizon.
