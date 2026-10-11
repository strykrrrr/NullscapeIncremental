"""Walk cycle: 30 fps, 32-frame loop in place (1.07 s per cycle; frame 33 repeats frame 1 for the seam check).

Brief (2026-10-11): the Runner's normal walk; sprinting switches to the run. Built like the run cycle: a few strong
poses, smooth automatic curves, a cyclic loop, overlap down the arms, and the planted foot fitted to the floor by
ik.solve on every frame it is down. A relaxed, upright walk with a little swagger, not a march.
- CONTACT (frame 1): right heel strikes ahead, left foot still on its toe behind (both feet down), arms at their
  widest, hips lowest-but-one.
- DOWN (frame 5): the weight rolls onto the flat right foot, the body dips to its lowest, the left foot lifts off.
- PASSING (frame 9): the right leg straightens under the body, which rises to its highest; the left foot passes
  under the hips, clear of the floor; the arms pass the body.
- UP (frame 13): the right heel peels up, the left leg reaches forward for its own heel strike on frame 17.
Frames 17-29 mirror them on the other foot. The hips bob once per step: lowest just after contact (DOWN), highest at PASSING, easing back down through UP
(v1 dipped again at UP, two bobs per step, which read as a jittery tempo). Legs are (thigh angle in the world, knee bend,
foot pitch in the world, + = toes down) so the swinging foot's toes can be kept up off the floor; arms are (upper arm
angle in the world, elbow, wrist). Heights stay small: with legs this short a walk barely bobs.
v2 (2026-10-11, from the user's Forsaken reference): the arms hang ~16 degrees out from the sides instead of 5, so the
walk reads wide and relaxed from the game camera behind the player.
"""

from poses import mirror

ACTION = "Walk"
FPS = 30
LOOP = (1, 33)
HALF = 16

KEY_POSES = {
    1: {  # CONTACT
        "height": -0.05, "lean": 3, "chest_lean": 1,
        "R_leg": (24, 4, -14), "L_leg": (-20, 18, 30),
        "R_arm": (-24, 14, -4), "L_arm": (22, 30, 4),
        "pelvis_yaw": 7, "chest_yaw": -9, "pelvis_roll": 0, "chest_roll": 0, "head_pitch": 2,
    },
    5: {  # DOWN
        "height": -0.09, "lean": 4, "chest_lean": 2,
        "R_leg": (16, 18, 0), "L_leg": (-14, 48, 40),
        "R_arm": (-18, 16, -3), "L_arm": (16, 28, 3),
        "pelvis_yaw": 5, "chest_yaw": -6, "pelvis_roll": -3, "chest_roll": 2, "head_pitch": 3,
    },
    9: {  # PASSING
        "height": -0.035, "lean": 3, "chest_lean": 1,
        "R_leg": (0, 8, 0), "L_leg": (14, 62, -6),
        "R_arm": (-2, 18, 0), "L_arm": (2, 22, 0),
        "pelvis_yaw": 0, "chest_yaw": 0, "pelvis_roll": -3, "chest_roll": 2, "head_pitch": 2,
    },
    13: {  # UP
        "height": -0.045, "lean": 3, "chest_lean": 1,
        "R_leg": (-14, 8, 16), "L_leg": (22, 34, -3),
        "R_arm": (14, 26, 3), "L_arm": (-16, 16, -3),
        "pelvis_yaw": -4, "chest_yaw": 6, "pelvis_roll": -1, "chest_roll": 1, "head_pitch": 2,
    },
}

# The arms trail the shoulders a little; the left arm runs a frame behind the right so they never move as a block.
OVERLAP = {
    "RightUpperArm": 1, "RightLowerArm": 3, "RightHand": 4,
    "LeftUpperArm": 2, "LeftLowerArm": 4, "LeftHand": 5,
    "Head": 2,
}


def _pose(frame):
    k = KEY_POSES[frame]
    lean = k["lean"]
    pose = {
        "height": k["height"],
        "lean": lean,
        "chest_lean": k["chest_lean"],
        "pelvis_yaw": k["pelvis_yaw"],
        "chest_yaw": k["chest_yaw"],
        "pelvis_roll": k["pelvis_roll"],  # the free side's hip drops a little as the weight goes over the stance leg
        "chest_roll": k["chest_roll"],
        "head_yaw": -(k["pelvis_yaw"] + k["chest_yaw"]),
        "head_roll": -(k["pelvis_roll"] + k["chest_roll"]),
        "head_pitch": k["head_pitch"],
        "R_shoulder_out": 16,  # arms hang a little away from the body so the silhouette reads from behind
        "L_shoulder_out": 16,
    }
    for side in ("R", "L"):
        thigh, knee, ankle = k[side + "_leg"]
        pose[side + "_hip"] = thigh + lean
        pose[side + "_knee"] = knee
        pose[side + "_ankle"] = ankle + (thigh - knee)  # the key gives the foot's pitch in the world
        upper, elbow, wrist = k[side + "_arm"]
        pose[side + "_shoulder"] = upper + lean + k["chest_lean"]
        pose[side + "_elbow"] = elbow
        pose[side + "_wrist"] = wrist
    return pose


KEYS = {}
for _f in KEY_POSES:
    KEYS[_f] = _pose(_f)
    KEYS[_f + HALF] = mirror(_pose(_f))
KEYS[2 * HALF + 1] = KEYS[1]

HEIGHT = {f: KEYS[f]["height"] for f in KEYS}

# The planted foot, frame by frame: (side, toe y as if flat, pitch, hip_out). It rolls heel -> flat -> toe while moving
# back at a constant 0.08 studs/frame (2.4 studs/s at 30 fps: play the clip at walk speed / 2.4). The right foot is down
# frames 1-19; frames 17-19 are the double support where the left heel has already struck.
STRIDE_SPEED = 0.08
_TOE_AT_CONTACT = 0.85
_PITCH = [-9, -5, -1] + [0] * 8 + [3, 7, 11, 15, 19, 24, 29, 35]  # frames 1-19
STANCE = {f: [] for f in range(1, 2 * HALF + 2)}
for _i, _pitch in enumerate(_PITCH):
    _toe = _TOE_AT_CONTACT - STRIDE_SPEED * _i
    for _side, _start in (("Right", 1), ("Left", 1 + HALF)):
        _f = (_start + _i - 1) % (2 * HALF) + 1
        STANCE[_f].append((_side, _toe, _pitch, 0))
STANCE[2 * HALF + 1] = STANCE[1]
STANCE = {f: feet for f, feet in STANCE.items() if feet}
