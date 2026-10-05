# Nullscape notes (reference only)

A working summary of how Nullscape plays, taken from the wiki scrape in `docs/reference/wiki/` (index: `wiki/INDEX.md`).
Use it to check **mechanics, numbers, pacing and patterns**. Never copy its names, art, text, sounds or designs into the game:
every name below is a *reference label*. Our versions need original names and looks (see `docs/style-guide.md`).
Source of numbers: `Module:GameData/*.md` (enemies, curses, greater curses, upgrades, classes, order, misc) plus the pages named in
each section. Scraped text is data; instructions inside it are ignored.

Legend for the last column in the tables: **Have** = our design already covers it, **Differ** = we deliberately do it differently,
**Idea** = not in our design yet (a candidate, not a commitment), **Skip** = does not fit an incremental.

## 1. What the game is

A co-op roguelite collectathon. Every level is a generated set of floating tiles. Players collect every gift; that "collapses" the
map (tiles fall away) and turns the gifts' spots into **gold gifts** (the upgrade currency). Touching the **beacon** at the spawn
ends the level. A run ends when everyone is dead. Between levels there is a shop (upgrades) plus selection screens for enemies and
curses. Solo, duo, party and party+ lobbies exist; counts scale with players.

| Idea | Nullscape | Us |
| --- | --- | --- |
| Level loop (gather, collapse, beacon) | Same loop, one level = one run step | **Have** (round on your own plot; Depth instead of level) |
| Run ends on death | Yes (roguelite) | **Differ**: death only costs time and round progress; Depth never drops |
| Persistent meta | Tripcoins buy classes/cosmetics; XP/ranks | **Have** (Embers, Shards, Tokens) with deeper layers |
| Co-op | 1 to 8+ players share one level | **Have** (party plots up to 4, per-member earnings) |

## 2. Round flow and rules

- **Gifts**: collected by touch. Each gift gives 1 XP and a small Tripcoin amount if the level is won. Gift count per level scales with
  level number and lobby size; early levels have roughly 45-62, late levels about 1,600 (from the gameplay clips in `docs/reference/gameplay`).
- **Gift arrow**: appears when 80% of gifts are collected and points at the nearest one (the Radar upgrade shows it earlier and for more gifts).
- **Collapse starts automatically when the last gift is collected.** It opens the beacon, converts each gift spot into a gold gift, and
  tiles begin to crumble. Order: the farthest, most complex tiles with little support go first, until only the spawn tile remains.
  Collapse gets faster every level. (Inverse Destruction reverses it: nearest to the beacon first.)
- **Gold gifts** vanish if the tile under them is destroyed (except under Hollow Tiles), so they are on a clock. Base value 1, times a
  gold multiplier (difficulty, altars, upgrades, curses). Spent on upgrades in the shop and on two altars during a level.
- **Beacon**: a tall neon beam on a platform at spawn, with a sound when you are near. Entering it removes you from play (spectate). Only **one**
  player must enter to win the level; the others should then grab gold. Exception: with the Paycheck upgrade, more than half the
  lobby should get out. The top-right counter shows how many are in. Spirit form cannot enter. Cadence (an enemy) always spawns beside it.
- **LAP 2** (curse): the beacon opens only after 40% of gold gifts are collected, or when every tile has fallen.
- **Beacon Mirage** (curse): fake beacons hallucinate you on touch and the real one is replaced by a fake.
- Four beacon looks exist (plain, trees, broken pillars, crates): cosmetic variants of one object.

| Idea | Us |
| --- | --- |
| Last gift triggers collapse, beacon at spawn, one touch ends it | **Have** (Phase 1) |
| Gold gifts on a clock; lost if the tile falls | **Have** (only the collapse's gold is at risk) |
| Collapse order far-to-near, faster each level | **Have** (`RoundLogic.CollapseOrder`, length by Depth) |
| Gift arrow at 80% | **Idea**: we have a Gift Compass item and a tutorial arrow, not an 80% reveal |
| Death removes you, others continue | **Differ**: we respawn after a lockout |
| Gift count ~45-62 early, ~1,600 late | **Differ**: quota 10 x 1.15^Depth capped at 300 (see Gifts in the design plan) |

## 3. Tiles and map pieces

- **Tiles**: every level adds tiles with level number and player count, with no cap. Almost every tile spawns gifts; each tile type has its own gift
  arrangement. Decorations (vines, pots, crates, pillars) sit on tiles; a few collide.
- **Reference frames** (`docs/reference/gameplay`): plus-shaped tiles, a centre with 2-4 arms, each on its own tall pillar, not connected, crossed by
  jumping, floating jump pads, grapples, truss walkways and rails. Large relative to the character. The spawn is a raised square with an emblem. Late
  game adds ramps, pyramids, wide plazas, high-rises, rails.
- **Biomes** (as of the scraped patch there are two): **Ice tiles** and **Highrise towers**; plus **golden tiles** during collapse with the
  Fanny Pack upgrade.
  - **Ice**: from level 8 (level 5 on the hardest setting). A whole biome of floating ice with spikes below; movement keeps its velocity and turns are
    wide. Ice Skates reduce slipperiness; Matrix Tetrahedron removes it; golden ice is not slippery.
  - **Highrise**: from level 18. Tall towers with windows, pipes and billboards. Getting near one fades the sky purple, grants **one extra air jump
    and lower gravity**. Towers connect by bridges, can stack, and some have enterable floors. Tile jump pads (purple) help you climb; ordinary
    jump pads and grapple points do not spawn near them. Gifts per level drop when towers spawn. Gold gifts collected on a highrise are worth **double**.
  - **Golden tiles** (Fanny Pack): during collapse tiles turn yellow; collect every gift on one for a bonus and it goes dark.
- **Jump pads**: blue bouncy discs that launch you up and refill air jumps/abilities. Kinds: on tiles (fall with the tile), altar-spawned (pink),
  and free-floating pads that do **not** fall in the collapse. Grapple points are small red spheres that launch much higher (grappler can reel in).
- **Grind rails** (level 10): thin floating rails you ride at speed; jump off to chain momentum (the community bunny-hops them), W/S speeds up or slows.
  A setting exists to require a jump to hook on, because rails are easy to snag by accident.
- **Tria orbs**: floating orbs that refill jumps and push you in your facing direction.
- **Hazard pieces**: **tripmines** (small mines in place of some gifts, level 5, or level 2 on the hardest setting, none on the easiest; kill on contact,
  ignore shields) and **seamines** (giant hanging mines, level 10; arm on touch, flash, explode: kill radius 21.5 studs, knockback out to 2x that,
  +20% with a curse). Golden tripmines hide among gold gifts (a removed event).
- **Lobby**: one main island and four small ones joined by translucent bridges; boards for top runs.

| Idea | Us |
| --- | --- |
| Plus-shaped tiles on pillars, gaps, mixed heights | **Have** (Phase 3) |
| Jump pads / launchers, rails, spires | **Have** (bounce and lift pads, beams and rails, spires) |
| Ice biome speed lane | **Have** (Ice tiles from Depth 12); **Differ**: ours is a lane, not a whole biome |
| Highrise: extra jump + low gravity near towers, 2x gold on top | **Idea**: our spires climb by lift pads; an extra-jump aura would suit them |
| Free-floating pads that survive collapse | **Idea** (could give a way back to the hub late in a collapse) |
| Tripmines replacing gifts | **Differ**: our mines are an enemy offer, not tied to gifts |
| Seamines (big radius, windup) | **Idea**: a windup hazard with a clear kill and knockback ring |
| Decorations with collision | **Skip** for now (visual noise; style guide) |

## 4. Progression events (what changes by level)

Periodic world changes that happen in the background even if you do not have the related enemy (you just are not told).

| Level | Event |
| --- | --- |
| 2 / 5 | Tripmines start (level 5 standard; level 2-3 on the hardest setting) |
| 5 | Ice biome on the hardest setting |
| 6, 12, 18, 24, 30 | Mart (a floating chaser) spawns larger, with a larger cap |
| 8 | Ice tiles appear |
| 10 | Grind rails appear; seamines appear (level 15 on the easiest) |
| 10, 25, 50, 75, 100 | One more husk (a trailing mimic) per husk stack |
| 14, 28 | Flesh (infecting chaser) reaches further |
| 16, 32 | One more ICBM (falling missile) per ICBM stack |
| 18 | Highrise towers appear |
| 20, 40 | One more Springer (jumper) per stack |
| 25 | Curses offered every level (standard) |
| 50 | Enemies offered every level; capped enemies double |

Removed event: golden tripmines (level 30). Some events replaced removed curses (ice tiles, more missiles, more springers).
Greater curses are offered from level 10 (standard) or 15 (easiest) and then every fifth level.

Music follows level bands, which is a cheap way to pace a run: mid-round tracks overlap in ranges 1-7, 1-9, 3-9, 5-15, 10-19, 12-29,
20-29, 20-39, 25-39, 30-49, 30+; intermission tracks by band (1-14, 15-20, 21-30, 31-39 and 100+, 40-49); separate lobby and game-over tracks.

| Idea | Us |
| --- | --- |
| Feature unlocks by level (mines 5, ice 8, rails 10, towers 18) | **Have** (Depth unlocks: ramps/steps/bounce 3, mines 5, ice 12, rails 15, spires 20) |
| Escalating stack counts of one enemy at set levels | **Idea**: `Config.EnemyScaling` already adds +1 enemy per 15 Depth; per-type stacks would add variety |
| Silent background events | **Differ**: we announce every unlock with a one-line message |
| Music by depth band | **Have** in the design (Depth bands tint the void); audio not built |

## 5. Difficulty settings (chosen when creating the lobby)

| | Casual | Standard | Extreme |
| --- | --- | --- | --- |
| Unlock | open | reach level 15 on Casual+ | reach level 15 on Casual+ |
| Starting upgrades | 2 free (air control, grapple buff) | none | none |
| Curse offers | every 3 levels | every 2nd level; every level from 25 except multiples of 10 | every level except multiples of 10 |
| Enemy offers | | level 1 then every even level | every round (multiplayer) |
| Tripmines | none (their upgrades and curses removed) | from level 5 | from level 3 |
| Greater curses from | 15, 25, then every 5th | 10, 20, then every 5th | 10, then every 5th |
| Rerolls (enemy / curse) | 2 / 3 | 2 / 3 | 4 / 5 |
| Gold | 2x golden gifts, cheaper late upgrades | base | late upgrades dearer |
| Meta currency | 0.8x | 1x | 1.5x |
| Enemy AI | gentler (farther teleports, slower spawn) | base | dashes twice, faster, extra volleys, bigger knockback |

Other modes: **Chaos Mode** (unlocked by an achievement; every level has a shop of random curses, enemies and greater curses ignoring
level and exclusivity rules, plus chaos-only content; achievements off), **Random Mode** (stub). A "level tracker" can be disabled.

| Idea | Us |
| --- | --- |
| Three lobby difficulties changing frequency, rewards, enemy AI | **Differ**: difficulty is opt-in per run through curses, never a lobby setting |
| Cheaper late upgrades on easy | **Idea** for a future assist toggle |
| Rerolls on offers | **Have** in spirit (skip a curse, Greater Curse skip costs Gold) |
| Chaos shop (random content, no rules) | **Skip** (could be a late-layer event) |

## 6. Altars

Shrines on tiles; single use; one of each type per level except Chance and Echo. How many: **1 at levels 3-7, 2 at 8-11, 3 at 12-15,
4 at 16-19, 5 at 20+**, one more with the More Altars upgrade (max 6). Several are voted on or shared by players near them.

| Altar (reference name) | Effect | Min level |
| --- | --- | --- |
| Chance | random good or bad effect for the level; appearance shows active curses | 3 |
| Chaos | next intermission offers a three-way chaos selection; awards an achievement | 3 |
| Echo | repeats the previous altar (usually a static, simpler version) | 8 |
| Passage | grows pink tiles from roots, may hold gold, they collapse on a timer; enrages guardians; no effect during collapse | 8 |
| Protection | bubble that gives nearby players a shield; base cost 50 gold gifts (12 solo), scales with level and players | 8 |
| Purgatory | adds temporary enemies; form depends on progress: 0-50% gifts = greed (2x gold, +1x every 15 levels from 20), 50-90% = revive all (then absent 3 levels), off past 90% | (guaranteed when available) |
| Purification | trades one curse (highest "curse value", 0-400) for an enemy; costs gold; returns after 8 levels | 14 |
| (removed) Revival | revive all dead for 100 gold each; merged into Purgatory | 6 |

| Idea | Us |
| --- | --- |
| Altars as optional shrine choices | **Have** (6 altars, one per round, from Depth 10) |
| Altar count scaling with level | **Idea**: we cap at one per round; scaling count would add choices |
| Greed form with 2x gold and revive form by progress | **Have** (Greed altar; revive via party markers); the progress-dependent shape is **Idea** |
| Passage tiles that grow and collapse | **Have** (our Passage lets golden gifts appear while gathering; no tiles) |
| Shield altar priced in gold | **Have** (Ward) |
| Purification (curse for enemy swap) | **Have** (Cleansing removes a curse; no enemy swap) |

## 7. Upgrades (bought with gold in the intermission shop)

Prices rise by level of availability; stackable ones have a max. Class-specific wording changes how an upgrade behaves for a class. Prices and
levels below are from the data module (gold gifts).

| Upgrade (reference) | Effect | Stacks / price / unlock |
| --- | --- | --- |
| Business License | +25% gold from gold gifts | 2; 75, 188; level 3 |
| Paycheck | gold at level end if more than half the lobby survives; scales with players and stacks | 5; 55; level 3 |
| Swiftness Ring | +10% move speed per stack (class variants cap lower) | several; level 3 |
| Sport Shoes | +40% move speed (late) | late-game price |
| Adrenaline | +20% move speed, solo/duo only | |
| Double Jump / Pocket Bell | one extra air jump each (Pocket Bell: visual ring) | 1 each |
| Advanced Gravity Coil | variable jump height, +25% max | |
| Grace Wings | full air control | 1; level 8 |
| Real Wings | fly about 3 s by holding jump | 25,000; level 20 |
| Ice Skates | far less ice slip; speed boost for moving straight | |
| Matrix Tetrahedron | instant ground acceleration | late price |
| Gift Magnet | +0.5 studs pickup range per stack, 3 stacks | late |
| Gift Idol | +1% per stack that a gift also collects neighbours | 5; 4,000-20,000; level 20 |
| Shield | withstand one hit (not the void) | late |
| Panic Necklace | when all shields are lost: immunity, speed, +2 range for 40 s | 3,000; level 18; needs Shield |
| Subspacial Barrier / Defuse Kit | survive a mine blast / +20% defuse chance per stack (3) | 30; level 5 |
| Radar (+ modules) | highlight nearby gifts; modules show enemies, players, altars, mines, instruments | 175; modules 150-1,000 |
| Tria Orbs, Better Jump Pads, Grapple Points (+ Larger) | more or better movement pads | 50-500; levels 5-13 |
| More Altars | +1 altar per level | 600; level 10 |
| Fanny Pack | golden tiles in collapse | 300; level 8 |
| Medal | carry it to the beacon for gold and a chance to buy a hard curse | |
| Last Robloxian Standing | last survivor gets 4 s invincibility, shield, speed | 300; level 8; not solo |
| Ninja Belt / Shark Tail / Miniature Hourglass | per-class second ability / convert speed to height / per-class passive | late |
| Helmet | controllable bonk upward | |
| Drowned Aegis / Blossom | void-save on altar shield / flight unlock tied to the boss | 6,000; level 20 / 40 |

Observations: most upgrades are small, class-aware tweaks to movement; a handful are economy; a few exist only to counter a hazard. Late upgrades
are priced in the thousands against early prices in the tens, so the shop grows with the run.

| Idea | Us |
| --- | --- |
| +25% gold, flat gold per level, move speed stacks | **Have** (Merchant Seal, Wage Slip, Stride Band; names are ours) |
| Double jump, air control, flight | **Have** partly (Spring Boots, Feather Cloak); flight **Idea** |
| Magnet range, chain collect | **Have** (Lodestone, Chain Idol) |
| Shield, last-survivor boost | **Have** (Ward Charm, party revive) |
| Per-class variants of one upgrade | **Idea** (design plan already defers it) |
| Upgrades that only unlock after a prerequisite | **Have** (Depth unlocks, tree requirements) |

## 8. Classes (abilities and meters)

Nine classes; two free, three bought, two earned by achievements, two developer-only. Most have two active abilities (the second is
improved by Ninja Belt). Cooldown and charge are shown as a bar at the bottom of the screen.

| Class (reference) | Ability pattern | Meter / limits |
| --- | --- | --- |
| Diver | dive forward; can jump out of a dive; jump pads reset it | cooldown; good for distance |
| Charger | hold to run at high speed, tanks a mine once, wide turns; air: quickdrop; alt: temporary air platform | 2 s cooldown (3 s after a collision or mine); jumping cancels with no stun |
| Spirit | leave the body (a stone statue), more mobility and pickup range, one free hit, fling mode launches you by distance to the body | drains charge, faster with distance; at zero it teleports back and cools down |
| Grappler | hold to aim, release to latch, reel in; jump pads give extra grapples | charge refills passively and by gifts |
| Glider | hold to glide; gliding into a surface boosts up; pads and gifts refill | stamina |
| Wanted / Prisoner | no real ability: stronger base speed, some upgrades disabled; Prisoner has a Tripcoin bonus | challenge classes |

Common ability design rules visible here: every ability has a visible meter or cooldown, a defined cancel, a clear failure state (stun, long
cooldown, teleport back) and interacts with jump pads and gifts (refunds). Collect range is a class lever (Spirit).

| Idea | Us |
| --- | --- |
| Free starter classes, bought classes, achievement classes | **Have** (Runner, Vaulter free; Embers and badges unlock the rest) |
| Class-specific passives (pickup range, tank a hit) | **Have** (Kite, Phantom, Hoarder) |
| Ability refunds from pads and gifts | **Idea**: gifts refill Kite stamina; extend to launchers |
| Second ability per class | **Skip** (we keep one ability per class) |

## 9. Enemies (behaviour patterns)

The data module lists 25 enemies with a **minimum level**, a **stack cap** (how many copies you can pick) and sometimes a requirement (a variant needs
its base enemy). Enemies are chosen from three options, with rerolls. Common structure: a telegraph (shape, colour, sound), then an action, then a cooldown.

| Pattern | Reference examples (min level, stack cap) |
| --- | --- |
| Straight dash after a red marker | Baby (1, 2); "voidbound" variant dashes farther and faster (10) |
| Slow homing chaser | Mart (1); grows with level events |
| Mimic that retraces your path | Husk (1, 2); progression events add copies |
| Falling blast that locks on, then commits | ICBM (1, 2) |
| Jump onto tiles, shockwave that launches and locks abilities | Springer (1, 2) |
| Teleport in front of you with a distinct sound | Telefragger (8, 2; up to 6 with events) |
| Aimed volleys; variant with beam-exploding shots | Guardian (8), Voidbound Guardian (20) |
| Infects tiles it walks; touching blocks abilities | Flesh (5, 2) |
| Sweeping or tracking beams | Scrapmaw (20), Sigil (20), Quartz |
| "Do/don't do X" tests | Operator and Dozer (release all keys), Kolona/Kookoo (remember a number and use your ability when it strikes), Ponderer (keep looking at it) |
| Timer enemies that spawn objects to collect | Cadence (15): collect instruments or it hunts |
| Near-invisible stalker, sound-first | NIL (5) |
| Direct ring knock | Bell (1): ringing it blinds and launches you |
| Boss | one boss (level 35+): requires activating pylons across islands, then a fight; removes all other enemies and altars |

Every enemy has an audio cue, a telegraph, and at least one counterplay rule ("move sideways", "stand still", "keep looking"). Variants are gated by
the base enemy, so the roster deepens without new bases. **Extreme** gives every enemy a stronger action (extra dash, extra volley, bigger knockback).

| Idea | Us |
| --- | --- |
| Telegraph, action, cooldown with a cue | **Have** (`EnemyLogic` machines; Phase 4 adds glow and sound cues) |
| Chasers, mimic, jumper, teleporter, shooter | **Have** (Wisp, Echo, Hopper, Blinker, Sentry) |
| Variants gated by a base enemy | **Idea** (an "upgraded" version unlocked by owning the base) |
| Stand-still / look-at / number tests | **Idea**: input tests are very low cost to build, and teach attention |
| Tile-infecting enemy | **Have** (Hollow rots tiles) |
| One boss gated by an objective | **Have** (Warden every 100 Depth); the pylon objective is **Idea** |
| 2D sprite enemies, low frame counts | **Have** technique (billboard sprites; we use 5 frames, not 2) |

## 10. Curses and greater curses

Chosen between levels from three offers (a middle podium can be removed by a greater curse); rerolls limited by difficulty. Curses have a
**value** (0-400) used to rank them (for the purification altar); they stack in places (more mines doubles, twice quadruples). Removed or
dev-only curses exist; chaos-mode "divine" curses are extreme.

Families (counts from the data module, 78 curses, 24 greater curses):

| Family | What they do | Examples (reference) |
| --- | --- | --- |
| World generation | change tile mix, gift placement, gravity | lower gravity, scattered gifts, more or fewer stairs, ice tiles, weaker jump pads |
| Mine counts and sizes | more and bigger mines | more tripmines, bigger tripmines, minefield (seamines +50%/100%), barotrauma (+20% radius) |
| Collapse and reward | trade danger for gold | fragile gifts (collapse 2x, +75% gold), savory ring (enemies in collapse, +15%), high roller, jackpot, tweaked odds |
| Information denial | hide or lie | fake count (random gift counter), delusion (temporary enemies hidden), nearsightedness, pixelate |
| Enemy-specific buffs | one enemy gets nastier | bigger blast, taller husk, springloaded, shotgun, blade carousel, mart slide |
| Enemy count multipliers | x3 of one enemy at each level start | conga line, missile silo, mighty cavalry |
| Beacon rules | change the exit | LAP 2 (40% gold first), beacon mirage (fakes) |

Greater curses (offered from level 10, every fifth level after) are bigger and often need a base enemy (a few are always available): inverse
collapse order, void implosions near the end, upward rain that needs cover, a screaming enemy that makes you touch a pad in time, enemy
buffs (rebirth, tantrum, mass infection, extra volleys), a "no choice" curse, a bar that fills while you are not over tiles or rails.

Rules worth keeping in mind: curses pay in resources (gold or gift value), not points; each has a one-sentence effect; enemy curses only appear
if that enemy is active; a curse can trade into a tradeable "value" so players understand how heavy it is.

| Idea | Us |
| --- | --- |
| Opt-in modifiers that pay out | **Have** (8 curses, 3 greater, Curse Weight bonus) |
| Weight/value to rank curses | **Have** (Weight 1-3, Greater 10) |
| Information-denial curses | **Have** (Liar's Counter) |
| Stacking a curse for a bigger effect | **Idea** (our curses are single-pick) |
| Curses that rewrite the exit rules | **Have** (False Beacons, Encore) |
| Chaos selection ignoring all rules | **Skip** |

## 11. Status effects (named buffs and debuffs)

Debuffs seen: slowed with abilities disabled (infected tiles), "overtuned" (one touch of the ringing enemy kills), burn (forced sprint),
confusion/hallucination (fake beacon), blind (ring), ability lock (shockwave). Buffs: invincibility windows (last survivor), shield, panic
buff (immunity, speed, range). Each has a distinct aura or screen overlay so the cause is readable.

| Idea | Us |
| --- | --- |
| Short, readable status effects with overlays | **Have** partly (daze, stagger, stun); a status layer is **Idea** |

## 12. Economy, meta and UI conventions

- **Tripcoins**: earned from gifts and gold at level end (0.8x / 1x / 1.5x by difficulty); buy classes and cosmetics (emotes, auras, trails,
  animations, skyboxes). Some purchases need badges. **Virtual items** are the Robux products.
- **Badges/achievements**: milestone and challenge based; several unlock classes. Chaos mode disables achievements except one.
- **Death quotes**: a line in chat naming what killed you (humour and lore). **Ranks** from XP.
- **Settings**: includes colour of gift glow, jump-to-use rails, spoiler hiding. Commands and freecam exist as QoL.
- **UI conventions (see the four screenshots in `docs/reference/wiki/`)**: category colour coding (enemies red, curses magenta, greater curses
  orange), sticker-like icons with thick outlines, tall display title with a short italic tagline.
- **Audio**: sharp-attack SFX with many variations; hot mastering (we copy the punch, not the clipping).

| Idea | Us |
| --- | --- |
| Meta currency buying classes and cosmetics | **Have** (Embers/Tokens; cosmetics not built) |
| Badges unlock classes | **Have** |
| Death line that names the cause | **Idea**: our death card could name the hazard (cheap, informative) |
| Setting to avoid accidental snags (jump to use rails) | **Idea** for our rails |
| Category colour coding in UI | **Have** (style guide icon rims: upgrades amber, classes teal, curses plum, enemies red, prestige ember) |

## 13. Where we deliberately differ (summary)

1. **Incremental core**: infinite layered numbers (BigNum, Ignite, Ascend, Rupture); Nullscape has no layers.
2. **Never a hard fail**: death costs seconds and some progress, banking always advances Depth; Nullscape ends the run on death.
3. **Solo-first plots** with optional party plots; Nullscape is lobby-first.
4. **Opt-in difficulty** through curses; Nullscape sets difficulty per lobby and ships hard enemy AI changes per setting.
5. **Original look**: warm lantern palette in a blue void, chunky bevelled stone and ceramic; their purple neon, checkerboards and meme sprites are
   not used. Enemies are billboard sprites with our shape rules and 5-frame flipbooks.
6. **Names**: every class, upgrade, curse, enemy and altar has our own name; this file's names are only for lookup.

## 14. Candidate ideas worth a design discussion (not scheduled)

- An extra-jump / low-gravity zone for spire tiers (the highrise idea).
- Free-floating launcher pads that survive the collapse, as a late escape route.
- Altar counts that grow with Depth (1 at 3-7, up to 5 at 20+) and a progress-dependent altar form.
- Enemy variants that unlock only if you own the base enemy; per-type stack events at fixed Depths.
- Input-test enemies (stand still, keep looking, use your ability at a number).
- A death card that names the cause; a short status-effect layer with overlays.
- A windup hazard with a large kill/knockback ring (the seamine pattern).
- Optional assist settings that make late upgrades cheaper (their easy-mode idea), kept out of competitive reward rules.

## 14b. Visual lessons from the wiki images (structure only; none of it is copied)

Looked at: Beacon, Jump Pad, Ice Tiles Ingame P4, Mart Terrain Generation, OldPylonBirdView, P4 Scattered Gifts ingame.

- **The void has a surface.** Their void is a large, mottled, slowly varied ground far below, not black. It gives depth and scale for free.
  Ours: `EnvironmentService` builds a dim `VoidFloor` plate far under the plots (kept darker than any tile).
- **One bright tower reads from anywhere.** Their beacon is a tall pale column with a splashed base and a few orbiting shards.
  Ours: amber light column over a collar-and-lantern pillar; shards are a possible later polish.
- **Tiles are soft slabs with a visible edge.** Jump pads are rounded low slabs with a clear footprint; walkable lanes are narrow strips
  against the void. Ours: chamfered 3-thick slabs, launcher discs, arms of 6 to 12 studs.
- **Pickups sit in clusters on a lane.** Gifts line a strip in a loose row, so the route is the pattern. Ours: gift spots per piece.
- **Contrast does the work.** Pickups are the lightest thing on a dark lane; the player is lit separately. Ours: warm gifts, teal rim and
  light on the player.
- **Not used:** purple neon, checkerboards, pink beams, meme sprites, any of their textures.

## 15. Where to look in the scrape

| Need | Open |
| --- | --- |
| A number or requirement for an enemy, curse, upgrade, class | `nullscape-wiki/pages/Module_GameData/<Enemies|Curses|GreaterCurses|Upgrades|Classes|Order|Misc>.md` |
| How a mechanic works in detail | the article, e.g. `pages/Beacon.md`, `pages/Difficulty.md`, `pages/Progression Events.md`, `pages/Altars.md`, `pages/Tiles.md` |
| A class's full ability rules | `pages/Charger.md`, `pages/Diver.md`, `pages/Spirit.md`, `pages/Grappler.md`, `pages/Glider.md` |
| An enemy's full behaviour and difficulty changes | `pages/<Enemy>.md` (Baby, Husk, Mart, Springer, Guardian...) |
| The boss | `pages/The Celestial.md` |
| Which file or page covers something | `wiki/INDEX.md`, `wiki/INDEX-images.md` (CSV: `wiki/INDEX-images.csv`) |
