"""Fall: 30 fps, 40-frame loop (frame 41 repeats frame 1), played while airborne and coming down.

Brief (v3, 2026-10-11; user: needs more humanlike, fluid body movement). A slow float with the body never still:
arms up and out (air pushes them up), legs hanging and reaching for the ground with soft knees, head tipped down to
find the landing. Three different poses rather than a back-and-forth between two, so the loop never reads as a
pendulum: A (right leg forward, hips rolled right), B (legs together, chest arching open, arms highest), C (left leg
forward, hips rolled left). Motion travels down the body in a chain: the hips lead, the chest follows two frames
later, the head four, and each limb rolls out joint by joint (upper arm -> forearm -> hand, thigh -> shin -> foot),
the left side a frame behind the right. Frame 1 (POSE_A) is Jump's last pose, so takeoff flows straight in.
Legs are (thigh angle in the world, knee bend, foot pitch in the world); arms are (upper arm angle in the world,
elbow, wrist, lift out to the side). See poses.from_world.
"""

from poses import from_world

ACTION = "Fall"
FPS = 30
LOOP = (1, 41)

POSE_A = {
    "height": 0.1, "lean": 2, "chest_lean": 1, "head_pitch": -8,
    "R_leg": (26, 34, 14), "L_leg": (2, 20, 22),
    "R_arm": (34, 40, 0, 70), "L_arm": (16, 34, 0, 80),
    "pelvis_roll": 3, "chest_roll": -3, "pelvis_yaw": 4, "chest_yaw": -6,
}
POSE_B = {
    "height": 0.12, "lean": 0, "chest_lean": -3, "head_pitch": -4,
    "R_leg": (12, 30, 16), "L_leg": (16, 44, 10),
    "R_arm": (20, 30, 0, 84), "L_arm": (26, 46, 6, 74),
    "pelvis_roll": 0, "chest_roll": 1, "pelvis_yaw": -1, "chest_yaw": 2,
}
POSE_C = {
    "height": 0.1, "lean": 3, "chest_lean": 2, "head_pitch": -10,
    "R_leg": (6, 24, 20), "L_leg": (24, 40, 12),
    "R_arm": (28, 44, 4, 74), "L_arm": (36, 38, 0, 70),
    "pelvis_roll": -3, "chest_roll": 3, "pelvis_yaw": -3, "chest_yaw": 5,
}
KEY_POSES = {1: POSE_A, 14: POSE_B, 27: POSE_C, 41: POSE_A}

OVERLAP = {
    "UpperTorso": 2, "Head": 4,
    "RightUpperArm": 3, "RightLowerArm": 6, "RightHand": 9,
    "LeftUpperArm": 4, "LeftLowerArm": 7, "LeftHand": 10,
    "RightLowerLeg": 2, "RightFoot": 5, "LeftLowerLeg": 3, "LeftFoot": 6,
}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
