"""Run cycle: 30 fps, 16-frame loop in place (frame 17 repeats frame 1 for the seam check).

Brief (v7, 2026-10-11, from the user's contact-sheet review): four readable key poses per step, posed first and
checked in side view before any smoothing.
- CONTACT (frame 1): front foot reaches clearly ahead, leg nearly straight; back leg trails with the heel up;
  opposite arm forward. Hips mid-height.
- DOWN (frame 3): the supporting knee bends ~65 as the body drops to its lowest; the free leg folds and passes under
  the hips.
- PUSH (frame 5): the supporting leg extends long behind on the ball of the foot; the free knee drives forward.
- PEAK (frame 7): both feet clearly off the ground at the highest point, legs split in opposite phases.
Frames 9-15 mirror them on the other foot. Round 2 (user review): the landing foot ~1.1 studs ahead of the hips with
a slightly bent knee, the body travelling over the supporting foot in DOWN, PUSH as the last grounded frame (toe on
the floor), forward hands lowered with the elbows opened to ~80. Modest forward lean; arms swing forward and back beside the body (not
across the chest) with the elbows bent; red (right) leg forward = red arm back.

Legs are written in world terms: thigh angle forward of straight down, knee bend, ankle relative to the shin
(+ points the toes). _pose converts thighs to the rig's hip values (hip = thigh + pelvis lean). The supporting leg on
frames 1-5 is fitted by ik.solve to a foot that moves back along the ground at a constant speed (no sliding).
"""

from poses import mirror

ACTION = "Run"
FPS = 30
LOOP = (1, 17)
HALF = 8

LEAN = 13  # pelvis, unless a key pose sets its own
CHEST_LEAN = 5

# Key poses for the right step. R_ is the right (red) leg, L_ the left (blue).
KEY_POSES = {
    1: {  # CONTACT
        "height": -0.4, "lean": 12,
        "R_leg": (34, 10, -5), "L_leg": (-26, 72, 25),
        "R_arm": (-55, 65), "L_arm": (40, 80),  # (upper arm angle in the world, elbow bend)
        "pelvis_yaw": 18, "chest_yaw": -16,
    },
    3: {  # DOWN
        "height": -0.44, "lean": 16,
        "R_leg": (28, 65, 0), "L_leg": (8, 108, 10),
        "R_arm": (-32, 70), "L_arm": (28, 82),
        "pelvis_yaw": 8, "chest_yaw": -8,
    },
    5: {  # PUSH
        "height": -0.06, "lean": 15,
        "R_leg": (-36, 12, 45), "L_leg": (55, 85, -5),
        "R_arm": (32, 80), "L_arm": (-40, 65),
        "pelvis_yaw": -8, "chest_yaw": 10,
    },
    7: {  # PEAK
        "height": 0.05, "lean": 12,
        "R_leg": (-24, 72, 25), "L_leg": (48, 32, 10),
        "R_arm": (40, 80), "L_arm": (-55, 65),
        "pelvis_yaw": -14, "chest_yaw": 16,
    },
}


def _pose(frame):
    k = KEY_POSES[frame]
    lean = k.get("lean", LEAN)
    pose = {
        "height": k["height"],
        "lean": lean,
        "chest_lean": CHEST_LEAN,
        "pelvis_yaw": k["pelvis_yaw"],
        "chest_yaw": k["chest_yaw"],
        "head_yaw": -(k["pelvis_yaw"] + k["chest_yaw"]),  # the head keeps facing the run
        "head_pitch": 10,
        "R_shoulder_out": 8,
        "L_shoulder_out": 8,
    }
    for side in ("R", "L"):
        thigh, knee, ankle = k[side + "_leg"]
        pose[side + "_hip"] = thigh + lean
        pose[side + "_knee"] = knee
        pose[side + "_ankle"] = ankle
        upper, elbow = k[side + "_arm"]
        pose[side + "_shoulder"] = upper + lean + CHEST_LEAN  # cancel the lean: angles above are in the world
        pose[side + "_elbow"] = elbow
    return pose


KEYS = {}
for _f in KEY_POSES:
    KEYS[_f] = _pose(_f)
    KEYS[_f + HALF] = mirror(_pose(_f))
KEYS[2 * HALF + 1] = KEYS[1]

# Root height on the supporting frames (the key heights, with the in-betweens), and through the flight.
HEIGHT = {1: -0.4, 2: -0.44, 3: -0.44, 4: -0.3, 5: -0.06, 6: 0.02, 7: 0.05, 8: -0.2}
HEIGHT.update({f + HALF: h for f, h in list(HEIGHT.items())})
HEIGHT[2 * HALF + 1] = HEIGHT[1]

# Supporting foot per frame: (side, toe y, foot pitch toes-down, hip_out). The toe moves back in a straight line at
# a constant 0.625 studs/frame (18.75 studs/s at 30 fps: play the clip at run speed / 18.75), from well ahead of the hips at
# contact to well behind them at push-off, the heel peeling up from frame 4.
STRIDE_SPEED = 0.625
_TOE_START = 1.75
_PITCH = [0, 0, 2, 16, 45]
STANCE = {}
for _i, _pitch in enumerate(_PITCH):
    STANCE[1 + _i] = ("Right", _TOE_START - STRIDE_SPEED * _i, _pitch, 0)
    STANCE[1 + HALF + _i] = ("Left", _TOE_START - STRIDE_SPEED * _i, _pitch, 0)
STANCE[2 * HALF + 1] = STANCE[1]
