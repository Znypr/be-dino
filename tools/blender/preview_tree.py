"""Render one tree for a review sheet: a built .blend (its own preview materials) or a fetched kit mesh folder (mesh_0.gltf + texture_0.png).

    blender -b --factory-startup -P tools/blender/preview_tree.py -- --in <file.blend | folder> --out <png> [--height 17] [--samples 48]

Same light, sky, ground and camera every time (camera at about player-camera height, 3/4 view), so candidates compare fairly.
Not the Roblox renderer: a look check of shape and colour.
"""
import math
import os
import sys

import bpy
from mathutils import Vector


def args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = {"height": "17", "samples": "48"}
    for i in range(0, len(argv) - 1, 2):
        out[argv[i].lstrip("-")] = argv[i + 1]
    return out


def load(path, height):
    if path.endswith(".blend"):
        bpy.ops.wm.open_mainfile(filepath=path)
        return [o for o in bpy.data.objects if o.type == "MESH"]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(path, "mesh_0.gltf"))
    obs = [o for o in bpy.data.objects if o.type == "MESH"]
    m = bpy.data.materials.new("tex")
    m.use_nodes = True
    img = m.node_tree.nodes.new("ShaderNodeTexImage")
    img.image = bpy.data.images.load(os.path.join(path, "texture_0.png"))
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = .85
    m.node_tree.links.new(img.outputs["Color"], bsdf.inputs["Base Color"])
    for o in obs:
        o.data.materials.clear()
        o.data.materials.append(m)
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ Vector(c) for o in obs for c in o.bound_box]
    zmin, zmax = min(p.z for p in pts), max(p.z for p in pts)
    s = height / (zmax - zmin)
    for o in obs:
        o.scale = [v * s for v in o.scale]
        o.location.z -= zmin * s
    return obs


def main():
    a = args()
    h = float(a["height"])
    obs = load(a["in"], h)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = int(a["samples"])
    sc.render.resolution_x, sc.render.resolution_y = 900, 900
    for o in list(bpy.data.objects):
        if o.type in ("LIGHT", "CAMERA"):
            bpy.data.objects.remove(o, do_unlink=True)
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (.62, .74, .9, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = .9
    sc.world = world
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.2
    so = bpy.data.objects.new("sun", sun)
    so.rotation_euler = (math.radians(50), 0, math.radians(35))
    sc.collection.objects.link(so)
    bpy.ops.mesh.primitive_plane_add(size=300)
    g = bpy.context.object
    gm = bpy.data.materials.new("ground")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (.16, .2, .08, 1)
    g.data.materials.append(gm)
    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = 35
    cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam)
    d = h * 2.1
    cam.location = (d * .6, -d * .8, h * .42)
    target = Vector((0, 0, h * .5))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam
    sc.render.filepath = a["out"]
    bpy.ops.render.render(write_still=True)
    print("RENDERED", a["out"])


main()
