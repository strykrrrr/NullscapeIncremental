---
name: project-map
description: Cheap orientation for new sessions — read and keep up to date two compact maps (docs/ARCHITECTURE.md for code, docs/PLACE_MAP.md for the Roblox Studio place) instead of crawling files or the Studio tree. Use this at the START of every new session before exploring, whenever you need to find where something lives, and after any change that adds, removes, renames or moves modules or Studio instances.
---

# Project map

Goal: a new session understands the project from two short files, not by reading every script or walking the whole DataModel. That saves context and avoids guessing.

## At session start
1. Read `CLAUDE.md`, `docs/ARCHITECTURE.md` and `docs/PLACE_MAP.md`. Do not open other files until the task needs them.
2. If either map is missing or older than the latest commit touching `src/` (check `git log -1 --format=%cd -- src` vs the map's "Updated" line), regenerate it (below) before working.

## Finding things cheaply
- Code: search before reading (`rg -n "FunctionName" src`), then open only the matching file and only the relevant range.
- Studio place: use the Studio MCP's targeted tools (`search_game_tree` with a path/class filter, `script_search`, `script_grep`, `inspect_instance` on one instance) instead of dumping the whole tree.
- Never paste full file contents or full trees into the conversation when a summary or line range answers the question.

## docs/ARCHITECTURE.md (code map)
Keep it under ~250 lines. Sections:
- **Updated:** date + short commit hash.
- **Layers and dependency rules** (from CLAUDE.md, short).
- **Module table:** one line per module — path, what it owns, who calls it, line count. Flag modules over 400 lines.
- **Remotes:** one line per remote — name, direction, payload, server validator.
- **Data:** save schema version and top-level fields.
- **Known issues / TODO:** short list (e.g. tile layout polish pass pending).
Regenerate by listing `src/` files with line counts and reading each module's header comment (first ~10 lines), not whole files.

## docs/PLACE_MAP.md (Studio place map)
Rojo only syncs `src/`. Anything built directly in Studio (maps, models, UI, lighting, sounds, templates) lives only in `Place1.rbxl` — this map makes it visible.
Keep it under ~200 lines:
- **Updated:** date.
- Per service (Workspace, ReplicatedStorage, ServerStorage, StarterGui, Lighting, SoundService): top 2–3 levels of children with class, child count, and a tag **[Rojo]** or **[Studio-only]**.
- Collapse repeated siblings ("Tile_Plain ×14").
- Lighting and Atmosphere key values.
- List every **Studio-only** asset folder — these must be backed up via the place file (or moved into Rojo-managed files over time).

Generate it with one MCP `execute_luau` call that walks services to depth 3, collapses duplicates by name+class, and returns a compact text summary; write the result to `docs/PLACE_MAP.md`. Do not return per-part properties.

## After changes
Update the relevant map in the same commit as the change. Stale maps are worse than none.

## Lessons (append here when something goes wrong, with the reason)
- (empty)
