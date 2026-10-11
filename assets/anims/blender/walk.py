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
v3 (user: still stiff, arms and legs need more sway): the arms swing ~40% wider and the forearms follow through
further behind the upper arms; the hips drift ~0.08 studs over the standing foot and rock more against the shoulders;
the chest trails the hips by a frame; the free knee lifts higher as it passes.
v4 (user: still stiff, maybe the torso): a light forward lean (~6), the shoulders twist ~19 degrees against the hips
and rock side to side with each step (chest roll ~5), so the torso carries the motion instead of riding still.
"""

from poses import mirror

ACTION = "Walk"
FPS = 30
LOOP = (1, 33)
HALF = 16

KEY_POSES = {
    1: {  # CONTACT
        "height": -0.05, "lean": 6, "chest_lean": 2,
        "R_leg": (24, 4, -14), "L_leg": (-20, 18, 30),
        "R_arm": (-34, 12, -6), "L_arm": (32, 40, 6),
        "pelvis_yaw": 12, "chest_yaw": -19, "pelvis_roll": 2, "chest_roll": -3, "head_pitch": 2, "sway": 0.0,
    },
    5: {  # DOWN
        "height": -0.09, "lean": 7, "chest_lean": 3,
        "R_leg": (16, 18, 0), "L_leg": (-14, 52, 40),
        "R_arm": (-26, 14, -4), "L_arm": (24, 36, 4),
        "pelvis_yaw": 9, "chest_yaw": -14, "pelvis_roll": -5, "chest_roll": 5, "head_pitch": 3, "sway": 0.06,
    },
    9: {  # PASSING
        "height": -0.035, "lean": 6, "chest_lean": 1,
        "R_leg": (0, 8, 0), "L_leg": (18, 68, -8),
        "R_arm": (-4, 20, 0), "L_arm": (4, 26, 0),
        "pelvis_yaw": 0, "chest_yaw": 0, "pelvis_roll": -6, "chest_roll": 5, "head_pitch": 2, "sway": 0.08,
    },
    13: {  # UP
        "height": -0.045, "lean": 6, "chest_lean": 2,
        "R_leg": (-14, 8, 16), "L_leg": (22, 34, -3),
        "R_arm": (20, 32, 4), "L_arm": (-22, 14, -4),
        "pelvis_yaw": -8, "chest_yaw": 13, "pelvis_roll": -3, "chest_roll": 2, "head_pitch": 2, "sway": 0.04,
    },
}

# The arms trail the shoulders a little; the left arm runs a frame behind the right so they never move as a block.
OVERLAP = {
    "UpperTorso": 1,
    "RightUpperArm": 2, "RightLowerArm": 4, "RightHand": 6,
    "LeftUpperArm": 3, "LeftLowerArm": 5, "LeftHand": 7,
    "Head": 3,
}


def _pose(frame):
    k = KEY_POSES[frame]
    lean = k["lean"]
    pose = {
        "height": k["height"],
        "sway": k["sway"],  # the hips drift over the standing foot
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
    for _side, _start, _x in (("Right", 1, 0.5), ("Left", 1 + HALF, -0.5)):
        _f = (_start + _i - 1) % (2 * HALF) + 1
        STANCE[_f].append((_side, _toe, _pitch, 0, _x))  # x: the planted foot stays put while the hips sway
STANCE[2 * HALF + 1] = STANCE[1]
STANCE = {f: feet for f, feet in STANCE.items() if feet}
