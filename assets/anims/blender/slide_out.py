"""Slide recovery: 30 fps, 11 frames, played as a slide ends (over Config.Pose.SlideExitSettleSeconds). Brief
(2026-10-11, the user's phase 5): the game raises the body back to standing height the moment the slide ends, so
frame 1 is the slide pose sat on the normal floor; the trailing foot plants under the hips and the weight shifts
forward (frame 4), the hips rise as the body leans into the run (frame 7), ending on the run's stride pose
(frame 11) so the sprint picks straight up. Both feet are fitted to the floor once planted.
"""

import copy

from poses import from_world

import run
import slide

ACTION = "SlideOut"
FPS = 30

KEY_POSES = {
    1: copy.deepcopy(slide.SLIDE),
    4: {"relative": True, "height": 0.0, "lean": 4, "chest_lean": 10, "head_pitch": 14, "pelvis_yaw": 6,
        "chest_yaw": -8, "R_leg": (60, 70, 0, 0), "L_leg": (30, 120, 10, 30),
        "R_arm": (20, 40, 4, 22), "L_arm": (90, 50, 0, 18)},
    7: {"height": -0.35, "lean": 16, "chest_lean": 8, "head_pitch": 12, "pelvis_yaw": 4, "chest_yaw": -14,
        "R_leg": (30, 50, 0), "L_leg": (-10, 70, 20), "R_arm": (-40, 50, -6, 16), "L_arm": (50, 100, 6, 16)},
}

OVERLAP = {"UpperTorso": 1, "Head": 1, "RightLowerArm": 1, "LeftLowerArm": 2, "LeftHand": 2}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
KEYS[11] = run._pose(1)  # the run's stride pose
FITTED = {1: -1.459, 4: -0.32}  # fitted in Blender: lowest point on the floor
for _f, _h in FITTED.items():
    KEYS[_f]["height"] = _h
HEIGHT = {f: KEYS[f]["height"] for f in KEYS}

# From frame 7 both feet are planted; by frame 11 the run's own contact takes over. (side, toe y, pitch, hip_out, x)
STANCE = {f: [("Right", 1.0, 0, 0, 0.5), ("Left", 0.1, 25, 0, -0.5)] for f in (7, 8, 9)}
