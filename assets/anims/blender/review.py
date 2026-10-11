"""Review helpers for the Blender animation pipeline: key a whole clip as blocking, then render side/front views of
chosen frames through the skill's animation_tools (runs inside Blender)."""

import animation_tools
import poses

ARMATURE = "__AnimRig_Armature"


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
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 6.2
    cam.location = Vector((9, 0, 4.0)) if side else Vector((6.5, 7.5, 5.0))
    direction = Vector((0, 0, 4.0)) - cam.location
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
