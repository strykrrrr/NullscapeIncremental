"""Run cycle: 30 fps, 20-frame loop in place (0.67 s per cycle; frame 21 repeats frame 1 for the seam check).

Brief (v9, 2026-10-11): rebuilt on the structure of the user's reference tutorial, studied rather than copied.
Few strong poses, smooth automatic curves, a cyclic loop:
- STRIDE (frame 1): the big split. Front leg reaching to land, back leg long behind, opposite arm forward. The same
  pose flipped is frame 11, and frame 21 repeats frame 1.
- DOWN (frame 3): the body drops onto the front foot; the back foot lifts off and turns horizontal.
- UP (frame 6): the body rises higher than the stride pose; the supporting leg pushes long behind on its toe, the
  other knee drives forward with the foot lifted; the hands come in close to the body as the arms pass.
DOWN and UP sit early in each half (frames 3 and 6 rather than 4 and 7), the tutorial's offset that makes the drop
snappy and the rise floaty. One arm runs a frame late (review.build's overlap) so the arms do not move as a block.
v1-v8 keyed the supporting leg on every frame to stop foot slide; the dense curves made the motion stiff.

Legs are written in world terms: thigh angle forward of straight down, knee bend, ankle relative to the shin
(+ points the toes). Arms: upper arm angle forward of straight down in the world, elbow bend.
"""

from poses import mirror

ACTION = "Run"
FPS = 30
LOOP = (1, 21)
HALF = 10
CHEST_LEAN = 5

KEY_POSES = {
    1: {  # STRIDE: right (red) leg forward, left arm forward
        "height": -0.16, "lean": 12,
        "R_leg": (38, 18, -10), "L_leg": (-34, 34, 30),
        "R_arm": (-55, 32), "L_arm": (45, 80),
        "pelvis_yaw": 12, "chest_yaw": -16, "head_pitch": 10,
    },
    3: {  # DOWN: weight drops onto the right foot, left foot lifts off behind
        "height": -0.3, "lean": 15,
        "R_leg": (16, 44, -4), "L_leg": (-22, 88, 20),
        "R_arm": (-38, 45), "L_arm": (28, 85),
        "pelvis_yaw": 6, "chest_yaw": -8, "head_pitch": 13,
    },
    6: {  # UP: right leg pushes long behind on its toe, left knee drives, hands close to the body
        "height": -0.02, "lean": 13,
        "R_leg": (-26, 14, 40), "L_leg": (50, 92, -6),
        "R_arm": (10, 75), "L_arm": (-20, 70),
        "pelvis_yaw": -4, "chest_yaw": 6, "head_pitch": 9,
    },
}


def _pose(frame):
    k = KEY_POSES[frame]
    lean = k["lean"]
    pose = {
        "height": k["height"],
        "lean": lean,
        "chest_lean": CHEST_LEAN,
        "pelvis_yaw": k["pelvis_yaw"],
        "chest_yaw": k["chest_yaw"],
        "head_yaw": -(k["pelvis_yaw"] + k["chest_yaw"]),  # the head keeps facing the run
        "head_pitch": k["head_pitch"],
        "R_shoulder_out": 6,
        "L_shoulder_out": 6,
    }
    for side in ("R", "L"):
        thigh, knee, ankle = k[side + "_leg"]
        pose[side + "_hip"] = thigh + lean
        pose[side + "_knee"] = knee
        pose[side + "_ankle"] = ankle
        upper, elbow = k[side + "_arm"]
        pose[side + "_shoulder"] = upper + lean + CHEST_LEAN  # cancel the lean: the angles above are in the world
        pose[side + "_elbow"] = elbow
    return pose


# Follow-through: the forearms and head trail by a frame, and the whole left arm runs a frame late so the two arms
# never move as one block.
OVERLAP = {"LeftLowerArm": 2, "RightLowerArm": 1, "LeftUpperArm": 1, "Head": 1}

KEYS = {}
for _f in KEY_POSES:
    KEYS[_f] = _pose(_f)
    KEYS[_f + HALF] = mirror(_pose(_f))
KEYS[2 * HALF + 1] = KEYS[1]
