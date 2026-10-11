"""Run cycle: 30 fps, 16-frame loop in place (frame 17 repeats frame 1 for the seam check).

Brief (v4, 2026-10-11, after the user's reference video): a fluid, upright athletic run built on running mechanics
rather than held poses. Per step: contact (foot lands just ahead of the hips, opposite leg trailing, opposite arm
forward) -> compression (stance knee soaks up the landing, recovering leg passes under the hips with the heel tucked)
-> push-off (stance leg extends behind, the other knee drives forward) -> flight (both feet off the ground, legs in
opposite phases). The stance foot is down 4 of 8 frames, so there is real airtime. Arms swing from the shoulders with
the elbows bent ~90 and opening on the back swing; shoulders counter-rotate against the hips; the hips rise and fall
a little. Leg values are keyed on every frame; the arms and torso follow one smooth sine phase so nothing pops.
v1-v3 read as stiff, crouched and posed.

Hip angles are relative to the pelvis and shoulder angles to the chest, so with the body leaning a thigh points
(hip - lean) degrees forward in the world and an arm (shoulder - lean - chest_lean). Frames 1-8 are the right step;
frames 9-16 mirror them for the left step.
"""

import math

from poses import mirror

ACTION = "Run"
FPS = 30
LOOP = (1, 17)
HALF = 8

# The leg that is NOT standing during the right step, frame by frame (frames 1-8): (hip, knee, ankle). It leaves the
# ground behind, tucks its heel up, passes under the hips at the compression, drives the knee forward at the right
# foot's push-off, then unfolds to reach for its own landing on frame 9.
_RECOVER = [(-8, 100, 28), (4, 112, 24), (22, 118, 20), (45, 105, 12), (62, 85, 6), (68, 60, 0), (60, 35, -4), (45, 18, -8)]
# The right leg after its toe-off (frames 6-8): still long behind, heel starting to rise. Frames 1-5 are solved by ik.
_AFTER_PUSH = {6: (-24, 45, 38), 7: (-20, 65, 32), 8: (-14, 85, 28)}
# Rough stance values for frames 1-5 (ik.solve replaces them; they only seed the blocking pass).
_STANCE_SEED = {1: (30, 25, 0), 2: (22, 40, -8), 3: (10, 48, -10), 4: (-6, 30, 6), 5: (-20, 15, 30)}

# Hips: a small rise and fall. Low through the compression, high in flight.
_BOUNCE = [-0.12, -0.25, -0.3, -0.18, -0.08, 0.04, 0.1, 0.0]


def _phase(frame):
    """0 at frame 1, one full turn over the 16-frame cycle."""
    return 2 * math.pi * (frame - 1) / (2 * HALF)


def _pose(frame):
    """Body-terms pose for frames 1-8 (the right step)."""
    c = math.cos(_phase(frame - 1))  # arms peak a frame after contact, so they lead out of the landing
    hip, knee, ankle = _STANCE_SEED.get(frame) or _AFTER_PUSH[frame]
    l_hip, l_knee, l_ankle = _RECOVER[frame - 1]
    return {
        "height": _BOUNCE[frame - 1],
        "lean": 12 + 3 * math.sin(math.pi * (frame - 1) / HALF),  # leans in a little more through the compression
        "chest_lean": 6,
        "pelvis_yaw": 10 * c,  # right hip forward with the right leg
        "chest_yaw": -18 * c,  # shoulders twist the other way
        "head_yaw": 7 * c,  # the head stays facing the run
        "head_pitch": 12,
        "pelvis_roll": 4 * math.sin(math.pi * (frame - 1) / 5) if frame <= 5 else 0,  # settles over the stance leg
        "R_hip": hip, "R_knee": knee, "R_ankle": ankle,
        "L_hip": l_hip, "L_knee": l_knee, "L_ankle": l_ankle,
        # Contralateral swing from the shoulder; the elbow closes on the way forward and opens on the way back.
        "L_shoulder": 55 * c, "L_elbow": 88 + 18 * c, "L_shoulder_out": 8,
        "R_shoulder": -55 * c, "R_elbow": 88 - 18 * c, "R_shoulder_out": 8,
    }


KEYS = {}
for _f in range(1, HALF + 1):
    KEYS[_f] = _pose(_f)
    KEYS[_f + HALF] = mirror(_pose(_f))
KEYS[2 * HALF + 1] = KEYS[1]

HEIGHT = {f: KEYS[f]["height"] for f in KEYS}

# Stance foot per frame: (side, toe y, foot pitch toes-down, hip_out). The toe moves back in a straight line at a
# constant 0.35 studs/frame (10.5 studs/s at 30 fps: play the clip at run speed / 10.5) from just ahead of the hips to
# behind them, the heel peeling up for the toe-off. ik.solve fits the standing leg to it on every stance frame.
STRIDE_SPEED = 0.35
_TOE_START = 0.8
_PITCH = [0, 0, 4, 16, 40]
STANCE = {}
for _i, _pitch in enumerate(_PITCH):
    STANCE[1 + _i] = ("Right", _TOE_START - STRIDE_SPEED * _i, _pitch, 0)
    STANCE[1 + HALF + _i] = ("Left", _TOE_START - STRIDE_SPEED * _i, _pitch, 0)
STANCE[2 * HALF + 1] = STANCE[1]
