"""Renders the art kit in the game palette (kit.py's props, the colours VisualStyle gives each part) to preview.png, so a
change to the kit can be judged before it is uploaded. Run: python3 preview.py <out_dir> (bpy module) or blender -b -P.
"""

import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402

OUT = kit.OUT

PALETTE = {
    "GiftCyan": (0.37, 0.88, 1.0),
    "Amber": (1.0, 0.70, 0.25),
    "Gold": (1.0, 0.82, 0.40),
    "Stone": (0.24, 0.22, 0.38),
    "StoneLight": (0.42, 0.40, 0.62),
    "Violet": (0.36, 0.25, 0.82),
    "Ink": (0.10, 0.08, 0.19),
    "Rock": (0.20, 0.18, 0.32),
}
# part -> (colour, emission strength); matches what PropBuilder applies in game.
LOOK = {
    ("Gift", "Body"): ("GiftCyan", 0.0),
    ("Gift", "Ribbon"): ("Amber", 0.0),
    ("Gift", "Bow"): ("Amber", 0.6),
    ("GoldenGift", "Body"): ("Gold", 0.4),
    ("GoldenGift", "Bands"): ("Amber", 0.0),
    ("GoldenGift", "Gem"): ("Gold", 3.0),
    ("Beacon", "Base"): ("Stone", 0.0),
    ("Beacon", "Pillar"): ("StoneLight", 0.0),
    ("Beacon", "Collar"): ("Gold", 0.2),
    ("Beacon", "Cage"): ("Gold", 0.0),
    ("Beacon", "Core"): ("Amber", 4.0),
    ("HubCrest", "Ring"): ("Violet", 2.0),
}


def material(name, color, emit):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Roughness"].default_value = 0.55
    if emit > 0:
        bsdf.inputs["Emission Color"].default_value = (*color, 1)
        bsdf.inputs["Emission Strength"].default_value = emit
    return mat


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    x = 0.0
    layout = [("Gift", 1.6), ("GoldenGift", 1.6), ("Beacon", 0.55), ("Debris", 1.0)]
    for name, scale in layout:
        for part, bm in kit.PROPS[name]().items():
            obj = kit.mesh_object(part, bm)
            colour, emit = LOOK.get((name, part), ("Rock", 0.0))
            obj.data.materials.append(material(f"{name}_{part}", PALETTE[colour], emit))
            obj.scale = (scale, scale, scale)
            if name == "Debris":
                index = int(part[-1])
                obj.location = (x + (index - 2) * 2.6, 0, 1.2 + index * 0.3)
            else:
                obj.location = (x, 0, 0.0 if name == "Beacon" else 2.0)
        x += 6.5
    crest = kit.mesh_object("Ring", kit.hub_crest()["Ring"])
    crest.data.materials.append(material("Crest", PALETTE["Violet"], 2.0))
    crest.scale = (0.5, 0.5, 0.5)
    crest.location = (6.5 * 1.5, -6, 0.05)
    # floor: the hub top
    bpy.ops.mesh.primitive_plane_add(size=60, location=(9, -2, -0.05))
    bpy.context.active_object.data.materials.append(material("Floor", PALETTE["Ink"], 0.0))

    world = bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.03, 0.03, 0.09, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0

    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 2.5
    sun.data.color = (0.75, 0.72, 1.0)
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(35))
    scene.collection.objects.link(sun)

    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    scene.collection.objects.link(cam)
    cam.location = (9.5, -26, 11)
    direction = Vector((9.5, 0, 3.5)) - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 40
    scene.camera = cam

    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = 1280, 640
    scene.render.filepath = os.path.join(OUT, "preview.png")
    scene.view_settings.view_transform = "Standard"
    bpy.ops.render.render(write_still=True)
    print("preview at", scene.render.filepath)


main()
