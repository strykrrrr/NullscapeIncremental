# VFX references (study only, never ship)

**Added:** 2026-10-09. Three Roblox VFX showcase clips the user picked as the quality bar. The clips are other creators' work: take
**technique, timing and layering** only. Colours come from `docs/style-guide.md`, effects are built through `Config.VFX`
(see `docs/VFX.md`). Contact sheets: `vfx/ref1_void_slash.jpg`, `vfx/ref2_gold_summon.jpg`, `vfx/ref3_ink_strike.jpg`.

## The lesson all three share
Our effects read "plain, generic" because each is one or two particle layers. These read "professional" because every moment is
**5-8 layers with different jobs**, and the climax has a **1-2 frame impact frame** (the whole screen goes white, black or one tint).
They also hold the shapes still for a beat and let them fade slowly, instead of popping and vanishing.

## Ref 1: void slash (purple / magenta, dark sky, cinematic)
- **Anticipation:** a glow charges along the weapon; a few petals and motes start drifting toward it.
- **Release:** thin, very bright crescent slashes (a hot near-white core with a coloured edge), not thick blobs. Then a fan of 6-10 long
  thin streak beams converging on one point, at different lengths and speeds.
- **Secondary layers:** fluttering petals and shards (rotating, slow, big size variance), tiny star glints, ground dust.
- **Impact:** a hue shift up the curve, purple to magenta to red-white at the hit, a full-screen bloom, then **one inverted
  white frame with black slash shapes** (the impact frame).
- **Dissipation:** about a second of drifting motes and a soft purple haze, so the effect fades out instead of cutting.
- **For us:** plum = curse, red = danger. Fits **Greater Curse accepted, Rupture and the Warden slam**. Copy the converging
  streaks and the hue shift; skip the camera cuts (that's a cutscene, not gameplay).

## Ref 2: golden summon (gold + white + small teal accents, daylight)
- Built mostly from **3D mesh pieces and flat decals**, not particles: a lotus-like flower under the character, concentric rune
  rings on the ground (several flat layers, each rotating at its own speed and direction), a big halo ring behind, light rays from above,
  floating ornaments around with a glowing orb in each.
- It works because of one clear focal point (bright white centre), strong symmetry, slow constant rotation, and gold detailed enough to
  read at a distance. It holds for seconds rather than bursting.
- **For us:** warm = reward. This is the language for the **bank at the beacon, Ascend and Ignite**: rotating ground rings
  under the beacon, a halo behind the lantern, rays down the beam. Our shapes must be our own (lanterns, void glyphs), with **no religious
  imagery** copied from the clip.

## Ref 3: ink strike (teal, black and white, painterly)
- Stylised: sumi-e ink splats and brush strokes as textures, **monochrome impact frames** (the scene drops to black and white for a few
  frames), one frame of full cyan tint, speed lines, smear frames on the swing, and a soft round burst with a chromatic (rainbow) edge.
- **For us:** teal = player. Fits **player moves**: slide or dash start, pad launch, class abilities, Surge at full. Cheap version:
  a `ColorCorrection` saturation dip for 2-3 frames plus brush-stroke streak textures.

## Rules when we borrow this
- Big cinematic beats only for **rare** moments (prestige, boss, Greater Curse). Gift pickups happen hundreds of times: keep them small.
- Every impact or colour flash respects **Reduce Effects** (`VFXMath`): no full-screen flashes when it is on, and never strobe
  more than about 3 flashes a second (photosensitivity).
- Shared texture set needed (add to the art-pass list in `docs/VFX.md`): thin crescent slash, streak with a hot core,
  petal/shard, rune ring (our own glyphs), ink splat, brush stroke, soft rays.
