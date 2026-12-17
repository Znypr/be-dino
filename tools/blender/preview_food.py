"""Render the 8 fixed V3 foods in a row with a chosen texture folder (look check for a review sheet, not the Roblox renderer).

    blender -b --factory-startup -P tools/blender/preview_food.py -- --tex <folder with <key>.png> --out <png>

Reads build/food-v3-fix/out/<key>.blend (tools/blender/fix_food_v3.py), swaps the texture for <tex>/<key>.png, same light and camera.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "build", "food-v3-fix", "out")
KEYS = ["berry_a", "berry_b", "fruit_a", "fruit_b", "egg_a", "egg_b", "amber_a", "amber_b"]


def args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    return {argv[i].lstrip("-"): argv[i + 1] for i in range(0, len(argv) - 1, 2)}


def main():
    a = args()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    x = 0.0
    for key in KEYS:
        with bpy.data.libraries.load(os.path.join(OUT, key + ".blend")) as (src, dst):
            dst.objects = [n for n in src.objects]
        ob = next(o for o in dst.objects if o and o.type == "MESH")
        sc.collection.objects.link(ob)
        img = next(n for n in ob.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE")
        img.image = bpy.data.images.load(os.path.join(a["tex"], key + ".png"), check_existing=False)
        bsdf = ob.data.materials[0].node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Roughness"].default_value = .6
        if key.startswith("egg"):
            # the fixed egg meshes come out on their side (the game turns them with rotX -90, fix_food_v3 notes)
            ob.rotation_mode = "XYZ"
            ob.rotation_euler.x += math.radians(float(a.get("egg_rot", "90")))
        bpy.context.view_layer.update()
        pts = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
        size = max(max(p[i] for p in pts) - min(p[i] for p in pts) for i in range(3))
        s = 1.0 / size
        ob.scale = [v * s for v in ob.scale]
        bpy.context.view_layer.update()
        pts = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
        cx, cy, zmin = sum(p.x for p in pts) / 8, sum(p.y for p in pts) / 8, min(p.z for p in pts)
        ob.location += Vector((x - cx, -cy, -zmin))
        x += 1.25
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 48
    sc.render.resolution_x, sc.render.resolution_y = 1400, 420
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (.62, .74, .9, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = .8
    sc.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(50), 0, math.radians(35))
    sc.collection.objects.link(sun)
    bpy.ops.mesh.primitive_plane_add(size=60)
    g = bpy.context.object
    gm = bpy.data.materials.new("ground")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (.16, .2, .08, 1)
    g.data.materials.append(gm)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = x + .2
    mid = (x - 1.25) / 2
    cam.location = (mid, -6, 3.2)
    cam.rotation_euler = (Vector((mid, 0, .45)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.render.filepath = a["out"]
    bpy.ops.render.render(write_still=True)
    print("RENDERED", a["out"])


main()
