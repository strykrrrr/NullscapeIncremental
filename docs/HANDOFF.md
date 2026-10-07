# Handoff

**Updated:** 2026-10-06, on branch `gift-scale` (not merged; see "Branches" and "`gift-scale`" below). Before it: `main`, with `claude/cool-cray-uj7j9j` (tile layout rounds 1-5, touch responsiveness, the pose
fix) and `vfx-pass` (pooled VFX system, five effects, the gold beacon beam) merged in. See "Branches". Read `CLAUDE.md`, then `docs/ARCHITECTURE.md` and `docs/PLACE_MAP.md`, before opening code.

## Current state

A playable Roblox incremental game (fan game inspired by Nullscape). One solo plot per player: gather gifts, hit the quota,
the plot collapses, touch the beacon to bank, Depth goes up, repeat. Layers on top: Ignite / Ascend / Rupture prestige,
classes, items, curses and enemy offers, trials, party plots, offline earnings. Server-authoritative; all numbers are `BigNum`.

Checks are green: `tools/check.sh --all` (StyLua, Selene, size ratchet, 200 unit tests, 300 s integration run, 0 script errors).
The last Studio play-test (Rojo connected) showed the round flow, the new HUD, offers, the Hopper sprite and the collapse
working, with a clean console (the only message is the expected "DataStore unavailable" in Studio). After the module split
a play-test confirmed the plot builds, gifts spawn and every menu tab renders, with the same clean console.

## Branches

Status on 2026-10-06. Remote `origin` is the private GitHub repo `strykrrrr/NullscapeIncremental`.

| Branch | Where | Status |
| --- | --- | --- |
| `main` | main folder | Module split, plus `claude/cool-cray-uj7j9j` merged: tile layout rounds 1-5 (`ScreenshotRig`, `TilePieces`, `TilePlacement`), `ConfigFeel`, touch responsiveness, the pose fix; plus `vfx-pass` merged (`e55d79d`). |
| `claude/cool-cray-uj7j9j` | GitHub only | The cloud session's branch (rounds 1-4 from `tile-layout-polish` plus round 5, `ConfigFeel`, responsiveness, pose fix). Merged into `main`. |
| `tile-layout-polish` | - | Rounds 1-4; contained in `main` through the cloud branch. Its last commit (`f4d52e5`) only touched this file and is superseded. |
| `gift-scale` | GitHub | From `main` (`8a45e6c`), **not merged**. Gift count formula, data-only server gifts drawn by each client, the bottom-centre counter, camera feel. See "`gift-scale`" below. Needs a Studio play-test before merging. |
| `vfx-pass` | local only | Merged into `main` (`e55d79d`); worktree removed. Pooled VFX system (`VFXController`, templates, `PlayVFX`, budgets), five effects (gift and golden pickup, collapse start, tile crack and drop, bank) and the gold beacon beam. Textures are engine stand-ins (see `docs/VFX.md`). |
| `claude/kind-feynman-aegbqs`, `phase3-tiles`, `phase4-models`, `tooling` | - | Old phase branches, all merged into `main`; kept for history. |

**`gift-scale` (2026-10-06, cloud session, no Studio).**
- **Gift count** = base(Depth) + perExtraPlayer(Depth) x (players - 1) (`GiftMath.RoundCount`, `Config.GiftCount`): base
  50 + 26 per Depth after 1, per extra player 6 + 3.25 per Depth after 1, capped at 3,000. Solo / 4 / 8 players: Depth 1
  50 / 68 / 92, Depth 10 284 / 390 / 531, Depth 30 804 / 1,105 / 1,506, Depth 60 1,584 / 2,178 / 2,969 (parties are
  still capped at 4). Replaces the old quota (10 x 1.15^Depth, cap 300) and the party x1.6 per member.
- **Spawn model (your choice):** `StartShare` (60%) of the round's gifts plus Bigger Piles are placed when the round begins;
  the rest spawn on the Quick Spawn interval divided by count / `SpawnRefCount` (50), so big rounds keep their pace. The
  waiting cap (never more normal gifts than the round still needs) is unchanged.
- **Gifts are data on the server:** `GiftService` keeps id -> position, kind and value (no Instances) and keeps the
  counts; `GiftReplicator` sends adds / removals / resets to the plot's members once per frame over `StateSync` (`Gifts`,
  packed by `GiftWire`). On the client `GiftField` holds the copy in a `GiftGrid`; `GiftRenderer` draws the nearest 250
  within 150 studs of the camera from per-kind pools; `CollectController` asks `GiftField` what is in reach, so touch
  prediction (hide on touch, come back after `PredictTimeout`) works as before. `ArrowGuide`, the collapse's golden count
  and Sprites read the new data.
- **Gift look unchanged and replaceable:** `PropBuilder.Gift` moved as-is to `shared/GiftVisual.Build` (used by
  `GiftRenderer` and `ScreenshotRig`). The gift redesign branch should replace only that function and keep its contract
  (one body Part, decoration as anchored BaseParts under it).
- **Counter:** `GiftCounter`, a big collected / total at the bottom centre that eases toward the real count
  (`Config.GiftCounter`); Liar's Counter scrambles it like the quota bar.
- **Camera:** `CameraFeelController` + `CameraFeelMath`: idle wobble, sideways roll and a speed bob, speed blur (a
  `BlurEffect`; Roblox has no true motion blur) above 28 studs/s. `Config.CameraFeel`; new setting "Camera sway and blur"
  (`CameraMotion`, default on); everything is off under Reduce Effects.
- **Tests:** `tests/Gifts.spec.luau` (count table, start pile, wire, grid, camera feel); the integration run checks that
  the client's gifts match the server's all run, and a 3,000-gift phase (no server Instances, every gift reaches the
  client, refused and real pickups, step cost, draw cap). The mock's `task.defer` now defers like Roblox.
- **Not verified (no Studio here):** how the pooled gifts, the counter and the camera feel look and feel; selene could
  not run in this container (see "Gate on gift-scale").
- **Studio check before merging:** play Depth 1 and Depth 30 (`DebugCommand SetDepth 30`): gifts appear around you,
  vanish the frame you touch them, the counter ticks smoothly; walk far across a big plot (gifts pop in at ~150 studs,
  watch for visible popping); run and slide: the sway should be subtle, blur only at slide speed; toggle Reduce Effects
  and the new setting; a party of two: both see the same gifts; the Gift Compass arrow; the micro-profiler with 1,500+
  gifts.

**Gift claim fix (gift-scale, 2026-10-07): touched gifts came back.** Cause: `CollectGift` can arrive before the server's
copy of the character catches up, so the path check saw you short of the gift and refused it. New `GiftClaims` (the
claim check moved out of `GiftService`): a claim that fails only on distance is held and re-checked every Heartbeat for
`Config.Contact.PendingWindow` (0.35 s), then refused; the server reach gets `ReachMargin` (1.5 studs); slide and airborne
count if the server saw them within `StateGrace` (0.3 s: the client reads MovementController, the server the late
`SlideState` and the "4 studs above the tile" check, now sampled on the plot tick too). The client keeps a touched gift
hidden for `PredictTimeout + PendingWindow`. In Studio every refusal prints `[GiftClaims] refused gift <id> ...: <reason>
(path X studs, reach Y)`; "gone" means a Sprite or the Chain Idol took it first. Anti-cheat: the path is still the
server's own samples, and a gift the path never came near is refused (tested). Integration: a claim landing 0.15 s before
the position catches up is taken (it fails with the window off), a never-near gift is refused, a slide that ended 0.2 s
earlier keeps its reach, and no touched gift came back in the 300 s run. **Not play-tested** (no Studio in the cloud):
check walking, sprinting, sliding and bouncing into gifts with Studio's Incoming Replication Lag at ~0.15 and watch the
Output for `[GiftClaims]` lines other than "gone".

**Gift claim fix, part 2 (2026-10-07): still lost while sliding.** Held claims were capped at 24 per player; a slide
through a dense field touches dozens of gifts before the server's copy of you arrives, so the rest were refused ("too
many held claims") and came back. `Config.Contact.MaxPendingClaims` is now 200 and a frame's re-checks share one
position / reach / floor lookup per player. Integration: 60 claims along a line ahead of the player are all taken once the
position catches up (36 of 60 were refused with the old cap). Known flake (pre-existing, not from this change): the
vertical-plot phase asserts three tiers on one clock-seeded plot; about 3% of 9-wide seeds top out at tier 2.

**Gift patterns and a gentler start (gift-scale, 2026-10-07).** Every tile now has a fixed gift layout (`GiftPattern`,
seeded by plot seed and tile): one straight line along its long side, a gift every 4 studs; about a third of tiles nudge
their end gifts sideways in opposite directions (the same from either end, point symmetry; `Config.GiftPattern`).
`GiftSlots` (new) holds a plot's spots: starting gifts fill whole tiles in a shuffled order, later spawns take a free spot
(weighted by tile type, Ice and Gilded as before), a collected spot refills after 1.5 s. A plot has about 80 (width 3) to
220 (width 9) spots, so big rounds are finished by re-sweeping refilled patterns (your choice). Count curve: base is now
20 + 11.6 x (Depth - 1)^1.25: solo / 4 / 8 players Depth 1 20 / 38 / 62, Depth 10 201 / 307 / 448, Depth 30 801 / 1,102 /
1,503, Depth 60 1,917 / 2,511 / 3,000 (was 50 at Depth 1, 284 at Depth 10). The scale test now fills every spot and runs
3,000 gifts through the plot (about 90 us each in the mock). The Studio refusal log no longer prints "gone".

**Tiles scale with the round (gift-scale, 2026-10-07).** A plot only had about 80-220 gift spots, so bigger rounds kept
refilling the same spots. `TileGen.Generate` now takes `minSpots` (RoundService passes the round's gift count): after the
Plot Size islands it keeps adding linked islands until the tiles hold that many spots (`GiftPattern.SpotsOn`), up to
`Config.TileGen.MaxIslands` (48) and `MaxPieces` (360, `PieceReserve` 60 kept for tiers, spires, bridges). The plot's
reach grows with the island count (`TilePlacement.Extent`, up to `MaxExtentCap` 330), so `PlotRingRadius` is now 900 and
the debris radii moved out with it. Measured (seeds 1-10): every plot up to Depth 30 holds its round (Depth 30 solo: 801
needed, 805-814 spots, ~160 pieces); Depth 60 caps at ~925 of 1,917 spots and still refills. Generation takes ~110-150 ms
at Depth 30 (worst ~230 ms at Depth 60) in the Luau CLI: a one-off server hitch at round start, worth measuring in Studio.
All TileGen structural tests now also run on these big plots (every other seed), and a new test checks the spot target.

**Gate on gift-scale (cloud, 2026-10-06).** StyLua check, size check, 206/206 unit tests and the 300 s integration run
pass (0 script errors, 0 warnings; 3,000 gifts: ~15 us per spawn, ~2 us per refused request, 8.8 ms per mock frame
with 250 drawn; client and server gift lists matched on all 150 checks). Not run here: **selene** (it cannot fetch
the Roblox API dump through the cloud proxy; run `tools/check.sh` locally) and the Studio play-test. `rojo build` with
the cloud's Rojo 7.4.4 / 7.5.1 fails on `StarterPlayer.CharacterBreakJointsOnDeath` (main too: these versions do not
know the property); without that one property the project builds.

**`vfx-pass` (merged 2026-10-06).** Adds `ConfigVFX`, `VFXController`, `VFXLibrary`, `VFXService`, `VFXMath`, the `PlayVFX`
remote and `PropBuilder.BeaconBeam`. Pickup effects follow touch responsiveness: they play on `GiftTouched` (the frame you touch
the gift) and the server's `Pickup` plays them only when not `Predicted`. Your play-test found the beacon column thin, overlapping
the pillar, yellow and see-through, and the effects plain and generic. The column is now a gold Beam from the lantern's top and the
bank burst was rebuilt; a frozen-frame review with a fresh reviewer is in `docs/reviews/vfx-2026-10-06/`. Agreed next: an art pass
on a new branch with our own texture set (drawn in code, uploaded to your Roblox account through Studio), see "What is next".

**Studio play-test of the merge (2026-10-06, local, Rojo from the main folder).** Measured frame by frame through the MCP:
- The character is R15, but on Roblox's newer avatar joints: every joint is an `AnimationConstraint` (no `Motor6D` at all), so the
  cloud's pose fix still found no joints and the character stood stiff. `PoseController` now drives either kind; running shows a
  -28 to -39 degree torso lean, arms swept back -61 to -79 degrees, hip sway and a turn lean, and it settles to idle on stopping.
- Pads fired ~66 ms (4 frames) after your feet reached them: one ray from the body's centre only hit once the middle of the body was
  over the disc. Now a footprint the body's width (`Config.Contact.PadFootprint`) is swept down: the launch comes 16-17 ms (one
  frame) after the feet touch.
- Gifts hid one frame after coming within reach and the server took them 31-36 ms later (Studio, no network latency). The user
  still felt an occasional gift delay: not reproduced; see "What is next", item 1.
- A Hopper's knockback played on the same frame its landing (Act) began.
- Slide: the MCP keyboard tool did not reach the game, so the slide pose is not verified in Studio yet.
- Round 5 captures for seeds 1 and 7 are in `docs/reviews/tile-layout-2026-10-05/` (`*_before_round4_round5.jpg`).

## What is done

| Phase | Result |
| --- | --- |
| 1. Round flow | Auto-collapse when the quota fills, beacon hidden in the hub and raised on collapse, banking by touch, piece-based collapse order. |
| 2. Environment | Void atmosphere, depth-band fog, debris, a dim `VoidFloor` plate far below, a light that follows the player and a teal rim on the character. |
| 3. Tile generation | `TileGen` v2: hub + plus-shaped islands, arms, bounce and lift launchers, ramps, steps, rails, spires, Rupture tiers; reachability proof; property tests. |
| 4. Models | Style-guide tiles (3 thick, chamfers, tapered pillars, hub emblem), 3-part gifts, beacon with collar and lantern, billboard sprite enemies with telegraph glow and a cue. |
| 5. Animation | Procedural R15 poses (walk, run, slide, air, dead, turn lean): 12 fps steps within a state, a state change shows on its frame with a 0.06 s blend. Fixed 2026-10-06: the pose showed nothing when Roblox swapped in the avatar's body parts (new joints) after spawn; joints are now re-found and the pose is written in PreSimulation. Fixed again in the local play-test: avatars on Roblox's newer joints use `AnimationConstraint`s instead of `Motor6D`s, and `PoseController` now drives both. |
| 6. UI | `UIKit` look, HUD inside the safe area with named rows, next-goal card, affordable-upgrade highlights, offer cards, Builder Sans fonts. |
| 7. Audit | Remotes and collection validated on the server; leaks and overlaps fixed (see commit history). |
| 8. Module split | No behaviour change, one commit per split, full gate green after each. `TileGen` 704 -> 561 + `TileGeometry`; `MenuController` 677 -> 121-line shell + `MenuTabs/` (one module per tab, `MenuWidgets`); `PlotService` 1510 -> 252 (lifecycle, party guests, the plot tick) + `PlotState`, `AltarService`, `PlayerHazardService`, `WardenService`, `GiftService`, `RoundService`. Lower plot services call up only through handlers `RoundService.Start` registers. Nothing is over 600 lines; `tools/size-baseline.txt` is empty. |
| 9. Tile layout (rounds 1-5) | Rounds 1-4 on `tile-layout-polish` (spacing and links, bounce pads from Depth 1, far links, a standalone raised hub, ring placement round the hub, no tucked islands, capped spire core; BounceVelocity 90 kept after the user's play-test). Round 5, the last layout round: small plots (width <= `OppositeFirstWidth` 5) link the hub both ways first, `Clearance` 14, spires on about half the plots (`SpireChance` 0.8 after placement losses), upper spire tiers hang off the core on brackets instead of their own pillars, and the end-to-end rule also stops a pad lining up with an arm. Seeds 1 and 7 pass every structural check (reachable, nothing dropped, all four quarters used). |
| 10. Touch responsiveness | Gifts, pads and enemies act on the frame you touch them. `ContactMath` (shared, tested) holds the rules and a 0.4 s server-side position trail, so the server checks a touch against the path you took (lag never turns a real touch into a miss). Gifts hide and spark on touch and come back if the server refuses; pads launch from `MovementController` the frame any part of your footprint is on one (`Config.Contact.PadFootprint`; the server no longer sends `Launch`); enemy touches are reported through the new `EnemyContact` remote (it can only hurt the reporter, and `EnemyService.Contact` re-checks both paths) with the stagger / knockback played at once and the server's echo swallowed. Knock-outs still wait for the server. Enemy hitboxes are 0.85x (`Config.Contact.EnemyHitboxScale`). |
| 11. Config split | `ConfigFeel` (Movement, Surge, Slide, Pose, Death, Stances, Contact) split out of `Config` (598 -> 498 lines); the merged table's fingerprint was identical before and after. |

Tooling: Luau CLI test runner with a Mock Roblox harness (`tools/run-tests.sh [--integration N]`), `tools/check.sh [--tests|--all|--fix]`,
a pre-commit hook (format, lint, size), `docs/reference/nullscape-notes.md` and `wiki/INDEX*.md` for reference lookups.

## What is next

1. **Your own feel check.** Slide (C / Left Shift) and the slide pose, which the MCP could not press; pads after the footprint
   fix; gifts: the occasional delay you felt was not reproduced in Studio (normal gifts hide one frame after coming in reach).
   If it happens again, note which gift (golden ones only count during the collapse), whether you were jumping or sliding,
   and whether it was in Studio or a live server (live latency only delays the server's confirmation, not the hiding).
   Tune `Config.Contact` and `Config.Pose` from what you feel.
2. **Animate other players.** Joint transforms (`Motor6D` or `AnimationConstraint`) are not replicated, so other players (party
   plots) still look stiff. Plan: the server mirrors the slide flag as a character attribute (it already receives
   `SlideState`), and `PoseController` drives every character, reading speed and air state from the replicated root velocity.
3. **Animation polish (after the play-test):** landing, pad-launch and hit reactions; more stride life if the glide reads
   too stiff (`Config.Pose.LegSwayDeg`).
4. **Finish the UI restyle:** the menu (`MenuController` + `MenuTabs/*`), `OfflineController` and `DebugPanel` still use their old
   layout (fonts only).
5. **VFX art pass (new branch, needs Studio).** The player's verdict on the effects: plain, generic, "AI-looking"; the bar is a
   professional game with its own look. Draw an original texture set in code (soft dot, hard spark, clean ring, 4-point star,
   puff, gradient strip, shard, ribbon curl), upload it through Studio (agreed), put the ids in `Config.VFX.Textures`, then
   redesign every effect around it and fix the deferred review items in `docs/VFX.md` (soft beam edges, non-tiling sparkle,
   clean halo, warm lantern focal point). Frozen-frame review with a fresh reviewer after each effect. Then the remaining
   style-guide effects (Ignite, enemy telegraph, hit / shield break, class abilities, curse accepted, slide dust onto
   VFX), beacon orbiting shards, final three-distance review of tiles, gifts and enemies, real sounds in place of the placeholder
   tones. Hub top colour and gold surfaces. Whole-island rotation stays deferred (approach agreed: rotation in TileGeometry only).
6. **Watch list (400-600 lines):** `FeedbackController` 472, `Config` 508, `PlotBuilder` 455, `EnemyService` 452, `TileGen` 439,
   `ClientState` 412. Split plans are in `docs/ARCHITECTURE.md`.

## Known issues

- The "YOU FELL" death text can overlap an open offer window.
- The avatar can still read dark against the dark stone even with the teal rim (depends on the player's outfit).
- The hub's teal ring rendered brighter than its colour values suggest in some screenshots (toned down, not re-verified).
- VFX textures are engine built-ins (`rbxasset://textures/particles/...`) standing in for the style guide's texture library; swap the ids in `Config.VFX.Textures`.
- `Place1.rbxl` is tracked although it is listed in `.gitignore`; Studio saves show up as a modified file. Do not rely on it for code.
- Plot part count was measured only at Depth 1 (142 parts, budget 600); gifts no longer add parts on the server
  (`gift-scale`), re-measure tiles at high Depth.
- `gift-scale`: gifts are only sent to a plot's members, so other players' plots show no gifts. Golden gifts still do not
  vanish when the tile under them falls (they never did).
- R6 avatars get no procedural pose (the game expects R15). The play-test character was R15 (on `AnimationConstraint` joints); Game
  Settings' Avatar type cannot be read from a script, so confirm it shows R15 there.
- Layout (round 5, last round before the models pass): seed 1's hub still sits at the east edge of its plot (islands N, S and W,
  none E): a 4-island plot cannot fill every side. Seed 7's hub is central with islands all round.
- A predicted enemy stagger can play when the server then refuses the hit (rare: a refused touch, or invulnerability the client
  does not know about). It is only movement feel; the server still decides every penalty.
- Gifts: the client uses the base collect reach (items, class, slide); Hookshot and Phantom bonuses only exist on the server, so
  with those the server would accept a little further out than the client asks.
- A 4 GB raw wiki scrape lives untracked in `docs/reference/wiki/nullscape-wiki/` (ignored by git); only its index files are committed.

## How to work here

- Rojo: `rojo serve default.project.json` (port 34872), then Connect in the Studio plugin. Edit files in `src/`, never scripts in Studio.
- Shell on this machine (Windows, Git Bash): `export PATH="/c/Users/teres/AppData/Local/Python/bin:/c/Users/teres/tools:$PATH" LUAU=/c/Users/teres/luau/luau.exe`
  (the `python3` on PATH is a Store stub; StyLua and Selene are in `C:/Users/teres/tools`). Scratch scripts: write them with the
  editor tool, then run them; bash heredocs with quotes are fragile here.
- `require` inside Studio MCP `execute_luau` returns a fresh copy of a module, so it cannot inspect live server state; use the Client
  data model, attributes or the debug panel (`DebugCommand`, Studio only) instead.
- Cloud sessions (no Studio): install the Luau CLI and StyLua from their GitHub releases. Selene's own download of the Roblox API
  dump fails behind the cloud proxy (its TLS ignores the proxy CA): fetch `API-Dump.json` with curl and point a locally patched
  Selene at it, or generate `roblox.yml` on a machine with direct access. Studio checks are left for the next local session.
- Never commit currency as plain numbers, hex colours outside `VisualStyle`, or anything copied from Nullscape (assets, names, sprites).
