"""Jump takeoff: 30 fps, 10 frames, plays once and hands over to Fall (frame 10 is close to Fall's first pose).

Brief (2026-10-11): the game leaves the ground the instant jump is pressed (Config.Jump: 46 studs/s up, about 0.3 s
to the top), so there is no wind-up crouch: frame 1 is already the push. The toes drive off the floor, the arms throw
up, then the knees pull up into a compact tuck that reaches the top of the jump.
- LAUNCH (frame 1): body stretched tall, both feet on their toes (fitted to the floor), arms thrown up and forward.
- RISE (frame 4): the right knee drives up, the left leg trails with the toes pointed, the arms are at their highest.
- TUCK (frame 7): both knees up under the body, the arms opening out for balance.
- TOP (frame 10): the legs start to open again; this is the pose Fall picks up.
Legs are (thigh angle in the world, knee bend, foot pitch in the world); arms are (upper arm angle in the world,
elbow, wrist, lift out to the side). See poses.from_world.
"""

from poses import from_world

ACTION = "Jump"
FPS = 30

KEY_POSES = {
    1: {  # LAUNCH
        "height": 0.27, "lean": 10, "chest_lean": 4, "head_pitch": 8,
        "R_leg": (-6, 6, 40), "L_leg": (-12, 10, 45),
        "R_arm": (105, 30, 0, 15), "L_arm": (90, 40, 0, 15),
        "pelvis_yaw": 4, "chest_yaw": -6,
    },
    4: {  # RISE
        "height": 0.28, "lean": 8, "chest_lean": 2, "head_pitch": 6,
        "R_leg": (55, 85, 10), "L_leg": (-10, 50, 40),
        "R_arm": (130, 40, 0, 25), "L_arm": (100, 50, 0, 25),
        "pelvis_yaw": 6, "chest_yaw": -8, "pelvis_roll": 2,
    },
    7: {  # TUCK
        "height": 0.2, "lean": 6, "chest_lean": 2, "head_pitch": 4,
        "R_leg": (60, 100, 0), "L_leg": (35, 95, 10),
        "R_arm": (85, 50, 0, 35), "L_arm": (75, 55, 0, 35),
        "pelvis_yaw": 3, "chest_yaw": -4, "pelvis_roll": 1,
    },
    10: {  # TOP
        "height": 0.12, "lean": 5, "chest_lean": 2, "head_pitch": 0,
        "R_leg": (35, 60, 5), "L_leg": (18, 60, 10),
        "R_arm": (55, 40, 0, 42), "L_arm": (40, 38, 0, 46),
        "pelvis_yaw": 1, "chest_yaw": -1, "pelvis_roll": 2, "chest_roll": -2,
    },
}

# The hands trail the arms by a frame so the throw-up whips.
OVERLAP = {"RightHand": 1, "LeftHand": 1, "Head": 1}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
HEIGHT = {f: KEYS[f]["height"] for f in KEYS}

# Frames 1-2: both feet still pushing off their toes, fitted to the floor. (side, toe y, pitch, hip_out, foot x)
STANCE = {
    1: [("Right", 0.3, 40, 0, 0.5), ("Left", 0.05, 45, 0, -0.5)],
    2: [("Right", 0.3, 60, 0, 0.5), ("Left", 0.05, 65, 0, -0.5)],
}
