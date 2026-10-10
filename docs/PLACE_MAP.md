# Place map (Roblox Studio, `Place1.rbxl`)

**Updated:** 2026-10-06 (MaterialService added on `models-pass`). Walked from the Edit DataModel with Studio connected over Rojo (depth 3, repeated siblings collapsed).

Rojo syncs only `src/`. Everything marked **[Studio-only]** exists solely in `Place1.rbxl`.

## Summary

The place is almost empty on purpose: the game is built by code at runtime. **There are no hand-built models, maps, UI or
sounds in the place.** Plots, props, enemies, the void floor, debris, lighting values and all UI are created by scripts, so
losing the place file loses very little (see "Studio-only assets" at the end).

## Workspace

| Instance | Notes |
| --- | --- |
| `Camera`, `Terrain` | Defaults, empty terrain. **[Studio-only]** (nothing to preserve) |
| *(at runtime)* `Plots/<name>_Plot` | One Model per player plot, built by `RoundService` / `PlotBuilder` (about 140 parts at Depth 1). |
| *(at runtime)* `VoidFloor`, `VoidDebris` | Created by `EnvironmentService`. |

## ReplicatedStorage

| Instance | Class | Source |
| --- | --- | --- |
| `Shared` | Folder, 37 ModuleScripts | **[Rojo]** `src/shared` (see `docs/ARCHITECTURE.md`) |
| `Remotes` | Folder, 29 RemoteEvents (`StateSync`, `PlayVFX`, `CollectGift`, `EnemyContact`, `ChooseOffer`, `PurchaseUpgrade`, ... `DebugCommand`) | **[Rojo]** `src/remotes` |
| `VFX` | Folder of effect templates, **runtime and client-local only** (built by `VFXLibrary`; pooled copies play in `Workspace/VFX`). Not in the saved place. | code (`Config.VFX`) |

## ServerScriptService / ServerStorage

| Instance | Notes |
| --- | --- |
| `ServerScriptService/Server` | Folder: `Main` (Script) and `Services` (31 ModuleScripts) **[Rojo]** `src/server` |
| `ServerStorage` | Empty |

## StarterPlayer / StarterGui / StarterPack

| Instance | Notes |
| --- | --- |
| `StarterPlayer/StarterPlayerScripts/Client` | Folder: `ClientMain` (LocalScript), 21 controller ModuleScripts and `MenuTabs` (Folder, 10 ModuleScripts) **[Rojo]** `src/client` |
| `StarterPlayer/StarterCharacterScripts` | Empty |
| `StarterGui`, `StarterPack` | Empty. All UI is built in code by the controllers. |

## Lighting

| Instance | Notes |
| --- | --- |
| `Sky`, `SunRays`, `Atmosphere`, `Bloom`, `DepthOfField` | Template leftovers **[Studio-only]**. `EnvironmentService.Start` removes template scenery and reconfigures lighting from `VisualStyle` at runtime (it creates `VoidAtmosphere`, `VoidBloom`, `VoidColor`, `VoidSky`), so these values are not the ones players see. |
| Saved values | `Brightness 3`, `Ambient` and `OutdoorAmbient` 70,70,70, `ClockTime 14.5`. The in-game values come from `VisualStyle.Lighting` (Ambient 110,124,168; OutdoorAmbient 150,166,214; Atmosphere density 0.38). |

## MaterialService

| Instance | Notes |
| --- | --- |
| `VoidStone` (Slate), `VoidPaint` (SmoothPlastic), `VoidGilt` (Metal) | MaterialVariant **[Rojo]** `default.project.json`; textures drawn by `tools/art/*.py` and uploaded (ids in the project file). Parts get them through `PartUtil.SetMaterial`. |

## SoundService, Teams

Empty. Sounds are placeholders created in code (`EnemySprites` cue tones); there are no audio assets yet.

## Studio-only assets (must survive in the place file)

1. The template `Lighting` children above (disposable; the code replaces them).
2. `Terrain` (empty).

3. `ServerStorage/_StudioMockups` (found 2026-10-09 in `Workspace`, moved there so it no longer renders): `VoidProps` (altar
   and gift mockups), `VoidFloor` (a 4096-stud pixel-camo floor at y=30), `VFX_Showcase` (5 effect mockups),
   `VoidIslandTile` (a checker-top island), plus seven Studio-only MaterialVariants they use (`VoidWall`, `VoidChecker`,
   `VoidGranite`, `VoidBrick`, `VoidCheckerFlat`, `VoidCheckerPx`, `VoidCamoPx`). Reference only, not used by code.

The Rojo-managed MaterialVariants are listed above; their textures are uploaded image assets, and their source PNGs
are in `assets/textures/`. List any imported meshes or sounds here and prefer storing them as Rojo-managed files.
Mockups built in Studio go to `ServerStorage/_StudioMockups`, never `Workspace` (they render in every play-test).
