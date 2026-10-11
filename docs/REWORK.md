# Game spec, v2: parkour roguelite (2026-10-10)

**Read this before touching anything.** This spec beats every older doc (design plan, HANDOFF, the v1 "void plot" round
on this branch). If something here is wrong, change this file first, then the code. Working title: **Lastlight**
(not final; check Roblox and trademarks before use).

## Why v2
The v1 rework rebuilt the Nullscape-style round cleanly, but it was still "collect in a void, bank at a beacon": too close
to Nullscape to be safe, and its early game has the same problem players complain about there (slow, samey, a grind before
anything changes). v2 keeps the code we built (movement, poses, camera, collection, economy, data, UI kit, VFX system) and
changes what the game is: a **parkour roguelite** where how well you move is what earns, and an incremental layer that makes
the numbers and the world grow between runs.

Decisions (user, 2026-10-10): all moves from the start, classes change the rules (not the moves), roguelite runs with an
intermission every few districts, enemies and curses, skydive between districts, short playable intro with a narrator,
monetization with no popups, multiplayer layered in. Nothing copied from Nullscape: no names, art, sounds, UI or story.

## The premise (lore, delivered in small pieces, never in the way)
Every night **the Hush**, a silent static, erases the city from the top down: districts crumble block by block into the
void. You are a **Runner** in the last guild that refuses to leave. Runners race across rooftops before they fall,
grabbing **Sparks** (light and memories left in the city). Sparks power the guild's **Haven**, the one place the Hush
cannot touch. Each run dives deeper toward the city's core, where Sparks burn brighter and the Hush is stronger.
- Sparks sometimes carry a **memory fragment**: a two-line story card about who lived there, collected in a journal.
- The guild **handler** speaks in subtitles: in the intro, the first time each move is needed, and on firsts only.

## The run (5 to 8 minutes)
1. **Dive in:** jump off the Haven's edge and skydive into district 1. Land with a timed roll to keep your speed.
2. **District (45 to 90 s):** a generated rooftop block: walls, ledges, gaps, pipes, rails, drops. Sparks lie along
   routes; the best routes need the moves. Collect, build flow, then the Hush starts erasing the district from its far
   edge in, and you **dive off the open edge** into the next district below (that dive is the transition: no loading).
3. **Boon pick:** during each dive, choose 1 of 3 boons (see Boons). No menu that stops play.
4. **Intermission every 3 districts:** a safehouse rooftop, about 30 s, walk-up stands, no freeze: a **shop** (3 offers
   for run Sparks), a **Hush bargain** (optional curse for a payout multiplier), an **elite gate** (optional harder next
   district for a rare boon). Then dive on.
5. **End:** falling into the void or being caught by the collapse ends the run; finishing the last district clears it.
   Either way the haul pays out to the Haven. Clear deeper districts to reach new **depth tiers** (the heat levels).

## Flow (the core multiplier)
Every move adds to a **flow meter**: wall run, vault, mantle, slide, landing roll, air time, chaining moves without
stopping. Sparks are worth `base x flow multiplier`. Flow drains when you stop, hit the ground hard without rolling,
get spotted by an Eraser or fall. A skilled run must be worth about 10x a sloppy one at the same depth. Upgrades raise
the base; skill raises the multiplier.

## Signature feel (user, 2026-10-10: each system must be uniquely good, not generic)
- **Movement, momentum is the currency:** speed builds in tiers as you chain moves (run, sprint, flow) and is kept
  through vaults, wall runs, rolls and slide-jumps; every move is an exit into the next (wall kick into slide, slide jump
  into long jump); tight air control, forgiving edge assist; nothing stops you dead except a failed landing.
- **Camera, it shows you the move:** pulls back and widens with speed, drops low and close in slides, swings to the side
  in wall runs so you see the wall and the gap, frames the skydive from above; flow state adds a soft speed blur and tint.
- **Lighting, the Hush drains the colour:** late dusk, a low warm key against cool violet shadows; erased areas lose
  colour, so the only warm light is Sparks, lamps and the player (with a rim light). Warm = safe, grey = erased.
- **Animation, athletic and punchy:** our own keyframed clips (never catalog animations): low forward freerunner
  silhouette, strong anticipation and follow-through, moves hit key poses held on twos (anime style), locomotion smooth.
  Pipeline: clips are authored as data, previewed on a dummy in Studio, approved by the user, uploaded as Animation assets.

Reference (user's movement clip, 2026-10-10; ideas only, nothing copied): skydive with the camera above and behind,
spread pose with a slow roll, white speed streaks and burst rings; crouched hero landing into a run; low forward-lean
run with a dark smoky afterimage at speed; running straight up tall walls then a ledge pull-up; one-hand side vault;
wall runs on curved pillars with the camera hugging close; spinning flip off a wall.

## Moves (all unlocked from the first second)
Run (momentum, lean), jump, slide, **wall climb** (run straight up a tall wall for a moment, then pull up or kick
off), **wall flip** (jump off a wall with a spin), **wall run** (along a wall at speed, slowly sinking, jump off it), **vault** (hop a
waist-high obstacle without losing speed), **mantle** (grab a ledge at chest height and pull up), **drop-roll** (press
slide just before landing: no speed loss, flow bonus; a hard landing without it stumbles), **skydive** (long falls: steer,
then land with the roll). Movement is client-predicted and server-checked as today (`MovementController`, `ContactMath`).

## Boons (run upgrades) without the build going wacky
One **slot per move**: Wall run, Vault, Roll, Slide, Collect, and one Wildcard. A boon for a move fills that slot; a second
one for the same move replaces it or levels it. At most 6 boons are active, each changes a move the player already knows
(e.g. "wall runs leave a trail that collects Sparks", "rolls refund 20% speed"). Rarities: common, rare (elite gates),
legendary (deep districts). No boons on boons, no random screen effects.

## Enemies and curses
- **Erasers** (the Hush's agents), always outrun or outmoved, never fought: searchlight drones (spotted = flow drains),
  a chaser that follows your route, crumble zones that fall early. Introduced one per depth tier.
- **Hush bargains** (curses) are opt-in at intermissions, max 3 per run, each changes one rule ("no rolls", "Sparks fade
  after 10 s", "the collapse is faster") for a payout multiplier.

## Classes (rules, not moves)
Runner (slide chains never lose speed), Climber (longer wall runs, mantles pay double), Acrobat (air time multiplies
flow), Courier (carries a parcel worth a lot if delivered to the dive edge, but slower). Unlocked in the Haven.

## The Haven (meta and incremental layer)
- Run payouts (Sparks) buy permanent upgrades: base Spark value, starting flow, boon rerolls, class unlocks, new boons
  in the pool, shop discounts. Costs and payouts grow exponentially (`BigNum`), like an incremental, but never gate moves.
- **The Haven is the progress bar:** a tower in the lobby that visibly grows floors and lights up as you upgrade.
- **Depth tiers:** reaching a tier once lets you start runs there, so veterans never replay the easy part. Each tier adds
  one new hazard or Eraser and one new district piece.
- **Prestige (later):** "relight the beacon" resets Haven upgrades for a permanent boost and a deeper city.

## Early game (fix the "boring and slow" problem)
All moves at once; district 1 is 45 s and dense; first boon after district 1; first intermission after district 3; the
first Haven purchase is affordable after one run; something new every minute in the first ten.

## Intro and tutorial
- **First play:** solo, straight into the cold open and the tutorial district; no lobby, no menus. The Haven lobby opens
  after the tutorial run.
- **Class select while loading:** an agent-select style screen (class cards with a portrait pose, the rule each class
  bends, a locked/unlocked state) fills the loading time before every run; the first run is locked to Runner.
- **Cold open (10 to 15 s, skippable, once):** camera over the city as a district crumbles; three handler lines; the
  camera lands on you at a rooftop edge; you jump.
- **The first dive is the tutorial:** "Roll when you land." District 1 is built to teach in order: open run, wall, gap,
  slide, collapse, dive out, each with one handler line when it is needed. Returning players spawn in the Haven.
- Voice: subtitles first; a real voice only from our own recording or a licensed one.

## Multiplayer (in order)
1. **Shared Haven:** everyone in the server spawns there; see each other's cosmetics and towers.
2. **Night Run (async):** one seeded run per day for everyone, ghosts of other players' best runs, a daily leaderboard.
3. **Party runs (co-op, up to 4):** same districts and collapse, shared Spark payout, per-player flow; passing near a
   teammate mid-move tags both for a flow bonus; a fallen player dives back in after a few seconds (out until the next
   district if they fall in the final collapse); districts scale with party size.
4. **Race mode (later):** first to dive out wins.

## Monetization (no popups, ever)
Nothing interrupts a run; purchase prompts appear only when the player taps something in the Haven shop. Sell
cosmetics (trails, roll and landing effects, skydive styles, class outfits, flow meter skins), a season pass with a free
and a paid cosmetic track, and a few one-time passes (extra boon reroll per run, early class unlock, loadout slots,
private servers). No paid random boxes, no sale popups, no raw multipliers for money. Roblox Premium payouts reward
retention.

## Keep, replace, park
**Keep:** `BigNum`, `Formatter`, `DataService`, `ContactMath` (collection confirm window), `MovementController` /
`MovementMath` / `CharacterController` (extended with the new moves), `PoseController` / `PoseMath`, `CameraController` /
`CameraMath`, `EconomyService` / `EconomyMath`, `VFXController` / `VFXService`, `SoundController`, HUD and UI kit, the
skybox and lighting (the violet void and cloud sea are the Hush), the art pipeline (`assets/blender`, `MeshKit`, `AssetIds`),
`tools/studio-sync`, the test harness.
**Replace:** `TileGen` and friends become a **district generator** (rooftop blocks with walls, ledges, gaps); `RoundService`
becomes a **run service** (districts, dives, intermissions); gifts become Sparks; the beacon becomes the dive edge.
**Park:** Ignite, golden gifts (may return as rare Sparks), the v1 three-upgrade shop (folds into the Haven).

## Milestones
| # | Goal | Done when |
| --- | --- | --- |
| P1 | Moves feel great | A grey-box test district with walls, ledges, gaps and drops; wall run, vault, mantle, drop-roll and skydive in movement and poses, with tests; the user plays it and says it feels good. |
| P2 | One district loop | District generator v1, Sparks, flow meter, the collapse and the dive edge, a solo run of 3 districts with boon picks. |
| P3 | The run | Intermission, 6 boon slots with a first pool, two Erasers, run end and payout, save/load. |
| P4 | The Haven | Lobby tower, permanent upgrades, depth tiers, classes (2 first). |
| P5 | First impression | Cold open, solo tutorial district on first play, handler lines, memory fragments, class select screen while loading. |
| P6 | Together | Shared Haven, party runs; then Night Run and ghosts. |
| P7 | Art and juice pass | Rooftop kit in Blender, VFX and sound per the style guide; cosmetics shop and season pass. |

## Rules for this branch
- Lead session only on `rework`. Assist sessions get a card in `docs/TASKS.md` and their own branch off `rework`.
- Every change: pure logic in `src/shared` with a test, then the service or controller, then a Studio play-test with
  the console clean. Sync with Rojo (click Accept) or `tools/studio-sync` when the Rojo panel will not connect.
- No new system, remote or currency without a spec change here first.

## Task card template (how to prompt an assist session)
```
Read docs/START_HERE.md, then docs/REWORK.md.
Branch: rework-<task> off origin/rework, in its own worktree. Do not touch other folders.
Task: <one sentence>
Spec: <the rows of REWORK.md this implements, or the exact numbers>
Out of scope: <what not to touch>
Done when: <test names green + what the screenshot must show>
At the end: commit, push, one line in the vault Session Log.
```
