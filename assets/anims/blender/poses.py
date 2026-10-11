"""Key poses for the Blender animation pipeline (.claude/skills/animate-roblox-characters), written in body terms and
converted to the imported R15 armature's bone-local rotations.

Runs inside Blender (needs mathutils) through the skill's `animation_tools.apply_pose`. Clip data lives here so every
clip can be rebuilt from the repo; the .blend working files stay out of git (assets/anims/work/).

Axis facts for the Cautioned-imported R15 (measured on AnimRig, model faces Blender +Y, 1 Blender unit = 1 stud):
- every limb bone rotates forward/back about its local X: +X swings a leg or arm backwards, bends the knee, points
  the toes down, tilts the torso back and the head up;
- local Y is the twist (UpperTorso +Y brings the right shoulder forward); local Z lifts a right limb outward, a left
  limb inward. Mirroring a pose swaps left/right and negates Y and Z;
- LowerTorso (the Root joint) location Y is up and X is sideways (+ = right);
- the upper arm bones run diagonally from inside the torso to the elbow, so their local X is tilted ~33 degrees;
  arm swing and lift are built about the world axes instead (see `_world_quat`), or the arms flap outwards.
"""

import math

SIDES = ("Right", "Left")


def _quat(x, y, z):
    from mathutils import Euler

    return list(Euler((math.radians(x), math.radians(y), math.radians(z)), "XYZ").to_quaternion())


def _world_quat(rest, swing, out_y):
    """Rotation about world X (swing) after world Y (lift), expressed in a bone's local space."""
    from mathutils import Quaternion

    world = Quaternion((1, 0, 0), math.radians(swing)) @ Quaternion((0, 1, 0), math.radians(out_y))
    return list(rest.inverted() @ world @ rest)


def rest_rotations(armature):
    """{bone name: rest orientation in armature space}, for to_bones."""
    return {b.name: b.matrix_local.to_quaternion() for b in armature.data.bones}


def mirror(pose):
    """The same pose on the other foot."""
    out = {}
    for key, value in pose.items():
        if key.startswith("R_"):
            out["L_" + key[2:]] = value
        elif key.startswith("L_"):
            out["R_" + key[2:]] = value
        else:
            out[key] = value
    for key in ("pelvis_yaw", "chest_yaw", "head_yaw", "pelvis_roll", "chest_roll", "head_roll", "sway"):
        if key in out:
            out[key] = -out[key]
    return out


def from_world(k, shoulder_out=5):
    """A key pose written in world terms -> body terms for to_bones. Legs are (thigh angle forward of straight down,
    knee bend, foot pitch in the world, + = toes down), optionally with a fourth value spreading the leg out
    sideways; arms are (upper arm angle forward of straight down, elbow, wrist), optionally with a fourth value lifting
    the arm out sideways. With "relative": True the leg and arm angles are measured from the body instead of the world
    (for poses that turn the body far from upright: skydiving, rolling). The head counters the body's yaw and roll so
    it keeps facing ahead, unless head_yaw / head_roll are given. Missing torso values default to 0."""
    g = k.get
    lean = g("lean", 0)
    relative = g("relative", False)
    pose = {
        "height": g("height", 0),
        "sway": g("sway", 0),
        "lean": lean,
        "chest_lean": g("chest_lean", 0),
        "pelvis_yaw": g("pelvis_yaw", 0),
        "chest_yaw": g("chest_yaw", 0),
        "pelvis_roll": g("pelvis_roll", 0),
        "chest_roll": g("chest_roll", 0),
        "head_yaw": g("head_yaw", -(g("pelvis_yaw", 0) + g("chest_yaw", 0))),
        "head_roll": g("head_roll", -(g("pelvis_roll", 0) + g("chest_roll", 0))),
        "head_pitch": g("head_pitch", 0),
    }
    for side in ("R", "L"):
        thigh, knee, pitch, *spread = k[side + "_leg"]
        pose[side + "_hip"] = thigh if relative else thigh + lean
        pose[side + "_hip_out"] = spread[0] if spread else 0
        pose[side + "_knee"] = knee
        pose[side + "_ankle"] = pitch if relative else pitch + (thigh - knee)
        upper, elbow, wrist, *out = k[side + "_arm"]
        pose[side + "_shoulder"] = upper if relative else upper + lean + pose["chest_lean"]
        pose[side + "_shoulder_out"] = out[0] if out else shoulder_out
        pose[side + "_elbow"] = elbow
        pose[side + "_wrist"] = wrist
    return pose


def to_bones(pose, rest):
    """Body-terms pose -> {bone: {"rotation_quaternion": ..., "location": ...}} for apply_pose.

    Body terms (degrees; studs for height and sway): height, sway (hips sideways, + = right), lean (pelvis forward), pelvis_yaw, pelvis_roll (+ dips toward
    the right side, i.e. onto a right stance leg), chest_lean, chest_yaw, chest_roll and head_roll (same sign as
    pelvis_roll),
    head_pitch (+ looks up), head_yaw, and per side (R_ / L_): hip (+ forward), hip_out, knee (+ bends), ankle
    (+ toes down), shoulder (+ forward), shoulder_out, elbow (+ bends), wrist (+ bends the hand forward).
    """
    g = pose.get
    bones = {
        "LowerTorso": {
            "rotation_quaternion": _quat(-g("lean", 0), g("pelvis_yaw", 0), -g("pelvis_roll", 0)),
            "location": [g("sway", 0), g("height", 0), 0],
        },
        "UpperTorso": {"rotation_quaternion": _quat(-g("chest_lean", 0), g("chest_yaw", 0), -g("chest_roll", 0))},
        "Head": {"rotation_quaternion": _quat(g("head_pitch", 0), g("head_yaw", 0), -g("head_roll", 0))},
    }
    for side in SIDES:
        p = side[0] + "_"
        out = 1 if side == "Right" else -1
        bones[side + "UpperLeg"] = {"rotation_quaternion": _quat(-g(p + "hip", 0), 0, out * g(p + "hip_out", 0))}
        bones[side + "LowerLeg"] = {"rotation_quaternion": _quat(g(p + "knee", 0), 0, 0)}
        bones[side + "Foot"] = {"rotation_quaternion": _quat(g(p + "ankle", 0), 0, 0)}
        bones[side + "UpperArm"] = {
            "rotation_quaternion": _world_quat(
                rest[side + "UpperArm"], g(p + "shoulder", 0), -out * g(p + "shoulder_out", 0)
            )
        }
        bones[side + "LowerArm"] = {"rotation_quaternion": _quat(-g(p + "elbow", 0), 0, 0)}
        bones[side + "Hand"] = {"rotation_quaternion": _quat(-g(p + "wrist", 0), 0, 0)}
    return bones
