"""Slide: 30 fps, 24-frame loop (frame 25 repeats frame 1), held for as long as the slide lasts.

Brief (2026-10-11): a low, fast side-slide, original to this game. The game lowers the body 0.8 studs while sliding
(Config.Slide.StandHeight 2.2 vs 3), so this clip is built against a floor 0.8 studs higher than standing
(GROUND_RAISE) and its heights are fitted in Blender so the body rides just on that floor. The lean back is owned here
(MovementController no longer tilts the root). Pose (v2, a baseball slide; v1's folded rear leg hung straight down and
the body sat upright, reading as a kick in mid-air): hips turned ~20 degrees to the side, torso leaning back ~35
degrees, lead (right) leg straight out along the floor with the toes up, rear (left) knee up with that foot on the
floor, head up to see ahead, front arm forward for balance, back hand trailing low behind. The loop is a small,
fast chatter (the ground rushing past): the body bobs a hair, arms and head shiver a few degrees out of step.
Angles are relative to the body ("relative": legs (hip, knee, ankle), arms (shoulder, elbow, wrist, lift)).
"""

from poses import from_world

ACTION = "Slide"
FPS = 30
LOOP = (1, 25)
GROUND_RAISE = 0.8  # Config.Slide: standing root height 3 minus crouched 2.2

_BASE = {
    "relative": True, "lean": -35, "chest_lean": 8, "pelvis_yaw": 20, "chest_yaw": -10,
    # Leaning the body back already swings the legs forward: these hip angles are relative to the leaned pelvis, so the
    # lead thigh lies along the floor (~85 degrees from straight down in the world) and the rear knee points up.
    "R_leg": (50, 4, -20), "L_leg": (8, 100, -10),
}

# Heights were fitted in Blender so the lowest part of the body rides on the raised floor.
POSE_A = {**_BASE, "height": -1.0, "head_pitch": 30, "pelvis_roll": 4,
          "R_arm": (80, 40, 6, 22), "L_arm": (-30, 14, 0, 30)}
POSE_B = {**_BASE, "height": -0.98, "head_pitch": 27, "pelvis_roll": 5,
          "R_arm": (84, 36, 4, 20), "L_arm": (-34, 18, 0, 32)}
POSE_C = {**_BASE, "height": -1.0, "head_pitch": 29, "pelvis_roll": 3,
          "R_arm": (78, 42, 8, 24), "L_arm": (-28, 12, 0, 29)}
KEY_POSES = {1: POSE_A, 9: POSE_B, 17: POSE_C, 25: POSE_A}

OVERLAP = {"RightLowerArm": 1, "RightHand": 2, "LeftLowerArm": 2, "LeftHand": 3, "Head": 1}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
HEIGHT = {f: KEYS[f]["height"] for f in KEYS}
