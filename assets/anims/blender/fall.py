"""Fall: 30 fps, 32-frame loop (frame 33 repeats frame 1), played while airborne and coming down.

Brief (v2, 2026-10-11; user: v1 was stiff and awkward): a slow float, not a twitch. Arms up and out to the sides
(air pushes them up), legs hanging below the body reaching for the ground with the knees soft, head tipped down to
find the landing. Every half loop the legs and arms trade places a little and the hips rock, and the motion rolls
down each limb (upper arm -> forearm -> hand, thigh -> shin -> foot trail one another), so it waves instead of
switching. Frame 1 is Jump's last pose exactly, so takeoff flows straight in.
"""

from poses import from_world

ACTION = "Fall"
FPS = 30
LOOP = (1, 33)

POSE_A = {
    "height": 0.1, "lean": 2, "chest_lean": 1, "head_pitch": -8,
    "R_leg": (26, 38, 12), "L_leg": (4, 22, 20),
    "R_arm": (34, 40, 0, 70), "L_arm": (18, 34, 0, 80),
    "pelvis_roll": 3, "chest_roll": -2, "pelvis_yaw": 3, "chest_yaw": -4,
}
POSE_B = {
    "height": 0.1, "lean": 3, "chest_lean": 1, "head_pitch": -10,
    "R_leg": (12, 26, 16), "L_leg": (20, 40, 12),
    "R_arm": (20, 34, 0, 80), "L_arm": (32, 42, 0, 70),
    "pelvis_roll": -3, "chest_roll": 2, "pelvis_yaw": -3, "chest_yaw": 4,
}
KEY_POSES = {1: POSE_A, 17: POSE_B, 33: POSE_A}

# The flutter rolls out along every limb: each joint trails the one above it.
OVERLAP = {
    "RightUpperArm": 2, "RightLowerArm": 5, "RightHand": 8,
    "LeftUpperArm": 3, "LeftLowerArm": 6, "LeftHand": 9,
    "RightLowerLeg": 2, "RightFoot": 5, "LeftLowerLeg": 3, "LeftFoot": 6,
    "Head": 3,
}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
