---
name: roblox-animation
description: Create and polish character animation for this game, which is procedural on R15 via PoseController and PoseMath (walk/run lean, slide, skid, jump, fall, land, abilities, hit, void fall, respawn). Use this whenever touching character poses, movement feel, PoseController/PoseMath, or when the user says movement or animation looks stiff, robotic, snappy, floaty or wrong.
---

# Animation (procedural, R15)

Read `docs/style-guide.md` (Animation language) and `docs/reference/README.md` (measured reference timings) first. Keep the procedural architecture; don't add KeyframeSequences unless the user asks.

## Style
- Strong key poses, stepped updates at 12 fps (snap joint targets every 0.083 s); smooth only between states (~0.1 s).
- Torso lean carries speed (walk 18° → top speed 40°), head counter-pitches to keep eyes level, arms swept back and out (50° → 80°), legs close together with a small mirrored sway — the character glides on momentum, it doesn't step.
- Hips and torso lead, limbs follow with overlap. Never move every part at the same speed.

## Before building any animation, write the pose plan
Starting pose → anticipation → main action → peak/contact → recovery → ending pose → transition into the next state, each with times. Fast actions: short anticipation, very fast action, brief peak, controlled recovery. Heavy actions: stronger anticipation, acceleration, strong impact, slower recovery.

## Rules
- Poses are data: per state, a table of joint → rotation at time t, in `PoseMath`. `PoseController` only evaluates and applies.
- Gameplay never waits on animation. Timings live in `Config`; animation reads the same numbers.
- Priority: ability and hit interrupt locomotion; void fall and respawn interrupt everything.
- One controller per character; no duplicate animators.

## Verifying
1. Render a pose sheet: in Studio, step the pose evaluation at fixed times (e.g. 8 frames across the cycle), pose a dummy R15 rig at each, capture from the side and 3/4 view, and tile them into one contact sheet. Review it with `roblox-visual-verify`.
2. Check at normal speed, slow motion (0.25×) and on loop at gameplay distance.
3. Look for: snapping between states, floating feet, odd joint rotations (elbows/knees bending backwards), loss of balance, unclear silhouette. Fix the biggest problem before adding detail.

## Lessons (append here when something goes wrong, with the reason)
- Joint Transforms never replicate: every client must pose every visible character itself. Read other players from what
  does replicate (root velocity, facing, a floor ray) rather than adding remotes; the slide shows as a crouched root height.
- A new state blends over Config.Pose.BlendSeconds, so on its very first frame a pose is only partly there. Tests check
  "started moving on the frame" and "fully there after BlendSeconds", not the full pose on frame one.
- Measure heights from the BUILT floor (a raycast), never from TileGen's layout numbers: the built hub top sat 1 stud below
  Hub.TopA, which made a standing character read as airborne in a test.
