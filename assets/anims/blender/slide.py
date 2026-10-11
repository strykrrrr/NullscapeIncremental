"""Slide: 30 fps, 24-frame loop (frame 25 repeats frame 1), held for as long as the slide lasts.

Brief (2026-10-11): a low, fast side-slide, original to this game. The game lowers the body 0.8 studs while sliding
(Config.Slide.StandHeight 2.2 vs 3), so this clip is built against a floor 0.8 studs higher than standing
(GROUND_RAISE) and its heights are fitted in Blender so the body rides just on that floor. The lean back is owned here
(MovementController no longer tilts the root). Pose: hips turned ~25 degrees to the side, lead (right) leg stretched
out in front with the toes up, rear (left) leg folded under with the shin along the ground, body leaning back with
the head up to see ahead, front arm forward for balance, back hand trailing at the floor. The loop is a small,
fast chatter (the ground rushing past): the body bobs a hair, arms and head shiver a few degrees out of step.
Angles are relative to the body ("relative": legs (hip, knee, ankle), arms (shoulder, elbow, wrist, lift)).
"""

from poses import from_world

ACTION = "Slide"
FPS = 30
LOOP = (1, 25)
GROUND_RAISE = 0.8  # Config.Slide: standing root height 3 minus crouched 2.2

_BASE = {
    "relative": True, "lean": -22, "chest_lean": 6, "pelvis_yaw": 25, "chest_yaw": -12,
    "R_leg": (76, 6, -30), "L_leg": (22, 96, 40),
}

POSE_A = {**_BASE, "height": -1.15, "head_pitch": 16, "pelvis_roll": 4,
          "R_arm": (72, 40, 6, 22), "L_arm": (-38, 12, 0, 34)}
POSE_B = {**_BASE, "height": -1.12, "head_pitch": 13, "pelvis_roll": 5,
          "R_arm": (76, 36, 4, 20), "L_arm": (-42, 16, 0, 36)}
POSE_C = {**_BASE, "height": -1.15, "head_pitch": 15, "pelvis_roll": 3,
          "R_arm": (70, 42, 8, 24), "L_arm": (-36, 10, 0, 33)}
KEY_POSES = {1: POSE_A, 9: POSE_B, 17: POSE_C, 25: POSE_A}

OVERLAP = {"RightLowerArm": 1, "RightHand": 2, "LeftLowerArm": 2, "LeftHand": 3, "Head": 1}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
HEIGHT = {f: KEYS[f]["height"] for f in KEYS}
