"""Run cycle: 30 fps, 16-frame loop in place (frame 17 repeats frame 1 for the seam check).

Brief (v2, 2026-10-11, from the user's reference stills): a low, driving parkour run. Torso leans ~40 degrees, long
stride (front foot reaches far out, back leg extends far behind), whole arms swing big and nearly level at the ends of
the swing, elbows open on the back swing and bend on the way forward; quick compression, explosive toe-off, short
compact flight. v1 (11 degree lean, small swings) read as stiff.

Hip angles are relative to the pelvis and shoulder angles to the chest, so with the body leaning a thigh points
(hip - lean) degrees forward in the world and an arm (shoulder - lean - chest_lean). Frames 1-7 are the right step;
frames 9-15 mirror them for the left step.
"""

from poses import mirror

ACTION = "Run"
FPS = 30
LOOP = (1, 17)

# Right foot reaches out and lands far ahead; left leg still extended behind.
CONTACT = {
    "height": -0.55, "lean": 24, "chest_lean": 14, "pelvis_yaw": 12, "chest_yaw": -20, "head_pitch": 30, "head_yaw": 6,
    "R_hip": 72, "R_knee": 22, "R_ankle": -6,
    "L_hip": -22, "L_knee": 34, "L_ankle": 30,
    "L_shoulder": 118, "L_elbow": 38, "L_shoulder_out": 10,
    "R_shoulder": -48, "R_elbow": 18, "R_shoulder_out": 14,
}
# Weight drops onto the right leg; left heel tucks as it swings through; arms pass the body.
DOWN = {
    "height": -0.78, "lean": 27, "chest_lean": 14, "pelvis_yaw": 4, "chest_yaw": -6, "head_pitch": 32, "head_yaw": 2,
    "R_hip": 34, "R_knee": 58, "R_ankle": -14,
    "L_hip": 30, "L_knee": 118, "L_ankle": 20,
    "L_shoulder": 46, "L_elbow": 70, "L_shoulder_out": 8,
    "R_shoulder": 20, "R_elbow": 62, "R_shoulder_out": 8,
}
# Explosive toe-off: right leg drives long behind, left knee punches forward and up.
PUSH = {
    "height": -0.42, "lean": 25, "chest_lean": 14, "pelvis_yaw": -10, "chest_yaw": 18, "head_pitch": 30, "head_yaw": -5,
    "R_hip": -18, "R_knee": 14, "R_ankle": 42,
    "L_hip": 98, "L_knee": 92, "L_ankle": 8,
    "L_shoulder": -44, "L_elbow": 22, "L_shoulder_out": 14,
    "R_shoulder": 112, "R_elbow": 44, "R_shoulder_out": 10,
}
# Short flight: right heel snaps up behind, left leg unfolds to reach for the next landing.
FLIGHT = {
    "height": -0.34, "lean": 24, "chest_lean": 14, "pelvis_yaw": -13, "chest_yaw": 21, "head_pitch": 30, "head_yaw": -6,
    "R_hip": -24, "R_knee": 70, "R_ankle": 26,
    "L_hip": 88, "L_knee": 46, "L_ankle": -2,
    "L_shoulder": -50, "L_elbow": 18, "L_shoulder_out": 14,
    "R_shoulder": 122, "R_elbow": 36, "R_shoulder_out": 10,
}

# Ground contact per key: (foot that touches, studs above the ground). review.block sets each key's height from this so
# a planted foot never sinks or floats; "height" in the poses above is only the starting guess. None = lowest foot.
GROUND = {
    1: ("Right", 0), 3: ("Right", 0), 5: ("Right", 0), 7: (None, 0.3),
    9: ("Left", 0), 11: ("Left", 0), 13: ("Left", 0), 15: (None, 0.3), 17: ("Right", 0),
}

KEYS = {
    1: CONTACT,
    3: DOWN,
    5: PUSH,
    7: FLIGHT,
    9: mirror(CONTACT),
    11: mirror(DOWN),
    13: mirror(PUSH),
    15: mirror(FLIGHT),
    17: CONTACT,
}
