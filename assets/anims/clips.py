"""Our own character animation clips (docs/REWORK.md, "Signature feel": athletic and punchy, low forward freerunner
silhouette, strong anticipation and follow-through; never catalog animations). Each clip is key poses in degrees
(see animlib). Run: python3 assets/anims/clips.py [outdir] -> one .rbxmx per clip, uploaded with tools/art/upload.py.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from animlib import blend, build, merge, mirror  # noqa: E402

CLIPS = {}


def clip(name, loop=True, priority="Movement"):
    def register(fn):
        CLIPS[name] = (fn, loop, priority)
        return fn

    return register


# ===== Run: a low, forward freerunner run. Four phases per step, the other step mirrored. =====


def run_phases(k=1.0, lean=-15):
    """Right-leg stance phases. k scales the swing (sprint > run), lean is the body pitch in degrees."""
    contact = {
        "Root": (lean, 8 * k, 0, 0, -0.05, 0),
        "Waist": (-6, -14 * k, 0),
        "Neck": (-lean - 2, 6 * k, 0),
        "RightHip": (34 * k, 0, 0),
        "RightKnee": (-12, 0, 0),
        "RightAnkle": (6, 0, 0),
        "LeftHip": (-28 * k, 0, 0),
        "LeftKnee": (-62 * k, 0, 0),
        "LeftAnkle": (-25, 0, 0),
        "LeftShoulder": (52 * k, 0, -8),
        "LeftElbow": (78, 0, 0),
        "RightShoulder": (-46 * k, 0, 10),
        "RightElbow": (32, 0, 0),
        "LeftWrist": (-10, 0, 0),
        "RightWrist": (-10, 0, 0),
    }
    midstance = {
        "Root": (lean - 3, 2 * k, 0, 0, -0.38 * k, 0),
        "Waist": (-8, -4 * k, 0),
        "Neck": (-lean + 1, 2, 0),
        "RightHip": (2, 0, 0),
        "RightKnee": (-34 * k, 0, 0),
        "RightAnkle": (-4, 0, 0),
        "LeftHip": (22 * k, 0, 0),
        "LeftKnee": (-118 * k, 0, 0),
        "LeftAnkle": (-18, 0, 0),
        "LeftShoulder": (16 * k, 0, -6),
        "LeftElbow": (92, 0, 0),
        "RightShoulder": (-12 * k, 0, 8),
        "RightElbow": (86, 0, 0),
    }
    push = {
        "Root": (lean - 1, -6 * k, 0, 0, 0.04, 0),
        "Waist": (-6, 12 * k, 0),
        "Neck": (-lean - 1, -5, 0),
        "RightHip": (-32 * k, 0, 0),
        "RightKnee": (-8, 0, 0),
        "RightAnkle": (-32, 0, 0),
        "LeftHip": (62 * k, 0, 0),
        "LeftKnee": (-88 * k, 0, 0),
        "LeftAnkle": (2, 0, 0),
        "LeftShoulder": (-32 * k, 0, -8),
        "LeftElbow": (48, 0, 0),
        "RightShoulder": (48 * k, 0, 10),
        "RightElbow": (88, 0, 0),
    }
    flight = {
        "Root": (lean, -8 * k, 0, 0, 0.16 * k, 0),
        "Waist": (-5, 14 * k, 0),
        "Neck": (-lean - 2, -6, 0),
        "RightHip": (-36 * k, 0, 0),
        "RightKnee": (-70 * k, 0, 0),
        "RightAnkle": (-22, 0, 0),
        "LeftHip": (46 * k, 0, 0),
        "LeftKnee": (-28, 0, 0),
        "LeftAnkle": (12, 0, 0),
        "LeftShoulder": (-46 * k, 0, -10),
        "LeftElbow": (34, 0, 0),
        "RightShoulder": (54 * k, 0, 8),
        "RightElbow": (80, 0, 0),
    }
    return [contact, midstance, push, flight]


def cycle(phases, seconds):
    """Four right-stance phases + the same four mirrored = one loop."""
    poses = phases + [mirror(p) for p in phases]
    step = seconds / len(poses)
    keys = [(i * step, p, "inout") for i, p in enumerate(poses)]
    keys.append((seconds, poses[0], "inout"))
    return keys


@clip("Run")
def run():
    return cycle(run_phases(1.0, -15), 0.52)


@clip("Sprint")
def sprint():
    return cycle(run_phases(1.25, -24), 0.44)


@clip("Walk")
def walk():
    phases = [blend({}, p, 0.45) for p in run_phases(1.0, -4)]
    return cycle(phases, 0.95)


# ===== Idle: athletic ready stance, breathing, weight shifting side to side =====

READY = {
    "Root": (-6, 8, 0, 0, -0.18, 0),
    "Waist": (-4, -6, 0),
    "Neck": (8, -2, 0),
    "RightHip": (10, 0, 6),
    "RightKnee": (-18, 0, 0),
    "RightAnkle": (8, 0, 0),
    "LeftHip": (-4, 0, -8),
    "LeftKnee": (-10, 0, 0),
    "LeftAnkle": (12, 0, 0),
    "RightShoulder": (8, 0, 10),
    "RightElbow": (22, 0, 0),
    "LeftShoulder": (4, 0, -12),
    "LeftElbow": (16, 0, 0),
    "RightWrist": (-6, 0, 0),
    "LeftWrist": (-6, 0, 0),
}


@clip("Idle", priority="Idle")
def idle():
    inhale = merge(
        READY,
        {
            "Root": (-5, 8, 0, 0, -0.12, 0),
            "Waist": (-1, -6, 0),
            "Neck": (5, -2, 0),
            "RightShoulder": (6, 0, 13),
            "LeftShoulder": (2, 0, -15),
        },
    )
    shift = merge(READY, {"Root": (-6, 4, 2, 0.08, -0.2, 0), "Neck": (8, 2, -2)})
    return [
        (0.0, READY, "inout"),
        (1.2, inhale, "inout"),
        (2.4, shift, "inout"),
        (3.6, inhale, "inout"),
        (4.8, READY, "inout"),
    ]


def main():
    out = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "out"))
    os.makedirs(out, exist_ok=True)
    only = set(sys.argv[2:])
    for name, (fn, loop, priority) in CLIPS.items():
        if only and name not in only:
            continue
        with open(os.path.join(out, name + ".rbxmx"), "w") as f:
            f.write(build(name, fn(), loop, priority))
        print("wrote", name)


if __name__ == "__main__":
    main()
