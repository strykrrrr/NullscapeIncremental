"""Jump takeoff: 30 fps, 16 frames, plays once while rising and ends exactly on Fall's first pose.

Brief (v2, 2026-10-11; user: v1 was awkward, not fluid): the game leaves the ground the instant jump is pressed
(Config.Jump: about 0.3 s up to the top, ~9 frames), so frame 1 is already the push. v1 crammed four unrelated poses
into 10 frames (arms up, down, out; knee straight to fully bent in 3 frames). v2 is one continuous motion: the arms
swing in a single arc forward, up and then out into the fall's balance pose; the legs push, fold up, and unfold
again, and the forearms, hands, shins and feet trail the bones above them.
- PUSH (frame 1): stretched long off both toes (fitted to the floor on frames 1-2), arms swinging forward.
- DRIVE (frame 5): right knee driving up, left heel folding up behind, arms at the top of their swing.
- TUCK (frame 10): both knees up under the body near the top of the jump, arms opening out.
- frame 16: Fall's first pose, so the handover has no pop.
Legs are (thigh angle in the world, knee bend, foot pitch in the world); arms are (upper arm angle in the world,
elbow, wrist, lift out to the side). See poses.from_world.
"""

from fall import POSE_A
from poses import from_world

ACTION = "Jump"
FPS = 30

KEY_POSES = {
    1: {  # PUSH
        "height": 0.27, "lean": 8, "chest_lean": 3, "head_pitch": 6,
        "R_leg": (-6, 6, 40), "L_leg": (-12, 10, 45),
        "R_arm": (60, 28, 0, 14), "L_arm": (48, 32, 0, 14),
        "pelvis_yaw": 4, "chest_yaw": -5,
    },
    5: {  # DRIVE
        "height": 0.3, "lean": 6, "chest_lean": 2, "head_pitch": 4,
        "R_leg": (58, 88, 12), "L_leg": (-14, 72, 45),
        "R_arm": (112, 34, 0, 26), "L_arm": (100, 40, 0, 28),
        "pelvis_yaw": 5, "chest_yaw": -6, "pelvis_roll": 2,
    },
    10: {  # TUCK
        "height": 0.24, "lean": 4, "chest_lean": 1, "head_pitch": -2,
        "R_leg": (52, 92, 8), "L_leg": (38, 96, 14),
        "R_arm": (70, 42, 0, 52), "L_arm": (58, 40, 0, 60),
        "pelvis_yaw": 4, "chest_yaw": -5, "pelvis_roll": 3, "chest_roll": -2,
    },
    16: POSE_A,
}

# Forearms, hands, shins and feet trail the bones above them so every limb moves as a whip, not a block.
OVERLAP = {
    "RightLowerArm": 1, "RightHand": 2, "LeftLowerArm": 2, "LeftHand": 3,
    "RightFoot": 1, "LeftFoot": 1, "Head": 1,
}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
HEIGHT = {f: KEYS[f]["height"] for f in KEYS}

# Frames 1-2: both feet still pushing off their toes, fitted to the floor. (side, toe y, pitch, hip_out, foot x)
STANCE = {
    1: [("Right", 0.3, 40, 0, 0.5), ("Left", 0.05, 45, 0, -0.5)],
    2: [("Right", 0.3, 62, 0, 0.5), ("Left", 0.05, 66, 0, -0.5)],
}
