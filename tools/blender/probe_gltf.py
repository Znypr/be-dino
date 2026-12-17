"""Print what a glTF holds (objects, triangles, size, materials, images). Headless:
    blender -b --factory-startup -P tools/blender/probe_gltf.py -- <file.gltf>
"""
import sys

import bpy

path = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=path)
for ob in bpy.context.scene.objects:
    if ob.type != "MESH":
        print("OBJ", ob.name, ob.type, "parent", ob.parent.name if ob.parent else "-")
        continue
    me = ob.data
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    mats = [m.name for m in me.materials if m]
    print("MESH", ob.name, "tris", tris, "dims", tuple(round(v, 2) for v in ob.dimensions), "loc", tuple(round(v, 2) for v in ob.matrix_world.translation), "mats", mats, "parent", ob.parent.name if ob.parent else "-")
for m in bpy.data.materials:
    imgs = [n.image.name for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image] if m.use_nodes else []
    print("MAT", m.name, "blend", getattr(m, "blend_method", "?"), imgs)
for im in bpy.data.images:
    print("IMG", im.name, im.size[:], "channels", im.channels, "alpha", im.alpha_mode)
