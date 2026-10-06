# Handoff

**Updated:** 2026-10-06. See "Branches" for where each line of work stands. Read `CLAUDE.md`, then `docs/ARCHITECTURE.md` and `docs/PLACE_MAP.md`, before opening code.

## Current state

A playable Roblox incremental game (fan game inspired by Nullscape). One solo plot per player: gather gifts, hit the quota,
the plot collapses, touch the beacon to bank, Depth goes up, repeat. Layers on top: Ignite / Ascend / Rupture prestige,
classes, items, curses and enemy offers, trials, party plots, offline earnings. Server-authoritative; all numbers are `BigNum`.

Checks are green: `tools/check.sh --all` (StyLua, Selene, size ratchet, 172 unit tests, 300 s integration run, 0 script errors).
The last Studio play-test (Rojo connected) showed the round flow, the new HUD, offers, the Hopper sprite and the collapse
working, with a clean console (the only message is the expected "DataStore unavailable" in Studio). After the module split
a play-test confirmed the plot builds, gifts spawn and every menu tab renders, with the same clean console.

## Branches

Status on 2026-10-06. All branches are pushed to the private GitHub repo `strykrrrr/NullscapeIncremental` (remote `origin`).

| Branch | Where | Status |
| --- | --- | --- |
| `main` | not checked out | Module split merged (`744d6b2`); gate green. The base of both open branches. |
| `tile-layout-polish` | main folder | Not merged. Four layout rounds: `ScreenshotRig` (Studio-only captures with viewport check), `TilePieces` (island shapes, launchers, bridges), `TilePlacement` (placement rules), one planned link per island, bounce pads from Depth 1 with far links, `BounceVelocity` 90 (play-tested by the user: keep 90), a bigger raised hub with ring placement round it, spiral spires with a capped core. Gate green (183 tests). Reviews and captures: `docs/reviews/tile-layout-2026-10-05/`. |
| `vfx-pass` | worktree `../NullscapeIncremental-vfx` | Not merged, not play-tested. Pooled VFX system (`VFXController`, templates, `PlayVFX`, budgets) and five effects: gift and golden pickup, collapse start, tile crack and drop, bank. Textures are engine stand-ins (see `docs/VFX.md`). |
| `claude/kind-feynman-aegbqs`, `phase3-tiles`, `phase4-models`, `tooling` | - | Old phase branches, all merged into `main`; kept for history. |

**Open layout work (`tile-layout-polish`).** A round 5 was planned and approved but not started: opposite hub sides first on
small plots, `Clearance` 14, spire frequency back to about half, no individual pillars under upper spire tiers, and the end-to-end
rule extended to pads lining up with arms. Known layout issues from the round 4 review: the seed 7 Depth 25 plot is too dense
(gaps narrower than an arm, the spire and two islands read as one block at 45 degrees); seed 1's hub has an empty south side
(4 islands run out before every quarter is filled); the spire's top-tier pillar reads as a second shaft beside the core; a few
near-contacts between island corners. After round 5 the plan is to merge to `main` even if some remain, and list them here.
The delay felt on bounce pads is latency, for a separate responsiveness session: do not change pad detection in layout work.

**Merging.** Both open branches start from `main` and both edit `docs/HANDOFF.md`, `docs/ARCHITECTURE.md`,
`docs/PLACE_MAP.md`, `src/shared/ConfigWorld.luau` and skill lessons, so expect conflicts in those files. Merge one branch, then
merge `main` into the other, resolve, and run `tools/check.sh --all` before merging it.

## What is done

| Phase | Result |
| --- | --- |
| 1. Round flow | Auto-collapse when the quota fills, beacon hidden in the hub and raised on collapse, banking by touch, piece-based collapse order. |
| 2. Environment | Void atmosphere, depth-band fog, debris, a dim `VoidFloor` plate far below, a light that follows the player and a teal rim on the character. |
| 3. Tile generation | `TileGen` v2: hub + plus-shaped islands, arms, bounce and lift launchers, ramps, steps, rails, spires, Rupture tiers; reachability proof; property tests. |
| 4. Models | Style-guide tiles (3 thick, chamfers, tapered pillars, hub emblem), 3-part gifts, beacon with collar and lantern, billboard sprite enemies with telegraph glow and a cue. |
| 5. Animation | Procedural R15 poses at 12 fps with a 0.1 s state blend (walk, run, slide, air, dead, turn lean). |
| 6. UI | `UIKit` look, HUD inside the safe area with named rows, next-goal card, affordable-upgrade highlights, offer cards, Builder Sans fonts. |
| 7. Audit | Remotes and collection validated on the server; leaks and overlaps fixed (see commit history). |
| 8. Module split | No behaviour change, one commit per split, full gate green after each. `TileGen` 704 -> 561 + `TileGeometry`; `MenuController` 677 -> 121-line shell + `MenuTabs/` (one module per tab, `MenuWidgets`); `PlotService` 1510 -> 252 (lifecycle, party guests, the plot tick) + `PlotState`, `AltarService`, `PlayerHazardService`, `WardenService`, `GiftService`, `RoundService`. Lower plot services call up only through handlers `RoundService.Start` registers. Nothing is over 600 lines; `tools/size-baseline.txt` is empty. |

Tooling: Luau CLI test runner with a Mock Roblox harness (`tools/run-tests.sh [--integration N]`), `tools/check.sh [--tests|--all|--fix]`,
a pre-commit hook (format, lint, size), `docs/reference/nullscape-notes.md` and `wiki/INDEX*.md` for reference lookups.

## What is next

1. **Tile layout polish.** Review generated plots at several seeds and Depths against `docs/reference/gameplay` frames and the
   style guide: island proportions, arm lengths and gap variety, more readable launcher placement, ramp and spire pacing, where gift
   spots fall, how the plot reads from the hub at gameplay distance. Use the `roblox-map` skill and the TileGen property tests; keep the
   reachability proof green.
2. **Finish the UI restyle:** the menu (`MenuController` + `MenuTabs/*`), `OfflineController` and `DebugPanel` still use their old
   layout (fonts only).
3. **Art and effects polish:** beacon orbiting shards, collapse and bank VFX per the style guide (rewards brightest, short pooled bursts),
   final three-distance review of tiles, gifts and enemies, real sounds in place of the placeholder tones.
4. **Watch list (400-600 lines):** `Config` 598, `TileGen` 561, `FeedbackController` 509, `EnemyService` 413,
   `RoundService` 389. Split plans for `Config` and `FeedbackController` are in `docs/ARCHITECTURE.md`.

## Known issues

- The "YOU FELL" death text can overlap an open offer window.
- The avatar can still read dark against the dark stone even with the teal rim (depends on the player's outfit).
- The hub's teal ring rendered brighter than its colour values suggest in some screenshots (toned down, not re-verified).
- `Place1.rbxl` is tracked although it is listed in `.gitignore`; Studio saves show up as a modified file. Do not rely on it for code.
- Plot part count was measured only at Depth 1 (142 parts, budget 600); re-measure at high Depth and with many waiting gifts.
- A 4 GB raw wiki scrape lives untracked in `docs/reference/wiki/nullscape-wiki/` (ignored by git); only its index files are committed.

## How to work here

- Rojo: `rojo serve default.project.json` (port 34872), then Connect in the Studio plugin. Edit files in `src/`, never scripts in Studio.
- Shell on this machine (Windows, Git Bash): `export PATH="/c/Users/teres/AppData/Local/Python/bin:/c/Users/teres/tools:$PATH" LUAU=/c/Users/teres/luau/luau.exe`
  (the `python3` on PATH is a Store stub; StyLua and Selene are in `C:/Users/teres/tools`). Scratch scripts: write them with the
  editor tool, then run them; bash heredocs with quotes are fragile here.
- `require` inside Studio MCP `execute_luau` returns a fresh copy of a module, so it cannot inspect live server state; use the Client
  data model, attributes or the debug panel (`DebugCommand`, Studio only) instead.
- Never commit currency as plain numbers, hex colours outside `VisualStyle`, or anything copied from Nullscape (assets, names, sprites).
