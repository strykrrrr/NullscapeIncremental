"""Slide (held): 30 fps, 24-frame loop (frame 25 repeats frame 1). SlideIn drops into it, SlideOut recovers from it.

Brief (v6, 2026-10-12; the user's reference of a slide seen from behind, and their note: only the calf goes back, the
thigh stays in front). A knee slide: the front (right) leg stretched forward, heel on the floor, toes up; the back
(left) leg folded under the body, its thigh pointing down and a little forward so the knee rides on the floor just
ahead of the hips, its calf trailing straight back along the floor, the toes dragging (leg angles searched in
Blender so the front heel, the back knee and the back toes all touch the floor). The torso leans back a little, tilted
toward the back-leg side and turned ~15 degrees; the front-side arm is thrown up and out for balance, the
other trails low and back over the folded leg. The head stays level, looking ahead. The game lowers the body
0.73 studs while sliding (Config.Slide.StandHeight), so this is built on a floor 0.8 rig studs higher
(GROUND_RAISE). The loop is momentum, not bounce: the arms and head shiver a few degrees out of step and the trailing
foot drags. Legs are (thigh angle forward of straight down, knee bend, foot pitch, spread); arms are (upper arm
angle forward of straight down, elbow, wrist, lift out to the side). See poses.from_world.
"""

from poses import from_world

ACTION = "Slide"
FPS = 30
LOOP = (1, 25)
GROUND_RAISE = 0.8  # Config.Slide: the crouch drop, in rig studs

SLIDE = {
    "height": 0.0, "lean": -18, "chest_lean": 6, "pelvis_yaw": 15, "chest_yaw": -10,
    "pelvis_roll": -8, "chest_roll": -10, "head_pitch": -10,
    "R_leg": (64, 12, -20, 5),  # front: stretched forward, heel on the floor
    "L_leg": (18, 106, 115, 4),  # back: thigh down, knee on the floor, calf trailing straight back, toes dragging
    "R_arm": (110, 30, 0, 60), "L_arm": (-40, 25, 10, 40),
}


def _variant(**changes):
    pose = dict(SLIDE)
    pose.update(changes)
    return pose


KEY_POSES = {
    1: SLIDE,
    9: _variant(head_pitch=-11, R_arm=(114, 34, 3, 63), L_arm=(-44, 28, 12, 42), chest_roll=-11,
                L_leg=(18, 106, 118, 4)),
    17: _variant(head_pitch=-9, R_arm=(106, 27, 0, 57), L_arm=(-37, 22, 8, 38), chest_roll=-9,
                 L_leg=(18, 106, 112, 4)),
    25: SLIDE,
}

OVERLAP = {"RightLowerArm": 1, "RightHand": 2, "LeftLowerArm": 2, "LeftHand": 3, "Head": 1}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
# Root heights fitted in Blender (review.fit_heights) so the lowest part of the body rides on the raised floor.
FITTED = {1: 0.086, 9: 0.086, 17: 0.086, 25: 0.086}
for _f, _h in FITTED.items():
    KEYS[_f]["height"] = _h
