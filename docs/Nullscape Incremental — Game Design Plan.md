# Nullscape Incremental — Game Design Plan

Oct 4, 2026 · @Blud

## Overview

An endless incremental where you run around a procedurally generated tile plot collecting gifts, dodging enemies, and stacking upgrades, classes and curses until your numbers reach e(e) territory. It takes Nullscape's systems (gifts, golden gifts, beacon, upgrades, altars, curses, enemies, classes, tile generation) and turns them into a progression game with no ceiling.

**Working title:** Nullscape Incremental (fan game). Keep a fallback name ready, e.g. *Void Gift Incremental*, in case the Nullscape devs ask for a rename.

**Pillars**

- **Movement matters.** Unlike button or tycoon incrementals, you physically collect gifts and avoid enemies. Skill speeds progress; idle play still works.
- **Risk for reward.** Curses and harder tiles always trade danger for bigger multipliers, like Nullscape's altars.
- **Infinite numbers.** Layered prestige and power upgrades push gains from 1 to e1e15 and beyond, with new layers added in updates.
- **Every run feels different.** The plot regenerates, golden gifts are random, and class + curse combos change how you play.
- **Never stuck, never forced.** Death costs only the current collapse, difficulty is mostly opt-in, idlers progress, and friends can team up on one plot.

**How it stands apart**

| Game | Genre | Ceiling | Movement/skill |
| --- | --- | --- | --- |
| Nullscape | Roguelite platformer | Run ends on death | Very high |
| Nullscape Tycoon | Tycoon | Fixed | None |
| This game | Incremental with action | Infinite | Medium, optional |

**Originality rules (non-negotiable)**

- All models, music, sounds, icons and UI made by you or licensed. No ripped Nullscape assets.
- Own names for every upgrade, class, curse and enemy. Mechanics can echo Nullscape; names and designs can't copy it.
- Description credits and links Nullscape and says you will change anything the devs ask.
- Contact the devs once a playable build exists, before launch.

## What Nullscape is (research)

Nullscape is a co-op roguelite collectathon: each level is a randomly generated set of floating tiles, you grab every gift, then reach the beacon to advance, and the run ends when everyone dies ([NULLSCAPE Wiki](https://nullscape.fandom.com/wiki/NULLSCAPE_Wiki), [NamuWiki](https://en.namu.wiki/w/Nullscape)). It is inspired by Wega's Challenge and is known for hard movement, dense enemies and an original electronic soundtrack.

**The level loop**

1. Tiles generate; normal gifts spawn on them.
2. Collect all normal gifts → the map starts to **collapse** (tiles fall into the void) and **golden gifts** appear on the ground.
3. Grab as many golden gifts as you dare before tiles drop, then touch the beacon.
4. Between levels: pick an enemy, pick a curse, visit an upgrade shop on some levels. Intermission rest stops break up the run.

**Systems and how they work in the source game**

| System | How it works in Nullscape | What to take for the incremental |
| --- | --- | --- |
| Golden gifts | Spawn during collapse after normal gifts are done; the only currency for upgrades ([Paycheck page](https://nullscape.wiki/wiki/Paycheck)) | Golden gifts as the risky, higher-tier currency gathered during a collapse phase |
| Upgrades | \~30 items bought with golden gifts at shops on levels ending 0, 3, 5, 8; many stack to a cap; price scales with player count ([Upgrades](https://en.namu.wiki/w/Nullscape/%EC%97%85%EA%B7%B8%EB%A0%88%EC%9D%B4%EB%93%9C)) | Stackable item upgrades with caps, unlocked by progress milestones |
| Economy upgrades | +25% golden gifts per stack (max 2); flat golden payout per level if half the team survives (max 5); a gift-range magnet; a "collecting a gift helps you collect more" item | Your Swiftness-Ring / License style items: speed, golden %, payout, magnet range |
| Altars | Optional shrines on the map: random buff/debuff, shields, "greed" double golden value but more enemies, golden-gift tiles that crumble, remove a curse for a cost, repeat last altar ([NamuWiki](https://en.namu.wiki/w/Nullscape)) | Risk/reward shrines on your plot |
| Curses | 50 obtainable as of Patch 5; general ones (more mines, faster collapse for +75% golden, lap 2) and enemy-specific ones; Greater Curses every 5–10 levels ([Curses](https://en.namu.wiki/w/Nullscape/%EC%A0%80%EC%A3%BC)) | Opt-in modifiers that trade danger for multipliers |
| Enemies | Picked at the start and every 1–2 levels; each has its own behaviour (chasers, teleporters, shooters, things that follow your path, mines) | A growing roster of plot hazards |
| Classes | 7 classes, 2 free; each has one movement ability (dive, charge/dash, grapple, spirit form, glide), two hard-mode classes have none; unlocked with the meta currency or badges ([Classes](https://en.namu.wiki/w/Nullscape/%ED%81%B4%EB%9E%98%EC%8A%A4)) | Movement-ability classes that change how you farm |
| Difficulty | Casual / Standard / Extreme change enemy frequency, curse frequency and meta-currency gain | Optional "heat" levels for more reward |
| Meta currency | Trip Coins earned per run, used to buy classes and cosmetics | Persistent currency that survives every reset |

**Style:** dark void backgrounds, neon accents, chunky readable silhouettes, heavy sound feedback, and lore told in short dramatic lines. Players praise the movement and music and complain about visual overload and a weak tutorial. Copy the feel, not the assets.

**Design takeaways**

- The best moment in Nullscape is the collapse: greed for golden gifts versus falling. Make that the heart of your loop.
- Players love unlocking classes that change movement. Classes are your long-term chase.
- Curses are fun because players choose them. Keep them opt-in.
- Fix their weak spots: add a clear tutorial and keep effects readable.

## Core loop

The game is a series of short **rounds** on your own plot: gather gifts, trigger the collapse, grab golden gifts, bank at the beacon, repeat with a harder and richer plot. A round lasts 30–90 seconds early on.

**Currencies**

| Currency | Earned from | Spent on | Survives reset? |
| --- | --- | --- | --- |
| Gifts | Normal gifts on tiles | Gift upgrades (speed, value, spawn rate) | No (reset by Ignite) |
| Gold | Golden gifts during collapse | Item upgrades, altars | No (reset by Ignite) |
| Embers | Ignite (first prestige) | Ember tree, class unlocks | No (reset by Ascend) |
| Void Shards | Ascend (second prestige) | Shard tree, power upgrades | Until next layer |
| Tokens | Badges, milestones, events | Cosmetics, trails, plot themes | Always |

**One round, step by step**

1. **Gather.** Normal gifts spawn on tiles over time. Walking into one collects it. A bar fills toward the round quota.
2. **Light the beacon.** When the quota fills, the beacon activates. You can bank now (safe) or press **Collapse** (greedy).
3. **Collapse.** Tiles start dropping one by one from the edges, golden gifts burst out, enemies speed up. 15–25 seconds.
4. **Bank.** Touch the beacon to keep everything. Falling into the void loses the Gold from this collapse only, never your Gifts.
5. **Next round.** The plot regenerates one **Depth** deeper: +gift value, +1 tile type chance, slightly tougher enemies.

Idle players can skip collapses and still progress through auto-collect upgrades. Active players earn several times more by collapsing every round. That split keeps both crowds happy.

**First 10 minutes (target pacing)**

| Time | What happens | Hook |
| --- | --- | --- |
| 0:00 | Spawn on a small 3×3 plot, tutorial arrows to gifts | First upgrade affordable in under 10 s |
| 0:45 | Beacon lights for the first time; tutorial explains collapse | First golden gift burst with big sound and particles |
| 2:00 | First item upgrade (speed ring style) | Movement visibly faster |
| 4:00 | First enemy appears on the plot | Tension starts |
| 6:00 | Plot expands to 4×4, a new tile type appears | Sense of growth |
| 8:00 | First curse offered (optional) | Choice with a big multiplier |
| 10:00 | Ignite becomes available | First prestige within 10–15 min |

## Combo, failure and penalties

Death never touches saved progress; it only costs the current round's momentum or the current collapse's Gold. This keeps the collapse tense without making an incremental feel punishing.

**Combo**

- Each gift collected within 2 s of the last one adds +1 combo; the timer resets on every pickup.
- Gift value × (1 + 0.02 × combo), capped at ×3 (combo 100). Ember nodes raise the cap later.
- Combo shows as a growing number beside the cursor with a rising pickup pitch.

**Penalties**

| What happens | During gathering | During collapse |
| --- | --- | --- |
| Fall into the void | Respawn on spawn tile, combo lost | Respawn, lose this collapse's Gold, combo lost |
| Light enemy hit (Wisp, Sentry) | Combo lost | Combo lost |
| Knockback (Mine, Hopper) | No penalty, but can push you off | Same |
| Heavy enemy hit (Echo, Blinker) | Respawn, combo lost | Respawn, lose this collapse's Gold |
| Hollow rots a tile | Gifts on that tile lost | Same |
| Fail a Warden round | No Depth gained this round | n/a |
| Leave or disconnect mid-collapse | Gifts kept | Collapse Gold auto-banked at 50% |

**Protection**

- A shield (Ward Charm, Altar of Ward, party revive) absorbs one hit or one fall, then breaks with a loud glass sound.
- Respawn takes 2 s with 1 s of invulnerability.
- Greater Curses can turn penalties up (e.g. "one hit kills, shields disabled") for players who opt into danger.

## Movement

Movement is momentum-based and slippery on purpose, but unlike Nullscape the slide is never "fixed" by an upgrade: speed feeds the economy through a Momentum meter, so staying fast and smooth is how skilled players earn more. Build it from scratch with your own tuning; don't try to match Nullscape's feel.

**Core feel**

| Parameter | Start value | Changed by |
| --- | --- | --- |
| Max ground speed | 20 studs/s | Stride Band, Runner, Momentum Gem |
| Acceleration | 60 studs/s² | Grip stance, classes |
| Ground friction (no input) | 8 | Stance, tile type |
| Turn penalty | Lose 30% speed on a 90° turn | Grip stance lowers it |
| Air control | 30% of ground acceleration | Feather Cloak |
| Jump | Keeps all horizontal speed | Spring Boots (double jump) |

**Momentum meter (the signature mechanic)**

- Fills while you move above 70% of max speed; drains fast when you stop, get hit, or fall.
- Range 0–100; gift value × (1 + Momentum ÷ 100), so up to ×2 at launch. Ember and Shard nodes raise the cap (×3, ×5 …), which makes movement part of infinite scaling.
- Shown as a ring around the crosshair or a bar under the combo; it glows at 100.
- Momentum and combo stack, so a smooth, fast route through the plot is the best way to earn.

**Ice tiles as speed lanes**

- Friction × 0.15, max speed +25%, Momentum fills 2× faster.
- Turning on ice is hard, so the skill is planning straight routes through ice during a collapse.
- Ice gets its own sliding sound and a frosty trail so players feel the change.

**Stance: grip vs slide (player choice)**

Unlocked at Depth 8. A slider from Grip to Slide replaces Nullscape-style "remove slippery" upgrades.

| Stance | Friction | Turn penalty | Momentum gain | Best for |
| --- | --- | --- | --- | --- |
| Full Grip | × 2 | 10% | × 0.5 | Dodging enemies, beginners |
| Balanced | × 1 | 30% | × 1 | Default |
| Full Slide | × 0.5 | 45% | × 1.5 | Fast routes, ice, high income |

**Class interactions**

- Runner: Sprint burst also fills Momentum by 20.
- Vaulter: dashing keeps Momentum and ignores the turn penalty.
- Kite: falling speed converts into Momentum when you land.
- Hookshot: a grapple swing adds speed and Momentum.
- Phantom: Momentum doesn't drain while in ghost form.
- Hoarder and Exile: no Momentum gain bonus, matching their trade-offs.

**How to build it in Roblox**

1. A LocalScript drives movement, because client movement feels instant. Default Humanoid walking snaps to full speed, so replace it.
2. Add a `LinearVelocity` to the HumanoidRootPart in **Plane** mode (horizontal only) so gravity and jumping still work normally.
3. Every `RunService.PreSimulation` frame: read `Humanoid.MoveDirection` (works for keyboard, thumbstick and gamepad, with thumbstick magnitude scaling the target), compute target velocity = direction × max speed, move the current velocity toward it by acceleration × dt (or slow it by friction × dt when there's no input), apply the turn penalty, then set `LinearVelocity.PlaneVelocity`.
4. Read the tile under the player with a short downward raycast to pick friction and speed values (ice, normal).
5. Keep all tuning numbers in one `MovementConfig` module so you can tweak feel quickly; build a test place with on-screen sliders for them.
6. **Momentum is calculated on the server** from the player's position sampled \~10 times a second, because it affects earnings. The client meter is just a display; the server value is what multiplies gifts.
7. Anti-cheat: the server flags speeds above 1.5× the player's possible max and resets their Momentum.

**Feel polish**

- Camera FOV widens slightly with speed (70 → 80); speed lines appear at high Momentum.
- Footstep pitch rises with speed; a skid sound plays on sharp turns.
- Add a "Classic movement" setting (Full Grip, no turn penalty) for players who find sliding uncomfortable; it caps Momentum gain at × 0.5 so it stays fair.

## Idle play

Idling automates each step of the round one unlock at a time, and earns about 20–30% of what an active player makes. Idlers always progress; players who collapse by hand always earn more.

| Step | Automated by | Unlocks at | Idle rate vs active |
| --- | --- | --- | --- |
| Collecting gifts | Lodestone radius, then Gift Sprites (helpers that walk the plot and collect) | Depth 8 / Ember tree | Sprites start at 1, upgrade to 8 |
| Banking | Auto-Bank toggle: beacon banks itself when the quota fills | Ember tree | Skips collapse Gold |
| Upgrades | Auto-buy toggles per gift upgrade | Ember tree | Full |
| Collapse | Safe Collapse: sprites gather golden gifts, no risk | Void Shard tree | 25% of active Gold |
| Prestige | Auto-Ignite at a chosen Ember amount | Ascend milestone 3 | Full |

**Gift Sprites**

- Small glowing helpers with your own design; each walks to the nearest gift and collects it at your gift value × 0.5.
- Upgrades: sprite count (1 → 8), sprite speed, sprite value (to × 1.0 late).
- Sprites never fall or get hit, so idle play has no penalties.

**Offline earnings**

- On leave, save the current idle rate (gifts per second from sprites and auto-bank).
- On rejoin, pay 25% of that rate × time away, capped at 8 h (12 h with an Ember node, 24 h with the gamepass).
- Show a "While you were away" popup with the amount and a button to collect.
- Roblox kicks players after 20 minutes without input, so offline earnings are what make AFK play work; never rely on players staying connected.

## Co-op and servers

Solo plots are the default, but playing together is the most rewarding way to play: party plots, team collapses and revives bring back Nullscape's teamwork without forcing anyone into a group.

**Server layout**

- 8 players per server, 8 plots arranged in a ring around a central lobby island (leaderboards, shop, class pedestals, event timer).
- Each player claims a plot on join; it loads their saved Depth, tile size and theme.
- Players can walk to other plots to watch, but can't collect there unless invited.

**Party plots (up to 4)**

| Rule | How it works |
| --- | --- |
| Joining | Invite from the player list or the plot gate; guests teleport to the host's plot |
| Plot | Host's plot and Depth; grid grows +1 width per extra member so there is room |
| Earnings | Every member earns with their own multipliers, so a new player and a veteran can play together |
| Party bonus | ×1.25 per extra member to Gifts and Gold (×1.75 at 4 players) |
| Quota | Scales ×1.6 per extra member |
| Collapse | More tiles and +50% golden gifts per extra member, so team collapses are the best Gold in the game |
| Beacon | Round banks when anyone touches it; others keep collecting until the last tile falls, then auto-bank |
| Revives | A fallen teammate leaves a marker; touching it within 8 s brings them back with their collapse Gold |
| Depth progress | Guests gain Depth on their own save only if the host's Depth is within 10 of theirs (stops boosting exploits) |
| Curses and enemies | Host's active set applies; host picks offers, guests vote with a 5 s timer |
| Leaving | Members return to their own plot with everything earned |

**Server-wide**

- Golden Rush hits every plot at once every 15 min.
- Community goal: a lobby counter of gifts collected by the server; each goal reached gives everyone online a 10-minute ×2 boost.
- Party-only badges (e.g. "revive 25 teammates") reward helping others.

**Technical notes**

- Each plot is a model under `Workspace/Plots`; PlotService owns all of them, so parties only change who may collect where.
- Collect requests check plot membership on the server.
- Use `TeleportService` reserved servers for friends who want a private party.

## Tile generation

Each player owns a floating plot built from a grid of tiles over the void. The grid regenerates every round from a seed, so layouts feel fresh but stay fair.

**Grid rules**

- Start at 3×3 tiles; the *Plot Size* upgrade grows it to 4×4, 5×5 … up to 9×9, then later layers add vertical tiers (tiles at different heights linked by jump pads).
- Each tile is a 16×16 stud cell; a tile can be a full platform, a split platform, a raised platform, or empty void (never two empty tiles next to the beacon).
- The beacon spawns on the tile farthest from your spawn tile, so every round has a route.
- Use a seeded random number generator (`Random.new(seed)`) so you can reproduce a layout when debugging.

**Tile types (unlock by Depth)**

| Tile | Unlocks at Depth | Effect | Gift effect |
| --- | --- | --- | --- |
| Plain | 1 | Normal floor | Base gifts |
| Bounce | 3 | Jump pad in the centre | +1 gift on a high ledge |
| Rich | 5 | Glows faintly | 2× gift value |
| Brittle | 8 | Drops 3 s after you step on it (respawns next round) | 3× gifts, risky |
| Ice | 12 | Speed lane: very low friction, +25% speed, 2× Momentum (see Movement) | +50% gift spawn rate |
| Gilded | 15 | Golden trim | 3× golden gift chance during collapse |
| Cursed | 20 | Dark purple, spawns an extra enemy | 5× all gifts on this tile |
| Shrine | 10 | Holds one altar | See altars below |

Tile odds shift with Depth: plain tiles drop from 100% to about 40%, and rarer tiles take their place. Upgrades like *Better Odds* push rich and gilded tiles higher.

**Altars (shrine tiles)**

One shrine per round at most, 25% chance from Depth 10. Each altar is a choice the player can ignore.

| Altar (your name) | Cost | Effect |
| --- | --- | --- |
| Altar of Fortune | Free | Random effect for this round: ×2 Gold, or an extra enemy, or a free shield |
| Altar of Greed | 10% of current Gold | ×3 golden gift value this collapse, double enemy speed |
| Altar of Ward | Gold (scales) | One shield that blocks an enemy hit or a fall |
| Altar of Cleansing | Gold (large) | Remove one active curse |
| Mirror Shrine | Free | Repeat the last altar you used |

## Gifts and golden gifts

Normal gifts are the steady income; golden gifts are the greedy jackpot, earned mainly during the collapse, exactly like the source game's best moment.

**Normal gifts**

- Spawn on random non-void tiles every *spawn interval* (start 1.5 s, upgrades push it to 0.1 s), up to a cap per tile.
- Value per gift = base × all multipliers (tile, Depth, upgrades, class, curses, Embers, Void Shards …). Every multiplier is a big number.
- Round quota = 10 × 1.15^Depth gifts collected (count, not value), so rounds stay 30–90 s long.

**Golden gifts — all three of your ideas, layered**

| Source | When | How much | Why it matters |
| --- | --- | --- | --- |
| Collapse burst | Every collapse | 5–20 golden gifts scattered on falling tiles | Core risk/reward, the main Gold income |
| Rare spawn | Any time | 0.5% of normal gifts become golden; upgrades raise it | Surprise dopamine during calm gathering |
| Golden Rush event | Server-wide every 15 min | Gold rains on every plot for 60 s | Reason to stay in the server |
| Ignite bonus | On each prestige | Permanent +x% golden chance | Makes rebirth feel rewarding |

**Golden gift value** = normal gift value × golden multiplier (starts ×25). Gold is a separate currency, so its upgrades never compete with gift upgrades.

**Gift variants (later layers)**

| Variant | Unlock | Effect |
| --- | --- | --- |
| Prism gift | Ascend 1 | ×100 value, 1 in 5,000 |
| Void gift | Ascend 3 | Raises gift gain to ^1.01 for 30 s |
| Cracked gift | Curse "Shattered Wrapping" | Breaks if not collected in 4 s, worth ×5 |

Play a distinct sound and screen flash for every rarity tier. The rarer the gift, the louder the feedback; this is the cheapest way to make collecting addictive.

## Upgrades

There are two kinds: **gift upgrades** with infinite levels (the number engine) and **item upgrades** bought with Gold that stack to a cap (the Nullscape-style collection). Rename your existing Swiftness Ring and Business License, since those are Nullscape's exact names; keep the code and effects.

**Gift upgrades (Gifts, infinite levels)**

| Upgrade | Effect per level | Base cost | Cost scale |
| --- | --- | --- | --- |
| Wrapping Paper | +1 base gift value | 10 | ×1.15 |
| Ribbon Press | ×1.5 gift value | 250 | ×3 |
| Quick Spawn | −5% spawn interval (min 0.1 s) | 50 | ×1.4 |
| Bigger Piles | +1 max gifts per tile | 500 | ×4 |
| Better Odds | +2% rare tile chance | 5,000 | ×6 |
| Plot Size | +1 grid width (max 9) | 1e4 | ×100 |

**Item upgrades (Gold, capped stacks)**

| Item (rename of) | Effect | Max stacks | Unlocks at |
| --- | --- | --- | --- |
| Stride Band (Swiftness Ring) | +10% walk speed | 3 | Depth 3 |
| Merchant Seal (Business License) | +25% Gold gain | 4 | Depth 3 |
| Wage Slip | Flat Gold every round you bank | 5 | Depth 3 |
| Gift Compass | Arrow to nearest gift | 1 | Depth 5 |
| Spring Boots | Double jump | 1 | Depth 5 |
| Lodestone | +2 studs collect radius | 5 | Depth 8 |
| Feather Cloak | Better air control, slower falls | 1 | Depth 8 |
| Hunter's Lens | Shows enemies through walls | 1 | Depth 8 |
| Ward Charm | Start each round with 1 shield | 3 | Depth 15 |
| Momentum Gem | Each gift grants +1% speed for 5 s (stacks) | 1 | Depth 15 |
| Chain Idol | Each gift collected gives +1% chance to auto-collect a neighbour | 1 | Depth 20 |
| Void Anchor | Once per round, a fall teleports you back up | 1 | Depth 25 |

The last few items should have a unique effect per class (like Nullscape's class-specific upgrades). That is extra work, so add it in an update, not at launch.

**Cost formulas**

Normal levels:

```latex
\text{cost}(L) = \text{base} \cdot \text{scale}^{L}
```

Past a softcap level S, costs accelerate so no upgrade runs away forever:

```latex
\text{cost}(L) = \text{base} \cdot \text{scale}^{L} \cdot \text{scale}^{\,(L-S)^{2}/10}
```

Bulk buy ("Max") uses the geometric series, so one click buys hundreds of levels without a loop:

```latex
\text{cost}(n \text{ levels}) = \text{base} \cdot \text{scale}^{L} \cdot \frac{\text{scale}^{n} - 1}{\text{scale} - 1}
```

**Rules for feel**

- Something is always affordable or nearly affordable; show a progress ring on the next upgrade.
- Add an "Auto-buy" toggle for each gift upgrade, unlocked by Embers, so mid-game isn't clicking.
- Show the number *and* the multiplier ("1.2e45 → 1.8e45, ×1.5").

## Classes

A class is a loadout with one passive bonus and one movement ability on E. Seven classes, two free, the rest unlocked through prestige currencies or challenges. Mastery levels on each class give infinite scaling and a reason to play them all.

| Class | Unlock | Passive | Ability (E) | Playstyle |
| --- | --- | --- | --- | --- |
| Runner | Free | +15% walk speed | Sprint burst: ×2 speed for 2 s, 6 s cooldown | Simple, good for beginners and idlers |
| Vaulter | Free | Immune to mines while dashing | Dash forward 25 studs, 4 s cooldown | Fast ground collecting |
| Kite | 50 Embers | Collect radius ×2 while airborne | Hold to glide; stamina refills by collecting gifts | Air routes, great during collapse |
| Hookshot | 200 Embers | Hook point pulls nearby gifts toward it | Grapple onto any tile edge or pad | Highest skill ceiling |
| Phantom | 1,000 Embers | Ghost form survives one hit | Leave your body; the ghost collects gifts within a tether range | Safest class, slower |
| Hoarder | Ascend once | ×3 Gold, −20% speed | None (heavy) | Gold farmer |
| Exile | Badge: reach Depth 100 with 5 curses | ×10 all gains | None, no item upgrades except speed | Challenge class for flexing |

**Mastery (infinite)**

- Each class earns Mastery XP from gifts collected while equipped.
- Every Mastery level: ×1.05 to that class's gains while equipped, plus +0.5% global gift value for every Mastery level across all classes.
- Milestones at Mastery 10 / 25 / 50 / 100 upgrade the ability (shorter cooldown, longer glide, second dash charge, wider ghost tether). These replace Nullscape's class-specific item effects with something simpler to build.

**How to implement classes in Roblox**

1. One ModuleScript per class in `ReplicatedStorage/Classes`, each returning `{Name, Passive = {...}, Ability = {Cooldown, Activate(player)}}`.
2. A `ClassService` on the server stores the equipped class, applies passive multipliers, and checks cooldowns.
3. Movement abilities run on the client for responsiveness (dash, glide, grapple use `LinearVelocity` / `VectorForce`), then fire a RemoteEvent; the server validates the cooldown and distance and rejects impossible moves.
4. Multipliers from the class feed into the same multiplier list as upgrades (see Technical architecture), so adding a class never touches the economy code.

## Curses

Curses are opt-in modifiers that make the plot harder in exchange for multipliers. They are offered every 5 Depth, the player picks one of three or skips, and they last until the next Ignite. Total **Curse Weight** also becomes a permanent multiplier, which is what makes them part of the infinite engine.

**Normal curses**

| Curse (your name) | Downside | Reward | Weight |
| --- | --- | --- | --- |
| Heavy Air | Lower gravity, harder to land | ×1.5 gifts | 1 |
| Shattered Wrapping | Gifts break after 4 s | ×2 gifts | 2 |
| Quick Rot | Collapse is 40% faster | ×1.75 Gold | 2 |
| Encore | Beacon needs 40% of golden gifts collected to open | ×1.25 Gold, slower collapse | 2 |
| Minefield | Mines on 20% of tiles | ×2 gifts | 3 |
| Liar's Counter | Quota bar shows random numbers | ×1.5 all | 1 |
| False Beacons | Two fake beacons spawn; touching one stuns you | ×2 Gold | 3 |
| Hungry Void | Enemies spawn 50% more often | ×2.5 gifts | 3 |

**Enemy curses** only appear if that enemy is active (for example "the Stalker gets faster" or "Mines leave fire"), each Weight 2 for ×2 gifts.

**Greater Curses** are offered every 25 Depth: one forced pick from three brutal options (e.g. "tiles fall during gathering too", "one hit kills, shields disabled"), each Weight 10 for ×10 to a currency. A skip costs Gold.

**Curse Weight → permanent bonus**

- Your highest total Weight ever reached gives a permanent multiplier:

```latex
\text{Curse bonus} = 1.1^{\,\text{highest weight}}
```

- Weight 50 = ×117, Weight 100 = ×13,780. This rewards brave runs forever and gives skilled players a chase.

**Curse challenges (later layer)**

From Ascend 2, players can start a *Trial*: a fixed set of curses, reach a target Depth to earn a permanent reward (e.g. +1 item stack cap, an extra curse slot, ^1.02 gift gain). Ten trials at launch of that layer, more in updates.

## Enemies

Enemies are hazards on your plot, not combat. Getting hit costs you something (combo, a slice of this collapse's Gold, or a respawn), never your saved progress. A new enemy type joins the pool every 10 Depth, and the player picks one of two to add, keeping Nullscape's "you choose your poison" feel.

| Enemy (your design) | Unlock Depth | Behaviour | Counterplay | On hit |
| --- | --- | --- | --- | --- |
| Wisp | 4 | Drifts slowly toward the nearest player | Outrun it | Lose combo |
| Mine | 5 | Static; arms 1 s after spawning | Walk around; Vaulter dashes through | Knockback (can push you off) |
| Hopper | 10 | Jumps between tiles, shockwave on landing | Watch its shadow | Knockback |
| Echo | 20 | Retraces your path 4 s behind you | Don't double back | Respawn, lose collapse Gold |
| Blinker | 30 | Teleports in front of you after a warning sound | Stop or turn on the cue | Respawn |
| Sentry | 40 | Stands on a tile edge and fires slow bolts | Break line of sight | Lose combo |
| Hollow | 50 | Tiles it touches rot and fall | Clear its area first | Tiles lost |
| Warden (boss) | Every 100 Depth | Mini-boss round: survive 60 s while it attacks in patterns | Learn patterns | Fail = no Depth gain |

**Scaling**

- Enemy speed and count grow slowly with Depth (+1% speed per Depth, +1 enemy per 15 Depth) and are capped so late game stays playable.
- Curses and Greater Curses are the main way enemies get scary, so difficulty stays a choice.
- Each enemy type counts toward a "Survivor" multiplier: ×1.1 per active enemy type while banking.

**Implementation tips**

- Run enemies on the server with simple state machines (Idle → Telegraph → Act → Cooldown). Telegraphs (sound + glow) are what make deaths feel fair.
- Use `Touched` only for gifts; for enemies, check distance on the server every 0.1 s to avoid exploit-y hitboxes.
- Pool enemy models instead of creating and destroying them each round.

## Prestige layers and infinite scaling

Three prestige layers ship over time (Ignite at launch, Ascend in the first big update, Rupture after), and each later layer raises the one below it to a power. That stacking is what turns e300 into e1e15 and beyond without any single upgrade breaking.

&#91;embedded content: prestige layers · round loop plus 3 layers at launch and updates\]

Layers stack top to bottom; each reset trades the layer above for a currency that makes the next run much faster.

**Gain and effect formulas (starting points, tune in playtests)**

| Layer | Currency gained on reset | Effect of the currency |
| --- | --- | --- |
| Ignite | Embers = floor((total Gifts ÷ 1e10)^0.25) | Gifts × (1 + Embers)^0.75, plus Ember tree nodes |
| Ascend | Shards = floor((log10(total Gifts) ÷ 300)^3) | Gift gain ^ (1 + 0.02 × log10(1 + Shards)) |
| Rupture | Null = floor(log10(log10(total Gifts)) − 4) | Shard gain ^ (1 + 0.1 × Null) |

**Rules that keep it fun forever**

- Every reset should finish the next run at least twice as fast as the last; show "You will gain X" live on the button.
- Keep milestone perks that skip early grind after each reset (start at Depth 10, keep auto-buy, keep one item stack).
- Use softcaps (gains past a threshold raised to ^0.5) instead of hard caps, so numbers always move.
- Plan each update as: one new layer or sub-system, 5–10 new upgrades, one new class or enemy, one event.

## Prestige trees

Each prestige currency is spent in a node tree. Early nodes remove grind (auto-buy, keeping things on reset), later nodes add raw power, and the final nodes unlock the next layer's features.

**Ember tree (Ignite layer, resets on Ascend)**

| Node | Cost (Embers) | Effect | Requires |
| --- | --- | --- | --- |
| Warm Start | 1 | Start each Ignite at Depth 5 | none |
| Kindling | 1 | Gifts × 2 | none |
| Sprite Spark | 3 | Unlock Gift Sprites (1 sprite) | Kindling |
| Auto-Bank | 5 | Beacon banks automatically when idle toggle is on | Sprite Spark |
| Auto-Buy I | 10 | Auto-buy for all gift upgrades | Warm Start |
| Golden Touch | 15 | Golden gift chance × 2 | Kindling |
| Keepsake | 25 | Keep 1 stack of every item upgrade on Ignite | Auto-Buy I |
| Combo Cap | 40 | Combo cap ×3 → ×5 | Golden Touch |
| Deep Start | 100 | Start each Ignite at Depth 15 | Warm Start |
| Long Nap | 150 | Offline cap 8 h → 12 h | Auto-Bank |
| Swarm | 300 | +3 Gift Sprites | Sprite Spark |
| Ember Echo | 1,000 | Gifts × Embers^0.3 | Kindling |
| Repeatable: Blaze | 10 × 3^n | Gifts × 1.5 per level, infinite | Ember Echo |

**Void Shard tree (Ascend layer, resets on Rupture)**

| Node | Cost (Shards) | Effect |
| --- | --- | --- |
| Remembrance | 1 | Keep the whole Ember tree on Ascend |
| Safe Collapse | 2 | Sprites gather golden gifts at 25% of active |
| Prism Sight | 3 | Unlock Prism gifts |
| Trialbound | 5 | Unlock Trials |
| Void Gifts | 10 | Unlock Void gifts |
| Power I / II / III | 20 / 200 / 2,000 | Gift gain ^1.01 / ^1.02 / ^1.03 |
| Auto-Ignite | 50 | Ignite automatically at a chosen Ember amount |
| Sprite Lord | 100 | Sprite value × 0.5 → × 1.0 |
| Repeatable: Fracture | 5 × 4^n | Gift gain ^(1 + 0.005n), infinite |

**What every reset keeps**

| Kept forever | Kept until a higher layer | Always reset |
| --- | --- | --- |
| Tokens, cosmetics, badges, classes owned, Mastery, highest Curse Weight bonus, gamepasses | Each layer's currency and tree until the next layer up | Gifts, Gold, gift upgrades, item upgrades (except Keepsake), Depth, active curses and enemies |

## Balance numbers and difficulty walls

These are starting values to tune in playtests. The rule behind them: difficulty grows slowly and is mostly opt-in, while rewards grow fast, so a player is never hard-stuck.

**Depth scaling**

| Value | Formula / number | Notes |
| --- | --- | --- |
| Gift value from Depth | × 1.08^Depth | Depth 100 ≈ ×2,200 |
| Round quota | 10 × 1.15^Depth, capped at 300 gifts | Cap keeps rounds under \~90 s; spawn upgrades keep up |
| Collapse length | 15 s + 0.1 s per Depth, max 25 s | Tiles fall from the edges inward |
| Golden gifts per collapse | 5 + Depth ÷ 5, max 40 (before party and tile bonuses) |  |
| Enemy speed | +1% per Depth, max +100% |  |
| Enemy count | 1 + Depth ÷ 15, max 6 per plot (curses can add more) |  |

**Pacing targets**

| Milestone | Target time for a new active player |
| --- | --- |
| First upgrade | 10 s |
| First collapse | 1 min |
| First Ignite | 10–15 min |
| Ascend 1 | 4–6 h |
| Rupture 1 | 2–4 days of play |
| e1e15 | 2–3 weeks |

If playtesters hit a milestone more than 50% slower or faster than this, adjust the layer's gain formula before touching individual upgrades.

**What if a player hits a wall?**

A wall happens when enemies or the plot get too hard to bank safely, or upgrades stop being affordable. The design prevents hard walls in six ways:

1. **Banking always advances Depth.** You never have to survive a collapse to go deeper; touching the beacon after the quota is enough (the only exception is a Warden round every 100 Depth, covered by point 6). Skill only affects how much Gold you earn.
2. **Enemies and penalties are capped.** Speed and count stop growing at the caps above. Anything harder comes from curses the player chose.
3. **Retreat.** A "Go back" button on the beacon drops you up to 10 Depth. Easier plots still pay well because your multipliers keep everything you bought.
4. **Cleanse.** The Altar of Cleansing, plus a free curse removal every Ignite, lets players drop a curse that walled them.
5. **Stall detector.** If income per minute hasn't grown for 10 minutes, show a hint: "Ignite now: you'll gain X Embers and come back 3× faster." Prestige is the main wall-breaker.
6. **Pity on boss rounds.** Each failed Warden attempt lowers its attack speed 10% (up to −50%) until beaten.

Soft walls (progress slowing until you prestige) are intended; they are what makes each reset feel good. Hard walls (no possible progress) should never exist, so watch analytics for players whose Depth stops rising (see Testing).

## Events, retention and monetization

Retention comes from three clocks: a short one (Golden Rush every 15 min), a daily one (rewards and quests), and a long one (weekly trials and updates). Monetization stays fair: speed and cosmetics, never exclusive power walls.

**Retention features**

| Feature | Timing | Reward |
| --- | --- | --- |
| Golden Rush | Every 15 min, server-wide, 60 s | Gold rain on all plots, countdown visible |
| Collapse streak | Bank 5 collapses in a row without falling | ×2 Gold on the 5th, resets on a fall |
| Offline earnings | On rejoin, up to 8 h (12 h with upgrade) | 25% of idle gift rate |
| Daily reward | 7-day calendar | Tokens, temporary boosts |
| Daily quests | 3 per day | Embers or Tokens |
| Weekly Trial | Fixed curse set, global leaderboard | Exclusive trail cosmetic |
| Leaderboards | Live in lobby | Highest Depth, total Gifts, Curse Weight |
| Badges | Milestones | Tokens, some unlock classes |

**Gamepasses and products (suggested)**

| Item | Type | Effect | Notes |
| --- | --- | --- | --- |
| ×2 Gifts | Gamepass | Permanent ×2 gift value | Standard for the genre |
| Auto-Collect | Gamepass | Gifts within 10 studs auto-collect | Also earnable later in game |
| VIP | Gamepass | Chat tag, +1 curse reroll per offer | Cosmetic + convenience |
| Extra Offline Time | Gamepass | Offline cap 8 h → 24 h | Good for idle players |
| Golden Rush Now | Dev product | Starts a Rush on your plot | Fun server-wide moment if it applies to everyone |
| Boost (30 min) | Dev product | ×3 Gold | Time-limited |

Keep multipliers from passes inside the same multiplier list so they scale with everything else, and make sure free players can reach every class and layer.

**Badges and milestones (launch set)**

| Badge | Requirement | Reward |
| --- | --- | --- |
| First Light | Bank your first round | 10 Tokens |
| Greedy | Bank a collapse with every golden gift collected | 25 Tokens |
| Into the Deep | Reach Depth 25 / 50 / 100 / 250 | Tokens, plot themes |
| Kindled | First Ignite | 25 Tokens, Ignite trail |
| Cursed Soul | Reach Curse Weight 10 / 25 / 50 | Tokens, a trail |
| Perfect Run | 10 collapses in a row without falling | Title |
| Lifesaver | Revive 25 teammates | Party trail |
| Collector | Reach 1e100 / e1e3 / e1e6 total Gifts | Tokens, frame |
| Master of One | Any class to Mastery 50 | Class skin |
| Exile | Depth 100 with 5 curses active | Unlocks the Exile class |

Milestones that change gameplay (auto-buy, keeping items on reset) live in the prestige trees, not in badges, so badge hunting stays optional.

## Technical architecture

Build the number system and the multiplier pipeline first; everything else plugs into them. All economy math runs on the server; clients only send "I touched gift #123" and "use ability".

**Big numbers**

- Use [EternityNum](https://devforum.roblox.com/t/how-to-use-eternitynum/2853584) or the faster [GammaNum](https://devforum.roblox.com/t/gammanum-up-to-100x-faster-than-eternitynum/3906397). Both go far past 1e308, well beyond e1e15 and into tetration.
- Wrap the library in your own `BigNum` module (`add`, `mul`, `pow`, `compare`, `format`, `toString`, `fromString`). If you ever switch libraries, only this file changes.
- Store values as strings in StringValues/attributes and DataStore; never NumberValues.
- Write your own rounding helper early; other devs have hit values like 0.99 vs 1 blocking purchases ([DevForum](https://devforum.roblox.com/t/eternitynum-issues/3925172)).
- Format: 1.23K → 1.23e15 → e1.2e15 → ee15.1, with a settings toggle for suffix vs scientific.

**Multiplier pipeline**

Every source of power registers itself in one list, and gift value is computed in a fixed order:

```latex
\text{gift value} = \Big(\text{base} \cdot \prod_{i} \text{mult}_i\Big)^{\prod_{j} \text{pow}_j}
```

- `mult` sources: upgrades, tile, Depth, class, mastery, curses, Embers tree, passes.
- `pow` sources (late game only): Void Shard tree, Trials, Void gifts. These are what push numbers into e-e territory.
- Recompute and cache the total when something changes, not on every gift.

**Module layout**

| Location | Module | Job |
| --- | --- | --- |
| ReplicatedStorage/Shared | BigNum, Formatter, Config (all tables of costs, unlocks) | Shared code and data |
| ReplicatedStorage/Classes | One module per class | Ability + passive data |
| ServerScriptService/Services | DataService | Load/save profiles, session locking |
|  | EconomyService | Currencies, multiplier pipeline, purchases |
|  | PlotService | Tile generation, gifts, collapse, beacon |
|  | EnemyService | Spawning, state machines, hits |
|  | CurseService | Offers, active curses, Weight |
|  | PrestigeService | Ignite, Ascend, later layers |
|  | EventService | Golden Rush, daily rewards |
| StarterPlayerScripts | UIController, AbilityController, EffectsController | Client visuals and input |

**Saving**

- Use a session-locked profile library such as ProfileStore/ProfileService instead of raw DataStore calls, so players can't duplicate data by server hopping.
- Save on leave, on prestige, and every 2 minutes. Keep a `version` field so you can migrate data when you change systems.

**Anti-exploit basics**

- The server spawns every gift with an id; a collect request is accepted only if the player is within (radius + 4) studs and the gift exists.
- Rate-limit remotes; ignore ability requests during cooldown.
- Never trust client-sent amounts or prices.

## Art, audio and style

Match Nullscape's mood (a lonely void, neon danger, satisfying pickups) with your own assets and a cleaner, more readable look, since players criticise the source game for visual overload.

The full rules (palette, shapes, materials, lighting, VFX, animation, UI, budgets and request workflow) live in the Visual Style Guide tab; it overrides anything in this section that disagrees.

**Visual rules**

- Background: near-black void with slow-moving fog and distant floating debris. Use Roblox `Atmosphere` and a dark custom skybox you make.
- Tiles: dark grey with a thin neon edge in your own palette (pick one signature colour, e.g. teal, that Nullscape doesn't lead with). Edge colour shows tile type.
- Gifts: simple boxes with ribbon; normal = white/teal, golden = gold with sparkle, prism = rainbow shimmer. Keep the silhouette identical so players read "gift" instantly.
- Enemies: one bright colour each and a clear telegraph glow before acting.
- Every Depth band of 25 gets a new accent colour and fog tint so progress is visible.
- Readable UI: big numbers top-centre, upgrades on the right, next goal always on screen.

**Audio rules**

- Pickup sound with a pitch that rises with combo; golden gifts get a heavier, chime-like sound.
- Collapse has its own tense loop that speeds up as tiles fall.
- Music: commission or license original electronic tracks, or use Roblox's licensed audio library. Never upload Nullscape's OST.
- Keep music audible over effects (a common complaint in the source game): duck SFX volume when many play at once.

**Thumbnail and icon**

- Use your own gameplay screenshot: a crumbling plot, golden gifts flying, a huge number on screen.
- Title text like "GIFT INCREMENTAL" with a small "inspired by Nullscape" tag, no Nullscape art.

## UI, controls, tutorial and settings

The screen always answers three questions: how much do I have, what can I buy next, and what is my next goal. Everything else lives in menus.

**HUD layout**

| Area | Shows |
| --- | --- |
| Top centre | Gifts (large), Gold, gain per second |
| Top left | Depth, quota bar, combo |
| Top right | Event timer (Golden Rush), party members |
| Right side | Upgrade panel (tabs: Gifts, Items, Trees), "next affordable" glows |
| Bottom centre | Ability button and cooldown, shield count |
| Bottom left | Next goal card ("Reach Depth 25 to Ignite") |
| Popups | Curse and enemy offers (3 cards + skip), altar prompts, offline earnings |

**Controls**

| Action | PC | Mobile | Console |
| --- | --- | --- | --- |
| Move / jump | WASD / Space | Thumbstick / jump button | Left stick / A |
| Class ability | E | Large ability button above jump | X |
| Collapse / bank prompt | F at the beacon | Tap the on-screen prompt | Y |
| Upgrades menu | Q or click | Button on the right edge | Menu button |

Use `ContextActionService` so one ability script works on all devices. Mobile is a huge share of Roblox players and was a weak point in Nullscape, so test it from Phase 2.

**Tutorial (first 3 minutes)**

1. Arrow to the first gift; "Walk into gifts to collect them."
2. Highlight the first upgrade when affordable.
3. When the beacon lights: "Bank now, or Collapse for golden gifts?" with a forced first collapse at slow speed.
4. When the first enemy appears, slow time briefly and label it.
5. Short tips appear the first time each system unlocks (curses, Ignite, sprites), then never again.

**Settings**

- Number format: suffixes (1.2Qa), scientific (1.2e15), or engineering.
- Reduce effects (fewer particles, no screen shake, no flashes); important for readability and photosensitive players.
- Music, SFX and pickup sound volume separately.
- Hide other players' plots for performance.
- Auto-bank and auto-buy toggles.

## Testing, analytics and launch

Balance an infinite game with data, not guesses: log a few key events, simulate the economy offline, and playtest the first hour with real players before launch.

**Economy simulator**

- Write a small script (Luau in Studio's command bar, or Python on your PC) that "plays" the game: buys the cheapest useful upgrade, banks every round, Ignites when gain doubles.
- Run it to e1e15 and check the pacing targets in Balance numbers. Any milestone way off means a gain formula needs changing.

**Analytics to log** (Roblox `AnalyticsService` funnel and custom events)

| Event | Why |
| --- | --- |
| Tutorial steps 1–5 | Find where new players quit |
| First collapse, first Ignite, first Ascend | Check pacing targets |
| Depth reached per session | Spot hard walls (Depth stops rising) |
| Falls and hits per enemy type | Find unfair enemies |
| Curse picked vs skipped | Find curses nobody wants |
| Session length and day-1 / day-7 return | Retention health |
| Purchases | Monetization health |

**Playtest plan**

1. Solo test the first hour on PC and phone.
2. 5–10 friends play the first hour; watch silently, note every "what do I do?" moment.
3. A small public test (unlisted or private server links) with analytics on.
4. Fix the top 3 drop-off points, then launch.

**Maturity and rules**

- Fill out Roblox's Maturity & Compliance questionnaire honestly before publishing. Keep enemies spooky but not gory and avoid blood so the game can stay in the lowest maturity bracket.
- Paid random items (loot boxes) need odds disclosed and are restricted in some countries; the plan avoids them.

**Launch checklist**

- [ ] Original thumbnail, icon, music and sounds
- [ ] Description credits Nullscape, links it, and says you'll change anything the devs ask
- [ ] Message the Nullscape devs with a gameplay clip
- [ ] Data saving tested with leave, rejoin, server hop and shutdown (`BindToClose`)
- [ ] Mobile controls tested on a real phone
- [ ] Analytics events firing
- [ ] Gamepasses priced and tested
- [ ] Discord or community group ready for feedback and update announcements

## Roadmap

Build in five phases and launch after phase 3; a playable, polished first hour beats a huge unfinished game. Tick tasks off as you go.

**Phase 1: Foundation (do this first, even before more content)**

- [ ] BigNum wrapper around EternityNum or GammaNum, plus formatter
- [ ] Move all currencies to strings and the multiplier pipeline
- [ ] Profile saving with session locking and a data `version`
- [ ] Port your existing upgrades (renamed) onto the new system
- [ ] Economy simulator script to check pacing as you build

**Phase 2: Core loop**

- [ ] Custom movement controller, Momentum meter and stance; tile grid generation with seeds, 3×3 → 9×9
- [ ] Gift spawning, server-validated collecting, round quota
- [ ] Beacon, collapse, golden gifts, falling and banking
- [ ] Depth progression and the first 6 tile types
- [ ] Tutorial arrows for the first 2 minutes

**Phase 3: Launch content**

- [ ] 6 gift upgrades and 8 item upgrades
- [ ] Combo system and penalty rules
- [ ] Runner, Vaulter and Kite classes with Mastery
- [ ] 4 enemies (Wisp, Mine, Hopper, Echo)
- [ ] 6 curses and Curse Weight bonus
- [ ] Ignite layer and Ember tree, including Gift Sprites and Auto-Bank
- [ ] Offline earnings popup
- [ ] Party plots: invites, shared beacon, revives, party bonus
- [ ] Golden Rush, community goal, daily reward, leaderboards, launch badges
- [ ] HUD, tutorial, settings, mobile and console controls
- [ ] Analytics events and the 4-step playtest
- [ ] Original music, sounds, thumbnail; message the Nullscape devs with a clip
- [ ] Launch with a credit and link to Nullscape in the description

**Phase 4: First big update (2–4 weeks after launch)**

- [ ] Ascend layer, Void Shards, Void Shard tree, Safe Collapse, Auto-Ignite
- [ ] Hookshot and Phantom classes, altars on shrine tiles
- [ ] Blinker and Sentry enemies, Greater Curses, Trials
- [ ] Weekly Trial leaderboard and private party servers

**Phase 5: Ongoing**

- [ ] Rupture layer and vertical plots
- [ ] Hoarder and Exile classes, Warden boss rounds
- [ ] One new layer or system per major update, weekly Trial rotation

**Open questions**

- What exactly is in your current 40%? Mapping it onto Phase 1–2 tells you how close launch is.
- Final game name, in case the devs ask for a rename.
- Classes, items, curses and enemies are close to Nullscape's designs. Decide before launch whether to keep them or give a few their own twist; the devs' reply will help.

## Sources

- [NULLSCAPE Wiki (Fandom) main page](https://nullscape.fandom.com/wiki/NULLSCAPE_Wiki)
- [NamuWiki: Nullscape](https://en.namu.wiki/w/Nullscape) (gameplay, difficulties, altars, OST)
- [NamuWiki: Nullscape upgrades](https://en.namu.wiki/w/Nullscape/%EC%97%85%EA%B7%B8%EB%A0%88%EC%9D%B4%EB%93%9C)
- [NamuWiki: Nullscape classes](https://en.namu.wiki/w/Nullscape/%ED%81%B4%EB%9E%98%EC%8A%A4)
- [NamuWiki: Nullscape curses](https://en.namu.wiki/w/Nullscape/%EC%A0%80%EC%A3%BC)
- [Official Nullscape Wiki: Paycheck](https://nullscape.wiki/wiki/Paycheck) (golden gift mechanics)
- [DevForum: GammaNum](https://devforum.roblox.com/t/gammanum-up-to-100x-faster-than-eternitynum/3906397), [DevForum: EternityNum](https://devforum.roblox.com/t/how-to-use-eternitynum/2853584)
