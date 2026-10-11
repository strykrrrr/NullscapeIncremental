"""Skydive: 30 fps, 48-frame loop (frame 49 repeats frame 1), played on long, fast falls (the game switches to it after
~0.45 s in the air falling faster than 35 studs/s; Config.Feel.SkydiveAfter / SkydiveMinFall).

Brief (v2, 2026-10-11; user: polish the posing). A stable box position, original to this game:
- the body tipped 65 degrees forward (the game's SkydivePitchDeg, now owned by this clip instead of code), the chest
  arched up out of it, the head lifted to watch the ground ahead;
- upper arms out to the sides just above shoulder height, elbows bent ~90 with the forearms pointing toward the head
  (the shoulder turns ~75 degrees so the elbow folds forward in the body's plane rather than down; measured in Blender);
- legs spread, thighs in line with the body, knees bent ~80 with the shins raised behind and the toes pointed.
The air buffets it: three poses trade a little weight between the sides (one arm rises as the other drops, the hips
roll and yaw against the chest, the body bobs slightly), and the motion runs along each limb, so it ripples.
Angles are relative to the body ("relative": legs (hip, knee, ankle, spread), arms (shoulder turn, elbow, wrist,
lift out to the side)).
"""

from poses import from_world

ACTION = "Skydive"
FPS = 30
LOOP = (1, 49)

_BASE = {"relative": True, "lean": 65}

POSE_A = {
    **_BASE, "height": 0.0, "chest_lean": -20, "head_pitch": 40,
    "R_leg": (-6, 78, 38, 22), "L_leg": (-10, 86, 42, 20),
    "R_arm": (74, 88, 8, 76), "L_arm": (78, 94, 10, 68),
    "pelvis_roll": 3, "chest_roll": -2, "pelvis_yaw": 2, "chest_yaw": -3,
}
POSE_B = {
    **_BASE, "height": 0.04, "chest_lean": -23, "head_pitch": 43,
    "R_leg": (-9, 84, 40, 24), "L_leg": (-7, 80, 38, 24),
    "R_arm": (76, 92, 8, 72), "L_arm": (76, 90, 8, 72),
    "pelvis_roll": 0, "chest_roll": 0, "pelvis_yaw": -1, "chest_yaw": 1,
}
POSE_C = {
    **_BASE, "height": -0.02, "chest_lean": -20, "head_pitch": 40,
    "R_leg": (-11, 88, 42, 20), "L_leg": (-5, 76, 38, 22),
    "R_arm": (78, 95, 10, 67), "L_arm": (73, 86, 8, 77),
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
