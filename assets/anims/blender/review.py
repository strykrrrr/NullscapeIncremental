"""Review helpers for the Blender animation pipeline: key a whole clip as blocking, then render side/front views of
chosen frames through the skill's animation_tools (runs inside Blender)."""

import animation_tools
import poses

ARMATURE = "__AnimRig_Armature"
GROUND_Z = 1.81  # bottom of the feet at rest: the review ground line


def block(clip, review_dir=None, label=None):
    """Keys every pose in clip.KEYS with constant interpolation; renders each key if review_dir is given."""
    import bpy

    rest = poses.rest_rotations(bpy.data.objects[ARMATURE])
    results = {}
    for frame, pose in sorted(clip.KEYS.items()):
        payload = {
            "armature": ARMATURE,
            "frame": frame,
            "interpolation": "CONSTANT",
            "action": clip.ACTION,
            "bones": poses.to_bones(pose, rest),
        }
        if review_dir:
            payload.update(
                render_directory=review_dir,
                pose_label=f"{label or clip.ACTION}-f{frame:02d}",
                review_front_direction=[0, 1, 0],
            )
        r = animation_tools.apply_pose(payload)
        results[frame] = {"ok": not r.get("errors"), "errors": r.get("errors"), "artifacts": r.get("artifacts")}
    return results


def _foot_bottom(side):
    import bpy

    feet = [side] if side else ["Right", "Left"]
    depsgraph = bpy.context.evaluated_depsgraph_get()
    lowest = None
    for name in feet:
        obj = bpy.data.objects[name + "Foot"].evaluated_get(depsgraph)
        z = min((obj.matrix_world @ v.co).z for v in obj.data.vertices)
        lowest = z if lowest is None else min(lowest, z)
    return lowest


def plant(clip, passes=3):
    """Keys the root height on every frame in clip.GROUND so the touching foot sits on the ground line (no floating or
    sinking between keys). Runs after polish: it measures the evaluated Bezier pose. Returns the worst miss in studs."""
    import bpy

    armature = bpy.data.objects[ARMATURE]
    root = armature.pose.bones["LowerTorso"]
    action = bpy.data.actions[clip.ACTION]
    worst = 0.0
    for _ in range(passes):
        worst = 0.0
        for frame, (side, above) in sorted(clip.GROUND.items()):
            bpy.context.scene.frame_set(frame)
            error = _foot_bottom(side) - (GROUND_Z + above)
            worst = max(worst, abs(error))
            root.location[1] -= error
            root.keyframe_insert("location", index=1, frame=frame, group="LowerTorso")
        for curve in animation_tools._action_fcurves(action):
            if curve.data_path == 'pose.bones["LowerTorso"].location' and curve.array_index == 1:
                for point in curve.keyframe_points:
                    point.interpolation = "BEZIER"
                    point.handle_left_type = point.handle_right_type = "AUTO_CLAMPED"
                curve.update()
    return worst


def foot_track(clip, side, frames):
    """Where the foot's lowest point is on each frame: [(frame, forward y, height above ground)]."""
    import bpy

    track = []
    for frame in frames:
        bpy.context.scene.frame_set(frame)
        obj = bpy.data.objects[side + "Foot"].evaluated_get(bpy.context.evaluated_depsgraph_get())
        points = [obj.matrix_world @ v.co for v in obj.data.vertices]
        low = min(points, key=lambda p: p.z)
        track.append((frame, round(low.y, 3), round(low.z - GROUND_Z, 3)))
    return track


def _delay(curve, frames, loop):
    """Shifts a curve's keys later by `frames`. On a loop the shifted keys wrap: the loop's first and last frames get
    explicit keys again (the audit and the exporter need them) and the key pushed past the end is dropped."""
    for point in curve.keyframe_points:
        for attr in ("co", "handle_left", "handle_right"):
            getattr(point, attr).x += frames
    if not loop:
        return
    start, end = loop
    edge = curve.evaluate(start)  # the cycles modifier wraps the shifted curve
    for point in [p for p in curve.keyframe_points if p.co.x > end]:
        curve.keyframe_points.remove(point)
    for frame in (start, end):
        point = curve.keyframe_points.insert(frame, edge)
        point.interpolation = "BEZIER"
        point.handle_left_type = point.handle_right_type = "AUTO_CLAMPED"


def build(clip, overlap=1):
    """Rebuilds clip.ACTION from scratch: blocking keys, Bezier polish, cyclic curves for a loop, and the head and
    forearms trailing the body by `overlap` frames. Returns the skill's final audit."""
    import bpy

    old = bpy.data.actions.get(clip.ACTION)
    if old:
        bpy.data.actions.remove(old)
    errors = {f: r["errors"] for f, r in block(clip).items() if not r["ok"]}
    if errors:
        return {"ok": False, "errors": errors}
    animation_tools.polish_curves(ARMATURE, clip.ACTION)
    curves = animation_tools._action_fcurves(bpy.data.actions[clip.ACTION])
    looping = getattr(clip, "LOOP", None) is not None
    for curve in curves:
        if looping and not any(m.type == "CYCLES" for m in curve.modifiers):
            curve.modifiers.new("CYCLES")
        if overlap and "rotation" in curve.data_path and any(f'"{b}"' in curve.data_path for b in OVERLAP_BONES):
            _delay(curve, overlap, clip.LOOP if looping else None)
        curve.update()
    start, end = clip.LOOP if looping else (min(clip.KEYS), max(clip.KEYS))
    missed = plant(clip) if getattr(clip, "GROUND", None) else 0.0
    audit = animation_tools.audit_action(
        ARMATURE,
        clip.ACTION,
        loop_start=start,
        loop_end=end,
        loop_required=looping,
        contacts_required=False,  # in-place locomotion: the stance foot travels back with the ground by design
        audit_stage="FINAL",
    )
    audit["ground_miss_studs"] = missed
    return audit


def strip(frames, out_path, side=True, size=320):
    """Renders `frames` from one fixed orthographic camera (side or three-quarter front) and saves them side by side,
    so height changes between frames stay readable. Review-only objects live in the export-excluded Review collection."""
    import bpy
    import numpy as np
    from mathutils import Vector

    scene = bpy.context.scene
    coll = bpy.data.collections.get("Review") or bpy.data.collections.new("Review")
    if coll.name not in scene.collection.children:
        scene.collection.children.link(coll)
    name = "Review_StripSide" if side else "Review_StripQuarter"
    cam = bpy.data.objects.get(name)
    if cam is None:
        cam = bpy.data.objects.new(name, bpy.data.cameras.new(name))
        coll.objects.link(cam)
    ground = bpy.data.objects.get("Review_Ground")
    if ground is None:
        mesh = bpy.data.meshes.new("Review_Ground")
        mesh.from_pydata([(-12, -12, 0), (12, -12, 0), (12, 12, 0), (-12, 12, 0)], [], [(0, 1, 2, 3)])
        ground = bpy.data.objects.new("Review_Ground", mesh)
        coll.objects.link(ground)
    ground.location.z = GROUND_Z
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 6.4
    target = Vector((0, 0, 4.1))
    cam.location = target + (Vector((9, 0, 0)) if side else Vector((6.8, 8.8, 2.2)))
    direction = target - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    old = (scene.camera, scene.render.resolution_x, scene.render.resolution_y, scene.render.filepath)
    scene.camera = cam
    scene.render.resolution_x = scene.render.resolution_y = size
    tiles = []
    for frame in frames:
        scene.frame_set(frame)
        scene.render.filepath = out_path + f".tmp{frame}.png"
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(scene.render.filepath, check_existing=False)
        tiles.append(np.array(im.pixels[:], dtype=np.float32).reshape(size, size, 4))
        bpy.data.images.remove(im)
    scene.camera, scene.render.resolution_x, scene.render.resolution_y, scene.render.filepath = old
    pixels = np.concatenate(tiles, axis=1)
    img = bpy.data.images.new("strip", pixels.shape[1], size, alpha=True)
    img.pixels = pixels.ravel()
    img.filepath_raw = out_path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    import os

    for frame in frames:
        os.remove(out_path + f".tmp{frame}.png")
    return out_path
