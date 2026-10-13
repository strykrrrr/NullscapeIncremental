"""Review helpers for the Blender animation pipeline: key a whole clip as blocking, then render side/front views of
chosen frames through the skill's animation_tools (runs inside Blender)."""

import animation_tools
import ik
import poses

ARMATURE = "__AnimRig_Armature"
GROUND_Z = 1.81  # bottom of the feet at rest: the review ground line
OVERLAP_BONES = ("Head", "LeftLowerArm", "RightLowerArm")  # trail the body by `overlap` frames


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


def body_low(frame, floor=GROUND_Z):
    """How far the lowest point of the whole body sits above `floor` on `frame` (negative = through it), and which
    part it is."""
    import bpy

    bpy.context.scene.frame_set(frame)
    depsgraph = bpy.context.evaluated_depsgraph_get()
    review = bpy.data.collections.get("Review")
    low, part = float("inf"), None
    for obj in bpy.data.objects:
        if obj.type != "MESH" or (review and obj.name in review.objects):
            continue
        evaluated = obj.evaluated_get(depsgraph)
        z = min((evaluated.matrix_world @ v.co).z for v in evaluated.data.vertices)
        if z < low:
            low, part = z, obj.name
    return low - floor, part


def fit_heights(clip, frames):
    """Root heights that put the body's lowest point exactly on the clip's floor on each of `frames` (the clip must
    already be built). Two passes, since the frame's root height is the only thing that changes."""
    floor = GROUND_Z + getattr(clip, "GROUND_RAISE", 0.0)
    heights = {}
    for frame in frames:
        height = clip.KEYS[frame]["height"] if frame in clip.KEYS else clip.HEIGHT[frame]
        for _ in range(2):
            gap, _part = body_low(frame, floor)
            height = round(height - gap, 3)
            _key_height(frame, height)
        heights[frame] = height
    return heights


def _key_height(frame, height):
    import bpy

    root = bpy.data.objects[ARMATURE].pose.bones["LowerTorso"]
    bpy.context.scene.frame_set(frame)
    root.location[1] = height
    root.keyframe_insert("location", index=1, frame=frame, group="LowerTorso")


def _delay(curve, frames, loop):
    """Shifts a curve's keys later by `frames`. On a loop the keys pushed past the end wrap round to the start (one
    period earlier), and the loop's first and last frames get explicit keys (the audit and the exporter need them)."""
    for point in curve.keyframe_points:
        for attr in ("co", "handle_left", "handle_right"):
            getattr(point, attr).x += frames
    if not loop:
        return
    start, end = loop
    period = end - start
    edge = curve.evaluate(start)  # the cycles modifier wraps the shifted curve
    wrapped = [(p.co.x - period, p.co.y) for p in curve.keyframe_points if p.co.x > end]
    while True:
        late = next((p for p in curve.keyframe_points if p.co.x > end), None)
        if late is None:
            break
        curve.keyframe_points.remove(late)
    for frame, value in wrapped + [(start, edge), (end, edge)]:
        point = curve.keyframe_points.insert(frame, value)
        point.interpolation = "BEZIER"
        point.handle_left_type = point.handle_right_type = "AUTO"


def _continuous_quaternions(action):
    """q and -q are the same rotation, but the curves interpolate each component on its own: a key that flips sign
    against its neighbour makes the bone spin the long way round between them. Flip such keys back."""
    curves = {}
    for curve in animation_tools._action_fcurves(action):
        if curve.data_path.endswith("rotation_quaternion"):
            curves.setdefault(curve.data_path, {})[curve.array_index] = curve
    for parts in curves.values():
        if len(parts) != 4:
            continue
        frames = sorted({round(p.co.x) for p in parts[0].keyframe_points})
        previous = None
        for frame in frames:
            points = [next(p for p in parts[i].keyframe_points if round(p.co.x) == frame) for i in range(4)]
            q = [p.co.y for p in points]
            if previous and sum(a * b for a, b in zip(q, previous)) < 0:
                for p in points:
                    p.co.y = -p.co.y
                q = [-x for x in q]
            previous = q
        for curve in parts.values():
            curve.update()


def build(clip, overlap=1):
    """Rebuilds clip.ACTION from scratch: blocking keys, smooth automatic Bezier handles, cyclic curves for a loop,
    and bones that trail the body (clip.OVERLAP {bone: frames}, default head and forearms by `overlap` frames).
    Returns the skill's final audit."""
    import bpy

    old = bpy.data.actions.get(clip.ACTION)
    if old:
        bpy.data.actions.remove(old)
    errors = {f: r["errors"] for f, r in block(clip).items() if not r["ok"]}
    if errors:
        return {"ok": False, "errors": errors}
    _continuous_quaternions(bpy.data.actions[clip.ACTION])
    animation_tools.polish_curves(ARMATURE, clip.ACTION)
    delays = getattr(clip, "OVERLAP", None) or {bone: overlap for bone in OVERLAP_BONES}
    curves = animation_tools._action_fcurves(bpy.data.actions[clip.ACTION])
    looping = getattr(clip, "LOOP", None) is not None
    for curve in curves:
        for point in curve.keyframe_points:
            point.handle_left_type = point.handle_right_type = "AUTO"  # smooth through the keys, no holds
        if looping and not any(m.type == "CYCLES" for m in curve.modifiers):
            curve.modifiers.new("CYCLES")
        bone = curve.data_path.split('"')[1] if '"' in curve.data_path else None
        if delays.get(bone) and "rotation" in curve.data_path:
            _delay(curve, delays[bone], clip.LOOP if looping else None)
        curve.update()
    start, end = clip.LOOP if looping else (None, None)  # a one-shot has no seam to check
    # Root heights (clip.HEIGHT) are keyed on every listed frame, and planted feet fitted, whenever a clip has either.
    missed = ik.solve(clip) if getattr(clip, "STANCE", None) or getattr(clip, "HEIGHT", None) else 0.0
    _continuous_quaternions(bpy.data.actions[clip.ACTION])  # ik keys are fresh quaternions: line them up too
    audit = animation_tools.audit_action(
        ARMATURE,
        clip.ACTION,
        loop_start=start,
        loop_end=end,
        loop_required=looping,
        contacts_required=False,  # in-place locomotion: the stance foot travels back with the ground by design
        audit_stage="FINAL",
    )
    audit["ankle_miss_studs"] = missed
    return audit


def strip(frames, out_path, side=True, size=320, ground_raise=0.0):
    """Renders `frames` from one fixed orthographic camera (side or three-quarter front) and saves them side by side,
    so height changes between frames stay readable. Review-only objects live in the export-excluded Review collection.
    `ground_raise` lifts the review floor for clips the game plays with the body lowered (the slide)."""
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
    if ground is not None and len(ground.data.vertices) != 8:
        bpy.data.objects.remove(ground)
        ground = None
    if ground is None:
        # A slab whose top face is the ground line, so it still reads as a floor from a level side camera.
        bpy.ops.mesh.primitive_cube_add(size=1)
        ground = bpy.context.active_object
        ground.name = "Review_Ground"
        for c in ground.users_collection:
            c.objects.unlink(ground)
        coll.objects.link(ground)
        ground.scale = (24, 24, 0.12)
        mat = bpy.data.materials.get("Review_GroundMat") or bpy.data.materials.new("Review_GroundMat")
        mat.use_nodes = True
        next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (
            0.16, 0.17, 0.2, 1)
        ground.data.materials.append(mat)
    ground.location.z = GROUND_Z - 0.06 + ground_raise
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 6.4
    target = Vector((0, 0, 4.0))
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
