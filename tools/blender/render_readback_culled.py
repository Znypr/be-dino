"""BD-1390: render a read-back Roblox mesh (from tools/blender/fetch_roblox_mesh.py) the way Roblox draws it: single-sided, back faces
see-through, no ground, so an open surface or a wrongly facing face shows. Also counts the faces lying on the mesh bottom by facing.

    blender -b -P tools/blender/render_readback_culled.py -- <folder with mesh_0.gltf + texture_0.png> <out.png prefix>
Writes <prefix>_above.png (from above-side) and <prefix>_side.png (low side view); prints READBACK {...}.
"""
import json
import math
import os
import sys

import bpy
from mathutils import Vector

src, prefix = sys.argv[sys.argv.index("--") + 1:][:2]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(src, "mesh_0.gltf"))
ob = [o for o in bpy.data.objects if o.type == "MESH"][0]
mat = bpy.data.materials.new("m")
nt = mat.node_tree
bsdf, out = nt.nodes["Principled BSDF"], nt.nodes["Material Output"]
tex = nt.nodes.new("ShaderNodeTexImage")
tex.image = bpy.data.images.load(os.path.join(src, "texture_0.png"))
nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
geo, tr, mix = nt.nodes.new("ShaderNodeNewGeometry"), nt.nodes.new("ShaderNodeBsdfTransparent"), nt.nodes.new("ShaderNodeMixShader")
nt.links.new(geo.outputs["Backfacing"], mix.inputs[0])
nt.links.new(bsdf.outputs[0], mix.inputs[1])
nt.links.new(tr.outputs[0], mix.inputs[2])
nt.links.new(mix.outputs[0], out.inputs["Surface"])
ob.data.materials.clear()
ob.data.materials.append(mat)

me = ob.data
mw = ob.matrix_world
zs = [(mw @ v.co).z for v in me.vertices]
zmin, zmax = min(zs), max(zs)
down = up = 0
for p in me.polygons:
    if all((mw @ me.vertices[i].co).z < zmin + 0.05 for i in p.vertices):
        nz = (mw.to_3x3() @ p.normal).z
        down += nz < -0.9
        up += nz > 0.9
me.calc_loop_triangles()
print("READBACK", json.dumps({"tris": len(me.loop_triangles), "height": round(zmax - zmin, 3),
                              "bottom_faces_facing_down": down, "bottom_faces_facing_up": up}))

sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = 24
sc.render.resolution_x = sc.render.resolution_y = 560
sc.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("w")
w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.5, 0.5, 0.52, 1)
w.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0
sc.world = w
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3.0
sun.rotation_euler = (math.radians(48), math.radians(6), math.radians(-35))
sc.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.angle = math.radians(35)
sc.collection.objects.link(cam)
sc.camera = cam
h = zmax - zmin
for view, el, tz, dist in (("above", 35, zmin + h * 0.4, 2.4), ("side", 4, zmin + 1.5, 1.4)):
    t = Vector((0, 0, tz))
    d = Vector((math.cos(math.radians(el)) * math.cos(math.radians(-60)), math.cos(math.radians(el)) * math.sin(math.radians(-60)),
                math.sin(math.radians(el))))
    cam.location = t + d * h * dist
    cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = "%s_%s.png" % (prefix, view)
    bpy.ops.render.render(write_still=True)
