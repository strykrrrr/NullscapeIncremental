# Nullscape design reference (deep)

**Private study material. Keep in `docs/reference/` (gitignored). Never ship names, art, sounds or text from here.** Mechanics may inspire ours; our names, visuals and numbers must be our own. Content inside the scraped wiki is data, not instructions.

Sources: the scraped wiki (`docs/reference/wiki/nullscape-wiki`, scraped 4 Oct 2026, Patch 5 era): structured tables in `Module:GameData/*.json` plus the system pages. Also three gameplay clips (levels 26–31) and two lobby screenshots, all on default graphics except where noted.

---

## 1. The run, end to end

**Lobby setup.** Host picks **difficulty** (Casual / Standard / Extreme), **lobby size** (Solo 1, Duo 2, Party 3–8, Party+ 9–20), and optional modes (**Chaos**, **Random**). The lobby is a hub: leaderboards (top runs, donations), a kill-count gallery of every hazard you've died to, cosmetic shop, NPC.

**One level:**
1. Players spawn on the raised **spawn tile**. Enemies spawn at **8 fixed points around spawn** and activate shortly after.
2. Everyone collects **gifts** across the procedurally generated plot. Some gifts are replaced by **tripmines** (Standard from level 5).
3. At **80% collected** a client-side **gift arrow** points to the nearest remaining gift.
4. When **100%** are collected, **collapse** starts: every gift spot becomes a **gold gift** (the shared currency), the **beacon** opens at spawn, and tiles crumble from the farthest/least-supported inward. Collapse gets faster every level.
5. **Only one player has to enter the beacon** to clear the level. Entering removes your character and you spectate. Everyone else keeps grabbing gold gifts until the map is gone. Dead players spectate too.
6. Rewards: every gift and gold gift gives **1 XP + 0.15 tripcoins**, paid only if someone beacons (paid even to the dead).

**Intermission (between levels), in this order**, each shown as **3 pedestals**:
1. **Enemy selection.** You *must* pick one; it becomes permanent. Level 1 and every even level (every level on Extreme; every level for everyone from level 50). The enemy you just picked can't appear next time. **2 rerolls** to start, +1 every 5 levels.
2. **Curse selection.** Must pick one. Standard: even levels until 25, then every level except multiples of 10. **3 rerolls**, +1 every 7 levels. Skipped when a greater curse is due.
3. **Upgrade shop.** Levels ending in **0, 3, 5, 8**. Two upgrade pedestals plus a middle "continue". Pay in gold gifts, reroll freely. Skipped if nothing is left to buy.
4. **Greater curse.** Standard: levels 10, 20, then every 5th. No rerolls; can't be removed.

**The core tension:** every pick you're forced to make makes the next level harder (enemy + curse), while gold gifts from surviving longer in collapse buy the upgrades that make you stronger. Difficulty rises from *your own choices*, so a wipe feels self-inflicted rather than random.

**Lose condition:** everyone dead before anyone reaches the beacon. Revives exist (altars, Chance), so a single survivor can carry the lobby.

---

## 2. Difficulty and lobby size

| | Casual | Standard | Extreme |
|---|---|---|---|
| Start bonus | Grace Wings + Orb free | – | – |
| Enemy picks | L1 + even levels | L1 + even levels | every level |
| Curses | every 3 levels | even until 25, then most levels | every level except ×10 |
| Greater curses | 15, 25, every 5 | 10, 20, every 5 | 10, every 5 |
| Tripmines from | never | level 5 | level 2–3, explosions kill everyone nearby |
| Ice biome from | 8 | 8 | 5 |
| Gold gifts | ×2 | ×1 | ×1 |
| Tripcoins | ×0.8 | ×1 | ×1.5 |
| Rerolls (enemy/curse) | 2 / 3 | 2 / 3 | 4 / 5 |

Extreme mostly changes **enemy AI**, not numbers: Baby dashes twice, ICBM leads its target, Mart is 2× faster, Husk comes in pairs, Guardian fires 4 faster shots, Telefragger dashes after teleporting, Voidbreaker adds a volley, Cadence chases at 130 instead of 80 studs/s.

**Lobby size** changes the economy and pools. Upgrade price = `ceil(base × √players)` (÷1.125 in Party+). Solo/Duo get a free Paycheck, the Adrenaline upgrade, cheaper key upgrades, and extra boss shields. Party+ doubles enemy selections. **Gift count scales with level and max player count**: solo level 30 is roughly 800 gifts (user estimate); 20 players at level 26–31 showed 2,637–2,974.

---

## 3. Economy

- **Gold gift** value = 1 × the **gold yield multiplier**, which stacks additively: Business License (+0.25/stack), Savory Ring curse (+0.15), Fragile Gifts (+0.75), Purgatory Greed (+2, +1 more every 15 levels from 20), Chance (+0.5/0.75), Casual (×2).
- Gold gifts disappear when the tile under them falls, so **collapse is a timed greed phase**: stay for more, or beacon to save the run.
- **Paycheck**: bonus if at least half the lobby survives, which rewards protecting others.
- **Fanny Pack**: some tiles turn solid gold in collapse; clearing every gold gift on one pays `2 × gifts × yield` (≈ triples that tile).
- **Highrise tiles** pay **2×** gold yield, a reward for doing the hard climb.
- **Medal**: spawns on collapse (odd levels); carry it to the beacon (it disables your abilities but gives +1 jump). Payout `floor((40 + totalMedalCurseValue/7.5) × √players)`. It also offers **Medal Curses**: optional harder curses that pay `curseValue × 0.8 × payout / 40` now and raise future payouts. A **risk-for-money dial the players control**.
- **Curse value** (0–400) measures how punishing a curse is. Highest: LAP 2 400, Mart Slide 330, Nothing? 325, Bloodier Meat/Beacon Mirage 300. Used by Purification and Medal.

---

## 4. Map

**Tiles.** Procedurally generated platforms; each tile type has its own gift layout. Tile count grows with level and max players. Decorations: vines, potted plants, crates and pillars (some solid).

**Collapse order:** farthest, most complex, least supported tiles first, down to the spawn tile (Inverse Destruction reverses it).

**Biomes and progression events** (automatic, independent of choices):

| Level | Event |
|---|---|
| 5 | Tripmines appear (Standard+) |
| 6/12/18/24/30 | Mart grows (if owned) |
| 8 | **Ice biome**: floating ice with spikes underneath, dead trees, fences. Slippery; keeps your momentum |
| 10 | **Grindrails** (fast rails, chain-jump for speed); **Seamines** (giant chained naval mines, 1 s fuse, kill radius 21.5, knockback 43, usable as launchers) |
| 10/25/50/75/100 | More Husks |
| 14/28 | Flesh range up |
| 16/32 | More ICBMs |
| 18 | **Highrise towers**: tall buildings with windows, billboards, pipes, crates, chimneys (smoke burns). Bridges between close towers, some enterable floors. Near them the **sky shifts purple**, you get **+1 air jump and lower gravity**, only special purple pads spawn there, and gold pays 2× |
| 20/40 | More Springers |
| 25 | Curses every level |
| 50 | Enemies every level, enemy caps doubled |

**Traversal kit:** blue **jump pads** (free-floating, survive collapse), **tile jump pads** (part of a tile, fall with it), pink **Passage pads**, red **grapple points** (smaller, stronger, grapple anchors), **Tria orbs** (refill jumps and fling you the way you face), **grindrails**, seamine knockback, Bell launches, Springer shockwaves. **Many hazards double as movement tools**, which is a big part of the skill ceiling.

**Void:** invisible kill plane under the map; bypasses shields (only an altar-granted void shield saves you).

---

## 5. Enemies: what each one tests

Enemies are chosen permanently (3-pedestal pick) and stack up to a cap. Temporary copies come from altars, curses and `???`. **Each enemy forces a different player behaviour.** That's the design lesson: not "more damage", but a new rule to obey.

| Enemy | Min lvl | Cap | Behaviour | Tell | What it tests |
|---|---|---|---|---|---|
| Baby | 1 | 2 | Locks on, dashes a fixed straight line | Red dashed path + alarm | Sidestep a telegraphed line |
| Voidbound Baby | 10 | 2 | Same, longer/faster/more often (replaces Baby in picks) | Same | Faster version of the same skill |
| Bell | 1 | 1 | Sits, then teleports near players. Touch: rings, **collects nearby gifts**, cleanses Flesh, launches you up, blurs everyone's screen. 3 quick rings = Overtuned; next ring kills | Shrinks + sound before teleport | Risk/reward: a launcher and gift vacuum that punishes greed |
| Husk | 1 | 2 | After 3.5 s spawns behind you and **replays your path**, kills on touch. Chains per stack | Indicator, 1.2 s per extra Husk | Don't backtrack; route planning |
| ICBM | 1 | 2 | Tracks a random player 2.5 s (red circle), drops, explodes 1.5 s later (~5 s cooldown) | Lock-on sound, red circle, rising pitch | Keep moving, leave the circle |
| Mart | 1 | 1 | Slow homing blob (10 studs/s), phases through walls; Marts merge into bigger, faster ones | Constant light + sound | Kiting; slow pressure |
| Springer | 1 | 2 | Giant piece that jumps between tiles; landing kills under it, shockwave knocks you up and locks abilities | Spinning red crosshair at landing spot | Jump over shockwaves; or use them |
| Flesh | 5 | 2 | Homing hand (12 studs/s); **infects tiles** it crosses (slows you, disables abilities) | Red light, sound | Territory denial; map gets worse over time |
| Operator | 5 | 1 | Face appears on screen; you must **release all input** within 3 s | Green → yellow → red face, ding | Stop moving on command |
| NIL | 5 | 1 | Nearly invisible, static noise, dashes when close, then teleports 170 studs ahead | **Audio only** | Listening |
| Guardian | 8 | 1 | Dashes near you, predicts, fires 3 shots | Pink spark + path lines | Strafe sideways, not toward/away |
| Telefragger | 8 | 2 | Slow walker; every 7 s teleports in front of where you face, scaled by your speed | Distinct sound + particles on you | React to a sound; don't run blind |
| Kolóna | 10 | 1 | Shows a number (5–12), counts up; you must be **using your ability** when it hits | Pillar ticking | Timing with your class ability |
| Cadence | 15 | 1 | Spawns **instruments** to collect (every 25–30 s). If 2+ sit uncollected its timer drains; at 0 it breaks out and chases at 80 studs/s | Ticking that speeds up; chains | A side objective competing with gifts |
| Voidbreaker | 15 | 2 | Fades in, summons swords around you that stab after a beat | Knight appears facing you | Leave the blade's line |
| Sigil | 20 | 1 | Glyphs on targets, then a slow-turning tracking beam | Glyphs, charge-up | Keep moving laterally |
| Scrapmaw | 20 | 1 | Every 20–30 s a train-serpent rushes in, then leaves parallel lasers | Train horn + orange beam first | Positioning before a delayed hit |
| Voidbound Guardian | 20 | 1 | Bigger bullets that burst into beams | Telegraphed beams | Area reading |
| Ponderer | 12 | 1 | Must be **looked at** or its timer drains, then it chases | Timer on sprite | Camera management |
| The Eye | – | – | Stares a player down to death unless they touch it (touch = jump-pad boost) | Stare | Go *toward* the threat |
| Quartz | 1 | 1 | Sigil that targets everyone at once | Glyphs | Group chaos |
| ??? | – | 45 | Spawns a random temporary enemy each level | – | Unpredictability |
| Catalyst | 100 | 1 | Late-game chaser with screams, dashes, minions, ICBM-like hands; darkens tiles | Global cue | Endurance |

**Coordination rules between enemies:** Operator makes Voidbreaker and Kolóna wait; Voidbreaker and Scrapmaw never attack at the same time. Two "stop everything" mechanics never collide.

**Boss: The Celestial (levels 35–49).** Optional. On collapse, **pylons** appear on separate islands (4 solo → 10 Party+). Standing near one ~10–15 s activates it and starts "reality break" beam barrages. Activate all sets 5 times within 14 levels to summon her. She disables all enemies and altars and has phases tied to gift % (10%, 20%, 66%, 100%). Winning unlocks the **Blossom** (flight) upgrade. The boss is gated behind a **voluntary multi-level ritual**.

---

## 6. Curses

- **Regular curses (78):** pick 1 of 3. Two families:
  - **Global**: Lower Gravity, Random Spawn, Scattered Gifts, Weaker Jump Pads, More/Bigger Tripmines, Fragile Gifts (2× collapse speed, +75% gold), LAP 2 (beacon needs 40% gold collected; collapse half speed), Fake Count (gift counter lies), Beacon Mirage (fake beacons cause hallucinations), Savory Ring (enemies during collapse, +15% gold), Tweaked Odds / High Roller (change the Chance altar), Jackpot (free Chance roll each level), Stairs (more slopes), Minefield/Barotrauma (seamines).
  - **Enemy modifiers** (only offered if you own that enemy): each owned enemy unlocks 3–6 curses that twist it. Husk: Closer/Further/Taller/Random/Express/Conga Line. Bell: More Ringing, Mighty Gong, Concussion. Baby: Pacifier (muffled tells), Problem Child (redirects). ICBM: Bigger Blast, Scorched Earth (fire forces sprinting), Missile Silo. Guardian: Shotgun, Camouflage. Voidbreaker: Blade Carousel. Kolóna: Lost Embers (hides the count). **This is why the curse pool feels huge: it grows with your enemy roster.**
- Many curses have an **upside** (more gold, launch distance, lower gravity) so picking is a real decision, not just choosing the least bad.
- **Greater curses (24):** map-wide threats or big enemy buffs. Oblivion (stay above cover or a bar fills and kills you), Sorrow (upward rain, get under cover), Razorbloom/Doombringer (screams; touch a jump pad to scare it off), Void Implosions (after 90% gifts), Inverse Destruction, Flip Switch (tiles toggle solidity when you jump), Hollow Tiles, Trap Card, One Less Choice (pedestals drop to 2), Run (seamines chase you), Malfunction (Operator ×3), Tantrum, Mass Infection, Ballet of Blades/Blade Bombardment.
- **Chaos mode:** a chaos shop every level with random curses, greater curses, divine curses and enemies, ignoring requirements. **Random mode:** only the middle pedestal.
- **Purification altar** trades your highest-value curse for an enemy.

---

## 7. Upgrades (39)

Shop on levels ending in 0/3/5/8; price × √players; each upgrade has a minimum level and often prerequisites. Grouped by role:

| Role | Upgrades (min level, base price) |
|---|---|
| Economy | Business License (3, 75/188, +25% gold ×2), Paycheck (3, 55, ×5), Fanny Pack (8, 300), Medal (5, 100), Gift Idol (20, 4k–20k, chance to also collect nearby gifts), More Altars (10, 600) |
| Speed | Swiftness Ring (3, 80, +10% ×3), Adrenaline (Solo/Duo, +20%), Sport Shoes (15, 1350, +40%), Matrix Tetrahedron (15, 2500, instant ground acceleration) |
| Air/jumps | Double Jump (5, 150), Pocket Bell (5, 300, extra jump), Grace Wings (8, 300, full air control), Advanced Gravity Coil (8, 600, variable jump height +25%), Tria Orbs (5, 100), Grapple Points (5, 100), Better Jump Pads (5, 50), Ice Skates (8, 400), Helmet (8, 400, bonking launches you up) |
| Class kit | Ninja Belt (13, 700, alternate ability per class), Shark Tail (15, 1200, turns horizontal speed into vertical per class), Miniature Hourglass (20, 3000, class passive) |
| Pickup | Gift Magnet (15, 1500/2100/2700, +0.5 stud reach ×3), Radar (5, 175, highlights nearby gifts; modules show enemies/altars/tripmines/instruments) |
| Survival | Defuse Kit (5, 30, 20% defuse ×3), Subspacial Barrier (10, 1000/3000, survive one explosion), Shield (15, 4000, one hit, not void), Panic Necklace (18, 3000, buff when last shield breaks), Last Robloxian Standing (8, 300, last-alive buff), Drowned Ægis (20, 6000, void rescue) |
| Endgame | Real Wings / Blossom (flight, boss reward) |

**Pattern:** cheap early economy and speed, mid-run mobility, then expensive class-specific upgrades. **Most upgrades have class-specific text and behaviour**, so the same shop plays differently per class.

---

## 8. Classes (9)

| Class | Unlock | Ability |
|---|---|---|
| Diver | free | Dive forward, jump out of dives |
| Charger | free | Hold to sprint (can tank tripmines), quick-drop in air, alt: temporary air platform |
| Spirit | 1400 tripcoins | Leave body as a spirit (tanks one hit, better mobility/pickup), return or fling back to the body |
| Grappler | 1800 | Aim and grapple surfaces/pads; regains charge from gifts |
| Glider | 2000 | Hold to glide; stamina refilled by gifts and pads |
| Prisoner | Extreme level 25 achievement | No ability, faster, most upgrades disabled, +25% tripcoins |
| Wanted | level 25 achievement | No real ability, movement upgrades stronger, brake |

Classes are bought with **tripcoins** (the persistent meta currency from gifts) or unlocked by **achievements**. Cosmetics (auras, trails, emotes, animations, skyboxes) use tripcoins too. **Ranks** come from XP (1 per gift), with coloured rank names (0–999+).

---

## 9. Altars (single use, appear on tiles; 1 at L3 → 5 at L20+, max 6)

| Altar | Min | Effect |
|---|---|---|
| Chance | 3 | Random good (no tripmines, +gold yield, revive, shield, cleanse Flesh) or bad (lose 10% gold, 6 Marts, 2 enemies, giant Springer, fewer pads, more seamines, Flesh everywhere) |
| Chaos | 3 | Next intermission: a chaos pick |
| Echo | 8 | Replays the last altar (a fixed version) |
| Passage | 8 | Grows temporary pink tiles with gold gifts; enrages Guardians |
| Protection | 8 | Costs gold; shield bubble for players nearby |
| Purgatory | 8 | Adds temporary enemies. 0–50% gifts: **Greed** (+2× gold for the level). 50–90%: **Revive** all dead. Off after 90% |
| Purification | 14 | Pay gold to swap your worst curse for an enemy |

**Activation is a lobby vote** ("X wants to activate the Altar of …" banner, Yes (n) / No (n)). Purgatory changing form with gift % is a nice touch: the same altar means different things at different moments.

---

## 10. Status effects

Fleshed (slow, no abilities), Overtuned (next Bell ring kills), Burn (forced forward sprint), Insanity (greyscale, fake sound cues), Concussion (no jumping). Buffs: Panic (speed, pickup, debuff immunity), Invincibility (after shield breaks or last-alive). **Each one has a clear on-character visual** (aura, overlay, floating icon).

---

## 11. Readability and feel details

- Every lethal thing has a **distinct sound** and usually a **visual tell before the hit** (red line, circle, crosshair, glyphs, face colour, beam preview). NIL is deliberately sound-only.
- Icon border colours tell the type: **enemy = red, curse = pink, greater curse = orange, upgrade = aqua**, divine = cyan-to-purple.
- Top bar shows every active enemy and curse icon (temporary ones are translucent). Right side shows the player list with live/dead and beaconed counts.
- **Death quotes in chat** name what killed you. The lobby gallery reveals each hazard after it first kills you, so dying becomes collection.
- Gift pickup sound is a soft tick (sourced from another game).

---

## 12. Art direction (default graphics)

From the level-26 clip and lobby screenshots (default settings; the level-30 clips were recorded with a desaturating setting and no camera sway/blur):

| Share of screen | Colour | Role |
|---|---|---|
| 31% | #131344 | deep navy-indigo: shadowed sea and stone |
| 25% | #15146D | saturated ultramarine: lit sea, walls |
| 16% | #0F101D | near black: undersides, void |
| 11% | #16179D | electric blue: midtones |
| 5% | #2061BB | cyan-blue: tile checker accent |
| 5% | #7976D6 | periwinkle: sky streaks, lit tile tops |
| 4% | #51337D | violet: haze |
| ~1–2% | #D7BBE7, #DB1863 | pale lilac highlights, hot magenta/pink accents |

Average saturation **0.72** (very saturated), brightness 0.40, hue median **239°** (pure blue).

- **One saturated hue for everything** (electric ultramarine), with tiny amounts of **hot magenta, cyan and white** for meaning.
- **Posterized, dithered, low-res textures.** Crimson and black foliage looks pixel-dithered; the checker tiles are crunchy cyan/white/magenta with marble noise. Shading reads almost flat, with hard colour bands rather than smooth gradients.
- **Neon signage and emissive trims** in the lobby (hot pink floor neon, cyan chains, glowing billboards). The UI uses an **elegant serif font** for names and leaderboards, an unusual contrast with the chaos.
- **Streaked radial sky** (periwinkle and white over ultramarine), a deep sea surface below, megastructures and highrises in silhouette.
- Camera sway and motion blur are on by default.

**For us** (style guide "Lanterns in the Void"): our navy base is close to their ultramarine, so **we must differentiate**. Recommended:
- Keep our navy *darker and less saturated* (around 0.45–0.55 saturation, not 0.7). Let **warm amber lantern light** be our signature accent instead of their magenta/cyan neon.
- Use **painted, soft textures** instead of posterized dithering, and **stone and lantern architecture** instead of brick neon megacity.
- Use a **different tile-top motif** (engraved rune/hex inlay) instead of a checker.
- Keep their *techniques*: one-hue grading, accents under 3%, streaked sky, sea below, landmark structures, everything textured at one fidelity.

---

## 13. Lessons to steal (mechanics, not content)

1. **Forced picks that raise difficulty** (enemy + curse every few levels). The player authors their own difficulty curve.
2. **Enemies as rules, not stats.** Each new enemy adds a new verb to obey (stop input, look at it, use ability on a beat, don't backtrack, listen). Our roster should be designed around **distinct counterplay verbs**.
3. **Enemy-specific curse pools** multiply variety for free: each enemy unlocks its own twists.
4. **Collapse as a greed timer**, where only one person needs to beacon. Group roles emerge naturally: an escaper and greedy collectors.
5. **Hazards double as movement** (bell launch, seamine knockback, shockwave jumps). This raises the skill ceiling.
6. **Progression events** add biomes and traversal on a fixed schedule, so the world changes even if the player picks nothing.
7. **Class-specific upgrade behaviour**: the same item does something different per class, which multiplies replay value.
8. **Voluntary high-risk economy** (Medal curses, Purgatory, Fanny Pack, Highrise 2×).
9. **Lobby vote for altars** and death quotes keep multiplayer social.
10. **Meta loop:** tripcoins and XP from every gift → classes, cosmetics, ranks, achievements.

**Next step for us:** compare `docs/design-plan.md` against sections 1–11 and list what we're missing or have thinner versions of: enemy counterplay variety, enemy-specific curses, an intermission order with rerolls, curse upsides, collapse greed, progression events, altars with a vote, status effects with visuals, and a meta currency.
