"""Quick Workbench preview of a veg-hq .blend (geometry check, each object its own colour, textures if present).
    blender -b <file.blend> -P tools/blender/preview_veg_hq.py -- <out.png>
"""
import math
import sys

import bpy
from mathutils import Vector

rest = sys.argv[sys.argv.index("--") + 1:]
out = rest[0]
for name in rest[1:]:  # objects to hide
    bpy.data.objects[name].hide_render = True
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.shading.light = "STUDIO"
sc.display.shading.color_type = "OBJECT"
sc.render.resolution_x, sc.render.resolution_y = 900, 700
cols = [(.3, .7, .3, 1), (.6, .4, .2, 1), (.3, .5, .9, 1)]
obs = [o for o in sc.objects if o.type == "MESH"]
lo = Vector((1e9,) * 3)
hi = Vector((-1e9,) * 3)
for i, o in enumerate(obs):
    o.color = cols[i % 3]
    for c in o.bound_box:
        w = o.matrix_world @ Vector(c)
        lo = Vector(map(min, lo, w))
        hi = Vector(map(max, hi, w))
centre = (lo + hi) / 2
size = max(hi - lo)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
cam.location = centre + Vector((0, -size * 2.2, size * .25))
cam.rotation_euler = (math.radians(84), 0, 0)
sc.camera = cam
sc.render.filepath = out
bpy.ops.render.render(write_still=True)
print("preview", out, [(o.name, len(o.data.polygons)) for o in obs])
