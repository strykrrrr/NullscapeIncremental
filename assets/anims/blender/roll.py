"""Roll: 30 fps, 16 frames (0.53 s; the game's roll lasts 0.45 s, so it plays slightly fast), plays once on a hard
landing when the slide key was pressed in time (ParkourMath.Landing -> "Roll").

Brief (2026-10-11): a forward safety roll, in place (the game carries the body forward). The landing force is turned
into rotation instead of being taken in the knees:
- TOUCH (frame 1): feet down, knees deep, chest already going over, hands reaching for the floor ahead.
- DIVE (frame 4): over the front, chin tucked, knees pulled in; the body becomes a ball.
- OVER (frame 7): upside down on the shoulders, tightest tuck.
- BACK (frame 10): rolling across the back, feet coming over towards the floor.
- FEET (frame 13): feet planted again in a deep crouch, chest over the knees, arms forward.
- DRIVE (frame 16): pushing up out of the crouch, leaning into the run.
The hips turn a full 360 degrees forward over the clip; the chest, head and arms trail them by a frame or two. Feet are
fitted to the floor whenever they are down (frames 1-2 and 13-16). Heights keep the rolling body on the floor (see HEIGHT).
Angles are relative to the body ("relative": legs (hip, knee, ankle), arms (shoulder, elbow, wrist, lift)).
"""

from poses import from_world

ACTION = "Roll"
FPS = 30

_LEGS = {"R_leg": (0, 0, 0), "L_leg": (0, 0, 0)}  # placeholders on frames where ik.solve plants the feet

KEY_POSES = {
    1: {  # TOUCH
        "relative": True, "height": -0.75, "lean": 40, "chest_lean": 14, "head_pitch": -12,
        "R_arm": (70, 30, 10, 20), "L_arm": (64, 34, 10, 22), **_LEGS,
    },
    4: {  # DIVE
        "relative": True, "height": -1.3, "lean": 100, "chest_lean": 28, "head_pitch": -40,
        "R_leg": (70, 120, 30), "L_leg": (62, 112, 30),
        "R_arm": (40, 120, 10, 24), "L_arm": (36, 124, 10, 26),
    },
    7: {  # OVER
        "relative": True, "height": -0.3, "lean": 180, "chest_lean": 34, "head_pitch": -44,
        "R_leg": (112, 140, 30), "L_leg": (104, 138, 30),
        "R_arm": (40, 124, 10, 20), "L_arm": (36, 126, 10, 22),
    },
    10: {  # BACK
        "relative": True, "height": -1.2, "lean": 270, "chest_lean": 26, "head_pitch": -30,
        "R_leg": (100, 138, 20), "L_leg": (94, 134, 22),
        "R_arm": (50, 104, 6, 24), "L_arm": (46, 108, 6, 26),
    },
    13: {  # FEET
        "relative": True, "height": -1.0, "lean": 380, "chest_lean": 14, "head_pitch": 6,
        "R_arm": (50, 50, 6, 14), "L_arm": (44, 54, 6, 14), **_LEGS,
    },
    16: {  # DRIVE
        "relative": True, "height": -0.4, "lean": 372, "chest_lean": 5, "head_pitch": 6,
        "R_arm": (22, 30, 0, 8), "L_arm": (-10, 40, 0, 8), **_LEGS,
    },
}

OVERLAP = {
    "UpperTorso": 1, "Head": 1,
    "RightLowerArm": 1, "RightHand": 2, "LeftLowerArm": 2, "LeftHand": 3,
}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
# Root height on every frame. While the body is rolling (frames 3-12) it was fitted in Blender so the lowest part of
# the body just touches the floor (hips rise high as the body goes over the shoulders, then drop as it rolls across
# the back); on the other frames the feet are planted by ik.solve.
HEIGHT = {
    1: -0.75, 2: -0.88, 3: -0.64, 4: -0.02, 5: 0.78, 6: 0.94, 7: 0.34, 8: -0.5,
    9: -1.27, 10: -1.69, 11: -1.55, 12: -1.12, 13: -0.85, 14: -0.67, 15: -0.5, 16: -0.35,
}

# Feet planted at the start and again at the end. (side, toe y, pitch, hip_out, foot x)
_FEET = [("Right", 0.65, 0, 0, 0.5), ("Left", 0.45, 0, 0, -0.5)]
STANCE = {f: list(_FEET) for f in (1, 2, 13, 14, 15, 16)}
