"""Jump takeoff: 30 fps, about 20 frames, plays once while rising and ends on Fall's first pose.

Brief (v3, 2026-10-11; user: needs more humanlike, fluid body movement). The game leaves the ground the instant jump
is pressed (Config.Jump: about 0.3 s up to the top), so frame 1 is already the push. One continuous motion, carried
by the spine: the chest arches open as the arms swing up (the body uncoils), then curls forward as the knees gather
under it, then opens again into the fall. The hips lead and the chest, head and arms follow a frame or more behind
(OVERLAP); the left foot leaves the floor a frame after the right.
- PUSH (frame 1): long off both toes, arms swinging forward from low.
- EXTEND (frame 4): fully stretched, chest arched, head up, arms high; right knee starting to drive.
- GATHER (frame 8): knees up under the body, chest curling forward, arms coming out and down.
- OPEN (frame 12): legs unfolding below, arms out, head tipping down to look for the ground.
- frame 17: Fall's first pose.
Legs are (thigh angle in the world, knee bend, foot pitch in the world); arms are (upper arm angle in the world,
elbow, wrist, lift out to the side). See poses.from_world.
"""

from fall import POSE_A
from poses import from_world

ACTION = "Jump"
FPS = 30

KEY_POSES = {
    1: {  # PUSH
        "height": 0.27, "lean": 8, "chest_lean": 5, "head_pitch": 6,
        "R_leg": (-6, 6, 40), "L_leg": (-12, 10, 45),
        "R_arm": (40, 24, 0, 12), "L_arm": (30, 28, 0, 12),
        "pelvis_yaw": 4, "chest_yaw": -6,
    },
    4: {  # EXTEND
        "height": 0.3, "lean": 6, "chest_lean": -6, "head_pitch": 12,
        "R_leg": (40, 60, 15), "L_leg": (-16, 40, 45),
        "R_arm": (115, 28, -8, 22), "L_arm": (100, 34, -6, 24),
        "pelvis_yaw": 5, "chest_yaw": -7, "pelvis_roll": 1,
    },
    8: {  # GATHER
        "height": 0.26, "lean": 5, "chest_lean": 6, "head_pitch": 0,
        "R_leg": (55, 95, 8), "L_leg": (36, 92, 14),
        "R_arm": (80, 40, 4, 50), "L_arm": (66, 44, 4, 56),
        "pelvis_yaw": 5, "chest_yaw": -6, "pelvis_roll": 3, "chest_roll": -2,
    },
    12: {  # OPEN
        "height": 0.14, "lean": 3, "chest_lean": 2, "head_pitch": -6,
        "R_leg": (34, 55, 10), "L_leg": (14, 36, 18),
        "R_arm": (45, 40, 0, 66), "L_arm": (30, 36, 0, 74),
        "pelvis_yaw": 4, "chest_yaw": -6, "pelvis_roll": 3, "chest_roll": -3,
    },
    17: POSE_A,
}

OVERLAP = {
    "UpperTorso": 1, "Head": 2,
    "RightUpperArm": 1, "RightLowerArm": 2, "RightHand": 3,
    "LeftUpperArm": 2, "LeftLowerArm": 3, "LeftHand": 4,
    "RightFoot": 1, "LeftFoot": 2,
}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
HEIGHT = {f: KEYS[f]["height"] for f in KEYS}

# Pushing off the toes, fitted to the floor; the left foot stays down a frame longer. (side, toe y, pitch, hip_out, x)
STANCE = {
    1: [("Right", 0.3, 40, 0, 0.5), ("Left", 0.05, 45, 0, -0.5)],
    2: [("Left", 0.05, 64, 0, -0.5)],
}
