"""Dino models redo, Stage 2 refinements on a parts .blend (built by build_dino_parts.py). Writes a NEW .blend; the input is kept.

Owner 2026-12-14 on Baryonyx F4 Stage 2: "slightly less low poly, and slightly more accurate face".
  * softer: one Catmull-Clark level (UVs follow), then a collapse decimate back to RATIO of that, shaded smooth with a 40 degree
    sharp-edge angle: big facets stay readable, small steps round off.
  * snout: the front SNOUT_FRAC of the Head (in front of the eyes) is stretched along the facing axis (+Y in Blender) by STRETCH and
    narrowed towards the tip (x by up to TAPER_X, height by up to TAPER_Z), for long-snouted species (Baryonyx, Spinosaurus).

    blender --background --factory-startup --python tools/blender/refine_parts.py -- <in.blend> <out.blend> [stretch] [ratio] [sharp degrees] [round] [blur px]
"""
import math
import os
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SRC, OUT = (os.path.abspath(a) for a in argv[:2])
STRETCH = float(argv[2]) if len(argv) > 2 else 1.0
RATIO = float(argv[3]) if len(argv) > 3 else 0.5
SHARP_DEG = float(argv[4]) if len(argv) > 4 else 40.0
ROUND = int(argv[5]) if len(argv) > 5 else 0  # -1 = keep the mesh as generated, 0 = subdivide only, N = also N smoothing passes
BLUR = int(argv[6]) if len(argv) > 6 else 0  # px box blur on the textures (soften painted facets)
SNOUT_FRAC = 0.32
TAPER_X = 0.35
TAPER_Z = 0.15

bpy.ops.wm.open_mainfile(filepath=SRC)
parts = [o for o in bpy.data.objects if o.type == "MESH"]

head = next((o for o in parts if o.name.startswith("Head")), None)
if head and STRETCH != 1.0:
    mw, mi = head.matrix_world, head.matrix_world.inverted()
    pts = [mw @ v.co for v in head.data.vertices]
    y_hi = max(p.y for p in pts)
    y_lo = min(p.y for p in pts)
    y0 = y_hi - SNOUT_FRAC * (y_hi - y_lo)
    snout = [p for p in pts if p.y > y0]
    cx = sum(p.x for p in snout) / len(snout)
    cz = sum(p.z for p in snout) / len(snout)
    for v, p in zip(head.data.vertices, pts):
        if p.y <= y0:
            continue
        t = (p.y - y0) / (y_hi - y0)
        q = Vector((cx + (p.x - cx) * (1 - TAPER_X * t), y0 + (p.y - y0) * STRETCH, cz + (p.z - cz) * (1 - TAPER_Z * t)))
        v.co = mi @ q
    head.data.update()
    print("REFINE snout stretched x%.2f from y %.3f (head %.3f..%.3f), %d verts" % (STRETCH, y0, y_lo, y_hi, len(snout)))

def blur_texture(img, radius):
    """Soften the facet light/dark patches the generator paints into the texture (owner: A and B 'look identical' because the facets
    are in the paint, not the geometry). Box blur, radius in px of the 1024 px texture."""
    import numpy as np
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    rgb = px[..., :3].copy()
    for axis in (0, 1):
        acc = np.zeros_like(rgb)
        for d in range(-radius, radius + 1):
            acc += np.roll(rgb, d, axis=axis)
        rgb = acc / (2 * radius + 1)
    px[..., :3] = rgb
    img.pixels.foreach_set(px.ravel())
    img.update()
    img.pack()


if BLUR > 0:
    for img in bpy.data.images:
        if img.size[0] > 0 and img.source in {"FILE", "GENERATED"} and img.has_data:
            blur_texture(img, BLUR)
    print("REFINE textures blurred, radius", BLUR)

total = 0
for o in parts:
    if ROUND < 0:  # snout only: keep the generator's mesh and facets
        total += sum(len(p.vertices) - 2 for p in o.data.polygons)
        continue
    if ROUND > 0:  # round the silhouette on the coarse mesh first (on the subdivided mesh each pass moves almost nothing)
        sm = o.modifiers.new("round", "SMOOTH")
        sm.iterations = ROUND
        sm.factor = 0.8
    sub = o.modifiers.new("soft", "SUBSURF")
    sub.levels = sub.render_levels = 1
    sub.uv_smooth = "PRESERVE_BOUNDARIES"
    dec = o.modifiers.new("cut", "DECIMATE")
    dec.ratio = RATIO
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
    o.modifiers.clear()
    old = o.data
    o.data = me
    bpy.data.meshes.remove(old)
    for p in me.polygons:
        p.use_smooth = True
    try:
        o.data.set_sharp_from_angle(angle=math.radians(SHARP_DEG))
    except AttributeError:
        pass
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    total += tris
    print("REFINE part %-9s tris %5d" % (o.name, tris))
print("REFINE total tris", total)
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print("REFINE saved", OUT)
