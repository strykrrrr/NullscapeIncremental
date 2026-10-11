"""Wall run with the wall on the RIGHT: 30 fps, 20-frame loop (frame 21 repeats frame 1), held while running along a
wall (up to 1.4 s, Config.Parkour.WallRun). wallrun_left.py is its mirror.

Brief (2026-10-11): the run cycle's own key poses (run.py), slightly more upright and faster-looking, with the whole
body rolled ~22 degrees away from the wall about the hips: the feet swing out to the wall (the body's centre is 1.1
studs from it) while the head counters the roll to stay level and watch the route. The arm on the open side swings
wider for balance. No floor: the feet are not fitted (ik) because they run on the wall.
"""

import copy

import run
from poses import mirror

ACTION = "WallRunR"
FPS = 30
LOOP = run.LOOP
HALF = run.HALF
ROLL = -22  # pelvis roll: negative tips the head away from a wall on the right (feet toward it)


def _pose(frame):
    pose = copy.deepcopy(run._pose(frame))
    pose["lean"] -= 4
    pose["pelvis_roll"] += ROLL
    pose["head_roll"] -= ROLL  # keep the head level
    pose["L_shoulder_out"] += 14  # open-side arm swings wide for balance
    pose["height"] = 0.0
    return pose


KEYS = {}
for _f in run.KEY_POSES:
    KEYS[_f] = _pose(_f)
    _m = mirror(run._pose(_f))  # the second step: mirror the legs and arms, but keep the roll toward this wall
    _m["lean"] -= 4
    _m["pelvis_roll"] += ROLL
    _m["head_roll"] -= ROLL
    _m["L_shoulder_out"] += 14
    _m["height"] = 0.0
    KEYS[_f + HALF] = _m
KEYS[2 * HALF + 1] = KEYS[1]

OVERLAP = run.OVERLAP
