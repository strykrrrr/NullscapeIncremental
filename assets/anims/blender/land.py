"""Land: 30 fps, 24 frames (0.8 s), plays once on touching down. Built for a big drop (a ~20 stud fall); the game
can play it faster for small hops.

Brief (v2, 2026-10-11; user: v1 had no impact in the legs). The weight has to arrive, sink and be pushed back up:
- TOUCH (frame 1): toes first, legs still long from reaching for the ground, arms up from the fall.
- frames 1-3: the heels roll down (toe pitch 30 -> 12 -> 0) as the knees start to give.
- COMPRESS (frame 4): halfway down and still moving fast.
- BOTTOM (frame 7): the deepest point. Hips very low, chest folded over the knees, arms thrown forward and down by
  their own momentum, head up so the eyes stay on the path.
- SETTLE (frame 11): a held moment barely above the bottom while the legs take the load.
- RISE (frame 17): pushing back up, chest lifting first, arms swinging in.
- STAND (frame 24): close to Idle's rest pose so it blends into idle, walk or run.
Fast in (6 frames), a hold, slow out (13 frames): the timing contrast is what sells the weight. Both feet are fitted
to the floor on every frame (ik.solve), so only the body, arms and head are keyed and the legs fold under it. The
arms, hands and head trail the body, so they keep falling after the hips stop.
Arms are (upper arm angle in the world, elbow, wrist, lift out to the side). See poses.from_world.
"""

from poses import from_world

ACTION = "Land"
FPS = 30

_LEGS = {"R_leg": (0, 0, 0), "L_leg": (0, 0, 0)}  # placeholders: ik.solve fits both legs on every frame

KEY_POSES = {
    1: {  # TOUCH
        "height": -0.02, "lean": 3, "chest_lean": 1, "head_pitch": -8,
        "R_arm": (30, 40, 0, 70), "L_arm": (20, 36, 0, 76), **_LEGS,
    },
    4: {  # COMPRESS
        "height": -0.62, "lean": 20, "chest_lean": 7, "head_pitch": 6,
        "R_arm": (34, 46, 4, 52), "L_arm": (26, 44, 4, 56), **_LEGS,
    },
    7: {  # BOTTOM
        "height": -1.0, "lean": 34, "chest_lean": 12, "head_pitch": 24,
        "R_arm": (44, 52, 14, 26), "L_arm": (36, 56, 14, 28), **_LEGS,
    },
    11: {  # SETTLE
        "height": -0.95, "lean": 32, "chest_lean": 11, "head_pitch": 22,
        "R_arm": (38, 50, 12, 22), "L_arm": (32, 54, 12, 24), **_LEGS,
    },
    17: {  # RISE
        "height": -0.38, "lean": 14, "chest_lean": 4, "head_pitch": 9,
        "R_arm": (14, 32, 5, 12), "L_arm": (10, 34, 5, 12), **_LEGS,
    },
    24: {  # STAND
        "height": -0.03, "lean": 3, "chest_lean": 1, "head_pitch": 2,
        "R_arm": (-4, 14, 0, 5), "L_arm": (4, 16, 0, 5), **_LEGS,
    },
}

OVERLAP = {
    "RightUpperArm": 1, "RightLowerArm": 2, "RightHand": 3,
    "LeftUpperArm": 1, "LeftLowerArm": 3, "LeftHand": 4,
    "UpperTorso": 1, "Head": 2,
}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
HEIGHT = {f: KEYS[f]["height"] for f in KEYS}

# Both feet planted, a little apart and the right slightly ahead; toes touch first and the heels roll down.
# (side, toe y, pitch, hip_out, foot x)
_TOE_PITCH = {1: 30, 2: 12}
STANCE = {
    f: [("Right", 0.7, _TOE_PITCH.get(f, 0), 0, 0.6), ("Left", 0.45, _TOE_PITCH.get(f, 0), 0, -0.6)]
    for f in range(1, 25)
}
