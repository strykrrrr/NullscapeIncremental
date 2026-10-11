"""Vault: 30 fps, 12 frames, plays once over (or onto) a waist-high obstacle; the game stretches it to the vault's real
length (MovementController.Snapshot.MoveLength), so it always plays in full.

Brief (v2, 2026-10-11; user: the hand should go onto the obstacle and help get over it, like in real life). A one-hand
side vault. The game carries the body along an arc whose highest point puts the root ~1.65 studs above the obstacle's
top (ParkourController.startVault), so mid-vault the top sits at z ~3.16 in this rig (root 4.81 - 1.65): the left
hand is placed there and moves back along it as the body passes, like a planted foot.
- REACH (1): chest dips toward the obstacle, left arm reaching forward and down, knees starting to lift.
- PLANT (3): hand on the top ahead of the shoulder, body rolling onto that arm, knees tucking.
- OVER (5): body rolled ~40 degrees over the planted arm (searched in Blender: hand on the top, tucked feet ~0.2
  studs above it, hips ~0.5 above), legs swung out to the open side, right arm up and out for balance.
- PUSH (8): the hand pushes off behind the shoulder, the legs drop and reach for the floor, the body rolls back upright.
- RUN (12): back to a running pose with the arms in their swing.
Angles are relative to the body ("relative": legs (hip, knee, ankle, spread), arms (shoulder, elbow, wrist, lift)).
"""

from poses import from_world

ACTION = "Vault"
FPS = 30

KEY_POSES = {
    1: {"relative": True, "height": 0.1, "lean": 24, "chest_lean": 10, "head_pitch": 4, "pelvis_roll": -15,
        "chest_roll": 4, "pelvis_yaw": -10, "chest_yaw": 8,
        "R_leg": (60, 80, 30, 20), "L_leg": (30, 70, 30, -10),
        "R_arm": (40, 40, 0, 30), "L_arm": (40, 8, 20, 4)},
    3: {"relative": True, "height": 0.15, "lean": 18, "chest_lean": 8, "head_pitch": 6, "pelvis_roll": -30,
        "chest_roll": 10, "pelvis_yaw": -16, "chest_yaw": 12,
        "R_leg": (85, 125, 20, 50), "L_leg": (77, 129, 20, -30),
        "R_arm": (60, 30, 0, 80), "L_arm": (30, 4, 30, 0)},
    5: {"relative": True, "height": 0.2, "lean": 14, "chest_lean": 6, "head_pitch": 10, "pelvis_roll": -40,
        "chest_roll": 12, "pelvis_yaw": -20, "chest_yaw": 14,
        "R_leg": (95, 145, 20, 75), "L_leg": (87, 149, 20, -55),
        "R_arm": (60, 30, 0, 110), "L_arm": (10, 4, 30, 0)},
    8: {"relative": True, "height": 0.1, "lean": 12, "chest_lean": 4, "head_pitch": 8, "pelvis_roll": -15,
        "chest_roll": 4, "pelvis_yaw": -8, "chest_yaw": 6,
        "R_leg": (40, 50, 20, 20), "L_leg": (20, 40, 24, 0),
        "R_arm": (50, 40, 0, 70), "L_arm": (-20, 10, 20, 10)},
    12: {"relative": True, "height": -0.1, "lean": 14, "chest_lean": 8, "head_pitch": 14,
         "R_leg": (40, 30, 0), "L_leg": (-10, 50, 30),
         "R_arm": (-50, 60, 0, 16), "L_arm": (50, 90, 0, 16), "pelvis_yaw": 8, "chest_yaw": -16},
}

OVERLAP = {"UpperTorso": 1, "Head": 1, "RightLowerArm": 1, "RightHand": 2}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
HEIGHT = {f: KEYS[f]["height"] for f in KEYS}
