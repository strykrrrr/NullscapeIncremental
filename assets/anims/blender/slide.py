"""Slide (held): 30 fps, 24-frame loop (frame 25 repeats frame 1). SlideIn drops into it, SlideOut recovers from it.

Brief (v3, 2026-10-11; the user's reference photo and five-phase spec). A low, fast, intentional slide, facing the
direction of travel. The game lowers the body 0.8 studs while sliding (Config.Slide.StandHeight 2.2 vs 3), so this is
built on a floor 0.8 studs higher (GROUND_RAISE); MovementController no longer tilts the root, the lean is here.
Pose (leg angles searched in Blender for the lowest flat silhouette the R15 rig allows): torso leaning back ~32 degrees
(less than the photo), hips ~0.5 studs off the floor; lead (right) leg extended forward low along the floor, toes up;
trailing (left) leg bent ~115 degrees with the knee turned out ~75 degrees for balance, shin near the floor; head up,
looking where it is going; the arms in a balancing hold, not the run: left arm raised high, right hand low behind,
skimming the floor. The loop is momentum, not bounce: the extended foot stays low, the arms and head shiver a few
degrees out of step and the trailing knee rocks a little. Angles are relative to the body ("relative": legs (hip,
knee, ankle, spread), arms (shoulder, elbow, wrist, lift)).
"""

from poses import from_world

ACTION = "Slide"
FPS = 30
LOOP = (1, 25)
GROUND_RAISE = 0.8  # Config.Slide: standing root height 3 minus crouched 2.2

SLIDE = {
    "relative": True, "height": 0.0, "lean": -32, "chest_lean": 6, "pelvis_yaw": 8, "chest_yaw": -6,
    "head_pitch": 26, "R_leg": (60, 18, -25, 0), "L_leg": (70, 115, 20, 75),
    "R_arm": (-24, 14, 4, 34), "L_arm": (150, 30, 0, 20),
}


def _variant(**changes):
    pose = dict(SLIDE)
    pose.update(changes)
    return pose


KEY_POSES = {
    1: SLIDE,
    9: _variant(head_pitch=24, L_arm=(146, 34, 4, 22), R_arm=(-20, 16, 6, 36), L_leg=(70, 112, 20, 72)),
    17: _variant(head_pitch=27, L_arm=(152, 28, 0, 18), R_arm=(-26, 12, 2, 33), L_leg=(70, 117, 20, 77)),
    25: SLIDE,
}

OVERLAP = {"RightLowerArm": 1, "RightHand": 2, "LeftLowerArm": 2, "LeftHand": 3, "Head": 1}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
# Root heights fitted in Blender so the lowest part of the body rides on the raised floor.
FITTED = {1: -0.659, 9: -0.642, 17: -0.659, 25: -0.659}
for _f, _h in FITTED.items():
    KEYS[_f]["height"] = _h
