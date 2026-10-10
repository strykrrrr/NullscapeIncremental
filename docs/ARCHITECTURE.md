# Architecture

**Updated:** 2026-10-09, on `loop-rework` (step A, fair enemies: `EnemyLogic.SpawnPool` / `KeepOut` / `PlotCap`, `EnemyService.OnRespawn`, the `Asleep` enemy state). Merged `models-pass` step 1 (materials and world grade: `PartUtil.SetMaterial`, `VisualStyle.Grade` / `BandLook` / `MaterialVariants`, texture scripts in `tools/art/`). Before that 2026-10-06, on `main` after merging `vfx-pass` (pooled VFX system: `ConfigVFX`, `VFXMath`, `VFXLibrary`, `VFXController`, `VFXService`, `PlayVFX`; see `docs/VFX.md`).

A map of the code in `src/`: what each module owns, who calls it, the rules that keep the dependencies sane, and which
modules are too big and how to split them. Written from the code (the `require` graph was extracted, not remembered), so
update it in the same commit when you add, move or split a module.

## Shape of the game

Rojo maps `src/` into Studio (`default.project.json`):

| Folder | Lives in Studio at | Runs on |
| --- | --- | --- |
| `src/shared` | `ReplicatedStorage/Shared` | both |
| `src/remotes` | `ReplicatedStorage/Remotes` (29 RemoteEvents) | both |
| `src/server` | `ServerScriptService/Server` (`Main.server.luau` + `Services/`) | server |
| `src/client` | `StarterPlayerScripts/Client` (`ClientMain.client.luau` + controllers) | client |

**Server-authoritative.** The server owns currencies, rewards, purchases, progression and damage. The client sends intent
(`CollectGift`, `UseAbility`, `PurchaseUpgrade`...), the server validates type, range, rate and ownership, applies it and
mirrors state back through one remote, `StateSync`. The client reads that mirror (`ClientState`) and only draws.

**Three layers inside each side:**

1. **Math / logic** (`shared/*Math`, `*Logic`, `BigNum`, `TileGen`, `CharacterController`): pure functions and state
   machines. No Roblox services, no instances. Unit-tested with the standalone Luau CLI.
2. **Services / controllers** (`server/Services/*`, `client/*Controller`): own Roblox instances, remotes, DataStores and
   timers; call down into layer 1 for every decision.
3. **Entry points** (`Main.server`, `ClientMain.client`): start modules in dependency order; each client controller starts
   in its own `pcall` so one bug cannot take the rest down.

## The round loop (where the modules meet)

```
beginRound (RoundService)
  TileGen.Generate  ->  PlotBuilder.Build  ->  EnemyService.OnRoundStart / SpriteService.OnRoundStart / altar, unlock toast
gather:   client CollectController (every frame, hides the gift on touch) -> CollectGift remote -> GiftService.Collect
          (validates plot membership and the touch against the player's recent path, ContactMath)
          -> EconomyService.GrantGifts (pipeline: Multipliers) -> RoundLogic.AddCollected
quota reached -> RoundService.onQuotaReached (handler injected into GiftService): Auto-Bank ? bank : startCollapse
collapse: golden gifts burst, RoundLogic.CollapseOrder -> TileCrumble (warn, then drop), beacon rises (raiseBeacon)
bank:     player touches the beacon (PlayerHazardService.TickTriggers reads positions, calls the injected bank) -> bank -> payout, Depth+1, OfferService, TrialService
          -> beginRound after Config.Balance.BankDelay
```

## Module map

"Called by" lists the direct requirers (from the real `require` graph). Pure modules are marked **pure**.

### `src/shared` (both sides)

| Module | Owns | Called by |
| --- | --- | --- |
| `Config`, `ConfigWorld`, `ConfigFeel` | Every tuning number and table (balance, items, curses, classes...). `ConfigWorld` holds the world side (TileGen dimensions, Vertical, Props, Environment, Beacon, EnemyArt/Sprites, UnlockMessages), `ConfigFeel` the character feel (Movement, Surge, Slide, Pose, Death, Stances); both are merged into `Config`, so callers still write `Config.X`. No logic. | almost everything |
| `VisualStyle` | The only place colours, materials and lighting values are written (**never type a hex elsewhere**): palette, tile looks, the MaterialVariant per base material, lighting, the colour grade and Depth bands (`BandLook(depth)`: what a band sets on Atmosphere, Lighting and ColorCorrection). | builders, controllers |
| `ConfigVFX` | Effect data (`Config.VFX`, merged through `ConfigWorld`): texture library, budgets, one definition per effect (layers, counts, timing, light, camera; colours as palette names). | VFXLibrary, VFXController, VFXService |
| `VFXMath` | How much of an effect plays: distance falloff, Reduce Effects, live-particle budget, definition queries. **pure** | VFXController, tests |
| `BigNum`, `Formatter` | Numbers of any size (mantissa;exponent strings) and their short text. **pure** | economy, UI |
| `Multipliers`, `EconomyMath`, `UpgradeMath`, `ItemMath` | Gift pipeline `(base * prod(mult)) ^ prod(pow)`, costs and bulk-buy, item effects. **pure** | EconomyService, UIs |
| `PrestigeMath`, `OfflineMath`, `ClassMath`, `CurseMath`, `TrialMath`, `PartyMath`, `EventMath`, `BadgeLogic`, `AltarLogic`, `OfferLogic`, `GiftMath`, `WardenLogic`, `EnemyLogic`, `DeathLogic` | Rules for one system each. **pure** | their Service, sometimes a controller |
| `GiftPattern` | Where a round's gifts sit: one symmetrical pattern per tile (long tiles: a line that weaves near both ends and runs straight through the middle; square tiles: a plus), gift count from tile size and type, the whole round shrunk to fit `MaxGiftsPerPlot`. **pure** | GiftService |
| `RoundLogic` | Round phase machine (Gathering, BeaconLit, Collapsing, Banked), collect checks, collapse order. **pure** | RoundService, GiftService, PlotService, PlotState |
| `TileGen` | Deterministic plot layout: places the hub and islands (one planned link each: a plain hop, a bounce climb, or a far link with a bounce pad at each end; at most `HubLinks` on the hub; spacing, end-to-end, hub-line and height-band rules), bridges, spiral spires; drops anything the reachability proof rejects. **pure** | RoundService, ScreenshotRig |
| `TilePlacement` | Where an island may go: spacing between islands (clearance, side by side, end to end, hub clearance), extent, lines and directions round the hub, link plans (rise, launcher, gap range) and the spot search. Never builds a plot or sets the generation order. **pure** | TileGen |
| `TilePieces` | The pieces a plot is made of, as data: island shapes (plus, T, L, bend, long), launcher pads aimed at their target, bridges. Never decides placement. **pure** | TileGen |
| `TileGeometry` | The `Piece` / `Plot` types and queries on a laid-out plot: rects, gaps and `SideOverlap`, `SurfaceY`, `PieceAt`, `JumpReach`, `LaunchSpeed`, the `Reachability` proof. **pure** | TileGen, TilePieces, PlotState |
| `MovementMath`, `Momentum`, `SurgeMath`, `CharacterController` | Speed, skill meters, our own character physics. **pure** | MovementController, GiftService / PlayerHazardService (server mirrors Surge/Momentum for anti-cheat) |
| `ContactMath` | What counts as touching: the recent-path trail and its distance check (lag tolerance), gift collectability, pad launch speeds, enemy hitboxes (scaled by `Config.Contact.EnemyHitboxScale`) and when an enemy's touch hurts. **pure** | CollectController, MovementController, EnemyContactController; GiftService, EnemyService, PlayerHazardService |
| `PoseMath` | Procedural R15 joint targets, state and blending (12 fps stepped by the caller). **pure** | PoseController |
| `SpriteShapes` | Pixel shapes (signed-distance) for the five placeholder enemy sprites and their frames. **pure** | SpriteSheet |
| `TutorialSteps` | The first-minutes script as data. **pure** | TutorialController, SettingsService |

### `src/server/Services`

| Module | Owns | Calls (main) | Called by |
| --- | --- | --- | --- |
| `DataService` | Load, session lock, autosave, replication of player data; `ProfileLoaded` / `ClientReady` signals | Config | almost every service |
| `AnalyticsLog` | pcall wrapper over AnalyticsService | - | many |
| `EconomyService` | Gift pipeline per player, gift grants, purchases, timed pow sources | DataService, math | most services |
| `SettingsService` | Validated player settings | DataService | - |
| `PrestigeService` | Ignite, Ember/Shard trees, Ascend, Rupture, offline earnings, idle rate | Economy, Data | RoundService, GiftService, PlotService, DebugService |
| `ClassService` | Equipped class, unlocks, ability cooldowns, mastery XP | Economy, Data | Main, GiftService |
| `OfferService` | Curse and enemy offers (one pending per player) | Economy, Data | RoundService, TrialService |
| `TrialService` | Trials and the Weekly Trial: snapshot/restore real progress | Economy, Data | RoundService; Main wires PlotService handlers into it |
| `PartyService` | Party invites and membership, private servers | Data, Economy | Main (wires PlotService handlers) |
| `DailyService`, `BadgeService`, `LeaderboardService`, `EventService`, `PassService` | Daily reward and quests, badges, leaderstats/OrderedDataStore, server-wide events, gamepass multipliers | Data, Economy | PlotService |
| `EnvironmentService` | Template cleanup, lighting and the colour grade (`ApplyLighting(depth?)` applies a band's look, our painted skybox per Depth band, classic distance fog), the drifting cloud sea far below with amber glints (`BuildCloudSea`) and debris (`ApplyLighting`, `BuildCloudSea`, `ScatterDebris` are public for the rig) | Config, VisualStyle, PartUtil | Main, ScreenshotRig |
| `PlotBuilder` | Turns a TileGen plot into Parts (bevelled slabs, slopes, stairs, launchers with a chevron, pillars, hub emblem, spire core columns) and writes the surface attributes; `GiftSpot` answers where a gift sits on a built tile (slopes included) | Config, VisualStyle, PartUtil | RoundService, GiftService, ScreenshotRig |
| `TileMotif` | The signature pattern on every walkable top: a Texture of fine deep-indigo diamonds (`VisualStyle.Textures.TileTop`, 8 studs per repeat), tinted per tile type. Decoration only | Config, VisualStyle | PlotBuilder |
| `PropBuilder` | The 3D props that are not tiles: gifts (the Blender gift meshes from `VisualStyle.Meshes`, loaded once with `AssetService:CreateMeshPartAsync`; parts as a fallback), beacon and its gold light beam (`BeaconBeam`), altars, mines, Echo, Warden | Config, VisualStyle, PartUtil | RoundService, GiftService, AltarService, WardenService, EnemyService |
| `PartUtil` | Part helpers: `SetMaterial` (material plus the style's MaterialVariant; use it instead of `.Material`), anchored `Fixture` for script-moved props, welded `Attach` for falling tiles, `MoveTo`, `PartsOf` | VisualStyle | PlotBuilder, PropBuilder, EnvironmentService, EnemyService, RoundService |
| `UnlockAnnouncer` | The one-line message the first time a feature unlocks | Config, TrialMath, DataService | RoundService, PlotService |
| `TileCrumble` | The only way a tile breaks: warn, then drop | Config | RoundService, PlayerHazardService, EnemyService |
| `EnemyService` | Plot hazards as hitboxes (sprite enemies) and small 3D models (Mine, Echo), driven by `EnemyLogic` state machines; publishes a `State` attribute (`Asleep` while sleeping). Fairness: spawns only on tiles away from the hub, keeps moving enemies out of it, sleeps at round start and after a respawn (`OnRespawn`: chasers return home), caps the count on small plots. Hits: client-reported touches (`Contact`, checked against the player's and the enemy's recent paths) plus its own 0.1 s check for anything unreported | Data, EnemyLogic, ContactMath, TileCrumble | PlotService, AltarService, PlayerHazardService |
| `SpriteService` | Gift Sprites (idle collectors) | Config, EnemyLogic | RoundService, PlotService |
| `PlotState` | Plot and per-player runtime types, the `Plots` / `OwnPlots` registries and the `Plots` folder, shared helpers (`SyncRound`, `MemberCount`, `TeleportToSpawn`, `TileUnder`, `RunningStates`). No rules, no loops; requires no plot service. | BigNum, Momentum, SurgeMath, TileGeometry | PlotService and the services split from it |
| `AltarService` | Altar shrines (roll, place, use, pay) and the False Beacons decoys | Data, Economy, EnemyService, PropBuilder, PlotState, AltarLogic | PlotService (round start) |
| `PlayerHazardService` | A player's body on a plot: knock-outs and falls, enemy hits and shields, revive markers, tile triggers underfoot (brittle, False Beacons, beacon touch via an injected handler; pads launch on the client), ability speed allowance, server-side position sampling for Momentum and the touch trail | Data, Badge, TileCrumble, EnemyService (`OnRespawn`), PlotState, DeathLogic, Momentum | PlotService (tick, wiring), Main |
| `WardenService` | The Warden boss round: boss prop, telegraphed slams, survival timer, win/lose with pity; bank, beacon and restart come from the round owner through `SetRoundHandlers` | Data, PropBuilder, PlayerHazardService, PlotState, WardenLogic | PlotService |
| `GiftService` | Gifts on a plot: every gift of the round placed at round start in its tile's pattern (`PlacePatterns`, the round's quota is that count), refills of lost gifts, golden and variant gifts, the waiting cap, validating and paying `CollectGift`, sprite collection, Golden Rush drops, Chain Idol; quota-reached goes to the round owner's handler | Data, Economy, Class, Prestige, Daily, Event, PropBuilder, PlotState, GiftMath, Momentum | PlotService |
| `RoundService` | A round from start to bank: begin (build the plot, reset per-round state, start enemies, sprites, altars, curses, the Warden), quota reached, collapse, raising the beacon, banking and the next round. Registers bank / quota / round handlers with Gift, Hazard and Warden services. | Gift, Warden, Hazard, Altar, Enemy, Sprite, Offer, Trial, PlotBuilder, TileGen, PlotState | PlotService |
| `PlotService` | Plot lifecycle: ring slots, plot state per player, party guests moving between plots, the 0.1 s plot tick (spawning, sprites, markers, meters, triggers, falls), remote wiring | PlotState, Round, Gift, Hazard, Enemy, Sprite, Event | Main |
| `VFXService` | The only server path to an effect: fires `PlayVFX` (id, position, own) to the plot's members and players within the cull radius; never creates instances | Config | GiftService, RoundService |
| `DebugService` | Studio-only playtest commands (`RunService:IsStudio()` guard) | Data, Economy, Offer | Main |
| `ScreenshotRig` | Studio-only, edit mode, driven from the MCP (no game code requires it): builds plots from fixed seeds, game lighting, a scale figure, gifts and the raised beacon, and returns the camera presets for `roblox-visual-verify` (`plot_topdown`, `plot_34`, `player_height`, `hub_close`, `gift_close`); adds `spire_view` on plots with a spire; `SetDepth` re-grades the scene to a Depth band; reports the viewport size (`Viewport`, `CheckViewport` warns when it differs from the baseline); `Teardown` restores Lighting | TileGen, PlotBuilder, PropBuilder, EnvironmentService | (MCP only) |

Plot services layer as `PlotState` <- `AltarService` / `PlayerHazardService` / `GiftService` / `WardenService` <-
`RoundService` <- `PlotService`. The lower ones call up only through handlers `RoundService.Start` registers
(`SetBeaconHandler`, `SetQuotaHandler`, `SetRoundHandlers`). Services never require `PlotService`; it injects handlers into them (`SetHitHandler`, `SetCollectHandler`,
`SetRushHandler`, `SetRestartHandler`, `SetPlotHandlers`) so dependencies stay one-directional.

### `src/client`

| Module | Owns |
| --- | --- |
| `ClientState` | Read-only mirror of server state + BindableEvents (`RoundChanged`, `Pickup`, `Died`...). Handles `StateSync`. |
| `MovementController` | Our character controller: input, floor raycasts, writes the root part; launches off bounce and lift pads on the frame you land; reports slide state. |
| `PoseController` | Drives R15 joints from `PoseMath` in PreSimulation (re-finding joints when the avatar replaces body parts); a pose state change shows on its frame, 12 fps steps within a state; disables Roblox animations. |
| `CollectController`, `AbilityController` | Send `CollectGift` / `UseAbility` (server validates). `CollectController` checks every frame and hides a gift on touch, bringing it back if the server does not take it. |
| `EnemyContactController` | Reports an enemy touch on the frame it happens (`EnemyContact`) and plays the stagger / knockback at once; `ClientState` swallows the server's confirmation of the same hit. Never decides damage. |
| `UIController`, `MenuController`, `OfferController`, `OfflineController`, `EventController`, `TutorialController`, `RoundController`, `DebugPanel` | HUD and menus built in code; read `ClientState`, never write game state. |
| `MenuTabs/*Tab` (`Items`, `Classes`, `Hazards`, `Embers`, `Shards`, `Trials`, `Daily`, `Party`, `Settings`) | One menu tab each: `Render(content, rerender)` draws it; buttons fire validated remotes. Required only by `MenuController`, the shell (panel, tab bar, open/close, re-render on state change). |
| `MenuTabs/MenuWidgets` | Label and button builders and the number format shared by the menu shell and tabs. No state. |
| `FeedbackController` | Juice: gift bob and prism cycle, pickup pops, tile warnings, death screen, surge meter. Calls `VFXController` for particle effects. |
| `VFXController` | The one client entry point for effects: `Play(name, cframe, { Own, Size })`, pooled copies in `Workspace/VFX`, `:Emit` bursts, light pulse, camera punch for your own big moments, budgets; plays what `PlayVFX` sends. |
| `VFXLibrary` | Builds the effect templates into `ReplicatedStorage/VFX` (client-local) from `Config.VFX` and `VisualStyle`. Called only by VFXController. |
| `EnemySprites`, `SpriteSheet` | Billboard sprite enemies: in-engine placeholder sheets from `SpriteShapes`, flipbook at 8-12 fps, telegraph glow and cue. |
| `EnvironmentController` | Tweens the colour grade (fog, ambient, tint, cloud sea tint) and swaps the skybox to the player's Depth band (`VisualStyle.BandLook`), drifts the cloud sea (one looping tween per layer); the player light and teal rim. |
| `PlotLocator`, `ArrowGuide`, `UIScaler` | Which plot am I on, gift arrow, viewport scaling; HUD guis use CoreUISafeInsets (below the Roblox top bar), only full-screen overlays use DeviceSafeInsets. |
| `UIKit` | The shared UI look (panels, Builder Sans fonts, buttons with press feedback and 44 px touch targets, currency colours) and `UIKit.Layout`, the named screen rows for top-centre messages. Owns no game state; every HUD controller builds on it. |

### Remotes (`src/remotes`)

`StateSync` is the server-to-client channel for state snapshots and events; `PlayVFX` (effect id, position, own) is the one
server-to-client channel for effects shown to other players and plot members (no server handler, nothing read from clients). Everything else is client-to-server
intent and is validated: `CollectGift`, `EnemyContact` (can only hurt the reporter, re-checked), `SlideState` (a flag only), `UseAbility`, `PurchaseUpgrade`, `PurchaseItem`,
`BuyTreeNode`, `BuyShardNode`, `Ignite`, `Ascend`, `Rupture`, `EquipClass`, `UnlockClass`, `ChooseOffer`, `ClaimDaily`,
`ClaimOffline`, `SetSetting`, `TutorialDone`, `ClientReady`, party remotes (`PartyInvite`, `PartyRespond`, `PartyLeave`,
`StartPrivateParty`), trial remotes (`StartTrial`, `AbandonTrial`, `RequestWeekly`) and Studio-only `DebugCommand`.
Banking, collapsing and any currency change have **no** remote: they happen from server-side state.

## Art tools (`tools/art/`, Python, not shipped)

`texlib.py` (seamless noise, normal maps, saving a set), `voidstone.py` (VoidStone), `painted.py` (VoidPaint, VoidGilt) draw the
MaterialVariant textures into `assets/textures/`; they are uploaded through Studio and their ids live in `default.project.json`
(MaterialService). `measure.py` measures a capture against the colour-grade targets (hue, saturation, accent share).

## Dependency rules

1. **`shared` requires only `shared`.** No client or server module, and no Roblox services or instances in the pure layer
   (`VisualStyle` and `Config` hold plain data and Roblox value types such as `Color3`, nothing else).
2. **`client` requires `shared` and `client`.** Never `server`.
3. **`server` requires `shared` and `server`.** Never `client`.
4. **Server services form layers and only call down:** `DataService` / `AnalyticsLog` -> `EconomyService` -> feature
   services (Prestige, Class, Offer, Trial, Party, Daily, Badge, Event, Pass, Leaderboard) -> world services (`VFXService`, `TileCrumble`,
   `PlotBuilder`, `EnemyService`, `SpriteService`) -> plot services (`PlotState` -> Altar / Hazard / Gift / Warden ->
   `RoundService`) -> `PlotService` -> `Main`. To call *up*, inject a handler.
5. **Decisions live in the pure layer.** A service reads state, asks a `*Math` / `*Logic` function, and applies the result.
   If you are writing an `if` about game rules inside a service, it probably belongs in `shared` with a test.
6. **Numbers in `Config`, colours and materials in `VisualStyle`.** No magic numbers, no hex values in scripts.
7. **Never trust the client.** Every remote validates type, range, rate and ownership on the server; anything that affects
   money, progress or damage is computed on the server (Momentum and Surge are mirrored there for anti-cheat).
8. **Currencies are `BigNum` strings,** never plain numbers.
9. **Studio-only code stays behind `RunService:IsStudio()`** (`DebugService`, `DebugPanel`, `ScreenshotRig`).
10. **No leaks:** connections are disconnected, temporary instances destroyed, loops are event-driven (the one 0.1 s
    plot tick is the deliberate exception).

## Oversized modules and proposed splits

`tools/check-size.sh` fails on any module over **600 lines** that is not in `tools/size-baseline.txt`, and a baselined
module may only shrink. Modules over 400 lines:

| Module | Lines | Problem | Proposed split |
| --- | --- | --- | --- |
| `shared/TileGen` | 390 | Split done: geometry and reachability in `TileGeometry`, shapes, launchers and bridges in `TilePieces`, placement rules in `TilePlacement`; what is left is generation order, spires and finalising. | Watch only. |
| `shared/Config` | 496 | Feel tables moved to `ConfigFeel` (fingerprint of the merged table unchanged). | Next split if it grows: `ConfigContent` (items, curses, enemies, classes), merged the same way. |
| `server/EnemyService` | 526 | Spawning and fairness, the per-type movement in one `step`, bolts, Hollow rot and reported contacts. | Split the per-type behaviour out of `step` (`SpriteEnemies`, `Enemies3D`) before the next enemy is added. |
| `client/FeedbackController` | 525 | Gift animation, pickup pops, tile warnings (with crack/drop effects and the fall fade), death screen and the surge meter in one controller. | `GiftFx`, `TileWarningFx`, `DeathScreen`, `SurgeMeter` behind a thin `FeedbackController`. |

## Known structure issues (for the next structure audit)

- `RoundService` (389) is the one place that knows the whole round; it is under the limit but is the next to watch.
- `EnemyService` repeats the "solid, GiftSpot tile" filter that gift spawning and altars also use: a shared `PlotQueries` helper would remove it.
- Gifts are three parts (cube, ribbon, bow) up to `Config.Props` detail limits, then a plain cube beyond 60 waiting gifts;
  golden gifts add a light up to 12. Plot part count was 142 at Depth 1 (budget 600): re-measure at high Depth.
- `EnemyService` (526) is next to split: see the table above.
- Tile layout polish: first pass on `tile-layout-polish`; whole-island rotation is deferred (see `docs/HANDOFF.md`).

## Working agreements

- **One branch per phase or feature**, small commits with clear messages, merge to `main` only when `tools/check.sh --tests`
  passes (the integration run too for anything touching `src/server` or `src/client`: `tools/check.sh --all`).
- **Before every commit:** the pre-commit hook runs StyLua (format check), Selene (lint) and the size check. Run
  `tools/check.sh --fix` to apply formatting.
- **Structure audit every 2-3 phases**, separate from the bug audit: duplicated systems, modules with mixed
  responsibilities, dependency-rule violations, oversized files. Propose refactors, do not add features.
- **Update this file** when a module is added, moved or split, and lower `tools/size-baseline.txt` when a file shrinks.
