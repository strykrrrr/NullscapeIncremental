"""Vault: 30 fps, 12 frames, plays once over a waist-high obstacle (Config.Parkour.Vault: 0.3 s to clear it, speed
kept), stretched by the game to the move's length.

Brief (2026-10-11): a one-hand side vault, original to this game. The left hand plants on the obstacle, the body tips
onto its side over that arm and the legs swing over together, tucked, to the right; the right arm opens up and out
for balance; then the legs drop and reach for the floor and the body rolls back upright into the run.
- PLANT (1): left hand reaching down and forward, knees lifting, chest over the hand.
- OVER (5): body rolled ~35 degrees, legs tucked and swung out to the side, left arm straight down, right arm high.
- CLEAR (8): legs past the obstacle and extending down, body rolling back.
- RUN (12): back to a running pose with the arms in their swing.
Angles are relative to the body ("relative": legs (hip, knee, ankle, spread), arms (shoulder, elbow, wrist, lift)).
"""

from poses import from_world

ACTION = "Vault"
FPS = 30

KEY_POSES = {
    1: {"relative": True, "height": 0.1, "lean": 24, "chest_lean": 10, "head_pitch": 14,
        "R_leg": (60, 80, 30), "L_leg": (30, 70, 30),
        "R_arm": (40, 40, 0, 30), "L_arm": (70, 10, 20, 14), "pelvis_yaw": -10, "chest_yaw": 8},
    5: {"relative": True, "height": 0.25, "lean": 14, "chest_lean": 6, "head_pitch": 10,
        "R_leg": (88, 112, 20, 30), "L_leg": (80, 116, 20, -10),
        "R_arm": (60, 30, 0, 110), "L_arm": (20, 6, 30, 30), "pelvis_roll": 35, "chest_roll": -10,
        "pelvis_yaw": -20, "chest_yaw": 14},
    8: {"relative": True, "height": 0.1, "lean": 12, "chest_lean": 4, "head_pitch": 8,
        "R_leg": (40, 50, 20, 14), "L_leg": (20, 40, 24, 0),
        "R_arm": (50, 40, 0, 70), "L_arm": (-10, 20, 10, 30), "pelvis_roll": 14, "chest_roll": -4,
        "pelvis_yaw": -8, "chest_yaw": 6},
    12: {"relative": True, "height": -0.1, "lean": 14, "chest_lean": 8, "head_pitch": 14,
         "R_leg": (40, 30, 0), "L_leg": (-10, 50, 30),
         "R_arm": (-50, 60, 0, 16), "L_arm": (50, 90, 0, 16), "pelvis_yaw": 8, "chest_yaw": -16},
}

OVERLAP = {"UpperTorso": 1, "Head": 1, "RightLowerArm": 1, "RightHand": 2, "LeftHand": 1}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
HEIGHT = {f: KEYS[f]["height"] for f in KEYS}
