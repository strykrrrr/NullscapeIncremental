"""Skydive: 30 fps, 48-frame loop (frame 49 repeats frame 1), played on long, fast falls (the game switches to it after
~0.45 s in the air falling faster than 35 studs/s; Config.Feel.SkydiveAfter / SkydiveMinFall).

Brief (2026-10-11): a stable box position, original to this game. The body is tipped 65 degrees forward (the game's
SkydivePitchDeg, now owned by this clip instead of code), the chest arched up out of it and the head lifted to watch
the ground ahead; arms spread wide with the elbows bent, legs apart with the knees bent and the shins raised. The air
buffets it: three poses trade a little weight between the sides (one arm dips as the other lifts, the hips roll and
yaw against the chest), and the motion runs along each limb, so it ripples rather than twitches.
Angles are relative to the body ("relative": legs (hip, knee, ankle, spread), arms (shoulder, elbow, wrist, lift)).
"""

from poses import from_world

ACTION = "Skydive"
FPS = 30
LOOP = (1, 49)

_BASE = {"relative": True, "height": 0.0, "lean": 65}

POSE_A = {
    **_BASE, "chest_lean": -16, "head_pitch": 34,
    "R_leg": (-4, 72, 30, 18), "L_leg": (-10, 80, 34, 16),
    "R_arm": (26, 44, 6, 82), "L_arm": (32, 50, 8, 78),
    "pelvis_roll": 3, "chest_roll": -2, "pelvis_yaw": 2, "chest_yaw": -3,
}
POSE_B = {
    **_BASE, "chest_lean": -19, "head_pitch": 38,
    "R_leg": (-8, 78, 34, 20), "L_leg": (-6, 74, 30, 20),
    "R_arm": (30, 48, 8, 86), "L_arm": (28, 46, 6, 86),
    "pelvis_roll": 0, "chest_roll": 0, "pelvis_yaw": -1, "chest_yaw": 1,
}
POSE_C = {
    **_BASE, "chest_lean": -16, "head_pitch": 34,
    "R_leg": (-11, 82, 34, 16), "L_leg": (-3, 70, 30, 18),
    "R_arm": (33, 52, 8, 77), "L_arm": (25, 42, 6, 83),
    "pelvis_roll": -3, "chest_roll": 2, "pelvis_yaw": -2, "chest_yaw": 3,
}
KEY_POSES = {1: POSE_A, 17: POSE_B, 33: POSE_C, 49: POSE_A}

OVERLAP = {
    "UpperTorso": 2, "Head": 4,
    "RightUpperArm": 3, "RightLowerArm": 6, "RightHand": 9,
    "LeftUpperArm": 4, "LeftLowerArm": 7, "LeftHand": 10,
    "RightLowerLeg": 3, "RightFoot": 6, "LeftLowerLeg": 4, "LeftFoot": 7,
}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
