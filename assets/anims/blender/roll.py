"""Roll: 30 fps, 18 frames (0.6 s; the game's roll lasts 0.45 s, so it plays a little fast), plays once on a hard
landing when the slide key was pressed in time (ParkourMath.Landing -> "Roll").

Brief (v2, 2026-10-11; user: v1 was stiff, it should flow like water). A forward safety roll, in place (the game
carries the body forward). v1 turned in uneven bursts and its body was not round, so the hips had to shoot up 2.6
studs as it passed upside down, which read as a hop. v2:
- one continuous turn: after the touch the hips rotate at a steady ~28 degrees a frame (a key every 2 frames, 55-60
  degrees apart) and only ease out as the feet plant;
- a tight ball: spine curled, chin tucked, thighs pulled to the chest, so the body stays round and the hips barely
  rise as it goes over;
- it rolls diagonally over the left shoulder to the right hip (a parkour roll), so the shoulder blade meets the
  floor instead of the head;
- the chest, head and arms trail the hips by a frame or two, so the curl rolls through the body like a wave;
- it leaves the crouch leaning forward with the arms already swinging, so it hands straight back to the run.
Phases: TOUCH (1, feet down, hands reaching), DIVE (3), OVER (5-7, on the shoulders), BACK (9-11, across the back,
feet coming over), FEET (13, planted in a crouch), DRIVE (15-18, up into the run). Feet are fitted to the floor
whenever they are down (1, 13-18); the root height on the rolling frames is fitted so the body rests on the floor.
Angles are relative to the body ("relative": legs (hip, knee, ankle), arms (shoulder, elbow, wrist, lift)).
"""

from poses import from_world

ACTION = "Roll"
FPS = 30

_PLANTED = {"R_leg": (0, 0, 0), "L_leg": (0, 0, 0)}  # placeholders on frames where ik.solve plants the feet
_TUCK = {"R_leg": (118, 148, 35), "L_leg": (112, 146, 35)}


def _key(lean, chest, head, r_arm, l_arm, legs, **extra):
    return {"relative": True, "lean": lean, "chest_lean": chest, "head_pitch": head,
            "R_arm": r_arm, "L_arm": l_arm, **legs, **extra}


KEY_POSES = {
    1: _key(28, 18, -10, (75, 30, 10, 18), (70, 34, 10, 20), _PLANTED),  # TOUCH
    3: _key(75, 34, -38, (50, 124, 10, 20), (46, 128, 10, 22), {"R_leg": (72, 112, 30), "L_leg": (64, 104, 30)}),  # DIVE
    5: _key(135, 42, -50, (46, 120, 10, 20), (42, 124, 10, 22), _TUCK),  # OVER
    7: _key(190, 44, -50, (44, 124, 10, 20), (40, 126, 10, 22), _TUCK),
    9: _key(245, 42, -48, (46, 120, 8, 20), (42, 122, 8, 22), _TUCK),  # BACK
    11: _key(300, 36, -38, (55, 104, 6, 20), (50, 108, 6, 22), {"R_leg": (104, 140, 25), "L_leg": (98, 136, 25)}),
    13: _key(365, 22, -6, (62, 54, 6, 14), (56, 58, 6, 14), _PLANTED),  # FEET
    15: _key(382, 14, 4, (40, 44, 4, 10), (-6, 60, 0, 10), _PLANTED),  # DRIVE
    18: _key(376, 6, 6, (30, 62, 0, 8), (-30, 52, 0, 8), _PLANTED),
}

# The roll runs diagonally over the left shoulder to the right hip, as a parkour roll does: the chest rolls onto its
# side and the head turns and tips away from the floor, so the shoulder blade, not the head, meets the ground.
_DIAGONAL = {3: 0.5, 5: 1.0, 7: 1.0, 9: 1.0, 11: 0.5}
for _f, _s in _DIAGONAL.items():
    _head = 1.6 if _f == 5 else 1.0  # tuck hardest as the shoulder meets the floor
    KEY_POSES[_f].update(
        chest_roll=30 * _s, pelvis_roll=15 * _s, head_roll=-25 * _s * _head, head_yaw=-25 * _s * _head,
        head_pitch=KEY_POSES[_f]["head_pitch"] - 10 * _s * _head,
    )

OVERLAP = {
    "UpperTorso": 1, "Head": 2,
    "RightUpperArm": 1, "RightLowerArm": 2, "RightHand": 3,
    "LeftUpperArm": 2, "LeftLowerArm": 3, "LeftHand": 4,
}

KEYS = {f: from_world(k) for f, k in KEY_POSES.items()}

# Root height on every frame. Frames 2-12 were fitted in Blender so the lowest part of the rolling body rests on the
# floor, then smoothed into one wave (up ~0.45 studs a frame as the body goes over, down again across the back): the
# blocky R15 spine cannot curl round, so the hips must rise as it passes upside down. Feet are planted on the rest.
HEIGHT = {
    1: -0.75, 2: -0.42, 3: -0.04, 4: 0.46, 5: 0.93, 6: 0.53, 7: 0.08, 8: -0.62, 9: -1.1, 10: -1.36,
    11: -1.36, 12: -1.14, 13: -0.85, 14: -0.7, 15: -0.5, 16: -0.4, 17: -0.32, 18: -0.28,
}

# Feet planted on the touch frame and again from frame 13. (side, toe y, pitch, hip_out, foot x)
_FEET = [("Right", 0.65, 0, 0, 0.5), ("Left", 0.45, 0, 0, -0.5)]
STANCE = {f: list(_FEET) for f in (1, 13, 14, 15, 16, 17, 18)}
