"""Stance-leg solver for in-place locomotion (runs inside Blender, after review.build has blocked and polished a clip).

A designed root bounce (clip.HEIGHT) is keyed on every frame, then on every stance frame the standing leg is solved
with two-bone IK so its foot travels backwards in a straight line on the ground at a constant speed (clip.STANCE):
no sliding back and forth, no sinking or floating. The swing leg and everything else stay as keyed.

Geometry (imported R15, 1 unit = 1 stud): the ankle joint sits 0.26 above the sole and the toe tip 0.5 ahead of it.
"""

import math

from mathutils import Euler

ARMATURE = "__AnimRig_Armature"
GROUND_Z = 1.81
ANKLE_ABOVE_SOLE = 0.26
TOE_AHEAD = 0.5


def _ankle_target(toe_y, pitch, ground=GROUND_Z):
    """Ankle (y, z) for a foot whose toe would sit at `toe_y` if it were flat. Pitched toes-down (+) it pivots on the
    toe (push-off); pitched toes-up (-) it pivots on the heel (heel strike), so the touching edge stays on the floor."""
    p = math.radians(pitch)
    if pitch >= 0:
        return toe_y - TOE_AHEAD * math.cos(p), ground + ANKLE_ABOVE_SOLE * math.cos(p) + TOE_AHEAD * math.sin(p)
    heel_y = toe_y - 2 * TOE_AHEAD
    return heel_y + TOE_AHEAD * math.cos(p), ground + ANKLE_ABOVE_SOLE * math.cos(p) + TOE_AHEAD * math.sin(-p)


def _solve_leg(armature, side, target, foot_pitch, hip_out, frame, foot_x=None, iterations=6):
    """Sets and keys hip/knee/ankle so the ankle lands on `target` (y, z) and the foot sits at `foot_pitch`. With
    `foot_x` the thigh also swings sideways until the ankle sits at that x (feet stay put while the hips sway);
    otherwise it keeps the fixed sideways angle `hip_out` (+ = outward)."""
    import bpy

    pose = armature.pose.bones
    thigh, shin, foot = pose[side + "UpperLeg"], pose[side + "LowerLeg"], pose[side + "Foot"]
    l1, l2 = thigh.bone.length, shin.bone.length
    out = 1 if side == "Right" else -1
    side_angle = out * hip_out  # local Z of the thigh: + swings either leg towards world +X
    thigh_world = shin_world = 0.0
    for _ in range(iterations):
        bpy.context.view_layer.update()
        hip = armature.matrix_world @ thigh.head
        ty, tz = target
        dy, dz = ty - hip.y, hip.z - tz
        d = min(math.hypot(dy, dz), l1 + l2 - 1e-3)
        knee = math.pi - math.acos(max(-1, min(1, (l1 * l1 + l2 * l2 - d * d) / (2 * l1 * l2))))
        alpha = math.acos(max(-1, min(1, (l1 * l1 + d * d - l2 * l2) / (2 * l1 * d))))
        want = math.atan2(dy, dz) + alpha  # thigh angle forward of straight down, in the world
        # Measure where the thigh points now and correct the local hip angle by the difference.
        now_vec = (armature.matrix_world @ thigh.tail) - hip
        now = math.atan2(now_vec.y, -now_vec.z)
        hip_local = -math.degrees(_euler_x(thigh)) + math.degrees(want - now)
        if foot_x is not None:
            ankle = armature.matrix_world @ shin.tail
            side_angle += math.degrees(math.atan2(foot_x - ankle.x, max(hip.z - ankle.z, 0.5)))
        _set_x(thigh, -hip_local, side_angle)
        _set_x(shin, math.degrees(knee))
        thigh_world, shin_world = want, want - knee
    bpy.context.view_layer.update()
    _set_x(foot, foot_pitch + math.degrees(shin_world))
    for bone in (thigh, shin, foot):
        bone.keyframe_insert("rotation_quaternion", frame=frame, group=bone.name)
    end = armature.matrix_world @ shin.tail
    return math.hypot(end.y - target[0], end.z - target[1])


def _euler_x(bone):
    return bone.rotation_quaternion.to_euler("XYZ").x


def _set_x(bone, x_degrees, z_degrees=0.0):
    bone.rotation_quaternion = Euler((math.radians(x_degrees), 0, math.radians(z_degrees)), "XYZ").to_quaternion()


def solve(clip):
    """Keys clip.HEIGHT on the root and solves every clip.STANCE frame (one (side, toe y, pitch, hip_out[, foot x])
    tuple, or a list of them when both feet are down). Returns the worst ankle miss in studs."""
    import bpy

    armature = bpy.data.objects[ARMATURE]
    root = armature.pose.bones["LowerTorso"]
    scene = bpy.context.scene
    for frame, height in sorted(clip.HEIGHT.items()):
        scene.frame_set(frame)
        root.location[1] = height
        root.keyframe_insert("location", index=1, frame=frame, group="LowerTorso")
    worst = 0.0
    ground = GROUND_Z + getattr(clip, "GROUND_RAISE", 0.0)  # the slide lowers the body: its floor is higher
    for frame, feet in sorted(getattr(clip, "STANCE", {}).items()):
        scene.frame_set(frame)
        for side, toe_y, pitch, hip_out, *foot_x in feet if isinstance(feet, list) else [feet]:  # one foot or both
            target = _ankle_target(toe_y, pitch, ground)
            x = foot_x[0] if foot_x else None
            worst = max(worst, _solve_leg(armature, side, target, pitch, hip_out, frame, x))
    _smooth(bpy.data.actions[clip.ACTION])
    return worst


def _smooth(action):
    """Smooth automatic handles everywhere, but clamped on the legs: unclamped handles overshoot around the densely
    keyed stance frames and would bend a knee backwards."""
    import animation_tools

    for curve in animation_tools._action_fcurves(action):
        leg = any(f'"{s}{part}"' in curve.data_path for s in ("Left", "Right") for part in ("UpperLeg", "LowerLeg", "Foot"))
        for point in curve.keyframe_points:
            point.interpolation = "BEZIER"
            point.handle_left_type = point.handle_right_type = "AUTO_CLAMPED" if leg else "AUTO"
        curve.update()
