# Midgame reference notes (2 clips, 6 Oct 2026)

Study only. Nothing here gets copied: no textures, sounds, music, names or icons. The notes describe *what makes it feel good*, so our own version can hit the same targets with original art.

Source: two Medal clips (2:47 and 2:38, 1440p60), level 30–31, 20-player server, multi-floor runs. Frames checked every 2 s, plus 6 full-res frames. Audio checked by signal analysis (loudness, music/effects split, event rhythm), not by ear.

## 1. Scale of a midgame round
- **Gift count = big base from level + extra per player.** These clips are level 30–31 in a 20-player server, with totals of `2742` and `2974`, cleared by the group in about 80–90 s. Solo at this level is roughly **800 gifts** (your estimate), so each extra player adds roughly **100** (≈ (2742 − 800) / 19). Even solo, a midgame plot is dense.
- Single gifts are hard to spot; collection reads as a fast-ticking counter while the player sweeps through.
- The white lines toward the player are **grapple lines from an equipped item** (a grapple-and-reel upgrade), not pickup effects. Much of the midgame speed comes from grappling between structures.
- **Counter is the main HUD element:** big `collected / total` number bottom-centre, a 3-segment bar above it, a thin progress bar below it. Everything else is small.

**For us:** gift count = `base(depth) + perExtraPlayer(depth) × (players − 1)`. Targets at Depth 30: base ≈ 800, ≈ 100 per extra player, so a full co-op plot reaches thousands. That means client-side gift visuals (server keeps only ids and positions), a pickup radius/magnet upgrade, and a counter that ticks rather than a pop per gift. This is a scaling and performance task, not an art task. A grapple-style movement upgrade (our own design and name) is worth a line in the design doc as a midgame movement unlock.

## 2. Art and environment style (their identity)

Measured from 8 environment-heavy frames (HUD cropped out):

| Share of screen | Colour | What it is |
|---|---|---|
| 38% | #201922, #332833 | near-black plum: undersides, shadowed stone |
| 26% | #4C3A48, #625371 | dusty mauve-grey: lit stone, brick |
| 22% | #2E294D, #433B65 | indigo: the sea below, far haze |
| 12% | #80678E, #A388AE, #CDB9D3 | lavender to pale lilac: sky, clouds, lit tile tops |
| ~1% | #C02D46 | saturated red: windows, danger |

Average saturation 0.32, brightness 0.34, median hue ~280° (violet).

**Caveat:** these clips were recorded with a client setting that makes the game more monochrome, and with camera sway and blur turned off. The default look is **more saturated and more strongly violet**, with camera sway and blur on. Read the numbers as the *structure* of the palette (what's dark, what's light, how little accent colour there is), not its exact saturation. The grainy, blurry, static-like texture you see is the default look, not the setting.

**What makes it distinctive:**
1. **One-hue world.** Stone, sky, sea and fog are all pulled toward the same violet (vibrant by default), so the scene reads as one mood. Saturated colour is rare (about 1–3% of the screen) and always means something: red windows/danger, gold reward, blue/white player stuff. That's why a crowded screen still reads.
2. **Dark, low, moody value range.** Most of the frame sits in the bottom third of brightness. Only the sky and tile tops get light. Undersides go nearly black.
3. **Overcast, shadowless light plus heavy haze.** No hard sun. Distance fades to lavender fog, so the megastructures layer into silhouettes.
4. **The sea below is a terrain, not fog.** A huge rolling surface with a high-frequency mottled texture, dark indigo with lighter flecks. It fills the bottom half of most frames and gives every jump a sense of height and speed.
5. **Radial streaked sky.** Long white-lilac cloud streaks converge on the horizon, a built-in sense of motion and drama.
6. **Megastructure architecture.** Brutalist/gothic brick towers far bigger than the player. Heavy diagonal struts and wedge buttresses converge under platforms. Glowing red slit windows, hanging rigs and cranes, chains, scaffolding, catwalks. Mostly boxes and wedges, but at huge scale with lots of overlapping depth.
7. **Deliberately crunchy, low-res textures.** Brick, marble-veined checker and noise are all visibly pixelated. It reads as an intentional lo-fi / early-internet "dreamcore" look, not low effort, because **everything** is textured at the same fidelity. No flat untextured parts.
8. **Surreal accents.** Flat neon purple "corruption" puddles, smiley-face objects, floating debris. Liminal, dreamlike mood.
9. **Camera feel (default, off in these clips):** camera sway and blur add speed and a dreamy, unstable feel on top of the static-like textures.
10. **Paths are the highest contrast thing in the world.** The tile tops' bold pattern is the brightest repeating element, so the route reads instantly against the dark world.

**For us. Take the techniques, keep our own look** (style guide: "Lanterns in the Void", navy void + warm lantern rewards):
- **Grade the whole world to one hue: ours is deep navy/indigo (~225°), not violet.** Use Lighting ambient, fog colour, Atmosphere and a ColorCorrection tint so stone, sky, sea and fog share it. Saturated colour stays under ~3% of the screen and only for meaning (amber reward, teal player, red danger, plum curse).
- **Keep the value range low.** Dark undersides, lit tops, so paths and gifts pop.
- **Our world can be vibrant, as long as it's one hue.** Saturated navy/indigo is fine; what matters is that accents stay rare.
- **Camera feel:** a subtle speed-based camera sway and motion blur, with a Settings toggle (and both off under Reduce Effects).
- **Our own void floor:** a slow dark cloud sea in navy far below, with faint amber lantern glints deep down. Not a lavender noise terrain.
- **Our own sky:** an original painted skybox with streaked clouds in navy/indigo and a dim warm glow at the horizon.
- **Our own landmark vocabulary:** ruined lantern-keeper towers, stone arches, buttresses under islands, chains with hanging lanterns. Windows glow **amber** (red is danger in our palette).
- **Texture rule:** everything gets a texture at one consistent fidelity. Flat untextured parts are the main reason our build looks like placeholder. Pick one fidelity (e.g. stylized painted stone at a fixed texel density) and apply it to every surface.
- **Signature walkable-top motif:** our own (e.g. engraved stone rune/hex inlay, lighter than the stone around it), never a checkerboard. The style guide's "no patterns on large surfaces" rule needs one exception for walkable tops.
- **Collapse tiles** (from the upgrade) get one bright, unmistakable state (theirs go bright yellow). Ours: a warm amber glow inlay.

## 3. VFX
- **Beacon after the collapse:** a giant white-gold pillar with branching lightning, visible across the whole map. It's the target for our beacon art pass.
- **Collapse tension:** the screen vignette closes in to near-black around the player, and a large countdown medallion (numbers counting up) sits left of centre.
- **Constant density:** red glowing projectiles, black spiky floating mines, falling blue shards, other players' trails. It stays readable because colour carries meaning: red = danger, white/gold = reward or player, purple = environment.
- **Death:** screen goes black and shows a grey placeholder avatar card (spectate/respawn).
- **Group votes:** altar activation shows a "<player> wants to activate the Altar of …" banner with Yes (n) / No (n) buttons.

**For us:** our palette rules already do the readability part. Missing pieces: a beacon that's visible from anywhere, a collapse vignette + countdown, and a party vote banner for altars. Grapple lines (if we add a grapple upgrade) should be thin, bright and player-coloured.

## 4. Audio
- **Music carries the energy.** About 83% of the sound energy is tonal and continuous. ~117 BPM, very bass-heavy, never stops during play.
- **Music builds:** quieter for the first ~10 s of a round, then rises to full.
- **Pickup sounds are tiny ticks**, about 4–5 per second (median gap 0.19 s), sitting under the music. No big sound per gift.
- **Big events** (collapse, bank, hits) are the only sounds that peak above the music, about 5 dB louder.

**For us:** a music system with intensity layers (calm round start → full → collapse layer), short pitch-rising pickup ticks with a per-second cap, and loud accents saved for collapse, bank and hits. All original audio.

## 5. Priority for our sessions
1. **Gift scale + counter** (Opus, gameplay/perf): client-rendered gifts, magnet pickup radius, ticking `x / y` counter.
2. **Models/Environment:** world colour grade to one hue, void cloud sea, original streaked skybox, textures on every surface at one fidelity, signature tile-top motif, buttresses and landmark towers, glowing collapse tiles.
3. **VFX art pass:** beacon pillar with branches, collapse vignette + countdown.
4. **Audio pass:** layered music, pickup tick system, event accents.
5. **UI:** altar vote banner, death/spectate card.
