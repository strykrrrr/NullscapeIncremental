"""Slide entry: 30 fps, 7 frames, played at the start of a slide (Config.Clips.SlideInSeconds), ending on the held
slide's pose (slide.SLIDE). Brief (2026-10-11, the user's phases 1-2): from the sprint the body drops its centre of
gravity fast, knees bending and hips falling while it keeps going forward (frame 1, both feet still on the raised
slide floor); then the hips drop and turn as the back leg sweeps behind and the front knee comes through
(frame 4); frame 7 is the slide (v6: front leg out, back knee down with the calf trailing). The arms leave the run
swing for the balance hold.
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
    4: {"height": 0.0, "lean": 0, "chest_lean": 4, "head_pitch": 0, "pelvis_yaw": 8, "chest_yaw": -8,
        "pelvis_roll": -4, "chest_roll": -5, "R_leg": (80, 95, -10, 3), "L_leg": (35, 130, 130, 10),
        "R_arm": (60, 40, 0, 40), "L_arm": (-20, 40, 6, 30)},  # front knee up and through, back knee folding under
    7: copy.deepcopy(slide.SLIDE),
}

OVERLAP = {"UpperTorso": 1, "Head": 1, "RightLowerArm": 1, "LeftLowerArm": 1, "LeftHand": 2}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
# Root height on every frame, fitted in Blender so the lowest part of the body touches the raised floor all the way
# down (keying only frames 1/4/7 let the swinging lead foot dip 0.25 studs into the floor, and an extending lead leg
# pushed the body up into a hop: the lead knee now stays tucked until the hips are low).
HEIGHT = {1: 0.18, 2: 0.209, 3: 0.149, 4: 0.101, 5: 0.146, 6: 0.057, 7: 0.086}
for _f in KEYS:
    KEYS[_f]["height"] = HEIGHT[_f]

# Frame 1: both feet still down on the slide floor as the body drops. (side, toe y, pitch, hip_out, foot x)
STANCE = {1: [("Right", 0.9, 0, 0, 0.5), ("Left", 0.1, 20, 0, -0.5)]}
