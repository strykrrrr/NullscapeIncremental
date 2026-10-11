"""Run cycle: 30 fps, 20-frame loop in place (0.67 s per cycle; frame 21 repeats frame 1 for the seam check).

Brief (v9, 2026-10-11): rebuilt on the structure of the user's reference tutorial, studied rather than copied.
Few strong poses, smooth automatic curves, a cyclic loop:
- STRIDE (frame 1): the big split. Front leg reaching to land, back leg long behind, opposite arm forward. The same
  pose flipped is frame 11, and frame 21 repeats frame 1.
- DOWN (frame 3): the body drops onto the front foot; the back foot lifts off and turns horizontal.
- UP (frame 6): the body rises higher than the stride pose; the supporting leg pushes long behind on its toe, the
  other knee drives forward with the foot lifted; the hands come in close to the body as the arms pass.
- FLIGHT (frame 8): both feet off the floor; the back heel folds up so it never drags, the front leg unfolds.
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
        "height": -0.24, "lean": 15,
        "R_leg": (16, 44, -4), "L_leg": (-22, 88, 20),
        "R_arm": (-38, 45), "L_arm": (28, 85),
        "pelvis_yaw": 6, "chest_yaw": -8, "head_pitch": 13,
    },
    6: {  # UP: right leg pushes long behind on its toe, left knee drives, hands close to the body
        "height": -0.12, "lean": 13,
        "R_leg": (-26, 14, 40), "L_leg": (50, 92, -6),
        "R_arm": (10, 75), "L_arm": (-20, 70),
        "pelvis_yaw": -4, "chest_yaw": 6, "head_pitch": 9,
    },
    8: {  # FLIGHT: top of the short airborne moment; the back heel folds up off the floor, the front leg unfolds
        "height": 0.0, "lean": 12,
        "R_leg": (-28, 64, 28), "L_leg": (40, 34, 4),
        "R_arm": (35, 82), "L_arm": (-45, 34),
        "pelvis_yaw": -9, "chest_yaw": 12, "head_pitch": 10,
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

# Ground contact: on every frame the supporting foot is down (1-6), ik.solve fits only that leg so its toe sits on
# the floor on one straight track moving back at a constant 0.4 studs/frame (12 studs/s at 30 fps: play the clip at
# run speed / 12). The body's height stays on the sparse keys below, so its curve stays smooth.
# (side, toe y, foot pitch toes-down, hip_out)
STRIDE_SPEED = 0.4
_TOE_AT_CONTACT = 1.15
_PITCH = {1: 0, 2: 0, 3: 0, 4: 4, 5: 16, 6: 40}
STANCE = {}
for _f, _pitch in _PITCH.items():
    _toe = _TOE_AT_CONTACT - STRIDE_SPEED * (_f - 1)
    STANCE[_f] = ("Right", _toe, _pitch, 0)
    STANCE[_f + HALF] = ("Left", _toe, _pitch, 0)
STANCE[2 * HALF + 1] = STANCE[1]

# Root height at the keys.
HEIGHT = {f: KEYS[f]["height"] for f in KEYS}
