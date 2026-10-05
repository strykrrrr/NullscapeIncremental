---
name: roblox-ship-check
description: The mandatory pre-commit gate for this Rojo project — rojo build, Luau tests, selene lint, StyLua format, file-size check — plus play-test and console check via the Roblox Studio MCP. Use this before every commit, before saying any task is done, after any refactor, and whenever the user asks to check, test, verify or audit code.
---

# Ship check

Nothing is "done" until this passes. Run from the project root.

## The gate (in order, stop and fix on first failure)
1. **Build:** `rojo build -o build.rbxl` — catches broken files and project mapping errors in seconds. Delete the output after.
2. **Tests:** `tools/run-tests.sh` (unit) and `tools/run-tests.sh --integration`. All green. If the Luau CLI is missing, install it (official luau-lang releases, or via the project's toolchain manager) rather than skipping tests.
3. **Lint:** `selene src` — no errors. Fix warnings in files you touched.
4. **Format:** `stylua src` then confirm `stylua --check src` passes.
5. **Size:** no module over 600 lines; if one is, split it by responsibility first (see CLAUDE.md architecture rules).
6. **Play-test via Studio MCP:** start play, exercise the changed feature, read the console. Zero new errors or warnings.
7. **Visual work:** run `roblox-visual-verify`.

If a tool isn't installed, set it up once (Rokit/Aftman or official releases), add it to the project's tool config, and note it in `docs/ARCHITECTURE.md`.

## Report format
- What changed, files changed, how it works, what the user should test in Studio, and the gate results (pass/fail per step).

## Lessons (append here when something goes wrong, with the reason)
- BindableEvent strips metatables: BigNum values passed through BindableEvents arrive as plain `{m, e}` tables. BigNum.new re-wraps them; never assume a BigNum survives a Bindable.
