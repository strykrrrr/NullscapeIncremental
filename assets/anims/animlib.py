"""animlib: builds R15 KeyframeSequence .rbxmx files from clips written as key poses in degrees.

A clip is a list of keys: (time, pose, easing). A pose maps joint names (the Motor6D names: Root, Waist, Neck,
RightShoulder, RightElbow, RightWrist, LeftShoulder, ..., RightHip, RightKnee, RightAnkle, LeftHip, ...) to
(rx, ry, rz) in degrees, or (rx, ry, rz, px, py, pz) with a position offset in studs. Joints left out of a pose are
at rest. Rotation axes are the joint's own (R15 C0 frames are axis-aligned): +rx swings a limb forward (hips,
shoulders), bends knees backward when negative, bends elbows forward when positive, tips the torso back when positive;
+ry turns left; +rz lifts a right arm/leg outward (left limbs: negative).

mirror(pose) swaps left and right (for the other half of a run cycle, or a wall run on the other side).
"""

import math
import uuid

# Pose hierarchy: part name -> parent part name. Motor (joint) name for each part.
PARENT = {
    "LowerTorso": "HumanoidRootPart",
    "UpperTorso": "LowerTorso",
    "Head": "UpperTorso",
    "RightUpperArm": "UpperTorso",
    "RightLowerArm": "RightUpperArm",
    "RightHand": "RightLowerArm",
    "LeftUpperArm": "UpperTorso",
    "LeftLowerArm": "LeftUpperArm",
    "LeftHand": "LeftLowerArm",
    "RightUpperLeg": "LowerTorso",
    "RightLowerLeg": "RightUpperLeg",
    "RightFoot": "RightLowerLeg",
    "LeftUpperLeg": "LowerTorso",
    "LeftLowerLeg": "LeftUpperLeg",
    "LeftFoot": "LeftLowerLeg",
}
JOINT_PART = {
    "Root": "LowerTorso",
    "Waist": "UpperTorso",
    "Neck": "Head",
    "RightShoulder": "RightUpperArm",
    "RightElbow": "RightLowerArm",
    "RightWrist": "RightHand",
    "LeftShoulder": "LeftUpperArm",
    "LeftElbow": "LeftLowerArm",
    "LeftWrist": "LeftHand",
    "RightHip": "RightUpperLeg",
    "RightKnee": "RightLowerLeg",
    "RightAnkle": "RightFoot",
    "LeftHip": "LeftUpperLeg",
    "LeftKnee": "LeftLowerLeg",
    "LeftAnkle": "LeftFoot",
}
PART_JOINT = {v: k for k, v in JOINT_PART.items()}

EASING = {"linear": (0, 0), "constant": (1, 0), "in": (3, 0), "out": (3, 1), "inout": (3, 2), "elastic": (2, 1)}
PRIORITY = {"Core": 1000, "Idle": 0, "Movement": 1, "Action": 2, "Action2": 3, "Action3": 4, "Action4": 5}


def mirror(pose):
    out = {}
    for joint, value in pose.items():
        other = joint.replace("Right", "§").replace("Left", "Right").replace("§", "Left")
        v = list(value) + [0] * (6 - len(value))
        # mirror across the body's centre plane (x): yaw, roll and sideways position flip
        out[other] = (v[0], -v[1], -v[2], -v[3], v[4], v[5])
    return out


def blend(a, b, t):
    """A pose part way between a and b (for in-betweens written by hand)."""
    out = {}
    for joint in set(a) | set(b):
        va = list(a.get(joint, (0, 0, 0))) + [0] * 6
        vb = list(b.get(joint, (0, 0, 0))) + [0] * 6
        out[joint] = tuple(va[i] + (vb[i] - va[i]) * t for i in range(6))
    return out


def merge(*poses):
    out = {}
    for p in poses:
        out.update(p)
    return out


def _matrix(rx, ry, rz):
    # CFrame.Angles(rx, ry, rz) = Rx * Ry * Rz (Roblox applies X, then Y, then Z in the local sense)
    x, y, z = map(math.radians, (rx, ry, rz))
    cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
    rxm = [[1, 0, 0], [0, cx, -sx], [0, sx, cx]]
    rym = [[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]
    rzm = [[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]]

    def mul(a, b):
        return [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]

    return mul(mul(rxm, rym), rzm)


class _Writer:
    def __init__(self):
        self.n = 0
        self.lines = []

    def ref(self):
        self.n += 1
        return "RBX%032X" % self.n

    def add(self, text):
        self.lines.append(text)


def _uid():
    return uuid.uuid4().hex


def _pose_xml(w, part, value, easing, weight, children):
    v = list(value) + [0] * (6 - len(value))
    m = _matrix(v[0], v[1], v[2])
    style, direction = EASING[easing]
    w.add('<Item class="Pose" referent="%s"><Properties>' % w.ref())
    w.add(
        '<CoordinateFrame name="CFrame"><X>%.6f</X><Y>%.6f</Y><Z>%.6f</Z>' % (v[3], v[4], v[5])
        + "".join("<R%d%d>%.6f</R%d%d>" % (i, j, m[i][j], i, j) for i in range(3) for j in range(3))
        + "</CoordinateFrame>"
    )
    w.add('<token name="EasingDirection">%d</token><token name="EasingStyle">%d</token>' % (direction, style))
    w.add('<string name="Name">%s</string><float name="Weight">%g</float>' % (part, weight))
    w.add("</Properties>")
    for child in children:
        child()
    w.add("</Item>")


def build(name, keys, loop=True, priority="Movement"):
    """keys: [(time, pose, easing)] -> rbxmx text."""
    w = _Writer()
    w.add('<roblox version="4"><Item class="KeyframeSequence" referent="%s"><Properties>' % w.ref())
    w.add('<float name="AuthoredHipHeight">2</float><bool name="Loop">%s</bool>' % ("true" if loop else "false"))
    w.add('<string name="Name">%s</string><token name="Priority">%d</token>' % (name, PRIORITY[priority]))
    w.add("</Properties>")
    children_of = {}
    for part, parent in PARENT.items():
        children_of.setdefault(parent, []).append(part)
    for time, pose, easing in keys:
        w.add('<Item class="Keyframe" referent="%s"><Properties>' % w.ref())
        w.add('<string name="Name">Keyframe</string><float name="Time">%.4f</float></Properties>' % time)

        def emit(part):
            joint = PART_JOINT.get(part)
            value = pose.get(joint, (0, 0, 0)) if joint else (0, 0, 0)
            kids = [lambda c=c: emit(c) for c in children_of.get(part, [])]
            _pose_xml(w, part, value, easing, 0 if part == "HumanoidRootPart" else 1, kids)

        emit("HumanoidRootPart")
        w.add("</Item>")
    w.add("</Item></roblox>")
    return "\n".join(w.lines)
