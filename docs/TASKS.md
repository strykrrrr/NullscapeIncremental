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

### T3 · Camera feel (lead, in progress)
Landing and pickup shake, turn tilt, speed FOV, blur pulses on the big moments (`CameraController`).

### T4 · Environment pass (lead, in progress)
Done: kit skybox (`assets/sky/skybox.py`: cloud sea far below, horizon glow, faint stars) replaces the flat void floor.
Next: tune Atmosphere density/haze against the skybox in a play-test; distant island silhouettes; drifting motes
near the player. To change the sky: edit `skybox.py`, run it, upload the PNGs with `tools/art/upload.py` (Decal),
read each decal's image id in Studio (`InsertService:LoadAsset(id)` -> Decal.Texture), put them under `"sky"` in
`assets/blender/out/mesh_ids.json`, run `python3 tools/art/assetids.py`.

### T5 · VFX Studio pass (assist, needs the user's PC and Studio; one session at a time)
- **Goal:** rebuild the pickup, golden pickup, collapse and bank effects in the VFX Studio plugin, then port the final
  numbers into `src/shared/ConfigVFX.luau` (effects stay code-driven).
- **Done when:** the user approves a screen recording of each effect.

## Done
- M0-M2 core rebuild, shop, Ignite (lead, 2026-10-10)
- Art kit v1: gifts, golden gift, beacon, hub crest, debris (lead, 2026-10-10)
- T2 tile kit in game: trim rails on open edges, corner caps with violet gems, rock undersides and pillars
  (`TileDressing`); `tools/art/assetids.py` regenerates `AssetIds.luau` (lead, 2026-10-10)
