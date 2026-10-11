"""Skid (slide-stop): 30 fps, 16 frames, plays once when letting go of every direction at sprint speed (the game brakes
at Config.Movement.SkidDecel, ~0.45 s from a full sprint) and holds its last frame until the body stops.

Brief (v3, 2026-10-11, from the user's reference drawing): a low, sideways braking stop with a hand down. Out of the
sprint (frame 1, the run's stride) the hips turn ~50 degrees across the line of travel and drop (frame 3); by frame 6
the body is folded forward over the knee, one hand flat on the floor ahead, the near leg bent hard with its foot
planted under the hip, the far leg stretched long out to the side along the floor, braking; the free arm swings up
and back for balance and the head stays up, looking where the body is still going. Frames 6-16 are the controlled
deceleration: a little deeper as the brake bites, then a steady, strong final silhouette. Not a crouch: the long leg
and the planted hand make it read as a skid. The leg, arm and lean angles were searched in Blender so the planted foot
and hand touch the floor; the root height is fitted on every frame so nothing sinks into it.
Angles are relative to the body ("relative": legs (hip, knee, ankle, spread), arms (shoulder, elbow, wrist, lift)).
"""

from poses import from_world

import run

ACTION = "Skid"
FPS = 30

SKID = {
    "relative": True, "height": 0.0, "lean": 50, "chest_lean": 20, "pelvis_yaw": 50, "chest_yaw": -10,
    "head_pitch": 40, "R_leg": (105, 135, 20, 15), "L_leg": (10, 8, 30, 75),
    "L_arm": (45, 20, 20, 20), "R_arm": (-50, 30, 0, 80),
}


def _variant(**changes):
    pose = dict(SKID)
    pose.update(changes)
    return pose


KEY_POSES = {
    3: {"relative": True, "height": 0.0, "lean": 24, "chest_lean": 10, "pelvis_yaw": 25, "chest_yaw": -12,
        "head_pitch": 22, "R_leg": (70, 90, 10, 10), "L_leg": (-5, 30, 20, 35),
        "L_arm": (60, 40, 10, 20), "R_arm": (-30, 40, 0, 50)},
    6: SKID,
    10: _variant(lean=53, L_leg=(10, 8, 30, 78), R_arm=(-56, 26, 0, 84), head_pitch=42),
    16: _variant(lean=48, chest_lean=18, R_arm=(-46, 32, 0, 78), head_pitch=38),
}

OVERLAP = {"UpperTorso": 1, "Head": 2, "RightUpperArm": 1, "RightLowerArm": 2, "RightHand": 3, "LeftHand": 1}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
KEYS[1] = run._pose(1)
# Root height on every frame, fitted in Blender (lowest part of the body on the floor).
HEIGHT = {1: -0.16, 2: -0.192, 3: -0.218, 4: -0.627, 5: -0.854, 6: -0.954, 7: -0.87, 8: -0.777, 9: -0.792, 10: -0.86,
          11: -0.934, 12: -0.951, 13: -0.944, 14: -0.94, 15: -0.939, 16: -0.939}
for _f in KEYS:
    KEYS[_f]["height"] = HEIGHT[_f]
