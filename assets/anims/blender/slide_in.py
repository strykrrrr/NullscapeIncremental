"""Slide entry: 30 fps, 7 frames, played at the start of a slide (Config.Clips.SlideInSeconds), ending on the held
slide's pose (slide.SLIDE). Brief (2026-10-11, the user's phases 1-2): from the sprint the body drops its centre of
gravity fast, knees bending and hips falling while it keeps going forward (frame 1, both feet still on the raised
slide floor); then the torso tips back and the weight goes onto the trailing hip as the lead leg shoots forward low
and the other folds, knee out (frame 4); frame 7 is the slide. The arms leave the run swing for the balance hold.
"""

import copy

from poses import from_world

import slide

ACTION = "SlideIn"
FPS = 30
GROUND_RAISE = slide.GROUND_RAISE

KEY_POSES = {
    1: {"height": 0.0, "lean": 16, "chest_lean": 6, "head_pitch": 10, "pelvis_yaw": 6, "chest_yaw": -12,
        "R_leg": (20, 30, 0), "L_leg": (-16, 60, 30), "R_arm": (-40, 50, -6, 16), "L_arm": (40, 90, 6, 16)},
    4: {"relative": True, "height": 0.0, "lean": -12, "chest_lean": 8, "head_pitch": 18, "pelvis_yaw": 8,
        "chest_yaw": -8, "R_leg": (90, 100, -10, 0), "L_leg": (62, 112, 20, 60),  # lead knee still tucked
        "R_arm": (-10, 30, 4, 28), "L_arm": (110, 40, 0, 18)},
    7: copy.deepcopy(slide.SLIDE),
}

OVERLAP = {"UpperTorso": 1, "Head": 1, "RightLowerArm": 1, "LeftLowerArm": 1, "LeftHand": 2}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
# Root height on every frame, fitted in Blender so the lowest part of the body touches the raised floor all the way
# down (keying only frames 1/4/7 let the swinging lead foot dip 0.25 studs into the floor, and an extending lead leg
# pushed the body up into a hop: the lead knee now stays tucked until the hips are low).
HEIGHT = {1: 0.18, 2: 0.18, 3: 0.16, 4: -0.17, 5: -0.2, 6: -0.46, 7: -0.659}
for _f in KEYS:
    KEYS[_f]["height"] = HEIGHT[_f]

# Frame 1: both feet still down on the slide floor as the body drops. (side, toe y, pitch, hip_out, foot x)
STANCE = {1: [("Right", 0.9, 0, 0, 0.5), ("Left", 0.1, 20, 0, -0.5)]}
