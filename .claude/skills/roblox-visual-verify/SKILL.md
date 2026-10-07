---
name: roblox-visual-verify
description: Screenshot-based visual verification for this Roblox game using fixed camera presets and fresh-context reviewer subagents. Use this after ANY change that affects what the player sees — tiles, models, map, lighting, UI, VFX, animation — and before reporting visual work as done, even if the user didn't ask for a review. Also use when the user says something "looks bad", "looks off", "is too dark", or asks to compare against references.
---

# Visual verification

The builder is biased toward its own work, so it must not grade itself. Visual work is only "done" after a fresh-context reviewer has compared screenshots against the style guide and references.

## Camera presets
Use the Studio-only `ScreenshotRig` (create it in `src/server/Services/DebugService` or a sibling Studio-only module if missing; gate with `RunService:IsStudio()`). Every shot is a named, repeatable camera so before/after comparisons are fair.

| Preset | Camera | Checks |
| --- | --- | --- |
| `plot_topdown` | High above the plot centre, looking straight down | Layout, spread, gaps, reachability at a glance |
| `plot_34` | 45° elevated, from the spawn hub side | Overall composition, height variation |
| `hub_close` | 12 studs from the spawn hub | Hub and beacon detail, bevels, z-fighting |
| `player_height` | Eye level (≈5 studs) at spawn, facing the farthest tile | Scale: do tiles, gifts and gaps read right for a character? |
| `gift_close` / `gift_60` | 8 studs and 60 studs from a gift | Close quality and gameplay-distance readability |
| `enemy_60` | 60 studs from each enemy type | Silhouette and threat readability |
| `collapse_mid` | `plot_34` during a collapse | Glow/crack/drop readability, beacon column |
| `ui_full` | Gameplay view with HUD | UI layout, overlaps, safe area |

Add presets when a new area or asset type appears. Edit-mode screenshots are reliable; for play-mode states, pose the scene in edit mode via a Studio-only setup function (spawn a collapse state, place enemies) rather than relying on live play captures.

## Process
1. Capture the relevant presets **before** the change (baseline) and **after**.
2. Spawn a reviewer subagent with **fresh context**. Give it only: the after (and before) screenshots, `docs/style-guide.md`, the relevant `docs/reference/` images and notes, and the brief for the asset/area. No conversation history, no code.
3. Ask it to return a numbered list of problems, each tagged **critical / should-fix / nitpick**, judged in priority order: silhouette → composition → readability → materials/colour → animation/VFX → detail. Also ask: "Does this look like one coherent game?"
4. Fix critical and should-fix items, re-capture, and re-review with a new fresh subagent. Stop when no criticals remain and should-fix items are addressed or explicitly deferred.
5. Report to the user with the final screenshots and any deferred items.

## Common failures to check every time
- Character or play area too dark against the void (player must always read clearly).
- Default Roblox look leaking in: default materials, baseplate, sky, grey parts.
- Scale wrong at `player_height` (tiles too small, gifts too tiny).
- More than one glowing element per asset; neon larger than the focal point.
- UI under the Roblox top bar or panels overlapping.

## Lessons (append here when something goes wrong, with the reason)
- Edit-mode `require` in Studio MCP calls keeps the old module after Rojo syncs new source, so the rig ran stale PlotBuilder/TileGen. Rule: run `ScreenshotRig` from fresh clones: clone `ReplicatedStorage.Shared` in place of the original (move the original to ServerStorage) and clone `Server.Services`, require the clone's `ScreenshotRig`, then destroy the clones and put `Shared` back in the same call.
- A cloned rig module alone cannot require its siblings. Rule: always clone the whole `Services` folder, also for `Teardown`.
- `screen_capture` calls time out when sent in parallel. Rule: capture one preset at a time.
- Studio draws a skeleton gizmo over an R15 dummy even without joints. Rule: the rig uses a plain-part 5-stud figure with the game's player light and teal rim.
- The game's void lighting makes plot_topdown / plot_34 very dark from 300+ studs (dense atmosphere). Judge layout on them, colour on player_height and close presets.
- Round-1 before/after shots were taken at different Studio window sizes, so the after plots looked smaller. Rule: pass the baseline's `Viewport` to `ScreenshotRig.Setup` / `CheckViewport` before every capture and stop on a Warning; record the viewport in the review's `manifest.json`.
- The first `screen_capture` after a camera move often times out or comes back before Future lighting settles (dark, lights missing). Rule: capture every preset twice and keep the second.
- The Studio viewport size changes on its own (Studio's side panels, e.g. the assistant or a plugin's floating panels, open and close), so a baseline size can drift mid-session. Rule: check `ScreenshotRig.CheckViewport(baseline)` right before each capture set; if it changed, re-shoot the before set at the new size (stash the asset changes so Rojo syncs main's code, keep the rig changes).
- Before trusting a rig run, confirm Rojo synced: grep a new symbol in the module's `Source` from `execute_luau`. If it is missing, the Rojo plugin is disconnected (the server can be up while the plugin is not); ask the user to click Connect.
- Judge the colour grade with numbers too: `python tools/art/measure.py shot.jpg` (world/void hue and saturation, accent share). The empty `Sky` renders the engine's night sky, which makes the void read near-fully saturated blue whatever the Atmosphere colour is.
