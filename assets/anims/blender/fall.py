"""Fall: 30 fps, 24-frame loop (frame 25 repeats frame 1), played while airborne and coming down.

Brief (2026-10-11): picks up from the top of Jump (or walking off an edge). Legs hang a little open and bent, ready
to land, one ahead of the other; arms out to the sides for balance, elbows soft. A slow flutter (the legs and arms
trade places a little, the hips and shoulders rock) keeps it alive without reading as swimming. The head tips down
slightly to look for the ground. Long falls are handled separately (the skydive).
"""

from poses import from_world

ACTION = "Fall"
FPS = 30
LOOP = (1, 25)

KEY_POSES = {
    1: {
        "height": 0.05, "lean": 4, "chest_lean": 2, "head_pitch": -4,
        "R_leg": (22, 42, 8), "L_leg": (0, 24, 14),
        "R_arm": (40, 35, 0, 46), "L_arm": (24, 30, 0, 52),
        "pelvis_roll": 2, "chest_roll": -2, "pelvis_yaw": 2, "chest_yaw": -3,
    },
    13: {
        "height": 0.05, "lean": 5, "chest_lean": 2, "head_pitch": -6,
        "R_leg": (12, 30, 10), "L_leg": (10, 40, 8),
        "R_arm": (28, 30, 0, 54), "L_arm": (38, 38, 0, 44),
        "pelvis_roll": -2, "chest_roll": 2, "pelvis_yaw": -2, "chest_yaw": 3,
    },
}
KEY_POSES[25] = KEY_POSES[1]

# Arms and hands lag the body so the flutter rolls out to the fingertips.
OVERLAP = {
    "RightUpperArm": 2, "RightLowerArm": 3, "RightHand": 4,
    "LeftUpperArm": 2, "LeftLowerArm": 3, "LeftHand": 4,
    "Head": 2,
}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
