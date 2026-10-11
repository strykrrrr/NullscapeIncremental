# Start here (any Claude session, any account)

Five minutes to be useful without breaking anything. Read this whole page first.

## 1. What this is
A Roblox incremental game inspired by Nullscape (all art and names our own). Code is Rojo + Luau in `src/`.
The game was rebuilt in October 2026 on branch **`rework`**: the spec is `docs/REWORK.md`, the code map is
`docs/ARCHITECTURE.md`. Everything on `main` and the older branches is the pre-rework game: reference only.

The round: sweep a floating plot for gifts → at the quota the beacon rises and the plot collapses from the edges →
grab golden gifts → touch the beacon to bank → Depth +1. Spend Gifts on three upgrades; Ignite after Depth 15.

## 2. Who does what
| Who | Works on | Where |
| --- | --- | --- |
| **Lead session** (the user's main account) | branch `rework`, merges everything | folder `NullscapeIncremental-rework` |
| **Assist account** | one task card at a time from `docs/TASKS.md` | its own branch `rework-<task>` and folder |
| **UGC account** | Roblox UGC items only, never this game's repo | its own folder outside this repo |

If you are not sure which one you are: you are an **assist**. Ask the user.

## 3. Rules that keep the project from breaking (each one was learned the hard way)
1. **Never work in a folder another session uses.** New branch + new folder:
   `git fetch origin && git worktree add ..\NullscapeIncremental-<task> -b rework-<task> origin/rework`
   (a cloud session: clone the repo and `git checkout -b rework-<task> origin/rework`).
2. **Before you start:** `git status`. Uncommitted changes you did not make → stop and tell the user.
3. **Never** `checkout`, `pull`, `reset`, `stash` or `clean` in someone else's folder. Never commit to `rework` unless
   you are the lead. Never merge to `main`.
4. **Only what your task card says.** No new systems, remotes or currencies; parked systems stay parked (`docs/REWORK.md`).
5. **Studio:** nothing made by hand in Studio counts. Code lives in `src/`; art comes from scripts (`assets/blender`) and
   ids in `src/shared/AssetIds.luau`. Never leave test objects in `Workspace`. After Rojo connects, click **Accept**
   and check the Studio source actually changed before you trust a play-test. If the Rojo panel will not connect (it
   can draw blank), run `tools\studio-sync.ps1` on the PC and load the printed `rbxasset://` name with
   `tools/studio-sync.luau` in Studio's Edit data model: it replaces the game's code with `src/` exactly.
6. **Secrets:** `ROBLOX_API_KEY` is an environment variable. Never print it, log it, or put it in a file or a command.
7. **Checks before you push:** `tools/check.sh --tests` (StyLua, Selene, sizes, unit tests). On the user's PC run
   `C:\Users\teres\Downloads\rw-sync.ps1` in the lead folder only; assists run `bash tools/check.sh --tests` in theirs.
8. **When you finish:** commit, push your branch, add one line to the Obsidian vault note `Session Log`
   (`C:\Users\teres\OneDrive\Documents\Obsidian Vault`), and tell the user the branch name. The lead merges.

## 4. How the user talks
Short prompts. Turn each into a 3-5 line brief (goal, files, constraints, how you'll check it), then do it. The user
judges by eye in Studio against Nullscape, so visual work ends with screenshots, not with "done".

## 5. The first message to paste into a new account
```
Read docs/START_HERE.md in github.com/strykrrrr/NullscapeIncremental (branch rework), then take the top open card in
docs/TASKS.md that says "assist". Work only on your own branch. Tell me the branch name when you're done.
```
