"""Skid (braced stop): 30 fps, 24 frames, plays once when letting go, or pressing back, at sprint speed (the game
brakes at Config.Movement.SkidDecel, ~0.8 s from a full sprint) and holds its last frame until the body stops.

Brief (v4, 2026-10-11; user: v3 lying flat with a hand down looked goofy, too quick and stiff. Think of running too
fast at an edge, or being knocked back in a fight and holding your ground): out of the sprint (frame 1) the body turns
across the line of travel and drops its hips (frame 4); by frame 8 it is braced: hips ~1.5 studs up and turned ~65
degrees, the front leg pushed out ahead nearly straight with the foot dug in, the back knee bent deep with that foot
planted well behind, the torso upright and tipped back against the momentum, arms out for balance (front arm
forward and low, back arm up behind). The friction bites (frames 8-14: a little deeper, the arms still settling) and
it holds a strong, steady stance to the end. The leg and lean angles were searched in Blender: both feet on the floor,
about 3 studs apart along the travel line. The root height is fitted on every frame so nothing sinks into the floor.
Angles are relative to the body ("relative": legs (hip, knee, ankle, spread), arms (shoulder, elbow, wrist, lift)).
"""

from poses import from_world

import run

ACTION = "Skid"
FPS = 30

BRACE = {
    "relative": True, "height": 0.0, "lean": -8, "chest_lean": 0, "pelvis_yaw": 65, "chest_yaw": -15,
    "pelvis_roll": -15, "head_pitch": 4, "R_leg": (70, 10, 10, 25), "L_leg": (15, 90, 10, 50),
    "R_arm": (60, 30, 0, 50), "L_arm": (-40, 20, 0, 60),
}


def _variant(**changes):
    pose = dict(BRACE)
    pose.update(changes)
    return pose


KEY_POSES = {
    4: {"relative": True, "height": 0.0, "lean": 4, "chest_lean": 4, "pelvis_yaw": 35, "chest_yaw": -12,
        "pelvis_roll": -8, "head_pitch": 4, "R_leg": (45, 30, 10, 15), "L_leg": (0, 60, 10, 30),
        "R_arm": (70, 40, 0, 40), "L_arm": (-20, 40, 0, 50)},
    8: BRACE,
    14: _variant(lean=-10, pelvis_roll=-17, L_leg=(15, 98, 10, 50), R_arm=(55, 34, 0, 56), L_arm=(-46, 24, 0, 64)),
    24: _variant(lean=-6, pelvis_roll=-13, L_leg=(15, 94, 10, 50), R_arm=(58, 32, 0, 52), L_arm=(-42, 22, 0, 60)),
}

OVERLAP = {"UpperTorso": 1, "Head": 2, "RightUpperArm": 1, "RightLowerArm": 2, "RightHand": 3,
           "LeftUpperArm": 2, "LeftLowerArm": 3, "LeftHand": 4}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
KEYS[1] = run._pose(1)
# Root height on every frame, fitted in Blender (lowest part of the body on the floor).
HEIGHT = {1: -0.16, 2: -0.049, 3: -0.126, 4: -0.158, 5: -0.273, 6: -0.385, 7: -0.575, 8: -0.689, 9: -0.692, 10: -0.696,
          11: -0.699, 12: -0.702, 13: -0.704, 14: -0.705, 15: -0.704, 16: -0.702, 17: -0.698, 18: -0.694, 19: -0.689,
          20: -0.684, 21: -0.68, 22: -0.677, 23: -0.675, 24: -0.674}
for _f in KEYS:
    KEYS[_f]["height"] = HEIGHT[_f]
