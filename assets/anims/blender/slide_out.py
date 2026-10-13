"""Slide recovery: 30 fps, 11 frames, played as a slide ends (over Config.Pose.SlideExitSettleSeconds). Brief
(2026-10-11, the user's phase 5): the game raises the body back to standing height the moment the slide ends, so
frame 1 is the slide pose sat on the normal floor; the front foot plants and the weight shifts
forward over it, the back knee leaving the floor (frame 4), the hips rise as the body leans into the run (frame 7), ending on the run's stride pose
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
    4: {"height": 0.0, "lean": 18, "chest_lean": 8, "head_pitch": 8, "pelvis_yaw": 8, "chest_yaw": -8,
        "pelvis_roll": -3, "R_leg": (50, 95, 0, 3), "L_leg": (-5, 70, 50, 8),
        "R_arm": (20, 40, 4, 22), "L_arm": (30, 50, 0, 30)},  # front foot planted, weight over it, knee leaving
    7: {"height": -0.35, "lean": 16, "chest_lean": 8, "head_pitch": 12, "pelvis_yaw": 4, "chest_yaw": -14,
        "R_leg": (30, 50, 0), "L_leg": (-10, 70, 20), "R_arm": (-40, 50, -6, 16), "L_arm": (50, 100, 6, 16)},
}

OVERLAP = {"UpperTorso": 1, "Head": 1, "RightLowerArm": 1, "LeftLowerArm": 2, "LeftHand": 2}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
KEYS[11] = run._pose(1)  # the run's stride pose
# Root height on every frame, fitted in Blender so the lowest part of the body touches the floor as the hips rise
# (keying only the key poses let the body sink 0.26 studs between them).
HEIGHT = {1: -0.714, 2: -0.6, 3: -0.391, 4: -0.41, 5: -0.345, 6: -0.316, 7: -0.35, 8: -0.302, 9: -0.255,
          10: -0.065, 11: -0.038}
for _f in KEYS:
    KEYS[_f]["height"] = HEIGHT[_f]

# From frame 7 both feet are planted; by frame 11 the run's own contact takes over. (side, toe y, pitch, hip_out, x)
STANCE = {f: [("Right", 1.0, 0, 0, 0.5), ("Left", 0.1, 25, 0, -0.5)] for f in (7, 8, 9)}
