# Project guide for Claude Code

Roblox incremental game inspired by Nullscape (fan game). Design: `docs/design-plan.md`. Art direction: `docs/style-guide.md`. Read both before large changes.

**Session start:** read `Nullscape Incremental.md` in the Obsidian vault (`C:\Users\teres\OneDrive\Documents\Obsidian Vault`) first and follow its read order; if the vault isn't reachable, start from `docs/HANDOFF.md`. At the end of a session, add one line to the note's session log and tick off finished "Next up" items.

**Short prompts:** the user writes short, casual requests and wants them raised to a full brief. Before acting, restate the request in 3-5 lines: the goal, the systems and skills involved, the style-guide constraints, and how it will be checked. Then carry on without waiting, unless it is ambiguous and expensive to redo. For VFX, `docs/reference/vfx-references.md` is the quality bar; for animation, the `roblox-animation` skill and `docs/reference/animations/`.

## Project facts
- Rojo project: files in `src/` are the source of truth. Never edit scripts directly in Studio; edit files and let Rojo sync.
- Never leave mockups or test builds in `Workspace` (they render in every play-test): put them in `ServerStorage/_StudioMockups` and list them in `docs/PLACE_MAP.md`.
- Roblox Studio is connected over MCP: use it to inspect the place, play-test and read the console.
- Character rig is **R15**, animated procedurally by `PoseController` + `PoseMath` (Roblox default animations are disabled). Movement is custom (`MovementController`, `CharacterController`); the Humanoid only handles health.
- Numbers use the project's own `BigNum` (mantissa;exponent strings). Never store currencies as plain numbers.
- Colours, materials and lighting come only from `ReplicatedStorage/Shared/VisualStyle`.
- `DebugService` / `DebugCommand` must stay Studio-only (`RunService:IsStudio()`).
- Nothing copied from Nullscape: no assets, sounds, names or sprites. Mechanics may be inspired, art and names must be original.

## Working rules
1. Inspect the relevant files and instances before changing anything. Reuse existing modules, remotes, UI and folders; don't create replacement systems or duplicate functionality.
2. Before changing an existing system, explain what it does now and what you'll change.
3. If a request conflicts with the architecture, stop and report:
   "Current architecture:" / "What conflicts:" / "Recommended solution:", then implement the safest minimal solution unless told otherwise.
4. Server-authoritative: never trust the client for currency, rewards, purchases, progression or damage. Validate every RemoteEvent/RemoteFunction argument on the server (type, range, rate, ownership). Avoid unnecessary remotes.
5. Code quality: clear names, small functions, ModuleScripts for reusable logic, typed Luau where useful, config in `Config`, no magic numbers, no giant scripts, no unnecessary polling loops, event-driven where possible.
6. Clean up: no dead code, debug prints, temporary parts or test objects left behind. Disconnect connections and destroy temporary instances.
7. Don't expand scope beyond the task without asking.

## Process for every task
1. Inspect. 2. Identify the architecture. 3. Explain the smallest approach. 4. Implement. 5. Check for Luau and runtime errors (play-test via MCP, read the console). 6. Verify it's connected to the existing game. 7. Summarize: what changed, files changed, how it works, what to test in Studio.

## Audit checklist (when asked to audit)
Luau errors, server/client authority, exploitable remotes, duplicated systems, unnecessary loops/connections, memory leaks, race conditions, respawn/reset behaviour, multiplayer edge cases, performance, mobile/UI issues, architecture that blocks future features. Fix only real issues; report critical fixes, non-critical fixes, remaining concerns, files changed and what to test.

## Art, VFX and animation
- Follow `docs/style-guide.md`: palette meaning (warm = reward, teal = player, red = danger, plum = curse), approved materials only, one focal point per asset, readable at gameplay distance.
- Before an important asset, animation or effect: write a short brief, then build silhouette → proportions → forms → materials → detail. Review at close, gameplay and icon distance.
- VFX: anticipation → buildup → release → impact → dissipation; Emit bursts, pooled, cleaned up, safe to trigger repeatedly with many players.
- Animation style: strong key poses, 12 fps stepped updates for actions, torso lean carries speed, legs glide rather than step; smooth only between states.
## Architecture rules (keep the codebase from tangling)
- One owner per responsibility. Before adding code, find the module that owns that job and extend it. Never create a second system for the same thing (e.g. two places that spawn gifts or change currency).
- Dependency direction: client controllers → shared logic; server services → shared logic. Shared modules never require services or controllers. Services talk to each other only through their public functions or signals, never by reaching into each other's internals.
- Pure logic (math, rules, generation) lives in src/shared as small testable modules with no Instances or side effects. Services only orchestrate: validate, call pure logic, apply results.
- Size limits: aim for modules under ~400 lines and functions under ~50 lines. If a change would push a module past ~600 lines, split it by responsibility first (e.g. PlotService → PlotBuilder, GiftSpawner, CollapseController, BeaconController), then make the change.
- All tuning numbers in Config, all colours/materials in VisualStyle. No magic numbers in services or controllers.
- Remotes: one file per remote in src/remotes, each with one server handler that validates input. No new remote without checking an existing one can't do the job.
- Every public module starts with a short header comment: what it owns, what it must not do, and who calls it.
- Keep docs/ARCHITECTURE.md up to date: one line per module (what it owns) and the dependency rules. Update it in the same change as any new module, split or rename.
- Delete dead code in the same change that replaces it. No commented-out code, no "v2" copies.