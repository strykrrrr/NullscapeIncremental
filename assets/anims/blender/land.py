"""Land: 30 fps, 10 frames (0.33 s, matching the game's 0.3 s landing recovery), plays once on touching down.

Brief (2026-10-11): absorb the drop, then stand. Both feet are planted from the first frame and fitted to the floor
on every frame (ik.solve), so only the body, arms and head are keyed: the legs fold under it.
- IMPACT (frame 1): feet just down, knees starting to give, arms still out from the fall.
- ABSORB (frame 3): the deepest point, hips low, chest over the knees, arms forward and down for balance, head up
  so the eyes stay on the path ahead. Fast in (2 frames), slow out: that contrast sells the weight.
- RISE (frame 6): pushing back up, arms coming in.
- STAND (frame 10): close to Idle's rest pose so it blends straight into idle, walk or run.
Arms are (upper arm angle in the world, elbow, wrist, lift out to the side). See poses.from_world.
"""

from poses import from_world

ACTION = "Land"
FPS = 30

_LEGS = {"R_leg": (0, 0, 0), "L_leg": (0, 0, 0)}  # placeholders: ik.solve fits both legs on every frame

KEY_POSES = {
    1: {  # IMPACT
        "height": -0.3, "lean": 12, "chest_lean": 4, "head_pitch": 6,
        "R_arm": (22, 38, 0, 52), "L_arm": (14, 36, 0, 56), **_LEGS,
    },
    3: {  # ABSORB
        "height": -0.8, "lean": 28, "chest_lean": 8, "head_pitch": 24,
        "R_arm": (30, 55, 10, 24), "L_arm": (24, 60, 10, 26), **_LEGS,
    },
    6: {  # RISE
        "height": -0.35, "lean": 14, "chest_lean": 4, "head_pitch": 10,
        "R_arm": (10, 35, 5, 12), "L_arm": (8, 38, 5, 12), **_LEGS,
    },
    10: {  # STAND
        "height": -0.03, "lean": 3, "chest_lean": 1, "head_pitch": 2,
        "R_arm": (-4, 14, 0, 5), "L_arm": (4, 16, 0, 5), **_LEGS,
    },
}

# The arms and head settle a frame or two after the body: the follow-through of the impact.
OVERLAP = {
    "RightLowerArm": 1, "RightHand": 2,
    "LeftLowerArm": 1, "LeftHand": 2,
    "Head": 1,
}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
HEIGHT = {f: KEYS[f]["height"] for f in KEYS}

# Both feet planted, a little apart and the right slightly ahead. (side, toe y, pitch, hip_out, foot x)
_FEET = [("Right", 0.7, 0, 0, 0.55), ("Left", 0.45, 0, 0, -0.55)]
STANCE = {f: list(_FEET) for f in range(1, 11)}
