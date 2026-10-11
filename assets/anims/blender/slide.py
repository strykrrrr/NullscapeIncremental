"""Slide (held): 30 fps, 24-frame loop (frame 25 repeats frame 1). SlideIn drops into it, SlideOut recovers from it.

Brief (v3, 2026-10-11; the user's reference photo and five-phase spec). A low, fast, intentional slide, facing the
direction of travel. The game lowers the body 0.8 studs while sliding (Config.Slide.StandHeight 2.2 vs 3), so this is
built on a floor 0.8 studs higher (GROUND_RAISE); MovementController no longer tilts the root, the lean is here.
Pose (v4, user: v3's knee-out legs and raised arm looked goofy; angles searched in Blender): torso leaning back ~40
degrees, hips ~0.4 studs off the floor; lead (right) leg out in front low along the floor, knee soft, toes up;
trailing (left) leg folded straight under it (no turn-out), shin on the floor; left hand flat on the floor beside the
hip, steadying; right arm resting forward over the lead knee; head level, looking where it is going. The loop is momentum, not bounce: the extended foot stays low, the arms and head shiver a few
degrees out of step and the trailing knee rocks a little. Angles are relative to the body ("relative": legs (hip,
knee, ankle, spread), arms (shoulder, elbow, wrist, lift)).
"""

from poses import from_world

ACTION = "Slide"
FPS = 30
LOOP = (1, 25)
GROUND_RAISE = 0.8  # Config.Slide: standing root height 3 minus crouched 2.2

SLIDE = {
    "relative": True, "height": 0.0, "lean": -42, "chest_lean": 4, "pelvis_yaw": 6, "chest_yaw": -4,
    # head_pitch is relative to the chest, which is tipped back ~38 degrees: tip the head forward by about that much
    # so the eyes stay level on the path
    "head_pitch": -30, "R_leg": (55, 22, -20, 0), "L_leg": (80, 105, 25, 0),
    "R_arm": (40, 40, 0, 15), "L_arm": (-45, 15, 10, 5),
}


def _variant(**changes):
    pose = dict(SLIDE)
    pose.update(changes)
    return pose


KEY_POSES = {
    1: SLIDE,
    9: _variant(head_pitch=-31, R_arm=(43, 44, 2, 14), L_arm=(-47, 17, 10, 6), R_leg=(55, 20, -22, 0)),
    17: _variant(head_pitch=-29, R_arm=(38, 37, 0, 16), L_arm=(-44, 13, 10, 5), L_leg=(80, 107, 25, 0)),
    25: SLIDE,
}

OVERLAP = {"RightLowerArm": 1, "RightHand": 2, "LeftLowerArm": 2, "LeftHand": 3, "Head": 1}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
# Root heights fitted in Blender so the lowest part of the body rides on the raised floor.
FITTED = {1: -0.583, 9: -0.583, 17: -0.558, 25: -0.583}
for _f, _h in FITTED.items():
    KEYS[_f]["height"] = _h
