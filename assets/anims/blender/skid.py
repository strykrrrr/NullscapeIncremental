"""Skid (slide-stop): 30 fps, 14 frames, plays once when letting go of every direction at sprint speed (the game brakes
at Config.Movement.SkidDecel, ~0.45 s from a full sprint) and holds its last frame until the body stops.

Brief (2026-10-11): a dramatic running slide-stop. Out of the sprint (frame 1, the run's stride) the hips drop
suddenly (frame 3), the torso throws back against the momentum and the lead (right) leg shoots forward with the heel
digging in, toes up, while the trailing leg bends deep under the body to brake (frame 6; v2: hips higher and the lead foot further out, so the
lead leg is nearly straight and the pose reads as a skid, not a crouch); the arms fly forward and
out to catch the balance. Frames 6-14 are a controlled deceleration: the body keeps sinking a little as the brake
bites, then settles into a strong low final silhouette with the hips slightly risen and the chest coming forward
(not a crouch, not sitting). Both feet are fitted to the floor from frame 3 (in place: the game carries the body).
"""

from poses import from_world

import run

ACTION = "Skid"
FPS = 30

KEY_POSES = {
    3: {"height": -0.45, "lean": -8, "chest_lean": -4, "head_pitch": 6, "pelvis_yaw": 10, "chest_yaw": -14,
        "R_leg": (30, 20, -20), "L_leg": (-10, 60, 20), "R_arm": (20, 40, 0, 30), "L_arm": (50, 50, 0, 30)},
    6: {"height": -0.72, "lean": -26, "chest_lean": -8, "head_pitch": 14, "pelvis_yaw": 14, "chest_yaw": -18,
        "R_leg": (50, 10, -30), "L_leg": (0, 110, 20), "R_arm": (60, 30, 0, 50), "L_arm": (80, 40, 0, 40)},
    10: {"height": -0.8, "lean": -22, "chest_lean": -4, "head_pitch": 12, "pelvis_yaw": 14, "chest_yaw": -16,
         "R_leg": (50, 12, -30), "L_leg": (0, 115, 20), "R_arm": (50, 36, 0, 46), "L_arm": (70, 46, 0, 36)},
    14: {"height": -0.7, "lean": -12, "chest_lean": 4, "head_pitch": 8, "pelvis_yaw": 12, "chest_yaw": -12,
         "R_leg": (45, 15, -25), "L_leg": (0, 105, 20), "R_arm": (30, 40, 0, 36), "L_arm": (40, 50, 0, 30)},
}

OVERLAP = {"UpperTorso": 1, "Head": 2, "RightLowerArm": 2, "RightHand": 3, "LeftLowerArm": 2, "LeftHand": 3}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
KEYS[1] = run._pose(1)
HEIGHT = {f: KEYS[f]["height"] for f in KEYS}

# Lead foot far forward on its heel, trailing foot under the hips. (side, toe y, pitch, hip_out, foot x)
_PLANT = [("Right", 2.15, -35, 0, 0.55), ("Left", -0.1, 20, 0, -0.55)]
STANCE = {f: list(_PLANT) for f in range(3, 15)}
