# Implementation Status

What is built in `src/`, mapped to the roadmap in the Game Design Plan. Last updated after Trials, Weekly Trial, vertical plots and private party servers.

**Verification level.** Pure logic (`src/shared/*`) is covered by 100 Luau tests (`tools/run-tests.sh`). The
Roblox-facing code (`src/server/Services/*`, `src/client/*`) also runs end to end against a mock Roblox API
(`tools/run-tests.sh --integration`), which found real wiring bugs, but it cannot judge movement feel, physics or
visuals, so **real Studio playtests are still the source of truth**.

## Feel pass (after first playtest feedback)
- **Custom character controller (no Humanoid walking).** Roblox's Humanoid movement is switched off (PlatformStand,
  character parts non-colliding). `CharacterController` (shared, unit-tested) does our own gravity, jumping with coyote
  time, extra jumps, landing, edge walk-off and glide caps; `MovementController` feeds it input and floor raycasts
  (probed at 5 points so the thin cracks between tiles never drop you) and writes the result onto the root part. Server
  triggers (bounce pads, brittle tiles, banking by touching the beacon, False Beacons) read the player's position instead
  of `Touched`. The server still samples positions to compute Momentum and check speed.
- **Breaking tiles always warn.** Every tile that falls (collapse, brittle, Crumbling Ground, Hollow rot) goes through
  `TileCrumble`, which tags it (`Crumbling` + `CrumbleSeconds`) before it drops. Collapse and curse breaks warn 1.5 s
  ahead, brittle tiles warn through their whole 3 s fuse, Hollow rot starts flashing halfway. The client shakes the tile,
  flashes it red faster as the drop nears and shows a "!" above it (reduce-effects keeps a steady tint, no shake). The
  integration test fails if any tile falls unannounced or with under 0.45 s notice. Tuning: `Config.TileWarning`.
- **Party plots fix:** guests now collect, see arrows and warnings on the host's plot (`PlotLocator` finds the plot you
  are standing on instead of assuming `<your name>_Plot`).
- **Mobile / any screen:** every ScreenGui gets a viewport-driven `UIScale` and the device safe insets (`UIScaler`).
- **Slide is the speed tool.** Start it while running near full speed: you burst to 1.3x top speed, then *carve*
  (steering swings your heading instead of braking, so turns are free; pushing straight back brakes hard) while the speed
  bleeds off at 3.5 studs/s^2 (a full slide lasts ~5 s). Gifts grabbed mid-slide add +2.5 studs/s, jumping out of a slide
  is 20% higher and the speed is carried through the air (slide-hop), Momentum fills 2.5x, collect reach +4 studs.
  Cost: you cannot stop or turn sharply, and there is a 1 s cooldown. Logic: `MovementMath.SlideStep/SlideBoost/SlideMove`;
  tuning: `Config.Slide`.
- **Procedural animation (`PoseMath`, `PoseController`).** Roblox's animations are off, so R15 joints are posed from how the
  body moves: idle breathing, a run cycle whose stride and lean grow with speed, rising/falling poses, a unique slide pose
  (leaned back, one leg out, one tucked, arms wide), a limp pose when knocked out. Slides also kick up dust and widen the FOV.
- **Movement identity: Stride, Surge, Slide.** Default movement is snappy (full speed in ~0.15 s, stop in ~0.12 s) instead
  of always-icy. Speed is *earned*: every gift gives a **Surge** (+5 studs/s, stacking to +16, fading in 1.6 s), so routes
  that chain pickups stay fast; **Slide** (hold Shift / C / B) is an active carve that keeps speed, steers lazily, scoops
  gifts from a wider reach and doubles Momentum fill. Ice is now a modest glide lane. Tuning: `Config.Movement`,
  `Config.Surge`, `Config.Slide`. Logic: `MovementMath`, `SurgeMath` (server mirrors Surge for anti-cheat).
- **Death costs time.** Heavy hits (Echo, Blinker, Warden) and falls knock you out: 3 s lockout, +1 s per death in a row
  (max 8 s, streak resets after 30 quiet seconds), you drop 15% of the round's gathering progress, lose combo, Momentum,
  Surge and any collapse Gold at risk, and respawn dazed (-40% speed for 4 s). Light hits stagger and halve Momentum.
  Shields and Void Anchor still prevent it. Tuning: `Config.Death`; logic: `DeathLogic`.
- **Game loop polish:** round intro banner, 5 gifts waiting at round start, pickup pops (floating numbers, sparks, bobbing
  gifts), surge meter, collapse countdown with golden-gift counter and danger border, round summary card (gifts, gold,
  time, knock-outs), 3.5 s before the next plot, FOV that opens with speed. Controllers: `FeedbackController`,
  `RoundController`.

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
| Combo + penalty rules | `Momentum`, `EnemyLogic.Hit`, `PlayerHazardService.ApplyHit` |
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

## Phase 4 — Built (verified on the mock-Roblox integration run, not in Studio)
Ascend + Void Shard tree (Safe Collapse, Auto-Ignite, Power I-III, Fracture, Sprite Lord), altars, Greater Curses,
Hoarder/Exile data, Blinker and Sentry, Hookshot and Phantom (simplified abilities), **Trials** (10 sandbox runs with fixed
curses; your real progress is snapshotted and restored on win, abandon or disconnect; rewards: gift gain ^1.02, +1 item
stack cap, +1 curse option), **Weekly Trial** (rotating curses, score = deepest Depth, OrderedDataStore leaderboard, Tokens),
and **private party servers** (host teleports the party to a reserved server; it re-forms on arrival from TeleportData).
The exclusive weekly trail cosmetic is not built (there is no cosmetics system yet).

## Phase 5 — Built
Rupture (Null), **vertical plots** (one tier per Rupture, max 3; strips of Lift pads between tiers; beacon on the top tier;
Warden arenas stay flat), Warden bosses with pity, Hollow, Prism / Void / Cracked gifts.
Sentry "line of sight" is just range because plots have no walls (tiered plots could add cover later).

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

## Gift cap and golden-gift rules
- Normal gifts on a plot are capped at what the round still needs (`Quota - Collected`), so standing idle can no longer stockpile gifts. Bigger Piles now raises how many gifts are waiting when a round starts.
- Golden gifts do not spawn among normal gifts while gathering. They appear once the beacon opens (Golden Rush, capped at `Gifts.MaxRushGolden`), or earlier if an Altar of Passage is opened that round (`Altars.Passage`; boosted chance, at most `Gifts.MaxLooseGolden` loose at once, outside the normal cap).
- Covered by the integration "Ninth phase" and the Passage altar unit test.
