"""Dino models redo: static preview renders of a parts .blend (built by build_dino_parts.py) for the Stage 2 proposal sheets.

Writes <out prefix>-front.png (3/4 front), -side.png and -head.png (straight from the front) at 891 x 436 with the dino centred in the region
tools/blender/proposal_sheet.py crops, so the renders drop straight into a sheet next to Studio captures.
Workbench engine (CPU, seconds), textures shown, soft studio light, grey-green ground colour. The input .blend is not changed.

    blender --background --factory-startup --python tools/blender/render_parts_views.py -- <in.blend> <out prefix>
"""
import math
import os
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SRC = os.path.abspath(argv[0])
PREFIX = os.path.abspath(argv[1])

bpy.ops.wm.open_mainfile(filepath=SRC)
scene = bpy.context.scene
meshes = [o for o in scene.objects if o.type == "MESH"]
lo = Vector((1e9, 1e9, 1e9))
hi = Vector((-1e9, -1e9, -1e9))
for o in meshes:
    for c in o.bound_box:
        w = o.matrix_world @ Vector(c)
        lo = Vector(map(min, lo, w))
        hi = Vector(map(max, hi, w))
centre = (lo + hi) / 2
size = hi - lo
span = max(size.x, size.y, size.z)

scene.render.engine = "BLENDER_WORKBENCH"
shading = scene.display.shading
shading.light = "STUDIO"
shading.color_type = "TEXTURE"
shading.show_specular_highlight = False
scene.render.resolution_x = 891
scene.render.resolution_y = 436
scene.render.film_transparent = False
world = scene.world or bpy.data.worlds.new("World")
scene.world = world
world.color = (0.36, 0.45, 0.33)

cam_data = bpy.data.cameras.new("PreviewCam")
cam_data.type = "ORTHO"
# the sheet crop keeps the middle 400 x 250 px: make the dino's longest side about 60% of the crop width, so the height fits too
cam_data.ortho_scale = span * 891 / 400 / 0.6
cam = bpy.data.objects.new("PreviewCam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam

# the parts face +Y in Blender (Roblox -Z): 3/4 front from +X +Y, side from -X
views = {
    "front": Vector((0.55, 1.0, 0.45)),
    "side": Vector((-1.0, 0.0, 0.12)),
    "head": Vector((0.0, 1.0, 0.12)),  # straight from the front: shows how thick crests, sails and plates are
}
for name, d in views.items():
    d = d.normalized()
    cam.location = centre + d * span * 4
    cam.rotation_euler = (centre - cam.location).to_track_quat("-Z", "Y").to_euler()
    out = "%s-%s.png" % (PREFIX, name)
    scene.render.filepath = out
    bpy.ops.render.render(write_still=True)
    print("RENDER wrote", out)
