"""Run cycle: 30 fps, 16-frame loop in place (frame 17 repeats frame 1 for the seam check).

Brief (v3, 2026-10-11): energetic, bouncy parkour run for a blocky humanoid, readable at speed. Extreme poses: deep
contact with a forward lean -> lowest compression -> high passing position -> explosive push-off -> short flight.
Strong contralateral arm swing with the shoulders counter-rotating against the hips, a clear vertical bounce, weight
shifting over the stance leg. Feet never float or sink: review.build plants the stance foot on the ground line on every
stance frame. v1 (11 degree lean) and v2 (locked torso, short swings) read as stiff.

Hip angles are relative to the pelvis and shoulder angles to the chest, so with the body leaning a thigh points
(hip - lean) degrees forward in the world and an arm (shoulder - lean - chest_lean). Frames 1-7 are the right step;
frames 9-15 mirror them for the left step.
"""

from poses import mirror

ACTION = "Run"
FPS = 30
LOOP = (1, 17)

# Right foot strikes far ahead; left leg still stretched behind; arms at full opposite swing.
CONTACT = {
    "lean": 22, "chest_lean": 12, "pelvis_yaw": 16, "chest_yaw": -30, "pelvis_roll": 0,
    "head_pitch": 28, "head_yaw": 9,
    "R_hip": 70, "R_knee": 20, "R_ankle": -8,
    "L_hip": -24, "L_knee": 40, "L_ankle": 35,
    "L_shoulder": 132, "L_elbow": 40, "L_shoulder_out": 10,
    "R_shoulder": -64, "R_elbow": 14, "R_shoulder_out": 16,
}
# Lowest point: the right knee soaks up the landing, body dips over it, left heel tucks.
DOWN = {
    "lean": 28, "chest_lean": 16, "pelvis_yaw": 8, "chest_yaw": -14, "pelvis_roll": 6,
    "head_pitch": 32, "head_yaw": 4,
    "R_hip": 44, "R_knee": 72, "R_ankle": -20,
    "L_hip": 22, "L_knee": 116, "L_ankle": 20,
    "L_shoulder": 82, "L_elbow": 62, "L_shoulder_out": 8,
    "R_shoulder": -4, "R_elbow": 44, "R_shoulder_out": 10,
}
# Highest stance point: right leg straightens under the body, left knee drives high, arms pass the body.
PASS = {
    "lean": 18, "chest_lean": 12, "pelvis_yaw": 0, "chest_yaw": 0, "pelvis_roll": 4,
    "head_pitch": 25, "head_yaw": 0,
    "R_hip": 4, "R_knee": 8, "R_ankle": 12,
    "L_hip": 88, "L_knee": 104, "L_ankle": 6,
    "L_shoulder": 18, "L_elbow": 74, "L_shoulder_out": 10,
    "R_shoulder": 54, "R_elbow": 76, "R_shoulder_out": 8,
}
# Toe-off: right leg snaps long behind on the ball of the foot, left knee punches forward.
PUSH = {
    "lean": 23, "chest_lean": 13, "pelvis_yaw": -10, "chest_yaw": 18, "pelvis_roll": 2,
    "head_pitch": 27, "head_yaw": -5,
    "R_hip": -26, "R_knee": 10, "R_ankle": 46,
    "L_hip": 96, "L_knee": 72, "L_ankle": 0,
    "L_shoulder": -42, "L_elbow": 24, "L_shoulder_out": 14,
    "R_shoulder": 112, "R_elbow": 46, "R_shoulder_out": 10,
}
# Short flight: right heel kicks up behind, left leg unfolds to reach for the landing, arms at full swing.
FLIGHT = {
    "lean": 22, "chest_lean": 12, "pelvis_yaw": -16, "chest_yaw": 30, "pelvis_roll": 0,
    "head_pitch": 27, "head_yaw": -9,
    "R_hip": -24, "R_knee": 78, "R_ankle": 30,
    "L_hip": 80, "L_knee": 30, "L_ankle": -6,
    "L_shoulder": -62, "L_elbow": 14, "L_shoulder_out": 16,
    "R_shoulder": 130, "R_elbow": 40, "R_shoulder_out": 10,
}

KEYS = {
    1: CONTACT,
    3: DOWN,
    5: PASS,
    6: PUSH,
    7: FLIGHT,
    9: mirror(CONTACT),
    11: mirror(DOWN),
    13: mirror(PASS),
    14: mirror(PUSH),
    15: mirror(FLIGHT),
    17: CONTACT,
}

# Ground contact per frame: (foot that touches, studs above the ground line; None = whichever foot is lower).
# Every stance frame is listed, so the planted foot stays on the ground between keys too.
GROUND = {
    **{f: ("Right", 0) for f in range(1, 7)},
    7: (None, 0.4),
    8: (None, 0.25),
    **{f: ("Left", 0) for f in range(9, 15)},
    15: (None, 0.4),
    16: (None, 0.25),
    17: ("Right", 0),
}
