---
name: roblox-environment
description: Own the world look of this game — lighting, sky, void floor or cloud sea, fog and colour grade, Depth bands, distant landmarks — and the translation of a design or concept image into something that looks as good inside Roblox. Use this whenever touching EnvironmentService, EnvironmentController, VisualStyle lighting or grade values, the skybox, the void, or when the user says the environment, world or lighting looks bad, dark, flat, noisy or worse than before, or that a design looked good but turned bad in Roblox.
---

# Environment and look-dev

Read `docs/style-guide.md` ("Lanterns in the Void") and section 2 of `docs/reference/midgame-notes.md` first.
Code owners: `EnvironmentService` (server: template cleanup, lighting, sky, void floor, debris) and `EnvironmentController`
(client: Depth-band grade tweens, player light, teal rim). Values live only in `VisualStyle` (colours, grade, `BandLook`)
and `Config.Environment` (sizes, heights). Props and tiles belong to `roblox-models`; layout to `roblox-map`; effects to `roblox-vfx`.

## Step 0: is the place clean? (always first)
Things built straight in Studio render in every play-test and can hide what the code builds.
1. List `Workspace` children with one `execute_luau` call. Anything that is not `Camera`, `Terrain` or created at runtime
   (`Plots`, `VoidFloor` Part, `VoidDebris`, `VFX`) is a **Studio-only mockup**.
2. Move mockups to `ServerStorage/_StudioMockups` (never delete the user's work) and set a ChangeHistory waypoint.
3. List `MaterialService` and compare with `default.project.json`; report variants that exist only in Studio.
4. Update `docs/PLACE_MAP.md` if anything changed.

## Step 1: capture the truth
Use `roblox-visual-verify`'s `ScreenshotRig` (fresh clones, see its lessons) and capture `player_height`, `plot_34` and
`hub_close`, twice each, keeping the second capture. Judge colour on `player_height`, never on the far views.
Measure with `python tools/art/measure.py shot.jpg`.

## Step 2: the value structure gates (fail any one = fix before detail)
| Gate | Pass when |
| --- | --- |
| Path reads | Walkable tops are clearly the brightest large surfaces; tops at least about 2x the luminance of the void behind them. |
| Player reads | The character separates from both the stone and the void at `player_height`. |
| Sky is designed | No black or engine-default sky: a painted skybox with streaks and a dim warm horizon glow. |
| Void is calm | The space below is soft and low-contrast (cloud sea, fog), never a tiled texture. |
| One hue | World, sky, fog and void share the navy hue; saturated accents stay under about 3% of the screen and only for meaning. |
| No noise at distance | No moiré, camo or shimmer from textures tiled over huge parts. |

## Rules that stop "it looked good in the design but bad in Roblox"
1. **A concept image is a target, not a spec.** It was lit by a perfect imaginary light. Rebuild the *value structure*
   (what's light or dark) in Roblox first with plain colours, pass the gates, and only then add textures and detail.
2. **Write the translation table before building:** for each element of the design, name the Roblox piece that makes it
   (Part, MeshPart, MaterialVariant, Decal, Beam, ParticleEmitter, Atmosphere, Sky) and what will be lost.
3. **Texel density is one number.** Textures tile at a fixed studs-per-tile on near surfaces. Huge or far surfaces
   (void floor, sky planes) get no tiled texture: use fog, gradients, a cloud-sea mesh or Beams.
4. **Lighting before materials.** Ambient stays near neutral (saturation 0.12 or less, see the `roblox-models` lessons);
   a band's hue goes into fog, void and sky. `ClockTime` and the Sky are set on purpose, never left as template defaults.
5. **Compare the same camera.** Render the design and the Roblox capture from the same viewpoint and put them side by side
   before calling it done. Then a fresh reviewer (`roblox-visual-verify`).
6. **Original look.** Don't use Nullscape's posterized checker or dithered camo; our signature is painted stone, navy void
   and warm lanterns (`docs/reference/nullscape-reference.md` section 12).

## Building the world (models-pass step 2 order)
Sky (original painted skybox, `tools/art/sky.py`) → void (cloud sea far below, `tools/art/clouds.py`, slow scroll) →
fog and grade per Depth band (`VisualStyle.BandLook`) → distant silhouettes (towers, arches, chains with lanterns) →
re-check every gate at Depths 1, 15 and 40 (`ScreenshotRig.SetDepth`).
Textures: draw in code, upload with Open Cloud (`ROBLOX_API_KEY` from the environment, never printed) or through Studio;
ids go in `VisualStyle` or `default.project.json`, never in scripts.

## Lessons (append here when something goes wrong, with the reason)
- 2026-10-09: a Studio-only mockup (`VoidFloor` folder, 4096 studs of pixel-camo at y=30, plus a checker island and altar
  props) sat 20 studs under every plot and made every play-test look worse; it wasn't in Rojo or the place map.
  Rule: Step 0 runs before any environment judgement.
- 2026-10-09: the user's verdict on the muted look was "mid, AI vibecoded". What fixed most of it, measured in Studio:
  bright walkable tops (Palette.TopLight) with dark edges, one bold two-tone motif on every top (TileMotif), a saturated
  deep sea (Grade.Sea S 0.65 V 0.58), more saturated fog, and no neon trims. Rule: value contrast and one bold pattern
  first; muted, uniform, untextured slabs read as generic. Next gap: the skybox is still painted at S 0.3 (dull grey
  next to the sea) and its lower half paints a black band at the horizon.
- 2026-10-09: Studio play-tests ran stale code because Rojo was not connected. Rule: before judging anything in Studio,
  `script_grep` for a symbol from the latest change; if it is missing, stop and get Rojo connected.
- 2026-10-09: models-pass step 1 gave the far void floor the `VoidStone` texture through `PartUtil.SetMaterial`; at that
  size and distance it shimmers. Rule: no tiled texture on huge or far surfaces (rule 3).
- 2026-10-09: the sea ended in a hard line with a dark band at the horizon. Causes: the sheet grid ends and the
  skybox's dark lower half shows below it (fog never touches the sky), and Roblox stops drawing a far part's Texture, so
  whole far sheets jumped to their brighter base colour in a straight line. Fixes: a mesh-scaled plate (SpecialMesh
  Brick, scale 24) under the sea so fogged sea reaches the horizon; base sheet colour = the texture's average, not the
  tint; fog colour greyed to the sky's horizon colour. An Atmosphere made it worse (it darkens this skybox).
