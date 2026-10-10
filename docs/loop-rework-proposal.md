# Game loop rework (proposal, 2026-10-09)

**Status:** proposal, not approved. Nothing here is built yet. When parts are agreed, fold them into the design plan and delete this file.

## What is wrong now (from the code and the user's play-tests)

1. **You get stuck waiting.** Gifts trickle in one at a time (`Config.Balance.SpawnIntervalStart` 1.5 s, down to 0.1 s
   with Quick Spawn) while the quota grows `10 x 1.15^Depth` up to 300. At Depth 20 the quota is about 164 gifts, roughly
   4 minutes of standing on an empty plot without Quick Spawn levels. There is nothing to do or buy during that time. That is
   idle play without the idle part.
2. **Enemies spawn-camp.** `EnemyService.OnRoundStart` puts enemies on any solid tile except the hub tile, so on small plots
   they sit one hop from spawn. A heavy hit sends you back to spawn (`TeleportToSpawn`) next to the same enemy, and the
   respawn shield is 1.5 s (`ConfigFeel.RespawnInvuln`).
3. **Enemies are only a cost.** Picking one gives a small multiplier (`SurvivorMult` x1.1 per type), but the round gets
   slower and more annoying with no new way to earn. Nullscape's lesson is the opposite: every pick adds a new rule to play
   around, and the reward for surviving it is visible.
4. **The incremental part is thin while you play.** Numbers go up only from pickups. There is no always-on income to
   watch grow and no "next thing to buy" during a round.

## The loop we want (one sentence)

**Sweep a full plot fast → greedy collapse → bank → pick your next risk and spend → the next plot is bigger and pays more,
while your hub keeps earning in the background.**

## Proposed changes, smallest first

### A. Make enemies fair (small, Config and EnemyService only) — DONE on `loop-rework` (2026-10-09), needs a Studio play-test
- **Safe hub:** enemies never spawn within `Config.Enemies.SpawnSafeRadius` (about 40 studs) of the hub and cannot enter
  the hub tile (homing ones stop at its edge).
- **Wake-up delay:** enemies stay asleep (shown dim) for about 3 s at round start, and again for about 3 s after you respawn.
- **Respawn reset:** after a heavy hit, homing enemies (Wisp, Echo) go back to their spawn points.
- **Respawn shield:** 1.5 s → 3 s.
- **Count by plot size:** at most one enemy per about 4 islands, so a small plot never holds three.
These rules belong in `EnemyLogic` (pure, tested) and are read by `EnemyService`.

### B. Full plot, no waiting (medium, GiftService, RoundLogic, Config) — DONE on `loop-rework` (2026-10-09): every gift placed at round start
(count = round quota + Bigger Piles, capped by `Config.Balance.MaxGiftsPerPlot`), plot width grows one step every
`DepthPerPlotWidth` (5) Depth on top of Plot Size. Quick Spawn now only paces refills of lost gifts: it needs a new job
(Magnet or Gift Density, user to pick).
Then (same day, user's design): gifts sit in a symmetrical **pattern per tile** (`GiftPattern`): long tiles get a line
that weaves left/right near both ends and runs straight through the middle, square tiles a plus. A tile's gift count
comes from its size and type, the round's quota is the total (about 60 at Depth 1, about 170 at Depth 30), Bigger Piles
packs the patterns tighter, and a party plot is simply bigger. The party x1.6 quota rule is gone.
- At round start **every gift is already placed** (Nullscape-style): count = `base(Depth) + extra per party member`.
  You plan a route and sweep the plot. The quota is "collect them all" (or 85%, with the arrow appearing at 80%).
- Rounds stay at 30-90 s at every Depth because gift count grows slowly while gift **value** grows fast.
- **Quick Spawn** turns into **Gift Density** (more gifts per plot) and **Magnet** (pickup radius). Same upgrade slots,
  new effects. Note: `docs/ARCHITECTURE.md` lists 60+ waiting gifts as a part-count concern; this depends on the `gift-scale`
  branch (client-drawn gifts) being merged first.

### C. An intermission with choices (medium, reuse OfferService)
After banking, a 10 s intermission (skippable) shows three pedestals, in this order:
1. **Risk pick** (on schedule): add an enemy or a curse. Each pick shows its reward up front (for example "+15% Gold, forever
   while active"). Two rerolls.
2. **Shop**: two random Gold upgrades and "continue". This is where Gold from the collapse gets spent.
3. **Next plot preview**: plot size, enemy rules and the multiplier you're playing at.
This replaces the pop-up offers. `OfferService` already owns picks, so it is extended, not duplicated.

### D. A hub that earns (bigger, new module, needs approval)
- **Lanterns:** generators on your hub island bought with Gifts, each producing Gifts per second, online and offline
  (`OfflineMath` already exists). They are the classic incremental layer: buy, scale and automate, with their numbers always moving.
- Each Lantern visibly lights up the hub, so progress shows in the world, not only in the UI.
- Prestige (Ignite) resets Lanterns and multiplies them, which gives the reset a clear payoff.

### E. Never stuck (check what exists)
The design plan already promises a Retreat button (go back up to 10 Depth), a stall detector ("Ignite now") and Warden pity.
Check `docs/Implementation Status.md` and build whichever is missing before anything above.

## Suggested order
A (a day, fixes the most annoying problem) → E → B (after `gift-scale` merges) → C → D.
Each step: brief, pure logic plus tests, service wiring, a play-test in Studio, then `roblox-ship-check`.

## Decisions (user, 2026-10-09)
1. **Solo first.** Tune gift counts, enemy counts and pacing for one player; co-op scaling comes later.
2. **Enemies are forced picks on a schedule** (Nullscape-style): at the scheduled intermission you must choose one of the
   offered enemies; declining is not an option, rerolls are. Step C carries this; step A makes it fair first.
3. **Hub generators (D): undecided.** Don't build D until the user decides.
