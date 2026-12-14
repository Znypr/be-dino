"""Close-up render of one spot of a parts model (joint checks), Workbench textured like render_parts_views.py.

    blender --background --factory-startup --python tools/blender/zoom_render.py -- in.blend out.png X Y Z size [dx dy dz]

X Y Z      the point to look at (Blender axes, parts face +Y); or an object name in X to aim at that object's origin (Y Z then ignored)
size       width of the view in metres (ortho)
dx dy dz   direction FROM the point TO the camera (default 1 1 0.6 = front-right, a bit above)
"""
import os
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SRC, OUT = os.path.abspath(argv[0]), os.path.abspath(argv[1])
bpy.ops.wm.open_mainfile(filepath=SRC)
if argv[2] in bpy.data.objects:
    target = bpy.data.objects[argv[2]].matrix_world.translation.copy()
else:
    target = Vector((float(argv[2]), float(argv[3]), float(argv[4])))
size = float(argv[5])
d = Vector(tuple(float(a) for a in argv[6:9])) if len(argv) >= 9 else Vector((1, 1, 0.6))

scene = bpy.context.scene
for ob in list(scene.objects):
    if ob.type in {"CAMERA", "LIGHT"}:
        bpy.data.objects.remove(ob, do_unlink=True)
cam_data = bpy.data.cameras.new("zoom")
cam_data.type = "ORTHO"
cam_data.ortho_scale = size
cam = bpy.data.objects.new("zoom", cam_data)
scene.collection.objects.link(cam)
cam.location = target + d.normalized() * (size * 4)
cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
cam_data.clip_end = size * 20
scene.camera = cam
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "STUDIO"
scene.display.shading.color_type = "TEXTURE"
scene.display.shading.background_type = "VIEWPORT" if hasattr(scene.display.shading, "background_type") else scene.display.shading.background_type
scene.render.resolution_x, scene.render.resolution_y = 760, 560
scene.render.filepath = OUT
bpy.ops.render.render(write_still=True)
print("ZOOM wrote", OUT, "at", tuple(round(c, 2) for c in target))
