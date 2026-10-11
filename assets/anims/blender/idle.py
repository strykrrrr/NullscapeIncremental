"""Idle loop: 30 fps, 72 frames (2.4 s; frame 73 repeats frame 1 for the seam check).

Brief (2026-10-11): the Runner at rest between runs, built the way the run cycle taught us: a few strong poses, smooth
automatic curves, a cyclic loop, overlap down the arms and head, feet locked to the floor by ik.solve.
An athletic ready stance, not a slump: feet staggered (right a little ahead), knees soft, weight on the right leg,
chest up, arms loose with a slight bend.
- REST (frame 1): weight settled on the right leg: the hips sway over it and the left hip drops.
- INHALE (frame 25): the chest lifts and opens, the arms drift out a touch, the body rises a hair.
- SETTLE (frame 49): breath out, the weight shifts across onto the left leg and the head glances aside.
v2 (user: more weight shift in the feet): the hips sway ~0.23 studs side to side between the legs.
The arms trail the chest by 4 frames and the head by 3, so the breath ripples outwards instead of moving as a block.
Same conventions as run.py: arms are (upper arm angle in the world, elbow bend, wrist).
"""

ACTION = "Idle"
FPS = 30
LOOP = (1, 73)

KEY_POSES = {
    1: {  # REST: weight on the right leg, hips swayed over it, the left hip dropped and its knee soft
        "height": -0.06, "sway": 0.12, "lean": 3, "chest_lean": 2,
        "pelvis_yaw": 8, "chest_yaw": -5, "pelvis_roll": -4, "chest_roll": 3,
        "head_pitch": 3, "head_yaw": -2,
        "R_arm": (-6, 20, 6), "L_arm": (4, 24, 8), "arm_out": 9,
    },
    25: {  # INHALE: the chest lifts and opens on the way across
        "height": -0.04, "sway": 0.03, "lean": 2, "chest_lean": -2,
        "pelvis_yaw": 7, "chest_yaw": -6, "pelvis_roll": -1, "chest_roll": 1,
        "head_pitch": 1, "head_yaw": -3,
        "R_arm": (-4, 16, 4), "L_arm": (6, 20, 6), "arm_out": 12,
    },
    49: {  # SETTLE: breath out, weight shifted onto the left leg, head glances aside
        "height": -0.07, "sway": -0.11, "lean": 4, "chest_lean": 3,
        "pelvis_yaw": 9, "chest_yaw": -3, "pelvis_roll": 4, "chest_roll": -3,
        "head_pitch": 5, "head_yaw": 7,
        "R_arm": (-8, 24, 8), "L_arm": (2, 28, 10), "arm_out": 8,
    },
}

OVERLAP = {
    "RightUpperArm": 3, "RightLowerArm": 4, "RightHand": 5,
    "LeftUpperArm": 4, "LeftLowerArm": 5, "LeftHand": 6,
    "Head": 3,
}


def _pose(k):
    lean = k["lean"]
    pose = {
        "height": k["height"],
        "sway": k["sway"],
        "lean": lean,
        "chest_lean": k["chest_lean"],
        "pelvis_yaw": k["pelvis_yaw"],
        "chest_yaw": k["chest_yaw"],
        "pelvis_roll": k["pelvis_roll"],
        "chest_roll": k["chest_roll"],
        "head_pitch": k["head_pitch"],
        "head_yaw": k["head_yaw"] - (k["pelvis_yaw"] + k["chest_yaw"]),  # head yaw is given in the world
        "head_roll": -(k["pelvis_roll"] + k["chest_roll"]),
        # Seed leg values only; ik.solve plants both feet on every key.
        "R_hip": 12 + lean, "R_knee": 14, "L_hip": -4 + lean, "L_knee": 12,
    }
    for side in ("R", "L"):
        upper, elbow, wrist = k[side + "_arm"]
        pose[side + "_shoulder"] = upper + lean + k["chest_lean"]
        pose[side + "_elbow"] = elbow
        pose[side + "_wrist"] = wrist
        pose[side + "_shoulder_out"] = k["arm_out"]
    return pose


KEYS = {f: _pose(k) for f, k in KEY_POSES.items()}
KEYS[LOOP[1]] = KEYS[1]

HEIGHT = {f: KEYS[f]["height"] for f in KEYS}

# Both feet planted on every key: (side, toe y, foot pitch, hip_out). Right foot a little ahead, left a little behind,
# both flat. When the hips sway sideways the legs angle in or out (hip_out, + = outward) so the feet stay put.
import math

_LEG_DROP = 1.88  # hip joint to ankle, standing
_FEET = (("Right", 0.65), ("Left", 0.15))
STANCE = {}
for _f, _k in KEY_POSES.items():
    _lean_out = math.degrees(math.atan2(_k["sway"], _LEG_DROP))
    STANCE[_f] = [(side, toe, 0, _lean_out if side == "Right" else -_lean_out) for side, toe in _FEET]
STANCE[LOOP[1]] = STANCE[1]
