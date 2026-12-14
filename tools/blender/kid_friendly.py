"""Make a staged dino friendlier for kids without remodelling it (owner 2026-12-14: "try making arche a bit more kids friendly").

    blender --background --factory-startup --python tools/blender/kid_friendly.py -- in.blend out.blend [head] [sat] [val] [warm] [fade] [drop]

head  size of the face, grown from the neck joint (the Head origin) outwards, e.g. 1.5; the neck itself keeps its size
fade  share of the head length over which the growth fades in from the joint (default 0.4)
drop  comma list of part names to delete (stray generator pieces), e.g. Beak
sat   colour saturation factor on every texture (1 = unchanged), e.g. 1.3 = livelier colours
val   brightness factor on every texture, e.g. 1.15 = lighter, less gloomy
warm  0..1 shift toward warm light (adds red/yellow, takes a little blue), e.g. 0.06

Parts face +Y (as render_parts_views.py expects). Textures are changed in place and packed into out.blend.
"""
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SRC, OUT = os.path.abspath(argv[0]), os.path.abspath(argv[1])
HEAD = float(argv[2]) if len(argv) > 2 else 1.0
SAT = float(argv[3]) if len(argv) > 3 else 1.0
VAL = float(argv[4]) if len(argv) > 4 else 1.0
WARM = float(argv[5]) if len(argv) > 5 else 0.0
FADE = float(argv[6]) if len(argv) > 6 else 0.4  # share of the head length over which the growth fades in from the neck joint
DROP = argv[7].split(",") if len(argv) > 7 and argv[7] else []  # part names to delete

bpy.ops.wm.open_mainfile(filepath=SRC)

for name in DROP:  # stray generator pieces (Archelon's "tail" = a lump on the forehead)
    ob = bpy.data.objects.get(name)
    if ob is not None:
        bpy.data.objects.remove(ob, do_unlink=True)
        print("KID dropped part", name)

head = bpy.data.objects.get("Head")
if head is not None and abs(HEAD - 1.0) > 1e-4:
    # Grow the FACE, not the neck (2026-12-14: a plain x1.5 about the back end made Archelon's neck a fat striped tube). The pivot is the
    # neck joint (the Head origin, build_dino_parts puts it on the seam); the scale fades in from 1 at the joint to HEAD at FADE of the
    # head's length in front of it, so the neck and the joint stay their size and the seam still fits the body.
    pivot = head.matrix_world.translation.copy()
    ys = [(head.matrix_world @ v.co).y for v in head.data.vertices]
    reach = max(1e-4, (max(ys) - pivot.y) * FADE)

    def grow(p):
        t = min(1.0, max(0.0, (p.y - pivot.y) / reach))
        s = 1.0 + (HEAD - 1.0) * (t * t * (3 - 2 * t))
        return pivot + (p - pivot) * s

    for ob in bpy.data.objects:  # the head and anything riding on it grow together
        if ob.type != "MESH" or not (ob is head or ob.name.split(".")[0] in ("Beak", "Crest", "Horns", "Jaw")):
            continue
        # parts carry only a location (build_dino_parts): world = location + co. The head keeps its origin (the joint); a riding piece
        # moves its origin with the face.
        old = ob.location.copy()
        new = old if ob is head else grow(old)
        for v in ob.data.vertices:
            v.co = grow(old + v.co) - new
        ob.location = new
        ob.data.update()
    print("KID head x%.2f from the neck joint %s, full size %.2f in front of it" % (HEAD, tuple(round(c, 3) for c in pivot), reach))

if SAT != 1.0 or VAL != 1.0 or WARM != 0.0:
    for img in bpy.data.images:
        if img.size[0] == 0 or img.source not in {"FILE", "GENERATED"} or not img.has_data:
            continue
        w, h = img.size
        px = np.empty(w * h * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        px = px.reshape(-1, 4)
        rgb = px[:, :3]
        grey = rgb.mean(axis=1, keepdims=True)
        rgb = grey + (rgb - grey) * SAT
        rgb = rgb * VAL
        rgb = rgb + np.array([WARM, WARM * 0.6, -WARM * 0.4], dtype=np.float32)
        px[:, :3] = np.clip(rgb, 0.0, 1.0)
        img.pixels.foreach_set(px.ravel())
        img.update()
        img.pack()
        print("KID texture %s sat %.2f val %.2f warm %.2f" % (img.name, SAT, VAL, WARM))

os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print("KID saved", OUT)
