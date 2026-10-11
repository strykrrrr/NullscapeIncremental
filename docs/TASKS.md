# Task cards

The lead keeps this list. Assists take the top open card marked **assist**, put their branch name on it in their first
commit, and leave everything else alone. Format per card: goal, files, out of scope, done when.

## Open

### P1 · Moves feel great (lead, in progress)
Grey-box test district plus wall run, vault, mantle, drop-roll and skydive (movement, poses, camera). See `docs/REWORK.md`
milestone P1. Landing and skydive poses are drafted on branch `rework-poses-wip`.

### T1 · Sound pass by ear (assist)
- **Goal:** replace the placeholder sounds in `Config.Sounds` with ones that sound good together; add footstep, wall-run,
  vault and roll sounds for the new moves once P1 lands. Only Roblox licensed library audio (creators `ProSoundEffects`,
  `APMOfficial`) or engine sounds; nothing ripped from other games.
- **Files:** `src/shared/Config.luau` (`Config.Sounds` only), `src/client/SoundController.luau`.
- **Done when:** the user approves by ear in a play-test.

### T5 · VFX Studio pass (parked by the user, 2026-10-10: animations and systems first)

## Done
- v1 void-plot round (rework M0-M4): kept as the code base for v2; the round itself is replaced by the run.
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
