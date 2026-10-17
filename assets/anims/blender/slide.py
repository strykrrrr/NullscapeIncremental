"""Slide (held glide): 30 fps, 24-frame loop (frame 25 repeats frame 1). SlideIn drops into it, SlideOut recovers.

Brief (v7, 2026-10-12; the user's spec: a low baseball slide that reads in a single still frame). From the side the
body is one long, low diagonal: the torso reclined ~30 degrees from upright with a small twist through the hips and
shoulders; the leading (right) leg extended forward along the travel line with a slight knee bend, the heel just off
the floor ahead of the pelvis; the trailing (left) leg folded out to the side and back, knee clearly bent, its shin
and foot lying on the floor behind the hip (a hurdler's fold, not an upright kneel); the pelvis tipped onto the
trailing side, as low as the blocky legs allow (~0.5 studs off the floor). Arms counterbalance asymmetrically: the
front one bent forward and low, guarding the body; the back one trailing out behind. The head pitches down against
the recline so the eyes keep looking along the slide. The glide is held, not cycled: only small settling in the
torso, arms, head and the trailing foot, out of step with each other. The game lowers the body 0.73 studs while
sliding (Config.Slide.StandHeight), so the clip is built on a floor 0.8 rig studs higher (GROUND_RAISE). Leg angles
were searched in Blender so the front heel, the trailing shin and foot sit on the floor with the pelvis lowest.
Legs are (thigh angle forward of straight down, knee bend, foot pitch, spread out to the side); arms are (upper arm
angle forward of straight down, elbow, wrist, lift out to the side). See poses.from_world.
"""

from poses import from_world

ACTION = "Slide"
FPS = 30
LOOP = (1, 25)
GROUND_RAISE = 0.8  # Config.Slide: the crouch drop, in rig studs

SLIDE = {
    "height": 0.0, "lean": -32, "chest_lean": 4, "pelvis_yaw": 15, "chest_yaw": -12,
    "pelvis_roll": -25, "chest_roll": 12, "head_pitch": -20,
    "R_leg": (82, 25, -15, 4),  # leading: forward along the floor, slight bend
    "L_leg": (40, 130, 40, 110),  # trailing: thigh out to the side, knee bent, shin and foot back on the floor
    "R_arm": (30, 50, 10, 35),  # forward and low, guarding
    "L_arm": (-60, 25, 0, 45),  # trailing out behind
}


def _variant(**changes):
    pose = dict(SLIDE)
    pose.update(changes)
    return pose


KEY_POSES = {
    1: SLIDE,
    9: _variant(chest_lean=6, head_pitch=-21, R_arm=(33, 54, 12, 38), L_arm=(-64, 28, 2, 48), L_leg=(40, 130, 45, 110)),
    17: _variant(chest_lean=3, head_pitch=-19, chest_roll=11, R_arm=(27, 47, 8, 33), L_arm=(-57, 22, 0, 43),
                 L_leg=(40, 130, 36, 110)),
    25: SLIDE,
}

OVERLAP = {"RightLowerArm": 1, "RightHand": 2, "LeftLowerArm": 2, "LeftHand": 3, "Head": 1}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
# Root heights fitted in Blender (review.fit_heights) so the lowest part of the body rides on the raised floor.
FITTED = {1: -0.288, 9: -0.288, 17: -0.288, 25: -0.288}
for _f, _h in FITTED.items():
    KEYS[_f]["height"] = _h
