"""Review helpers for the Blender animation pipeline: key a whole clip as blocking, then render side/front views of
chosen frames through the skill's animation_tools (runs inside Blender)."""

import animation_tools
import poses

ARMATURE = "__AnimRig_Armature"


def block(clip, review_dir=None, label=None):
    """Keys every pose in clip.KEYS with constant interpolation; renders each key if review_dir is given."""
    results = {}
    for frame, pose in sorted(clip.KEYS.items()):
        payload = {
            "armature": ARMATURE,
            "frame": frame,
            "interpolation": "CONSTANT",
            "action": clip.ACTION,
            "bones": poses.to_bones(pose),
        }
        if review_dir:
            payload.update(
                render_directory=review_dir,
                pose_label=f"{label or clip.ACTION}-f{frame:02d}",
                review_front_direction=[0, 1, 0],
            )
        r = animation_tools.apply_pose(payload)
        results[frame] = {"ok": r.get("ok"), "errors": r.get("errors"), "artifacts": r.get("artifacts")}
    return results
