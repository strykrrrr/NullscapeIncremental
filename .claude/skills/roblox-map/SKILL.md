---
name: roblox-map
description: Generate, change and verify the procedural plot/tile layout for this game (TileGen, PlotBuilder, PlotService geometry) — plus-shaped islands on pillars, heights, gaps, bounce pads, ramps, rails, spires, collapse order. Use this whenever touching tile generation, plot layout, map pieces, reachability, spawn hub or beacon placement, or when the user says the map/tiles look wrong, too small, too flat, or unlike Nullscape.
---

# Map and tile generation

Read `docs/style-guide.md` (shape language, scale chart) and `docs/reference/README.md` (gameplay notes) first. Layout follows the references' *structure and scale*; visuals follow the style guide.

## Design rules
- Base unit: plus-shaped island — centre pad 14–20 studs, 2–4 arms 20–48 long, wide (10–14) and narrow (6) variants, each on its own tapered pillar into the void.
- Islands at mixed heights with gaps, crossed by jumping, bounce pads, beams and later rails. Moving around the plot is light platforming, not walking on a floor.
- Spawn hub: distinct raised square with an emblem; the beacon rises there during the collapse.
- Pieces unlock by Depth (see `Config`): ramps/steps, bounce pads, mines, ice lanes, rails, spires.
- A guaranteed starter island next to the hub, reachable with a normal jump, before random placement.

## Generation pipeline: GENERATE → SPEC → BUILD → VERIFY
1. **Generate** a pure-data layout in `TileGen` (shared, no Instances): pieces with position, size, height, type, connections. Seeded and deterministic.
2. **Spec check** the data with the movement numbers read from `Config` (jump height, double jump, run/slide speed, gravity). Label every number with its source; list any guessed values in the report.
3. **Build** geometry from the data in `PlotBuilder` using `roblox-models` rules.
4. **Verify** with the checks below and `roblox-visual-verify` (`plot_topdown`, `plot_34`, `player_height`).

## Measurable checks (all must pass; run as tests over ≥1,000 seeds)
1. Every piece reachable from the hub, and the hub reachable back from every piece.
2. No floating decoration or unsupported pieces (every island has a pillar).
3. Every walkable top is actually standable (flat enough, wide enough for the character).
4. No high ground nobody can reach; no places reachable that shouldn't be.
5. No pockets the player can fall into and never climb out of (other than the void).
6. No parts intersecting each other.
7. Gaps within the jump envelope with a safety margin; no gap that needs a pixel-perfect jump at base stats.
8. At least one gift-capable tile on every plot.
9. Piece and part counts within budget; generation time within budget.
Never clamp around invalid maths (NaN, negative sqrt in arc solves): treat "no valid solution" as "this placement is invalid" and try another.

## Collapse
Tiles glow → crack → drop, edges inward, with a short warning before each drop. The beacon tile and the route back to it collapse last.

## Lessons (append here when something goes wrong, with the reason)
- makeLauncher crashed 3% of plots with `math.clamp max < min`: a NaN from an unreachable arc solve. Rule: reject the placement instead of clamping.
- Some plots had no gift tiles: no island fit beside the hub. Rule: always place the guaranteed starter island first.
- Plots read as one flat grid: every gap was 5-7.5 studs, islands only 4 apart, arms of neighbours ran parallel. Rule: one planned link per island (gap sized to its rise via JumpReach, facing overlap capped), and every other piece pair keeps Clearance, or ParallelClearance when side by side (tests enforce both).
- Depth 1 plots were nearly flat because JumpRise was well under the real jump apex (~7.4). Rule: derive height steps from the jump arc, and give every non-level link a minimum rise so heights read.
- A spire built island-by-island stepped sideways into a diagonal line. Rule: build structures (spires) as one group with their own geometry, exempt from inter-island spacing among themselves.
- Round 1 still read as a grid: level links and arms meeting tip to tip on one line looked like one walkway, and many islands linked straight to the hub crowded it. Rule: every link changes height (JumpRiseMin), never joins two long pieces end to end, the hub takes at most HubLinks links (one per side) and everything else keeps HubClearance from it.
- A plain jump only crosses ~9 studs and a bounce pad (BounceVelocity 70) ~12, so "far apart like the references" is capped by movement, not by TileGen. Gap caps are derived from JumpReach, so raising BounceVelocity widens far links automatically.
- The height band must cover the whole island (ramps rise up to SlopeRiseMax), and bridges must inherit their tier; both were caught by the "hub stays the high point" test.
- Round 2 at Depth 25 still showed a spine of islands on one line through the hub, and separate long pieces lining up end to end. Rule: at most AxisLineMax island pads on each line through the hub, and EndToEndClearance between ANY two long pieces on one line, not only linked ones.
- Raising the hub above its neighbours by more than JumpRise means the starter (and the fallback starter) needs a bounce pad facing the hub; the generator adds it and a test checks it.
- Round 3 pushed the hub to the plot's edge: every new rule removed spots near the hub, so islands chained off whichever side started first. Rule: place a ring first (the hub's links on their own sides, then one island per empty quarter) before random placement; a test checks quarters used and how far the islands' centre sits from the hub.
- Islands could tuck into the concave corner of another (an L inside a plus's arms). Rule: no island's pad centre inside another island's footprint, checked both ways.
- Splitting a pure generator: fingerprint thousands of generated pieces before and after; identical output proves the split changed no behaviour.
- Raising Clearance also makes spires harder to place, so spire frequency fell from ~65-90% to ~30% with Clearance 14. Rule: tune SpireChance against the measured share of plots that end up with a spire (a test pins it near half), not against the roll alone.
