# VFX

**Updated:** 2026-10-05 (branch `vfx-pass`). How effects are built and played, and the brief for each effect. Art rules
live in `docs/style-guide.md` ("VFX language"); this file is the implementation and the briefs.

## System

| Piece | Where | Job |
| --- | --- | --- |
| `ConfigVFX` (`Config.VFX`) | `src/shared` | Texture library, budgets, one data definition per effect (layers, counts, timing, light, camera). Colours are palette key names. |
| `VFXMath` | `src/shared` | Pure rules: distance falloff, Reduce Effects, live-particle budget, definition queries. Unit-tested. |
| `VFXLibrary` | `src/client` | Builds a template per effect into `ReplicatedStorage/VFX` (client-local, colours from `VisualStyle`). |
| `VFXController` | `src/client` | The one entry point: `Play(name, cframe, { Own, Size })`. Pools copies in `Workspace/VFX`, bursts with `:Emit`, pulses the light, punches the camera, returns the copy after `Life`. Listens to `PlayVFX`. |
| `VFXService` | `src/server/Services` | `Play(id, position, owners, exclude)`: fires `PlayVFX` to the plot's members (`own = true`) and anyone within the cull radius. Never creates instances. |
| `PlayVFX` | `src/remotes` | The one server-to-client effect remote: `(effectId: string, position: Vector3, own: boolean)`. No server handler: clients only receive. |

- **Your own pickups** play straight from the `Pickup` StateSync event the client already gets (the server excludes you from `PlayVFX`), so there is no extra message and no wait.
- **Plot events** (collapse start, bank) go to every member through `PlayVFX` with `own = true`; only those get camera feedback.
- **Tile crack and drop** need no network: the client already sees the replicated `Crumbling` and `Solid` attributes (FeedbackController).
- **Budgets** (`Config.VFX.Budget`): 1,500 live particles per client (bursts are trimmed, never queued); other players' effects at 50% beyond 80 studs from the camera and skipped beyond 200 (the server does not send them). Reduce Effects halves counts, drops `Secondary` layers and camera feedback.
- **Pool:** at most `PoolPerEffect` (16) copies per effect. If every copy is still playing, the new burst is skipped, so 20 rapid triggers or 8 players at once stay bounded.
- **Style rules are tested** (`tests/VFX.spec.luau`): every effect stays under its style-guide particle cap and inside the Event timing class, its `Life` covers every layer, textures come from the library, directional layers keep SpreadAngle at 30 or less (360 degree bursts only on pickups), fast particles have Drag, at least one core layer survives Reduce Effects, and FOV punches are 4 degrees or less.
- **Textures:** engine built-ins stand in for the shared library (`Config.VFX.Textures`) until our own set is uploaded; swap the ids there only.

## Briefs

Timeline = anticipation, buildup, release, impact, dissipation (seconds from Play).

### Normal gift pickup (Micro, 0.3 s, reward cream/amber, max 8)
Goal: a tiny, satisfying "got it" pop that never clutters a fast chain of pickups.
- Timeline: release 0 (white core flash + cream ring pop), impact 0 to 0.1 (6 amber dots burst out), dissipation 0.1 to 0.3 (dots decelerate, shrink and fade).
- Components: core (soft dot, near-white, 1), ring (cream, 1, secondary), dots (amber, 6). No light, no camera.
- Direction: 360 degree burst (pickups are the one exception), Drag 6, small upward lift.
- Not possible: the squash; the server removes the gift the moment it is collected.

### Golden gift pickup (Action, 0.5 s, gold, max 14)
Goal: clearly bigger and warmer than a normal pickup; reads as "valuable" from across the plot.
- Timeline: release 0 (white flash + gold light pulse), impact 0 to 0.15 (gold ring, 10 stars spin out), dissipation to 0.5 (stars fall slightly and fade, light fades by 0.35).
- Components: core (white, 1), ring (gold, 1, secondary), stars (4-point, gold, 10), glow (gold soft dot, 2, secondary), light (gold, short).
- Direction: 360 degree burst, Drag 6, mild gravity.

### Collapse start (Event, 1.6 s, Ember Core, max 60)
Goal: "the island is waking up and breaking": the beacon pulses and heat rises across the plot.
- Timeline: anticipation 0 (white core at the hub), buildup 0 to 0.1 (two ember rings expand), release 0.05 (12 sparks shoot up from the hub), impact 0.15 (40 embers lift off the ground around the hub), dissipation to 1.6 (embers rise slowly and fade).
- Components: core (1), rings (2, secondary), sparks (hard spark, 12, VelocityParallel, spread 20), embers (soft dot, 40, Area box around the hub), ember light, camera FOV punch 2 (members only).
- Direction: up. The edge-tile cracking itself is the tile crack effect, which starts as each tile is warned.

### Tile crack and drop (Action, 0.6 s each, stone + ember edge, max 10 per tile)
Goal: every falling tile announces itself with a crack and leaves with a shard burst, cheap enough for a whole collapse.
- Crack (when the warning starts): grit flecks jump from the tile top (stone, 2), one ember spark (secondary). Area box = the tile footprint.
- Drop (when the tile stops being floor): stone shards burst up and fall (shard, 5, rotating), a stone dust puff (secondary), one ember spark (secondary); the tile then fades out over 1.2 s as it falls (client-side `LocalTransparencyModifier`).
- Direction: up, spread 30, strong gravity on shards.

### Bank at beacon (Event, 1.3 s, amber, max 40)
Goal: the payoff moment: the lantern flares, a beam shoots up, sparks fountain, and the Gold counter ticks up in the HUD.
- Timeline: anticipation 0 (white flare in the lantern + amber light), buildup 0 to 0.1 (amber glow), release 0.08 (14 streaks shoot straight up), impact 0.1 to 0.2 (amber ring, 16 sparks fountain up and fall), dissipation to 1.3 (light and sparks fade).
- Components: core (1), glow (2, secondary), beam streaks (hard spark, 14, VelocityParallel, spread 4), ring (1, secondary), sparks (16, spread 30, gravity), amber light, camera FOV punch 3 (members only).
- The Gold count into the HUD is the existing round summary / currency UI.
