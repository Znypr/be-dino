"""BD-1390: import the originals fetched by tools/blender/fetch_roblox_mesh.py (Draco glTF wrapper), print stats, render previews.

    blender -b -P tools/blender/probe_original_meshes.py -- build/style-rework/orig
Per asset folder: imports mesh_0.gltf, prints triangles, bounds and each loose part (tris, bounds, mean texture colour),
and renders orig_a.png / orig_b.png (Cycles CPU, 16 samples) with the original texture on it.
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

root = sys.argv[sys.argv.index("--") + 1]


def aim(cam, target, az, el, dist):
    d = Vector((math.cos(math.radians(el)) * math.cos(math.radians(az)),
                math.cos(math.radians(el)) * math.sin(math.radians(az)), math.sin(math.radians(el))))
    cam.location = Vector(target) + d * dist
    cam.rotation_euler = (Vector(target) - cam.location).to_track_quat("-Z", "Y").to_euler()


for aid in sorted(os.listdir(root)):
    d = os.path.join(root, aid)
    g = os.path.join(d, "mesh_0.gltf")
    if not os.path.exists(g):
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=g)
    ob = [o for o in bpy.data.objects if o.type == "MESH"][0]
    img = bpy.data.images.load(os.path.join(d, "texture_0.png"))
    px = list(img.pixels)
    W, H = img.size
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    uvl = bm.loops.layers.uv.active
    seen = set()
    parts = []
    for f in bm.faces:
        if f.index in seen:
            continue
        stack = [f]
        seen.add(f.index)
        isl = []
        while stack:
            cur = stack.pop()
            isl.append(cur)
            for e in cur.edges:
                for nf in e.link_faces:
                    if nf.index not in seen:
                        seen.add(nf.index)
                        stack.append(nf)
        co = [v.co for fa in isl for v in fa.verts]
        col = [0, 0, 0]
        for fa in isl:
            u, v = fa.loops[0][uvl].uv
            x = min(W - 1, max(0, int(u * W)))
            y = min(H - 1, max(0, int(v * H)))
            i = (y * W + x) * 4
            for k in range(3):
                col[k] += px[i + k]
        parts.append({"tris": sum(len(fa.verts) - 2 for fa in isl),
                      "min": [round(min(c[k] for c in co), 2) for k in range(3)],
                      "max": [round(max(c[k] for c in co), 2) for k in range(3)],
                      "rgb": [round(c / len(isl), 2) for c in col]})
    parts.sort(key=lambda p: -p["tris"])
    allco = [v.co for v in ob.data.vertices]
    print("TOTAL", aid, sum(p["tris"] for p in parts),
          [round(max(c[k] for c in allco) - min(c[k] for c in allco), 3) for k in range(3)])
    print("PROBE", aid, json.dumps(parts[:40]))
    mat = bpy.data.materials.new("orig")
    t = mat.node_tree.nodes.new("ShaderNodeTexImage")
    t.image = img
    mat.node_tree.links.new(t.outputs["Color"], mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 16
    sc.render.resolution_x = sc.render.resolution_y = 480
    w = bpy.data.worlds.new("w")
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (.6, .6, .65, 1)
    sc.world = w
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3
    sun.rotation_euler = (math.radians(50), 0, math.radians(-30))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    co = [v.co for v in ob.data.vertices]
    size = max(max(c[k] for c in co) - min(c[k] for c in co) for k in range(3))
    for name, az, el in (("a", -60, 25), ("b", 120, 10)):
        aim(cam, (0, 0, 0), az, el, size * 2.3)
        sc.render.filepath = os.path.join(d, "orig_%s.png" % name)
        bpy.ops.render.render(write_still=True)
