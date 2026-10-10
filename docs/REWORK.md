# Rework spec (2026-10-09)

**Read this before touching anything on the `rework` branch.** This spec beats every older doc (design plan, HANDOFF,
loop-rework proposal). If something here is wrong, change this file first, then the code.

## Why
`main` grew to about 15,000 lines, 28 remotes and 20+ systems before the core round was fun. Several Claude sessions added
features in parallel with no shared spec, and the look was made from Roblox primitives and Studio-only drafts. The result
reads as "vibecoded". The rework rebuilds the core on a clean branch to one spec and one art kit, and only adds a system
back once the one below it is fun.

## Decisions (user, 2026-10-09)
1. **Scope:** rebuild the core on a clean branch (`rework`, from `main` 8a45e6c). Keep the solid parts, rebuild the loop,
   world, gifts and UI, and park everything else.
2. **Loop:** keep the Nullscape-style round, cut the extras until the round alone is fun.
3. **Art:** stylized void built from one Blender kit (see Art kit).
4. **Sessions:** one lead session owns `rework`; other accounts only do assigned task cards on their own branches.

## The game in 30 seconds
You spawn on a raised hub floating in a violet void. Walkways branch out in every direction and gifts sit along them.
**Sweep the plot** (run, jump, slide) and grab gifts. At the quota the **beacon on the hub opens and the plot starts to
collapse** from the edges in, while **golden gifts** appear on the far tips. Grab gold if you dare, then **reach the beacon
to bank**. You drop to the next plot: **Depth +1**, bigger and worth more. Spend Gifts on upgrades between rounds.
Later: Ignite (one prestige layer).

## Core loop spec (M1 to M2 numbers, tune in play-tests)
| Thing | Rule |
| --- | --- |
| Round start | Plot built, all gifts placed at once, 3-2-1 on the hub, then Gathering. |
| Gifts per plot | `20 + 4 x Depth`, cap 80. Placed along walkway centre lines, spaced 6 studs. |
| Quota | 80% of placed gifts. An arrow points at the nearest gift once you're past 60%. |
| Collapse | Starts at quota. Tiles fall from the far edges inward over 25 s; tiles shake 1.5 s before they drop. The hub never falls. |
| Golden gifts | 3 + Depth/5 (cap 8) appear on the outermost tiles at collapse. Worth Gold, held "at risk" until you bank. |
| Bank | Touch the beacon during collapse: bank gifts + at-risk Gold, Depth +1, next plot. |
| Fall | Gathering: quick respawn on the hub (1 s, no growing wait, no daze), keep everything. Collapse: the round ends with no Depth gain and at-risk Gold is lost. Respawn is never inside beacon range, and the beacon only counts a touch you walked into (play-test item 2: death banked for free). |
| Gift value | Each gift pays a whole number: `max(1, round(1.15^Depth x upgrades))`, never decimals. Big numbers are `BigNum`. |
| Upgrades (Gifts) | Gift Value (x1.25/level), Stride (+4% top speed/level, cap 15), Magnet (+0.5 stud reach/level, cap 10). Shop opens between rounds and from the hub. |
| Round length target | 45-90 s at every Depth. If a round runs longer, gift count is wrong, not the player. |

Fun checks for M1 (play it, don't argue it): (1) the first 10 s already feel good (movement plus the first pickups);
(2) the collapse is tense, not annoying; (3) you want "one more round".

## Keep, rebuild, park
**Keep as is** (tested, solid): `BigNum`, `Formatter`, `DataService` (trim fields), `ContactMath` (plus the pending-collect
confirm from branch `playable`), `MovementController` / `MovementMath` / `CharacterController` (movement feel was tuned),
`PoseController` / `PoseMath`, `TileGen` / `TilePieces` / `TilePlacement` / `TileGeometry` (layout, tuned over five rounds),
the test harness (`tests/run.luau`, Mock Roblox), `UIScaler`, `VFXController` / `VFXService` (pooled system; effects get
redone).

**Rebuild:** `RoundService` / `RoundLogic` / `PlotService` / `GiftService` (one simple round per the spec above),
`PlotBuilder` / `PropBuilder` (mesh kit instead of primitives), `EconomyService` / `EconomyMath` / `UpgradeMath` (three
upgrades), `UIController` / HUD / shop (one style), `EnvironmentService` (lighting, sky, void floor in code, not Studio drafts).

**Park** (removed from the build; history stays in git; each comes back only by a spec change): Party, Trials, Classes and
Abilities, Curses and Offers, Enemies (return at M5 with two types), Warden, Altars, Ascend / Rupture / Shards / Embers,
Daily, Events, Badges, Leaderboard, Sprites, Offline earnings, Passes, Golden Rush, gift variants, Momentum / combo.
Surge (pickups briefly raise top speed) stays: it is part of how movement feels, not a separate system.

## Art kit ("stylized void")
- **Palette:** void navy `#0B0E24`, violet haze `#5B3FD1`, walkway lilac `#B9A8F0`, ink `#1A1530`, accent gold `#FFC94A`,
  gift cyan `#5FE1FF`. Everything else derives from these.
- **Look:** chunky low-poly shapes with bevelled edges, pixel-camo texture (2-4 flat tones, nearest-neighbour), heavy
  bloom on accents only, fog that fades the walkways into the void. One hue per Depth band later, not now.
- **Kit (Blender, `assets/blender/kit.py`, exported FBX):** hub block, walkway straight / corner / T / cross / end cap,
  pillar, bounce pad, beacon (closed and open), gift, golden gift, debris chunk. Every piece on a 3-stud grid.
- **Pipeline:** Blender script → FBX → Open Cloud upload (`ROBLOX_API_KEY`) → asset IDs in `src/shared/AssetIds.luau` →
  builders clone the meshes. No Studio-only drafts, ever.
- **Done means:** Blender render, then in-game screenshot at the standard camera next to the reference, then user OK.

## Progress (2026-10-10)
- M0, M1, M2 built and checked: tests and lint green on the PC; Studio play-test of the round (place gifts, intro, pickups at
  speed 11/12 with the confirm window, quota, collapse with golden gifts, bank, Depth +1, fail on a collapse fall, shop).
  Waiting on the user's own play-test for the three fun checks.
- M3 started: `assets/blender/kit.py` (gift, golden gift, beacon, hub crest, debris), uploaded with `tools/art/upload.py`,
  mesh ids in `src/shared/AssetIds.luau`, assembled by `MeshKit` / `PropBuilder`. Palette switched to the stylized void.

## Milestones
| # | Goal | Done when |
| --- | --- | --- |
| M0 | Branch, spec, park list, vault | This file, vault updated, parked systems out of the build, tests green. |
| M1 | Grey-box round, playable | Spawn → sweep → collapse → bank → Depth+1 → save/load works; the three fun checks pass in a user play-test. |
| M2 | Economy and shop | Three upgrades, between-round shop, numbers tuned so Depth 1-15 takes about 20 min. |
| M3 | Art kit v1 | Kit meshes in game, lighting and sky in code, the user signs off a screenshot set. |
| M4 | Juice | Pickup, collapse, bank VFX; sounds; landing and slide animations; camera shake. |
| M5 | Content back | Ignite, then two enemies, then whatever the user picks from the park list. |

## Rules for this branch
- Lead session only on `rework`. Assist sessions get a task card (below) and their own branch off `rework`.
- Every change: pure logic in `src/shared` with a test, then the service, then a Studio play-test with the console clean.
- No new system, remote or currency without a spec change here first.
- Rojo: the Studio plugin asks to **Accept** the first sync; confirm the Studio source changed before trusting a play-test.

## Task card template (how to prompt an assist session)
```
Read Obsidian note "Nullscape Incremental", then docs/REWORK.md.
Branch: rework-<task> off origin/rework, in its own worktree. Do not touch other folders.
Task: <one sentence>
Spec: <the rows of REWORK.md this implements, or the exact numbers>
Out of scope: <what not to touch>
Done when: <test names green + what the screenshot must show>
At the end: commit, push, one line in the vault Session Log.
```
