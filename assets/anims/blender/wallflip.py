"""Wall flip (wall jump): 30 fps, 18 frames, plays once when jumping off a wall you are climbing (Config.Parkour
.WallFlip: 0.55 s, launched up and away from the wall).

Brief (2026-10-11): a tucked back flip. The body is still facing the wall as it kicks off, so the flip goes backwards,
away from it: the legs push off (frame 1), the knees snap to the chest and the body spins a full turn back (frames
3-12, fastest in the middle), then opens out arms wide to spot the landing (frames 14-18), ending close to Fall's
pose so the fall picks up from it. The hips turn 360 degrees; chest, head and arms trail by a frame or two.
Angles are relative to the body ("relative": legs (hip, knee, ankle), arms (shoulder, elbow, wrist, lift)).
"""

from poses import from_world

ACTION = "WallFlip"
FPS = 30


def _key(lean, chest, head, legs, r_arm, l_arm, height=0.0):
    return {"relative": True, "lean": lean, "chest_lean": chest, "head_pitch": head, "height": height,
            "R_leg": legs[0], "L_leg": legs[1], "R_arm": r_arm, "L_arm": l_arm}


KEY_POSES = {
    1: _key(-10, -8, 10, ((-8, 20, 40), (-14, 26, 44)), (150, 20, 0, 20), (140, 24, 0, 22)),  # KICK: arms thrown up
    4: _key(-70, 14, -20, ((96, 120, 30), (90, 116, 30)), (90, 100, 6, 18), (84, 104, 6, 20), 0.2),  # TUCK
    8: _key(-180, 24, -30, ((112, 136, 30), (106, 132, 30)), (70, 116, 6, 16), (66, 120, 6, 18), 0.3),  # OVER
    12: _key(-290, 18, -24, ((100, 124, 30), (94, 120, 30)), (74, 104, 6, 20), (70, 108, 6, 22), 0.2),
    15: _key(-345, 6, -8, ((40, 60, 20), (24, 50, 22)), (60, 40, 0, 60), (40, 36, 0, 70), 0.1),  # OPEN
    18: _key(-358, 2, -8, ((26, 34, 14), (4, 22, 20)), (34, 40, 0, 70), (18, 34, 0, 80), 0.1),  # ~Fall
}

OVERLAP = {"UpperTorso": 1, "Head": 1, "RightLowerArm": 1, "RightHand": 2, "LeftLowerArm": 2, "LeftHand": 3}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}
HEIGHT = {f: KEYS[f]["height"] for f in KEYS}
