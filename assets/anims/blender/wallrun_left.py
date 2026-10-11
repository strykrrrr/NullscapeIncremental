"""Wall run with the wall on the LEFT: the exact mirror of wallrun_right.py (see there)."""

from poses import mirror

import wallrun_right as _right

ACTION = "WallRunL"
FPS = 30
LOOP = _right.LOOP
KEYS = {f: mirror(pose) for f, pose in _right.KEYS.items()}
OVERLAP = {
    (name.replace("Right", "\0").replace("Left", "Right").replace("\0", "Left")): delay
    for name, delay in _right.OVERLAP.items()
}
