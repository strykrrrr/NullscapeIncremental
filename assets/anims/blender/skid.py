"""Skid (slide-stop): 30 fps, 26 frames, plays once when letting go, or pressing back, at sprint speed (the game brakes
at Config.Movement.SkidDecel, ~0.8 s from a full sprint) and holds its last frame until the body stops.

Brief (v5, 2026-10-11; the user's reference drawing, which they asked to keep, made less flat and more fluid than v3):
a low sideways braking stop with a hand down. Out of the sprint (frame 1, the run's stride) the hips start to turn
across the line of travel (frame 3), drop and turn further while the near knee comes up and the far leg slides out
(frame 6), and by frame 10 the stop is set: torso ~36 degrees above level (v3 lay almost flat), turned ~55 degrees,
one hand reaching to the floor ahead, the near leg bent with its foot planted under the hip, the far leg stretched out
to the side along the floor, braking; the free arm up and back for balance; the head up, looking where the body is
still sliding. Frames 10-18 sink a little deeper as the brake bites, then it eases into a steady hold. The angles were
searched in Blender so the planted foot, the long leg and the hand meet the floor; the root height is fitted on every
frame. Angles are relative to the body ("relative": legs (hip, knee, ankle, spread), arms (shoulder, elbow, wrist,
lift)).
"""

from poses import from_world

import run

ACTION = "Skid"
FPS = 30

STOP = {
    "relative": True, "height": 0.0, "lean": 40, "chest_lean": 5, "pelvis_yaw": 55, "chest_yaw": -10,
    "pelvis_roll": -12, "head_pitch": 30, "R_leg": (85, 115, 20, 15), "L_leg": (10, 8, 30, 75),
    "L_arm": (55, 18, 20, 10), "R_arm": (-50, 30, 0, 80),
}


def _variant(**changes):
    pose = dict(STOP)
    pose.update(changes)
    return pose


KEY_POSES = {
    3: {"relative": True, "height": 0.0, "lean": 16, "chest_lean": 6, "pelvis_yaw": 20, "chest_yaw": -8,
        "pelvis_roll": -4, "head_pitch": 14, "R_leg": (60, 60, 10, 10), "L_leg": (0, 30, 20, 30),
        "L_arm": (60, 40, 10, 25), "R_arm": (-20, 40, 0, 50)},
    6: {"relative": True, "height": 0.0, "lean": 32, "chest_lean": 6, "pelvis_yaw": 45, "chest_yaw": -10,
        "pelvis_roll": -9, "head_pitch": 24, "R_leg": (80, 105, 20, 15), "L_leg": (5, 15, 30, 60),
        "L_arm": (55, 25, 20, 15), "R_arm": (-40, 34, 0, 70)},
    10: STOP,
    18: _variant(lean=43, pelvis_roll=-14, L_leg=(10, 8, 30, 78), R_arm=(-56, 26, 0, 84), head_pitch=32),
    26: _variant(lean=38, pelvis_roll=-11, R_arm=(-46, 32, 0, 78), head_pitch=29),
}

OVERLAP = {"UpperTorso": 1, "Head": 2, "RightUpperArm": 2, "RightLowerArm": 3, "RightHand": 4,
           "LeftUpperArm": 1, "LeftLowerArm": 2, "LeftHand": 3}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
KEYS[1] = run._pose(1)
# Root height on every frame, fitted in Blender (lowest part of the body on the floor).
HEIGHT = {1: -0.16, 2: -0.115, 3: -0.068, 4: -0.176, 5: -0.368, 6: -0.539, 7: -0.659, 8: -0.729, 9: -0.77, 10: -0.79,
          11: -0.796, 12: -0.801, 13: -0.807, 14: -0.812, 15: -0.809, 16: -0.788, 17: -0.772, 18: -0.767, 19: -0.778,
          20: -0.805, 21: -0.81, 22: -0.798, 23: -0.783, 24: -0.77, 25: -0.761, 26: -0.758}
for _f in KEYS:
    KEYS[_f]["height"] = HEIGHT[_f]
