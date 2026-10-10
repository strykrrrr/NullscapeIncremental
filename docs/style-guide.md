# Visual Style Guide

## Identity

**Art direction in one line: "Lanterns in the Void."** Chunky, hand-crafted floating islands and gifts glow with warm light inside a cool, deep blue void. Warmth means reward; cold means space and safety; one clear red means danger.

Every asset in the game is judged against this guide. If a new asset doesn't fit it, the asset changes, not the guide.

**Pillars**

- **Read first, decorate last.** A player should identify any object (gift, tile type, enemy, beacon) from its silhouette and colour in under half a second.
- **Chunky and soft-edged.** Thick slabs, big bevels, slightly oversized props. Stylized, never photoreal.
- **Light is the reward.** The brightest, warmest thing on screen is always something worth collecting.
- **Calm until it matters.** Backgrounds and idle states are quiet so collapses, golden bursts and threats stand out.

**Deliberately different from Nullscape**

Nullscape is used as reference for layout, scale, traversal and timing only (see `docs/reference/README.md`). Its look is roughly the left column; ours is the right.

| Area | Nullscape | This game |
| --- | --- | --- |
| Background | Near-black or purple void, heavy fog and effects | Deep blue-slate void with soft gradients, never pure black |
| Accent colours | Saturated purple/pink neon, aqua UI borders | Warm amber/gold for rewards, frost teal for the player, one red for danger |
| Floors | High-contrast checkerboard tiles | Solid stone-and-ceramic slabs with bevelled edges, colour by tile type |
| Effects | Dense, often criticised as headache-inducing | Short, timed bursts that fade fast; a Reduce Effects setting |
| Icons | Sticker icons with glowing category borders | Rounded badge icons, two-tone, coloured by category |
| Mood | Oppressive, chaotic | Mysterious and cosy-eerie: lonely void, warm treasure |

## Nullscape style reference

Nullscape's look comes less from polish than from a few strong, consistent choices: crude 2D sprite enemies dropped into a 3D void, very low-frame animation, loud sound cues, dark humour mixed with dramatic lore, and a big original soundtrack. We adopt the techniques that make it feel eerie and readable, executed with our own art, and skip their signature designs.

**What defines their style**

| Trait | How it shows up |
| --- | --- |
| 2D sprite entities in 3D | Enemies are flat sprites that always face the player, driven by a sprite-sheet system |
| Very low-frame animation | Some enemies use only 2 frames, which reads as jittery and unsettling |
| Simple, crude silhouettes | Meme-like shapes that are instantly recognisable |
| Sound-first telegraphs | Each enemy has a loud cue before it acts; players learn threats by ear |
| Corrupted variants | Late-game corrupted versions of existing enemies |
| Tone | Absurd humour next to dramatic boss lines and death-screen quotes |
| Upgrades as worn items | Each upgrade adds a visible accessory on the player |
| Music-led atmosphere | Original electronic OST changing by level range |

**What we adopt (as technique, with our own art)**

- **Enemies as 2D billboard sprites** in our palette and shape rules: hand-drawn, chunky, 4–6 frame flipbooks (not 2, so they don't look like theirs), Signal Red eye as focal point. This also fits the performance budget: one part per enemy.
- **Sound-first telegraphs:** every enemy gets a distinct audio cue 0.5–1 s before acting, synced with its VFX telegraph.
- **Visible upgrades:** item upgrades add a small accessory to the player (a band on the wrist, a seal on the belt), designed to our shape and colour rules.
- **Tone:** eerie-cosy world with light humour in curse names and flavour text, plus one short dramatic line on each prestige.
- **Depth-banded music:** tracks change with Depth bands, made or licensed by us.

**What we avoid**

- Their enemy designs, names, sprites, sounds, death quotes, music, corrupted-variant name and look, their icon framing.
- Copying their crudeness as a style; ours stays chunky and premium so it reads as a different game in screenshots.

**Sprite enemies: technical notes**

- Each enemy is one invisible anchored part (the hitbox) with a `BillboardGui` (size in studs, `LightInfluence` 0, `AlwaysOnTop` off) holding one `ImageLabel`.
- Animate by stepping `ImageRectOffset` through one sprite sheet per enemy (max 1024 × 1024, frames in a grid) on the client at 8–12 fps; the server only moves the part.
- Frames are drawn with the same light direction (top left), outline weight and palette, so every enemy looks like part of one set.

## Colour language

Colour carries meaning, so each family has one job: **warm = reward, teal = player and interactive, red = danger, plum = curse, blue-slate and stone = everything else.** Keep about 70% of any frame in neutrals, 20% in mid tones and at most 10% in accents.

| Family | Name | Hex | Use for | Never use for |
| --- | --- | --- | --- | --- |
| Void | Void Deep | #0E1424 | Sky bottom, far fog | Anything interactive |
| Void | Void Mist | #1E2A44 | Atmosphere colour, fog | |
| Void | Void Haze | #3A4A6B | Distant debris, skyline shapes | |
| Island | Stone Shadow | #2E313A | Tile sides, undersides | |
| Island | Stone Base | #4A4E5A | Tile tops (plain) | |
| Island | Stone Light | #6B7080 | Bevel edges, trims | |
| Reward | Gift Cream | #F2E6CF | Normal gift paper | Enemies |
| Reward | Amber | #FFB23F | Ribbons, Gold UI, reward text | Danger |
| Reward | Gold | #FFD166 | Golden gifts, gilded tiles | |
| Reward | Ember Core | #FF8A1F | Small emissive cores, collapse heat glow | Large surfaces |
| Player | Frost Teal | #3FD8C8 | Abilities, player trails, buttons, Momentum meter | Rewards, enemies |
| Player | Ice | #A8E6F0 | Ice tiles | |
| Danger | Signal Red | #FF4A4A | Enemy eyes and telegraphs, mines, warnings | Anything good |
| Danger | Enemy Ink | #24202B | Enemy bodies | |
| Curse | Hex Plum | #7A4A8C | Curse cards, cursed tiles (muted, not neon) | |
| UI | Panel | #151C2E | UI panels (10% transparency) | |
| UI | Text | #F4F1EA | Main UI text | |
| UI | Subtext | #A9B1C6 | Secondary UI text | |

**Rules**

- The warmest, brightest object on screen must be a reward. If a decoration is brighter than a gift, dim the decoration.
- Signal Red appears only on threats. Players learn "red = move" within one round.
- Prism gifts are the only rainbow object in the game; the cycle stays on the gift itself.
- Depth bands (every 25 Depth) shift only the void colours and fog tint, never the meaning colours.
- Store every colour once in `ReplicatedStorage/Shared/VisualStyle` as `Color3` constants; scripts and builders read from there, never type hex values directly.

## Shape language and proportions

Shape tells the player what something is before colour does: **rounded = friendly or collectable, blocky = ground, sharp = dangerous.** Props are 1.2–1.4× larger than "real" proportions relative to a Roblox character so they read on phones.

**Shape rules by category**

| Category | Primary shape | Edge treatment | Focal point |
| --- | --- | --- | --- |
| Tiles and islands | Thick plus-shaped slab on a pillar | Big 45° chamfer on top edges, rough tapered underside | Coloured top inset shows tile type |
| Gifts | Rounded cube | Soft bevel, oversized bow | The bow (chunky, 2 loops) |
| Beacon | Tall tapered pillar with a floating lantern | Clean, symmetrical | The lantern core |
| Player abilities | Arcs, rings, rounded trails | Soft | Bright teal leading edge |
| Enemies | 2D billboard sprite with one primary shape each (round, cone, disc, tall shard); Echo and the Warden boss are 3D | Sharp spikes or notches on the outline | One Signal Red eye or core |
| Hazards (mines, rot) | Angular, low | Hard edges | Red pulse |
| Altars and shrines | Stacked stone with a hovering object | Chamfered | The hovering object |

**Scale chart** (a default character is about 5 studs tall)

| Asset | Size (studs) | Notes |
| --- | --- | --- |
| Tile arm | 10–14 wide, 3 thick, 20–48 long | Arms several character-lengths long; narrow variants 6 wide |
| Tile centre pad | 14–20 square | Spawn hub larger and raised, with an emblem |
| Pillar | Tapers from ~60% of pad width to a rough point far below | Makes height readable |
| Normal gift | 2.2 cube | Bow adds 1.0 on top; sits on a 0.2 shadow disc |
| Golden gift | 2.6 cube | Bobs 0.3 studs, slow spin |
| Prism gift | 3.0 cube | Rarest, largest |
| Bounce pad | 6 diameter, 0.6 tall | Teal ring, it's an interactive object |
| Beacon | 4 × 14 × 4 base, lantern 3 cube | Light column during collapse, visible from anywhere on the plot |
| Wisp | 2.5 sphere | |
| Mine | 2.5 × 0.8 disc | |
| Hopper | 4 tall | |
| Echo | Player-sized | Translucent copy of the player silhouette |
| Blinker | 5 tall, thin | |
| Sentry | 6 tall | |
| Warden | 20 tall | Boss; only enemy allowed to be big |
| Altar | 5 × 6 × 5 | |

**Silhouette tests**

- Every enemy must be identifiable as a solid black shape. If two enemies look alike in silhouette, change one shape.
- Gifts must read as gifts at 60 studs: the bow does most of that work.
- No tile type may rely on a surface pattern; colour inset, edge trim and one small prop (jump pad, crystals, cracks) carry the type.

## Materials and lighting

The whole game uses six materials. A small, fixed material set is what stops assets looking like mismatched Toolbox models.

**Approved materials**

| Material | Used for | Settings |
| --- | --- | --- |
| VoidStone (custom MaterialVariant on Slate) | Tiles, altars, beacon base, islands | Low-contrast, soft chiselled facets, painted blotches, rare faint cracks; StudsPerTile 16, Organic pattern so it never shows obvious repeats |
| SmoothPlastic, drawn as VoidPaint | Gifts, enemy bodies, UI props, ribbons | Matte, very faint painted brush strokes; colours from the palette only |
| Metal, drawn as VoidGilt | Golden gifts, gilded trims, beacon fittings | Soft sheen bands and fine brushed streaks; Gold or Stone Light colour, never chrome-grey |
| Glass | Ice tiles, the beacon lantern shell | Transparency 0.25–0.4, Reflectance ≤ 0.1 |
| Neon | Small emissive cores only | See neon rules |
| ForceField | Shields only | Frost Teal |

**Banned:** default textured materials (Grass, Brick, Wood, Concrete, DiamondPlate, CorrodedMetal, Foil, Fabric). They are the main reason Roblox games look like free models.

**Max 3 materials per asset.** If an asset needs a fourth, simplify the design.

**Every opaque surface is textured, at one fidelity.** Flat untextured parts are what make a build read as placeholder. Stone, painted and metal surfaces all use our own MaterialVariants (512 px per 16 studs, so every surface has the same texel density); their colour maps are near-white, so the part colour from the palette still sets the colour. Only Glass, Neon and ForceField stay untextured. Textures are drawn in code (`tools/art/`), declared in `default.project.json` and applied through `PartUtil.SetMaterial`.

**Neon rules**

- Neon is for light sources the player should notice: beacon lantern, ember cores, enemy eyes, gilded tile inset, Momentum glow at 100.
- No asset's neon surface may be larger than its focal point. Never neon on outlines, floors or whole bodies.
- Bloom is tuned so neon glows softly; if something looks like a lightsaber, its Neon part is too big.

**Lighting (starting values for `Lighting`)**

| Setting | Value |
| --- | --- |
| Technology | Future |
| Ambient / OutdoorAmbient | From the colour grade (below): the band's hue at saturation 0.12 / 0.10, value 0.66 / 0.84 |
| Brightness | 3 |
| EnvironmentDiffuseScale / SpecularScale | 0.4 / 0.3 |
| ClockTime | 0 (moonlit, key light from a custom moon direction) |
| Atmosphere | Density 0.38, Offset 0.2, Haze 1.8, Glare 0; Color and Decay from the colour grade |
| Bloom | Intensity 0.6, Size 24, Threshold 1.6 |
| ColorCorrection | Contrast 0.08, Saturation 0.05, Tint from the colour grade (the band's hue at saturation 0.02) |
| Sky | Our own skybox: soft blue gradient, faint distant islands, no stars brighter than gifts |

**Readability of the player:** the player character must always read clearly against the void. The play area is lit; the void stays dark. A subtle light that follows the player is allowed.

**Light sources (instances)**

- Beacon lantern: one PointLight, Amber, Range 24.
- Golden gifts: one small PointLight each (Range 8); never on normal gifts.
- Enemies: no lights; their red eye is Neon.
- Budget: at most 12 dynamic lights per plot at once; extra golden gifts during a collapse skip their light.

**Colour grade** (`VisualStyle.Grade`, `VisualStyle.BandLook`)

The whole world is graded to one hue, so stone, fog, sky and void read as one mood: our navy, darker and less saturated than a neon-blue look, with warm amber as the accent. Saturated colour stays under about 3% of the frame and only carries meaning (amber reward, teal player, red danger, plum curse). The grade fixes saturation and value; a Depth band only picks the hue.

| Part of the grade | Saturation | Value | Note |
| --- | --- | --- | --- |
| Fog (Atmosphere Color) | 0.45 | 0.28 | times the band's Dim |
| Void (Atmosphere Decay) | 0.5 | 0.11 | times the band's Dim |
| Ambient / OutdoorAmbient | 0.12 / 0.10 | 0.66 / 0.84 | kept muted so lit gifts and meaning colours do not shift between bands |
| ColorCorrection tint | 0.02 | 1 | a whisper only |

Target when measured on a capture (`tools/art/measure.py`): void saturation about 0.45–0.55, accents under 3%. Not met yet: the void renders near-fully saturated until our own skybox replaces the engine's empty night sky (models pass, step 2).

**Depth bands** (every 25 Depth; only the grade's hue changes, never a meaning colour)

| Depth | Band name | Hue | Look |
| --- | --- | --- | --- |
| 1–24 | Shallows | 225° | Navy (default) |
| 25–49 | Drift | 190° | Dusk teal |
| 50–74 | Hollow | 285° | Plum |
| 75–99 | Cinder | 18° | Ember, muted so amber rewards still stand out (Dim 1.2) |
| 100+ | Abyss | 228° | Near-black navy (Dim 0.7) |

Tween band changes over 3 seconds between rounds so the shift feels like descending.

## Detail density and readability

Detail is the lowest priority. Build every asset in the order silhouette → proportions → major forms → secondary forms → materials → small details, and stop adding detail the moment it stops helping readability.

**Three levels of form**

| Level | Share of the asset | Example (normal gift) |
| --- | --- | --- |
| Primary | ~70%: the shape you see at any distance | The rounded cube |
| Secondary | ~25%: breaks up the primary shape | Ribbon bands and the bow |
| Tertiary | ~5%: only near the focal point | A small knot in the bow centre, a fold line |

Large flat areas stay calm on purpose; that calm is what makes the focal point pop.

**Check every important asset at three distances**

| Distance | Camera | Must read as |
| --- | --- | --- |
| Close (5–10 studs) | Inspecting, shop previews | Well-made: clean bevels, no z-fighting, intentional proportions |
| Gameplay (30–60 studs) | Normal play, phone screen | Instantly identifiable by shape and colour |
| Icon (64 × 64 px) | Thumbnail, UI icon, leaderboard | Still recognisable as a dark silhouette with one bright focal colour |

**Outlines and silhouettes**

- No SelectionBox outlines or black edge parts on world objects; separation comes from value contrast (darker sides, lighter bevel trims) and the fog behind.
- `Highlight` instances are reserved for gameplay emphasis only: a fallen teammate's revive marker and the targeted gift of a tutorial step. Roblox limits how many Highlights render at once.
- Keep a value gap between objects and background: islands are mid-dark, the void is darker, rewards are brightest.

**Visual noise (remove it)**

- Small props scattered on tiles for decoration.
- Patterns on large surfaces.
- More than one glowing element per asset.
- Particles idling on objects that aren't important (only golden and prism gifts idle-sparkle).

## VFX language

Every effect is a short, timed sequence (anticipation, buildup, release, impact, dissipation) with a bright core and softer secondary layers. Effects should feel generated by the action, pointing in its direction, and then disappear completely.

**Timing classes**

| Class | Total length | Examples | Layers |
| --- | --- | --- | --- |
| Micro | 0.15–0.3 s | Gift pickup, combo tick, button press | 1–2 |
| Action | 0.3–0.6 s | Class abilities, hits, shield break, golden pickup | 2–4 |
| Event | 1–2.5 s | Collapse start, bank, Ignite, Golden Rush start | 3–5, plus light and camera |

**Style rules**

- **Core + secondary:** a near-white core, then palette-coloured outer layers that are larger, softer and fade sooner.
- **Direction:** particles inherit the action's direction (Orientation `VelocityParallel`, SpreadAngle ≤ 30° for directional effects); random 360° puffs only for pickups.
- **Motion curves:** fast start, quick deceleration (Drag 4–8), never constant speed. Size over lifetime grows fast then shrinks; transparency stays opaque briefly, then fades.
- **Shapes:** crisp stylized textures (sharp sparks, clean rings, soft-edged stars). No photo smoke, no big opaque clouds.
- **Colour by source:** rewards amber/gold, player abilities Frost Teal, enemies Signal Red, curses Hex Plum, neutral impacts white. Never mix two source colours in one effect.
- **LightEmission:** 0.5–1 on cores and sparks, 0 on smoke-like layers; LightInfluence 0 on glowing layers.
- **Camera feedback:** only for the local player's own big moments (bank, Ignite, shield break): FOV punch ≤ 4° or shake ≤ 0.15 s. Never for other players' effects. Off with Reduce Effects.

**Shared texture library** (make once, upload once, reuse everywhere)

| Texture | Used for |
| --- | --- |
| Soft dot | Glows, dust, sprite trails |
| Hard spark (stretched) | Sparks, streaks |
| Ring | Shockwaves, pickup pops, beacon pulse |
| 4-point star | Golden and prism sparkle |
| Soft puff (stylized) | Smoke, rot, landing dust |
| Gradient strip | Trails and beams |
| Shard | Tile breaking, shield break |
| Ribbon curl | Gift opening, reward pops |

**Key effects**

| Effect | Timing | Colour | Max particles |
| --- | --- | --- | --- |
| Normal gift pickup | 0.2 s: squash, ring pop, 6 dots fly to HUD | Cream + amber | 8 |
| Golden gift pickup | 0.4 s: flash, ring, 10 stars, small light pulse | Gold | 14 |
| Collapse start | 1.5 s: beacon pulse, edge tiles crack, ember rise | Ember Core | 60 total |
| Tile fall | 0.6 s: crack line, shard burst, tile drops with fade | Stone + ember edge | 10 per tile |
| Bank at beacon | 1.2 s: lantern flare, beam up, Gold counts into HUD | Amber | 40 |
| Ignite | 2.5 s: plot glows, inward pull, white flash, ember shower | Ember → white | 80 |
| Enemy telegraph | 0.5–1 s: red eye charge, ground decal | Signal Red | 12 |
| Player hit / shield break | 0.4 s: shard burst, teal ring | Teal | 16 |
| Class ability | 0.3–0.5 s each, own shape per class | Teal | 20 |
| Curse accepted | 1 s: plum ink spreads over tile tops then settles | Hex Plum | 30 |

**Performance architecture**

- One client `VFXController` module with `Play(effectName, cframe, params)`; effects are templates in `ReplicatedStorage/VFX`, pooled and re-used, triggered with `:Emit(n)`, never left emitting.
- The server never creates VFX instances. It fires a single `PlayVFX` RemoteEvent with an effect id and position to players on that plot or nearby; the local player's own actions play instantly client-side.
- Every effect has a fixed lifetime and returns to the pool after it; no stray connections.
- Budgets: ~1,500 live particles per client; effects from other plots play at 50% count beyond 80 studs and not at all beyond 200 studs. Reduce Effects halves counts and skips secondary layers.
- Only golden and prism gifts may have always-on emitters (Rate ≤ 3).

## Animation language

Animation sells the momentum system: characters lean into speed, skid when they turn hard, balance on ice and land with weight. Poses are strong and readable from the gameplay camera, with snappy starts and controlled settles, never linear, floaty or robotic.

**Implementation:** R15, procedural via `PoseController` + `PoseMath` (no KeyframeSequences). Joint targets update in 12 fps steps (every 0.083 s) for a stepped, punchy style; smoothing only between states (~0.1 s).

**Principles**

- **Strong key poses first**, then timing, then in-betweens.
- **Hips and torso lead**, limbs follow with overlap; never move every part at the same speed.
- **Torso lean carries speed;** legs glide rather than step (we move on momentum).
- **Readability over flair:** abilities are big and clear, idle and collect motions are small so they don't clutter.

**Locomotion poses (one blend driven by speed)**

- Torso pitch forward 18° at walk → 40° at top speed, ±3° breathing over a 0.9 s cycle (0.75 s at top speed).
- Head counter-pitches to keep eyes level.
- Arms swept back and out 50° → 80°, slight sway.
- Legs close together, small mirrored sway (±8°), no big stepping cycle.

**Slide**

- 0–0.08 s quick crouch; 0.08–0.16 s snap into slide pose (torso leaned back 25°, lead leg forward, back leg tucked, one arm forward, one trailing); hold with tiny jitter.
- Cancel: pop up through a crouch (0–0.25 s), settle into the walk lean (0.25–0.5 s).
- Lean into turns from lateral velocity (up to 15°).

**State set**

| State | Notes |
| --- | --- |
| Idle | Calm breathing, slight look-around variant every 8–12 s |
| Walk / Run | Speed blend above |
| Skid | Hard turn or stop at speed: feet planted, torso back, arms out |
| Ice glide | Wider stance, arms balancing |
| Jump / double jump | Double jump has a tucked spin to read differently |
| Fall | Arms up, legs loose; loops |
| Land (light / heavy) | Heavy when fall speed is high: deeper squash, 0.1 s longer recovery |
| Collect | Small upper-body grab toward the gift; skipped if it would play more than 3 times a second |
| Ability | One per class, always interrupts locomotion |
| Hit / Stunned | Flinch away from hit; wobble loop when stunned |
| Void fall / Respawn | Flail and shrink into the fog; drop onto the spawn hub in a ring of teal light |

**Key timings**

| Animation | Anticipation | Action | Peak | Recovery |
| --- | --- | --- | --- | --- |
| Skid | 0.03 s | Plant feet 0.08 s | Max lean 0.12 s | 0.25 s |
| Heavy land | n/a | Squash 0.06 s | Contact 0.06 s | 0.3 s rise |
| Dash ability | 0.05 s crouch | Explode forward 0.1 s | Max stretch 0.12 s | 0.2 s |
| Glide open | 0.08 s arms in | Spread 0.12 s | Glide pose holds | Fold 0.15 s |

**Gameplay sync:** animation is presentation only. Ability timings live in `Config` and run in code; the server never waits for an animation. Visual timings use the same numbers as config.

**Review** every animation at gameplay distance, in slow motion and on loop: fix foot sliding, snapping, floating, odd joint rotations and unclear silhouettes before adding detail.

## UI and icon style

UI uses the same rules as the world: chunky rounded shapes, the palette's meaning colours, and big readable numbers.

**Panels and type**

| Element | Spec |
| --- | --- |
| Safe area | Nothing under Roblox's top bar buttons; respect `GuiService:GetGuiInset()` |
| Panels | Panel colour at 10% transparency, `UICorner` 12 px, `UIStroke` 2 px Stone Light at 40% transparency |
| Buttons | Rounded 10 px; primary = Frost Teal fill with dark text, secondary = Panel with teal stroke; press scales to 0.94 and back |
| Font | One family everywhere (Builder Sans): Bold for numbers and headings, Medium for body |
| Numbers | Largest text on screen; currency colour matches its icon (Gifts cream, Gold amber, Embers ember, Shards teal-white) |
| Scaling | `UIScale` from screen size; touch targets at least 44 × 44 px on phones |
| Motion | Panels slide and fade in over 0.15 s with a slight overshoot; numbers tick up instead of jumping |

**Icons**

- Rounded-square badge with a two-tone symbol and a thin rim in the category colour: upgrades amber, classes teal, curses plum, enemies red, prestige ember.
- Symbols are single bold shapes readable at 32 px.
- Rarity shown by rim thickness and a small corner gem, not by changing the art style.
- Light from the top left on every icon.

**Readability rules**

- The next goal and the next affordable upgrade are always visible.
- Never more than one popup at a time; curse and enemy offers queue.
- No panels overlap each other (e.g. leaderboard vs event timer).
- Damage-like feedback (hit, lost Gold) uses Signal Red text floating from the player, 0.6 s, small.

## Technical rules and quality gate

Visual quality and performance are judged together: an asset that looks great but costs too much fails, and so does one that performs well but looks generic.

**Organisation**

| Location | Contents |
| --- | --- |
| `ReplicatedStorage/Shared/VisualStyle` | Palette, material names, lighting presets, Depth band tints, VFX budgets |
| `ReplicatedStorage/Assets/Tiles`, `/Gifts`, `/Enemies`, `/Props` | Template models, cloned at runtime |
| `ReplicatedStorage/VFX` | Effect templates (attachments + emitters), no scripts inside |
| `ServerStorage/Assets` | Anything only the server clones |

**Naming:** PascalCase, type first, then variant: `Tile_Plain`, `Tile_Ice`, `Gift_Normal`, `Gift_Golden`, `Enemy_Wisp`, `VFX_GiftPickup`. Parts inside a model are named by role: `Body`, `Bow`, `Core`, `Eye`, `Hitbox`.

**Model rules**

- MeshParts for anything curved; simple Parts for slabs and blocks. Unions only when a mesh isn't practical.
- One `PrimaryPart` per model; decorative parts welded to it, with `CanCollide`, `CanTouch` and `CanQuery` off on decoration.
- Collision: tiles use simple box collision; gifts collide off and use one invisible collect part; enemies use one hitbox part.
- Static world pieces anchored; falling tiles tweened rather than physics-simulated.
- `CastShadow` off on small props.

**Performance budgets**

| Item | Budget |
| --- | --- |
| Tile piece | ≤ 6 parts, ≤ 1,500 triangles |
| Gift | ≤ 3 visible parts + 1 invisible collect part, ≤ 600 triangles |
| Enemy | 1 hitbox part + BillboardGui, one sprite sheet ≤ 1024 × 1024 (3D exceptions: ≤ 12 parts, ≤ 4,000 triangles) |
| Plot | ≤ 600 parts total including gifts and enemies |
| Dynamic lights | ≤ 12 per plot |
| Live particles | ~1,500 per client |
| Textures | Shared library first; new textures ≤ 512 × 512 |

**Quality gate (every important asset)**

- [ ] Brief written first: purpose, silhouette, palette roles, materials, size from the scale chart
- [ ] Silhouette reads as a solid black shape
- [ ] Uses only palette colours and approved materials, ≤ 3 materials
- [ ] One focal point; neon no larger than it
- [ ] Checked at close, gameplay and icon distance
- [ ] Within the performance budget; collision and anchoring set correctly
- [ ] Named and stored per the organisation rules
- [ ] Looks like it belongs next to the existing assets

## Brief templates

**Model:** purpose and where it appears; silhouette and primary shape; size; palette roles (base, secondary, focal); materials (≤ 3); focal point and the one glowing element; parts budget, collision, anchoring, naming.

**VFX:** visual goal in one sentence; timeline (anticipation, buildup, release, impact, dissipation) with times; components; colour source family, direction and motion curve; particle budget, Emit counts, cleanup and repeat-trigger safety.

**Animation:** starting pose, anticipation, main action, peak, recovery, ending pose; timing per phase; what leads and what follows; blend into the next state.

**Example brief — golden gift:** a 2.6-stud rounded cube (Gold, Metal) with a chunky Amber SmoothPlastic bow, 3 visible parts plus one invisible collect part; focal point is a small Ember Core neon knot in the bow; one PointLight (Range 8); slow 0.3-stud bob and spin on the client; collect part invisible with collision off; pickup uses `VFX_GoldenPickup` (0.4 s, 14 particles); named `Gift_Golden`. Must read as a gift at 60 studs and as a gold square with a bow at icon size.
