"""Run cycle: 30 fps, 16-frame loop in place (frame 17 repeats frame 1 for the seam check).

Brief (approved 2026-10-10): athletic, punchy. ~11 degrees lean, landing nearly under the hips on the ball of the foot,
quick 2-frame compression, explosive toe-off, short compact flight with a fast heel recovery, head mostly steady.
Hip angles are relative to the pelvis, which leans forward with "lean", so a thigh points (hip - lean)
degrees forward in the world. Frames 1-7 are the right step; frames 9-15 mirror them for the left step.
"""

from poses import mirror

ACTION = "Run"
FPS = 30
LOOP = (1, 17)

# Right foot lands.
CONTACT = {
    "height": -0.05, "lean": 8, "chest_lean": 3, "pelvis_yaw": 7, "chest_yaw": -13, "head_pitch": 9, "head_yaw": 3,
    "R_hip": 30, "R_knee": 18, "R_ankle": 2,
    "L_hip": -26, "L_knee": 62, "L_ankle": 22,
    "L_shoulder": 34, "L_elbow": 86, "L_shoulder_out": 6,
    "R_shoulder": -36, "R_elbow": 72, "R_shoulder_out": 8,
}
# Quick compression over the planted right foot.
DOWN = {
    "height": -0.26, "lean": 10, "chest_lean": 3, "pelvis_yaw": 3, "chest_yaw": -6, "head_pitch": 11, "head_yaw": 1,
    "R_hip": 28, "R_knee": 36, "R_ankle": -8,
    "L_hip": 4, "L_knee": 112, "L_ankle": 14,
    "L_shoulder": 12, "L_elbow": 92, "L_shoulder_out": 6,
    "R_shoulder": -16, "R_elbow": 80, "R_shoulder_out": 7,
}
# Explosive toe-off: right leg extends behind, left knee drives up.
PUSH = {
    "height": 0.04, "lean": 9, "chest_lean": 3, "pelvis_yaw": -5, "chest_yaw": 10, "head_pitch": 9, "head_yaw": -2,
    "R_hip": -24, "R_knee": 12, "R_ankle": 34,
    "L_hip": 48, "L_knee": 88, "L_ankle": 6,
    "L_shoulder": -32, "L_elbow": 74, "L_shoulder_out": 8,
    "R_shoulder": 32, "R_elbow": 86, "R_shoulder_out": 6,
}
# Brief flight: right heel snaps up, left leg reaches out to land.
FLIGHT = {
    "height": 0.14, "lean": 8, "chest_lean": 3, "pelvis_yaw": -7, "chest_yaw": 13, "head_pitch": 9, "head_yaw": -3,
    "R_hip": -14, "R_knee": 78, "R_ankle": 20,
    "L_hip": 38, "L_knee": 22, "L_ankle": -4,
    "L_shoulder": -34, "L_elbow": 72, "L_shoulder_out": 8,
    "R_shoulder": 34, "R_elbow": 86, "R_shoulder_out": 6,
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
