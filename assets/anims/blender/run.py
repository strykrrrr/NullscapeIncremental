"""Run cycle: 30 fps, 16-frame loop in place (frame 17 repeats frame 1 for the seam check).

Brief (v5, 2026-10-11, targeted correction of v4 after the user's review): an athletic stride with clear leg
separation. The front leg lands nearly straight and only softens ~25 degrees; the rear leg extends long behind at
toe-off and only folds during recovery; the recovering foot lifts behind, passes under the hips and drives the knee
forward, then unfolds into extension before landing. Modest lean (~16 degrees), subtle hip/shoulder counter-rotation,
arms swinging evenly forward and back from the shoulders against the legs, hands kept in the direction of travel.
v6 (user: arms and upper body still stiff): arm swing ~70/80 degrees forward/back, elbows 60-110, chest twisting
~30 against the hips with a shoulder dip, the chest pitching once per step, the head holding still in the world.

Thighs are written as world angles (forward of straight down) so the lean cannot bend them by accident; _pose turns
them into the rig's hip values (hip = thigh + pelvis lean). Frames 1-8 are the right step; 9-16 mirror them.
"""

import math

from poses import mirror

ACTION = "Run"
FPS = 30
LOOP = (1, 17)
HALF = 8

# The swinging leg over a whole stride: (thigh angle in the world, knee bend, ankle relative to the shin; + points
# the toes). Index 0 is the frame after its
# own toe-off (frame 6 for the right leg); it then lifts behind, folds, passes under the hips, drives the knee,
# unfolds and paws back slightly before landing on frame 17. The left leg runs the same path 8 frames later.
SWING = [
    (-34, 26, 30),  # lifting off, still long behind; foot still pointed from the push
    (-31, 46, 26),
    (-26, 64, 20),  # heel coming up behind
    (-20, 82, 14),  # trailing behind as the other foot lands
    (-4, 106, 8),  # folding as it comes forward
    (18, 112, 2),  # folded tight, passing under the hips
    (40, 98, -4),  # knee drive, toes lifting
    (56, 74, -8),
    (56, 44, 8),  # unfolding
    (42, 20, 21),  # reaching, nearly straight; sole about level with the ground
    (32, 10, 25),  # paws back just before landing
]
# Rough right-leg values for its stance frames 1-5, same format (ik.solve replaces them; they only seed blocking).
STANCE_SEED = [(30, 12, -18), (20, 22, -2), (8, 26, 20), (-10, 20, 44), (-30, 12, 58)]

# Hips: a small rise and fall, never seated. They dip as the foot lands and again to let the leg reach long
# behind at toe-off, and rise in flight.
BOUNCE = [-0.1, -0.12, -0.12, -0.1, -0.12, 0.0, 0.04, -0.04]


def _cos(frame, lag=0):
    return math.cos(2 * math.pi * (frame - 1 - lag) / (2 * HALF))


def _leg(prefix, thigh, knee, ankle, lean):
    return {prefix + "hip": thigh + lean, prefix + "knee": knee, prefix + "ankle": ankle}


def _pose(frame):
    """Body-terms pose for frames 1-8 (the right step)."""
    i = frame - 1
    lean = 10 + 2 * math.sin(math.pi * i / HALF)
    chest_lean = 6
    c = _cos(frame, lag=1)  # the arms and torso peak a frame after contact
    right = STANCE_SEED[i] if frame <= 5 else SWING[i - 5]
    left = SWING[i + 3]  # the left leg is 8 frames (half a cycle) behind the right
    c2 = math.cos(4 * math.pi * (frame - 1) / (2 * HALF))  # twice per cycle: once per step
    # Arms: big, even swings from the shoulder. In the world the upper arm reaches ~70 forward and ~80 back; the
    # elbow closes to ~110 as the hand comes up in front and opens to ~60 on the back swing.
    arm_center = lean + chest_lean - 5
    pose = {
        "height": BOUNCE[i],
        "lean": lean,
        "chest_lean": chest_lean + 3 * c2,  # the chest dips forward on each landing and lifts in flight
        "pelvis_yaw": 14 * c,  # right hip forward with the right leg
        "chest_yaw": -30 * c,  # shoulders counter-rotate hard against the hips (net ~16 the other way)
        "chest_roll": 5 * c,  # the shoulder of the back-swinging arm dips
        "head_yaw": 14 * c,  # the head holds still in the world: it undoes the chest twist
        "head_roll": -4 * c,
        "head_pitch": 10 - 3 * c2,
        "pelvis_roll": 5 * math.sin(math.pi * i / 4) if frame <= 5 else 0,  # settles over the stance leg
        "L_shoulder": arm_center + 75 * c, "L_elbow": 85 + 25 * c, "L_shoulder_out": 4 - 4 * c,
        "R_shoulder": arm_center - 75 * c, "R_elbow": 85 - 25 * c, "R_shoulder_out": 4 + 4 * c,
    }
    pose.update(_leg("R_", *right, lean))
    pose.update(_leg("L_", *left, lean))
    return pose


KEYS = {}
for _f in range(1, HALF + 1):
    KEYS[_f] = _pose(_f)
    KEYS[_f + HALF] = mirror(_pose(_f))
KEYS[2 * HALF + 1] = KEYS[1]

HEIGHT = {f: KEYS[f]["height"] for f in KEYS}

# Stance foot per frame: (side, toe y, foot pitch toes-down, hip_out). The toe moves back in a straight line at a
# constant 0.475 studs/frame (14.25 studs/s at 30 fps: play the clip at run speed / 14.25) from ahead of the hips to
# behind them; the heel peels up for the toe-off. ik.solve fits the standing leg to it on every stance frame.
STRIDE_SPEED = 0.475
_TOE_START = 1.05
_PITCH = [0, 0, 3, 14, 55]
STANCE = {}
for _i, _pitch in enumerate(_PITCH):
    STANCE[1 + _i] = ("Right", _TOE_START - STRIDE_SPEED * _i, _pitch, 0)
    STANCE[1 + HALF + _i] = ("Left", _TOE_START - STRIDE_SPEED * _i, _pitch, 0)
STANCE[2 * HALF + 1] = STANCE[1]
