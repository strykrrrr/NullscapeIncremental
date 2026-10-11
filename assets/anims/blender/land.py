"""Land: 30 fps, about 29 frames (just under 1 s), plays once on touching down. Built for a big drop (a ~20 stud
fall); the game can play it faster for small hops.

Brief (v3, 2026-10-11; user: needs more humanlike, fluid body movement). The weight arrives, sinks and is pushed back
up, and the body takes it as a chain rather than one block:
- TOUCH (frame 1): right toes touch first, legs long; the left foot lands a frame later (toes first on both, heels
  rolling down over the next frames).
- COMPRESS (frame 4): halfway down and still moving fast, the hips tipping onto the right leg that landed first.
- BOTTOM (frame 7): the deepest point. The spine curls further than the hips lean, arms thrown forward and down by
  their momentum; the head comes up last so the eyes find the path.
- SETTLE (frame 11): held barely above the bottom while the legs take the load.
- RISE (frame 17): the hips lead the way up while the chest is still curled; it unrolls from the bottom up.
- OVERSHOOT (frame 21): the push carries the body a touch too tall, arms swinging slightly behind.
- STAND (frame 24): settles back to Idle's rest pose so it blends into idle, walk or run.
The chest trails the hips by two frames, the head by three and the arms by two to five, so every part keeps moving
after the one before it stops. Both feet are fitted to the floor whenever they are down (ik.solve); only the left
leg's reach on frame 1 is keyed.
Arms are (upper arm angle in the world, elbow, wrist, lift out to the side). See poses.from_world.
"""

from poses import from_world

ACTION = "Land"
FPS = 30

_LEGS = {"R_leg": (0, 0, 0), "L_leg": (0, 0, 0)}  # placeholders: ik.solve fits the planted legs

KEY_POSES = {
    1: {  # TOUCH
        "height": 0.16, "lean": 3, "chest_lean": -2, "head_pitch": -8,
        "R_arm": (30, 40, 0, 70), "L_arm": (20, 36, 0, 76),
        "R_leg": (0, 0, 0), "L_leg": (14, 26, 22),  # left foot still reaching, a frame from the floor
    },
    4: {  # COMPRESS
        "height": -0.62, "lean": 18, "chest_lean": 6, "head_pitch": 0,
        "R_arm": (34, 46, 4, 54), "L_arm": (26, 44, 4, 58),
        "pelvis_roll": 3, "chest_roll": -2, **_LEGS,
    },
    7: {  # BOTTOM
        "height": -1.0, "lean": 30, "chest_lean": 16, "head_pitch": 20,
        "R_arm": (46, 52, 14, 28), "L_arm": (38, 58, 14, 30),
        "pelvis_roll": 1, "chest_roll": -1, **_LEGS,
    },
    11: {  # SETTLE
        "height": -0.96, "lean": 31, "chest_lean": 15, "head_pitch": 24,
        "R_arm": (40, 50, 12, 22), "L_arm": (34, 54, 12, 24),
        "pelvis_roll": -1, "chest_roll": 1, **_LEGS,
    },
    17: {  # RISE
        "height": -0.4, "lean": 16, "chest_lean": 10, "head_pitch": 14,
        "R_arm": (16, 34, 6, 14), "L_arm": (12, 36, 6, 14), **_LEGS,
    },
    21: {  # OVERSHOOT
        "height": -0.015, "lean": 4, "chest_lean": 2, "head_pitch": 4,
        "R_arm": (-8, 16, 0, 6), "L_arm": (-2, 18, 0, 6), **_LEGS,
    },
    24: {  # STAND
        "height": -0.05, "lean": 3, "chest_lean": 1, "head_pitch": 2,
        "R_arm": (-4, 14, 0, 5), "L_arm": (4, 16, 0, 5), **_LEGS,
    },
}

OVERLAP = {
    "UpperTorso": 2, "Head": 3,
    "RightUpperArm": 2, "RightLowerArm": 3, "RightHand": 4,
    "LeftUpperArm": 3, "LeftLowerArm": 4, "LeftHand": 5,
}
END = 24 + max(OVERLAP.values())  # the clip runs until the last trailing bone has settled

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
HEIGHT = {f: KEYS[f]["height"] for f in KEYS}

# Feet planted, a little apart and the right slightly ahead. Toes touch first and the heels roll down; the left foot
# lands a frame after the right. (side, toe y, pitch, hip_out, foot x)
_RIGHT_PITCH = {1: 30, 2: 14, 3: 4}
_LEFT_PITCH = {2: 30, 3: 12, 4: 3}
STANCE = {
    f: [("Right", 0.7, _RIGHT_PITCH.get(f, 0), 0, 0.6)]
    + ([("Left", 0.45, _LEFT_PITCH.get(f, 0), 0, -0.6)] if f >= 2 else [])
    for f in range(1, END + 1)
}
