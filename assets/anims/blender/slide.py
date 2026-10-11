"""Slide (held): 30 fps, 24-frame loop (frame 25 repeats frame 1). SlideIn drops into it, SlideOut recovers from it.

Brief (v3, 2026-10-11; the user's reference photo and five-phase spec). A low, fast, intentional slide, facing the
direction of travel. The game lowers the body 0.8 studs while sliding (Config.Slide.StandHeight 2.2 vs 3), so this is
built on a floor 0.8 studs higher (GROUND_RAISE); MovementController no longer tilts the root, the lean is here.
Pose (v5, from the user's reference of a slide seen from behind; angles searched in Blender so both legs rest on the
floor): legs split, the front (right) leg stretched forward with a soft knee, the back (left) leg stretched behind;
hips ~0.35 studs off the floor; the torso upright but angled to the side (~20 degrees, turned ~25 degrees), the
low-side hand reaching toward the floor, the other arm raised up and out for balance; head level, looking ahead. The loop is momentum, not bounce: the extended foot stays low, the arms and head shiver a few
degrees out of step and the trailing knee rocks a little. Angles are relative to the body ("relative": legs (hip,
knee, ankle, spread), arms (shoulder, elbow, wrist, lift)).
"""

from poses import from_world

ACTION = "Slide"
FPS = 30
LOOP = (1, 25)
GROUND_RAISE = 0.8  # Config.Slide: standing root height 3 minus crouched 2.2

SLIDE = {
    "relative": True, "height": 0.0, "lean": -10, "chest_lean": 4, "pelvis_yaw": 25, "chest_yaw": -10,
    "pelvis_roll": 12, "chest_roll": 6, "head_pitch": 2,
    # the back thigh points behind the hips too (knee ~0.8 studs behind them, measured), not just the calf
    "R_leg": (90, 25, -15, 0), "L_leg": (-100, 30, 30, 15),
    "R_arm": (10, 15, 0, 35), "L_arm": (80, 30, 0, 100),
}


def _variant(**changes):
    pose = dict(SLIDE)
    pose.update(changes)
    return pose


KEY_POSES = {
    1: SLIDE,
    9: _variant(head_pitch=1, R_arm=(13, 18, 2, 37), L_arm=(84, 34, 4, 104), chest_roll=7),
    17: _variant(head_pitch=3, R_arm=(8, 12, 0, 33), L_arm=(77, 27, 0, 97), chest_roll=5),
    25: SLIDE,
}

OVERLAP = {"RightLowerArm": 1, "RightHand": 2, "LeftLowerArm": 2, "LeftHand": 3, "Head": 1}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
# Root heights fitted in Blender so the lowest part of the body rides on the raised floor.
FITTED = {1: -0.769, 9: -0.769, 17: -0.769, 25: -0.769}
for _f, _h in FITTED.items():
    KEYS[_f]["height"] = _h
