# Implementation Status

What is built in `src/`, mapped to the roadmap in the Game Design Plan. Last updated with the Phase 1–5 build.

**Verification level.** Pure logic (`src/shared/*`) is covered by 100 Luau tests (`tools/run-tests.sh`). The
Roblox-facing code (`src/server/Services/*`, `src/client/*`) also runs end to end against a mock Roblox API
(`tools/run-tests.sh --integration`), which found real wiring bugs, but it cannot judge movement feel, physics or
visuals, so **real Studio playtests are still the source of truth**.

## Phase 1 — Foundation: done
BigNum + Formatter, string-stored currencies, session-locked saving with `Version` + migrations, multiplier pipeline
(`Multipliers`, mult and pow sources), gift upgrades on the new system, economy simulator (`tools/Simulator.luau`).

## Phase 2 — Core loop: built, untested in Studio
Custom movement (`MovementMath`, `MovementController`), Momentum + stance, seeded tile grid 3×3→9×9 (`TileGen`),
server-validated gift collecting, quota, beacon, collapse, golden gifts, falling, banking, Depth. Six tile types
(Plain, Bounce, Rich, Brittle, Ice, Gilded). Tutorial arrow + steps (`TutorialSteps`, `ArrowGuide`).

## Phase 3 — Launch content: built, untested in Studio
| Item | Where |
| --- | --- |
| 6 gift upgrades, 12 item upgrades | `Config.GiftUpgrades`, `Config.Items`, `ItemMath`, `EconomyService` |
| Combo + penalty rules | `Momentum`, `EnemyLogic.Hit`, `PlotService.ApplyHit` |
| Runner, Vaulter, Kite + Mastery | `Config.Classes`, `ClassMath`, `ClassService`, `AbilityController` |
| 4 enemies (Wisp, Mine, Hopper, Echo) | `EnemyLogic`, `EnemyService` |
| 8 curses + Curse Weight bonus | `Config.Curses`, `CurseMath`, `OfferService` |
| Ignite + Ember tree, Gift Sprites, Auto-Bank, auto-buy | `PrestigeMath`, `PrestigeService`, `SpriteService` |
| Offline earnings popup | `OfflineMath`, `PrestigeService`, `OfflineController` |
| Party plots (invites, shared plot, revive markers, party bonus) | `PartyMath`, `PartyService`, `PlotService` |
| Golden Rush, community goal, daily reward + quests, badges | `EventMath`, `EventService`, `DailyService`, `BadgeLogic`, `BadgeService` |
| HUD, menus, settings, mobile/console bindings (ContextActionService) | `UIController`, `MenuController`, `OfferController` |
| Analytics events | `AnalyticsLog` |
| Gamepass hooks (ids are 0 until real passes exist) | `PassService`, `Config.Passes` |

## Phase 4 — Mostly built (untested in Studio)
Built: Ascend + Void Shard tree (Safe Collapse, Auto-Ignite, Power I–III, Fracture, Sprite Lord), altars on shrine
spots, Greater Curses, Hoarder/Exile class data, Blinker and Sentry enemies, Hookshot (grapple swing + short collect
boost) and Phantom (ghost-form collect reach + one free hit per round). Hookshot's "pull gifts to the hook" and
Phantom's separate ghost body are simplified to those bonuses. **Not built:** Trials, weekly Trial leaderboard,
private party servers (`TeleportService`).

## Phase 5 — Partly built
Built: Rupture layer (Null, Shard gain ^(1 + 0.1·Null)), Warden boss rounds every 100 Depth with pity, Hollow enemy,
Prism / Void / Cracked gift variants (Prism and Void need their Void Shard nodes). **Not built:** vertical plots.
Sentry "line of sight" is just range because plots have no walls yet.

## Not buildable from code (needs you)
- Original art, models, music, sounds, thumbnail and icon (design doc originality rules). All parts are placeholder
  shapes coloured from `VisualStyle`; no sounds play.
- Lobby island, global OrderedDataStore leaderboards (only `leaderstats` exist), real gamepass/dev-product ids.
- Contacting the Nullscape devs, the description credit, Roblox maturity questionnaire.

## Known design/tuning findings
- Simulator: first upgrade at 15 s (doc target < 10 s) and 1e10 total Gifts at ~45 min (doc target 10–15 min). The
  simulator models gifts only; combo, Momentum, tile bonuses and golden gifts should close part of the gap.
- A bot that Ignites the moment it gets 1 Ember speeds up only ~1.0–1.4× per run (doc wants ≥ 2×). Likely needs
  a later optimal Ignite point or stronger early Ember nodes — tune `Config.Prestige` / `Config.EmberTree`.
- Placeholder numbers (marked in `Config.luau`): Gold item prices, softcap level (200), mastery XP curve, altar
  costs, per-Ignite golden bonus, sprite rates, Greater Curse skip cost, tile gift cap.
