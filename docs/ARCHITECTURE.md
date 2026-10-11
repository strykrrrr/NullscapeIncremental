# Architecture

**Updated:** 2026-10-10, on `rework` (M0/M1: core rebuilt to `docs/REWORK.md`; parked systems removed, history on `main`).

A map of the code in `src/`: what each module owns and who calls it. Update it in the same commit when you add, move or
split a module.

## Shape of the game

| Folder | Lives in Studio at | Runs on |
| --- | --- | --- |
| `src/shared` | `ReplicatedStorage/Shared` | both |
| `src/remotes` | `ReplicatedStorage/Remotes` (8 RemoteEvents) | both |
| `src/server` | `ServerScriptService/Server` (`Main.server.luau` + `Services/`) | server |
| `src/client` | `StarterPlayerScripts/Client` (`ClientMain.client.luau` + controllers) | client |

**Server-authoritative.** The client sends intent (`CollectGift`, `PurchaseUpgrade`, `Ignite`, `SlideState`), the server
validates and applies it and mirrors state back through `StateSync`. The client reads that mirror (`ClientState`) and draws.

**Layers:** pure logic in `src/shared` (unit-tested, no instances) → services / controllers (instances, remotes, timers)
→ entry points (`Main.server`, `ClientMain.client`). Shared modules never require services or controllers; services talk
only through public functions or handlers they register.

## Remotes
`StateSync` (server → client mirror), `ClientReady`, `CollectGift`, `SlideState`, `PurchaseUpgrade`, `Ignite`, `PlayVFX`
(server → client effects), `DebugCommand` (Studio only).

## Shared (pure)
| Module | Owns |
| --- | --- |
| `Config` | round, collect, economy, upgrades, Ignite and save numbers; merges `ConfigWorld` (tiles, props, beacon, environment, VFX) `ConfigFeel` (movement, Surge, slide, parkour, pose, contact) and `ConfigRun` (flow, districts, boons) |
| `RoundLogic` | the round state machine (Intro → Gathering → Collapsing → Banked / Failed), gift and golden counts, plot width, collapse order, golden slots |
| `GiftLayout` | where gifts go: centre lines of walkways, spread evenly over the plot |
| `EconomyMath` | gift value (whole numbers), Gold per golden gift, Stride speed, Magnet reach, Embers for an Ignite |
| `UpgradeMath` | upgrade cost curves and bulk buying |
| `ContactMath` | the server's position trail, path distance, what can be collected, pad launch speeds |
| `EdgeMath` | which stretches of a flat tile's edges face the void (rails and corner caps go only there) |
| `CameraMath` | camera framing per move, frame-rate independent smoothing, kick spring, shake curve (pure maths for CameraController) |
| `ParkourMath` | parkour rules: wall slide, vault / mantle / wall classification, wall run, wall jump, roll or stumble |
| `FlowMath` | the flow meter: move gains, chains, drain, stumble, fall, tiers and their Spark multiplier |
| `DistrictGen` | seeded rooftop districts: roofs, links (jump, wall run, drop, climb, turns), vaults, Sparks, dive edge, collapse order |
| `BoonMath` | boons: one slot per move, take / level / replace, rarity-weighted offers |
| `TileGen` / `TileGeometry` / `TilePieces` / `TilePlacement` | deterministic plot layouts and reachability |
| `MovementMath` / `CharacterController` / `SurgeMath` | the custom character controller, slide and Surge |
| `PoseMath` | the pose state machine: which state (idle, move, air, slide, skid, a parkour move...) the character is in |
| `ClipMath` | which Blender-made character clip each pose state plays (moves without their own borrow the nearest), its speed and fade |
| `BigNum` / `Formatter` | big numbers and how they are shown |
| `VisualStyle` | the palette, materials, tile looks, lighting |
| `AssetIds` | the art kit mesh ids, sizes and offsets (generated) |
| `ConfigVFX` / `VFXMath` | effect definitions and budgets |

## Server
| Module | Owns | Called by |
| --- | --- | --- |
| `Main.server` | start order | - |
| `DataService` | load, session-lock, autosave, `Snapshot`, `ClientReady` | everyone |
| `EconomyService` | paying Gifts/Gold, upgrades (`PurchaseUpgrade`), `Ignite`, `Stats` sync | GiftService, RoundService |
| `PlotService` | plot slots, join/leave, the 0.1 s tick, gameplay remotes | Main, DebugService |
| `PlotState` | plot and runtime types, registry, `SyncRound`, spawn point, tile lookup | plot services |
| `RoundService` | one round: build, intro, collapse, golden gifts, bank, fail, next round | PlotService |
| `GiftService` | placing gifts, collecting with the confirm window, golden placement | RoundService, PlotService |
| `HazardService` | position trail, speed sanity, falls, beacon touches | PlotService |
| `PlotBuilder` / `PropBuilder` / `PartUtil` / `TileCrumble` | building tiles, gifts and the beacon; tile warnings | RoundService, GiftService |
| `TileDressing` | art-kit trim rails, corner caps, undersides and pillars on flat tiles | PlotBuilder |
| `MeshKit` | MeshParts from the art kit (`AssetIds`), cached templates, block fallback; `PartSized` stretches per axis | PropBuilder, PlotBuilder, TileDressing, EnvironmentService |
| `EnvironmentService` | lighting and the void | Main |
| `VFXService` | the only way the server shows an effect | RoundService, GiftService |
| `DebugService` | Studio-only commands | Main |
| `TestDistrict` | Studio-only grey-box parkour course (milestone P1) | DebugService |

## Client
| Module | Owns |
| --- | --- |
| `ClientMain.client` | start order |
| `ClientState` | the read-only mirror of server state and the touch prediction |
| `MovementController` | the custom character controller loop, walk / sprint (hold Shift), slide (C / Ctrl), pads, FOV |
| `ParkourController` | world probes and the parkour moves inside the movement loop (wall run, vault, mantle, roll, stumble) |
| `PoseController` | animates the character: pose state -> clip, every frame (no procedural poses) |
| `ClipPlayer` | the character clips' AnimationTracks on one Animator: preloading, crossfades, playback speed, holding one-shots |
| `CollectController` | touching gifts on the frame you reach them |
| `HUDController` | Depth/quota panel, currencies, message row, round summary, nearest-gift marker |
| `ShopController` | the three upgrades and Ignite |
| `FeedbackController` | gift bob, pickup pops, tile warnings, slide dust, Surge meter, the fall overlay |
| `CameraController` | the game's own third-person camera: orbit input, framing per move (CameraMath), follow, collision, shake, kicks, tilt, FOV, blur |
| `SoundController` | sound effects from `Config.Sounds` (chained pickup pitch, golden, collapse, bank, fall) |
| `VFXController` / `VFXLibrary` | pooled effects |
| `EnvironmentController` | fog tint by Depth, the player light |
| `PlotLocator` / `UIKit` / `UIScaler` | helpers |
| `DebugPanel` | Studio-only buttons |

## Animation pipeline (character clips)
Clips are authored in Blender from code in `assets/anims/blender/` (one module per clip, built by `review.build`), exported
as `.rbxanim` to `assets/anims/export/` (git-ignored), converted to KeyframeSequence `.rbxmx` by
`tools/anim/rbxanim_to_rbxmx.py` (which also scales root motion to R15 leg length), uploaded as Animation assets by
`tools/art/upload.py` (all at once: `tools/anim/publish_all.ps1 <userId>`), and their ids go in
`Config.Clips.Ids`. A changed clip needs a new upload (Open Cloud cannot update animation content) and a new id.
