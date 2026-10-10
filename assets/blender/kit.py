"""Nullscape Incremental art kit v1 ("stylized void", docs/REWORK.md "Art kit").

Builds every prop as separate low-poly, bevelled mesh objects (one object per colour, so the game colours each MeshPart
from VisualStyle), exports one FBX per prop and writes manifest.json with each part's size and offset in studs
(1 Blender unit = 1 stud). Run headless:

    blender -b -P assets/blender/kit.py -- <out_dir>        (or: python3 kit.py <out_dir> with the bpy module)

Brief: chunky shapes that read at gameplay distance, flat colours, hard bevels catching the bloom, one focal point per
prop (the bow, the crystal), nothing copied from any other game.
"""

import json
import math
import os
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

OUT = os.path.abspath(sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else (sys.argv[1] if len(sys.argv) > 1 else "out"))
os.makedirs(OUT, exist_ok=True)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mesh_object(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    for poly in me.polygons:
        poly.use_smooth = False
    return obj


def box(name, size, center=(0, 0, 0), bevel=0.12, segments=1, rot_z=0.0):
    """A bevelled box; size and center in studs (x, y = ground plane, z = up)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=segments, affect="EDGES", profile=0.5)
    if rot_z:
        bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(rot_z, 3, "Z"), verts=bm.verts)
    bmesh.ops.translate(bm, vec=Vector(center), verts=bm.verts)
    return bm


def prism(radius, height, sides, center=(0, 0, 0), taper=1.0, bevel=0.0, rot=0.0):
    """A low-poly n-sided prism (cylinder with `sides` faces); `taper` scales the top ring."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=sides, radius1=radius, radius2=radius * taper, depth=height)
    if rot:
        bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(rot, 3, "Z"), verts=bm.verts)
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect="EDGES", profile=0.5)
    bmesh.ops.translate(bm, vec=Vector(center), verts=bm.verts)
    return bm


def merge(*bms):
    out = bmesh.new()
    for bm in bms:
        me = bpy.data.meshes.new("tmp")
        bm.to_mesh(me)
        out.from_mesh(me)
        bpy.data.meshes.remove(me)
        bm.free()
    return out


def octahedron(radius, height, center=(0, 0, 0)):
    bm = bmesh.new()
    top = bm.verts.new((0, 0, height / 2))
    bottom = bm.verts.new((0, 0, -height / 2))
    ring = [bm.verts.new((radius * math.cos(a), radius * math.sin(a), 0)) for a in (0, math.pi / 2, math.pi, math.pi * 1.5)]
    for i in range(4):
        a, b = ring[i], ring[(i + 1) % 4]
        bm.faces.new((a, b, top))
        bm.faces.new((b, a, bottom))
    bmesh.ops.translate(bm, vec=Vector(center), verts=bm.verts)
    return bm


def torus(major, minor, major_segments=8, minor_segments=4):
    """A low-poly ring lying in the XZ plane (a bow loop), centred on the origin."""
    bm = bmesh.new()
    rings = []
    for i in range(major_segments):
        a = i / major_segments * math.pi * 2
        centre = Vector((major * math.cos(a), 0, major * math.sin(a)))
        out = Vector((math.cos(a), 0, math.sin(a)))
        ring = []
        for j in range(minor_segments):
            b = j / minor_segments * math.pi * 2 + math.pi / 4
            ring.append(bm.verts.new(centre + out * (minor * math.cos(b)) + Vector((0, minor * math.sin(b), 0))))
        rings.append(ring)
    for i in range(major_segments):
        r1, r2 = rings[i], rings[(i + 1) % major_segments]
        for j in range(minor_segments):
            k = (j + 1) % minor_segments
            bm.faces.new((r1[j], r2[j], r2[k], r1[k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def rock(radius, seed):
    import random

    rng = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=radius)
    for v in bm.verts:
        v.co *= 0.75 + rng.random() * 0.5
        v.co.z *= 0.7
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


# ===== Props =====
# Each prop function returns {part name: bmesh}; the part names are what the game looks up (AssetIds.luau).


def gift(size=2.2):
    s = size
    band = s * 0.2
    lift = 0.06  # bands stand proud of the body
    parts = {
        "Body": box("Body", (s, s, s), bevel=s * 0.09, segments=2),
        "Ribbon": merge(
            box("RibbonX", (s + lift * 2, band, s + lift * 2), bevel=0.04),
            box("RibbonY", (band, s + lift * 2, s + lift * 2), bevel=0.04),
        ),
    }
    # The bow: two chunky ring loops tilted up and out, and a knot - the focal point.
    top = s / 2 + lift
    loops = []
    for side in (-1, 1):
        bm = torus(s * 0.24, s * 0.085)
        bmesh.ops.scale(bm, vec=Vector((1.0, 1.0, 0.8)), verts=bm.verts)
        bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(side * math.radians(-35), 3, "Y"), verts=bm.verts)
        bmesh.ops.translate(bm, vec=Vector((side * s * 0.25, 0, top + s * 0.16)), verts=bm.verts)
        bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(45), 3, "Z"), verts=bm.verts)
        loops.append(bm)
    loops.append(box("Knot", (s * 0.24, s * 0.24, s * 0.2), center=(0, 0, top + s * 0.08), bevel=0.05, rot_z=math.radians(45)))
    parts["Bow"] = merge(*loops)
    return parts


def golden_gift(size=2.6):
    s = size
    band = s * 0.16
    lift = 0.07
    parts = {
        "Body": box("Body", (s, s, s), bevel=s * 0.12, segments=2),
        "Bands": merge(
            box("BandX", (s + lift * 2, band, s + lift * 2), bevel=0.05),
            box("BandY", (band, s + lift * 2, s + lift * 2), bevel=0.05),
            box("Rim", (s + lift * 2, s + lift * 2, band * 0.8), center=(0, 0, s * 0.18), bevel=0.05),
        ),
        "Gem": octahedron(s * 0.32, s * 0.62, center=(0, 0, s / 2 + s * 0.48)),
    }
    return parts


def beacon():
    """Stepped hex plinth, tapering hex pillar, gold collar, a six-post lantern cage and a floating crystal core."""
    parts = {
        "Base": merge(
            prism(2.6, 1.0, 6, center=(0, 0, 0.5), bevel=0.12),
            prism(2.1, 0.8, 6, center=(0, 0, 1.4), bevel=0.1),
        ),
        "Pillar": prism(1.4, 9.0, 6, center=(0, 0, 6.3), taper=0.62, bevel=0.08),
        "Collar": merge(
            prism(1.35, 0.6, 6, center=(0, 0, 11.1), bevel=0.08),
            prism(1.7, 0.35, 6, center=(0, 0, 11.6), bevel=0.06),
            prism(1.7, 0.35, 6, center=(0, 0, 14.9), bevel=0.06),
            prism(0.7, 0.9, 6, center=(0, 0, 15.5), taper=0.3),
        ),
    }
    posts = []
    for i in range(6):
        a = i / 6 * math.pi * 2 + math.pi / 6
        posts.append(box("Post", (0.28, 0.28, 3.0), center=(1.45 * math.cos(a), 1.45 * math.sin(a), 13.25), bevel=0.05, rot_z=a))
    parts["Cage"] = merge(*posts)
    parts["Core"] = octahedron(0.85, 2.2, center=(0, 0, 13.25))
    return parts


def hub_crest():
    """A flat ring of eight rune notches set into the hub top, around the beacon."""
    segs = []
    for i in range(8):
        a = i / 8 * math.pi * 2
        segs.append(box("Seg", (3.2, 0.9, 0.2), center=(7.5 * math.cos(a), 7.5 * math.sin(a), 0), bevel=0.08, rot_z=a + math.pi / 2))
        b = a + math.pi / 8
        segs.append(box("Dot", (0.7, 0.7, 0.2), center=(7.5 * math.cos(b), 7.5 * math.sin(b), 0), bevel=0.08, rot_z=b + math.pi / 4))
    return {"Ring": merge(*segs)}


def debris():
    return {f"Rock{i}": rock(1.0, seed=i * 17 + 3) for i in (1, 2, 3)}


def extrude_profile(profile, length=1.0):
    """A prism along X (length 1, centred) from a (y, z) profile in Blender's (Y = across, Z = up) plane."""
    bm = bmesh.new()
    left = [bm.verts.new((-length / 2, y, z)) for y, z in profile]
    right = [bm.verts.new((length / 2, y, z)) for y, z in profile]
    n = len(profile)
    bm.faces.new(list(reversed(left)))
    bm.faces.new(right)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((left[i], left[j], right[j], right[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def jagged_cone(seed, rings=((1.0, 0.0), (0.82, -0.28), (0.55, -0.6), (0.28, -0.85)), sides=8, tip=-1.0):
    """A rocky inverted cone: a square-ish 1 x 1 top at z = 0 narrowing to a point at `tip`, each ring jittered."""
    import random

    rng = random.Random(seed)
    bm = bmesh.new()
    loops = []
    for k, (scale, z) in enumerate(rings):
        loop = []
        for i in range(sides):
            a = i / sides * math.pi * 2 + math.pi / sides
            # the top ring hugs the 1 x 1 square so it sits flush under a tile; lower rings get rougher
            r = scale * (0.5 / max(abs(math.cos(a)), abs(math.sin(a))) if k == 0 else 0.5 * (0.8 + rng.random() * 0.35))
            r = min(r, 0.5 * math.sqrt(2)) if k == 0 else r
            x, y = r * math.cos(a), r * math.sin(a)
            if k == 0:
                x, y = max(-0.5, min(0.5, x)), max(-0.5, min(0.5, y))
            loop.append(bm.verts.new((x, y, z + (0 if k == 0 else (rng.random() - 0.5) * 0.08))))
        loops.append(loop)
    bm.faces.new(loops[0])
    for a_loop, b_loop in zip(loops, loops[1:]):
        for i in range(sides):
            j = (i + 1) % sides
            bm.faces.new((a_loop[i], b_loop[i], b_loop[j], a_loop[j]))
    point = bm.verts.new((rng.random() * 0.1 - 0.05, rng.random() * 0.1 - 0.05, tip))
    for i in range(sides):
        j = (i + 1) % sides
        bm.faces.new((loops[-1][i], point, loops[-1][j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def tile_kit():
    """Stretchable tile parts. TrimRail keeps its bevelled profile when stretched along X; Underside and PillarRock are
    rough rock, so non-uniform stretching just reads as a different rock."""
    # Trim profile (across, up): 1 stud wide, from the tile bottom (-3) to a lip 0.35 above the walkway (0).
    profile = [(0.0, -3.0), (1.0, -3.0), (1.0, 0.0), (0.7, 0.35), (0.15, 0.35), (0.0, 0.2)]
    parts = {
        "TrimRail": extrude_profile(profile),
        "CornerCap": box("CornerCap", (1.4, 1.4, 3.8), center=(0, 0, -1.1), bevel=0.18, segments=1),
        "CornerGem": octahedron(0.32, 0.7, center=(0, 0, 1.15)),
        "Underside": jagged_cone(seed=5),
    }
    pillar = jagged_cone(seed=11, rings=((0.62, 0.0), (0.5, -0.3), (0.42, -0.62), (0.3, -0.9)), sides=6, tip=-1.0)
    parts["PillarRock"] = pillar
    return parts


PROPS = {"Gift": gift, "GoldenGift": golden_gift, "Beacon": beacon, "HubCrest": hub_crest, "Debris": debris, "TileKit": tile_kit}


def build(name, fn, manifest):
    reset()
    objects = []
    for part, bm in fn().items():
        obj = mesh_object(part, bm)
        objects.append(obj)
    # Origin at each part's bounds centre so a MeshPart's position is its centre; record size and offset in Roblox axes
    # (Blender Z up -> Roblox Y up, Blender Y -> Roblox -Z).
    entry = {}
    for obj in objects:
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.origin_set(type="ORIGIN_GEOMETRY", center="BOUNDS")
        obj.select_set(False)
        d, c = obj.dimensions, obj.location
        entry[obj.name] = {"Size": [round(d.x, 4), round(d.z, 4), round(d.y, 4)], "Offset": [round(c.x, 4), round(c.z, 4), round(-c.y, 4)]}
    manifest[name] = entry
    for obj in objects:
        obj.select_set(True)
    bpy.ops.export_scene.fbx(
        filepath=os.path.join(OUT, name + ".fbx"),
        use_selection=True,
        apply_unit_scale=True,
        axis_forward="-Z",
        axis_up="Y",
        bake_space_transform=True,
        mesh_smooth_type="FACE",
    )
    return objects


if __name__ == "__main__":
    manifest = {}
    for name, fn in PROPS.items():
        build(name, fn, manifest)
    with open(os.path.join(OUT, "manifest.json"), "w") as f:
        json.dump(manifest, f, indent=1)
    print("kit written to", OUT)
