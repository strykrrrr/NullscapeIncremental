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
v10 (user: the forearm stays stiff): the elbow now opens to ~16 at the back of the swing and closes to ~112 at the
front, the hands are keyed, and forearm and hand trail the upper arm by 2-3 frames; the hips and shoulders also tilt
against each other and the chest pitches with each step.
v11 (user: needs more polish; matched against the reference video frame by frame): the reference drives the arms
from a twisting chest, so the back swing now lifts the upper arm to ~90 behind (nearly level), the forward arm
reaches ~55, the shoulders twist ~28 against the hips, and the body leans ~25 with the head lifted to look ahead.
v12 (user's Forsaken reference: the run must read from the camera behind the player): elbows held ~18 degrees out from
the body, the forward arm pumps higher (~68), and the shoulders twist harder against the hips (~36 / 13 at the stride).

Legs are written in world terms: thigh angle forward of straight down, knee bend, ankle relative to the shin
(+ points the toes). Arms: upper arm angle forward of straight down in the world, elbow bend, wrist.
"""

from poses import mirror

ACTION = "Run"
FPS = 30
LOOP = (1, 21)
HALF = 10

KEY_POSES = {
    1: {  # STRIDE: right (red) leg forward, left arm forward
        "height": -0.16, "lean": 14,
        "R_leg": (38, 18, -10), "L_leg": (-34, 40, 30),
        # (upper arm angle in the world, elbow bend, wrist). The elbow keeps working through the whole swing: it
        # opens almost straight at the back of the swing and closes to ~115 at the front, and the hand flicks with it.
        "R_arm": (-92, 52, -12), "L_arm": (68, 108, 8),
        "pelvis_yaw": 13, "chest_yaw": -36, "pelvis_roll": 0, "chest_roll": -4, "chest_lean": 10, "head_pitch": 18,
    },
    3: {  # DOWN: weight drops onto the right foot, left foot lifts off behind
        "height": -0.24, "lean": 17,
        "R_leg": (16, 44, -4), "L_leg": (-18, 100, 20),
        "R_arm": (-74, 48, -8), "L_arm": (54, 104, 6),
        "pelvis_yaw": 8, "chest_yaw": -24, "pelvis_roll": 5, "chest_roll": -2, "chest_lean": 13, "head_pitch": 22,
    },
    6: {  # UP: right leg pushes long behind on its toe, left knee drives, hands close to the body
        "height": -0.15, "lean": 15,
        "R_leg": (-26, 14, 40), "L_leg": (52, 96, -6),
        "R_arm": (2, 78, 4), "L_arm": (-30, 62, -4),
        "pelvis_yaw": -4, "chest_yaw": 8, "pelvis_roll": 3, "chest_roll": 1, "chest_lean": 10, "head_pitch": 18,
    },
    8: {  # FLIGHT: top of the short airborne moment; the back heel folds up off the floor, the front leg unfolds
        "height": 0.0, "lean": 14,
        "R_leg": (-24, 82, 28), "L_leg": (40, 34, 4),
        "R_arm": (60, 106, 10), "L_arm": (-86, 54, -12),
        "pelvis_yaw": -12, "chest_yaw": 32, "pelvis_roll": 0, "chest_roll": 3, "chest_lean": 9, "head_pitch": 17,
    },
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
        "pelvis_roll": k["pelvis_roll"],  # the hips settle over the supporting leg
        "chest_roll": k["chest_roll"],  # the shoulders tilt against the hips
        "head_roll": -(k["pelvis_roll"] + k["chest_roll"]),
        "head_yaw": -(k["pelvis_yaw"] + k["chest_yaw"]),  # the head keeps facing the run
        "head_pitch": k["head_pitch"],
        "R_shoulder_out": 18,  # elbows out from the body: the arm pump reads from behind
        "L_shoulder_out": 18,
    }
    for side in ("R", "L"):
        thigh, knee, ankle = k[side + "_leg"]
        pose[side + "_hip"] = thigh + lean
        pose[side + "_knee"] = knee
        pose[side + "_ankle"] = ankle
        upper, elbow, wrist = k[side + "_arm"]
        pose[side + "_shoulder"] = upper + lean + k["chest_lean"]  # cancel the lean: the angles above are in the world
        pose[side + "_elbow"] = elbow
        pose[side + "_wrist"] = wrist
    return pose


# Follow-through down each arm: the forearm trails the upper arm by 2 frames and the hand trails by 3, so the arm
# whips instead of swinging as one piece; the left arm runs a frame late overall and the head trails the body.
OVERLAP = {
    "RightLowerArm": 2, "RightHand": 3,
    "LeftUpperArm": 1, "LeftLowerArm": 3, "LeftHand": 4,
    "Head": 1,
}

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
