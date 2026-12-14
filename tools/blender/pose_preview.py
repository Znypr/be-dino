"""Pose a parts model for a joint check picture, the way the game's LowPolyAnimator turns parts (owner staged flow: joints before clips).

    blender --background --factory-startup --python tools/blender/pose_preview.py -- in.blend out.blend Part:axis:degrees [...]

Part   object name, or a prefix ending in * (FrontLeft* matches FrontLeftFlipper)
axis   x (pitch, nod), y (roll along the body), z (yaw, turn left/right); Blender axes, parts face +Y
Pivot  Head / Tail / Neck / Beak: the object origin (build_dino_parts puts it on the seam joint).
       Flipper / Wing: the inner edge of its box at mid height (LowPolyAnimator.pivotFor: -side * size.X / 2).
       Arm / Leg: the top centre of its box (hip / shoulder).
A part whose name has Beak / Crest / Horns / Jaw follows the Head (same turn about the head joint), like the animator's LPFollow.
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SRC, OUT = os.path.abspath(argv[0]), os.path.abspath(argv[1])
bpy.ops.wm.open_mainfile(filepath=SRC)
FOLLOW = ("Beak", "Crest", "Horns", "Jaw")


def box(ob):
    pts = [ob.matrix_world @ v.co for v in ob.data.vertices]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return lo, hi


def pivot_for(ob):
    n = ob.name
    lo, hi = box(ob)
    if any(w in n for w in ("Head", "Tail", "Neck")):
        return ob.matrix_world.translation.copy()
    if "Flipper" in n or "Wing" in n:
        inner_x = hi.x if (lo.x + hi.x) / 2 < 0 else lo.x  # the edge nearest the body centre line
        return Vector((inner_x, (lo.y + hi.y) / 2, (lo.z + hi.z) / 2))
    return Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, hi.z))


def turn(ob, piv, axis, deg):
    rot = Matrix.Rotation(math.radians(deg), 4, axis.upper())
    m = Matrix.Translation(piv) @ rot @ Matrix.Translation(-piv)
    ob.matrix_world = m @ ob.matrix_world


for spec in argv[2:]:
    name, axis, deg = spec.split(":")
    deg = float(deg)
    hits = [o for o in bpy.data.objects if o.type == "MESH" and (o.name == name or (name.endswith("*") and o.name.startswith(name[:-1])))]
    for ob in hits:
        piv = pivot_for(ob)
        turn(ob, piv, axis, deg)
        if ob.name == "Head":
            for f in bpy.data.objects:
                if f.type == "MESH" and f.name.split(".")[0] in FOLLOW:
                    turn(f, piv, axis, deg)
        print("POSE %s %s %+.0f about %s" % (ob.name, axis, deg, tuple(round(c, 2) for c in piv)))
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print("POSE saved", OUT)
