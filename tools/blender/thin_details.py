"""Dino models redo: thin the details that read too thick (owner 2026-12-14: "check which models have too thick details, like the crown
are feathers, but here it looks more like bananas"; audit sheet build/dino-models-v2/proposals/audit-thick-details.jpg).

Input: a dump folder from tools/blender/mesh_receiver.py (<Part>.obj in Roblox model space + <Part>.png). Output: <out>-before.blend
and <out>-after.blend (one textured mesh per part, for tools/blender/render_parts_views.py) and the thinned OBJs in <out>-obj/.

Thinning: for each vertex of a target part, the local thickness t is the distance from the surface, straight in along the inward
normal, to the opposite surface (BVH ray). Vertices where t < TMAX move inward by K * t, so a fat finger, plate or sail keeps its
outline but loses (2 * K) of its thickness; anything thicker than TMAX (the dome, the body) is left alone, with a soft fade near
TMAX. Coincident vertices (EditableMesh splits them at UV seams) move together, so no cracks open. An optional height window keeps the
pass to the top of a part (a sail or plates on the body).

    blender --background --factory-startup --python tools/blender/thin_details.py -- <dump dir> <out prefix> <spec> [<spec> ...]
spec = Part:TMAX:K[:ZMIN[:AXIS]]   TMAX in studs ('all' = no limit), K in 0..0.45, ZMIN = lowest height kept, as a fraction of the
part's box (empty = whole part), AXIS x/y/z (Blender axes: x = side to side, y = front to back, z = up) = flatten along that axis only
spec = Part:squash:FACTOR:ZMIN:AXIS   scale the region above ZMIN towards its centre line along AXIS by FACTOR (see squash())
"""
import os
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SEAMFIX = "--seamfix" in argv  # pad the texture islands and weld + smooth the mirrored halves (see pad_islands)
argv = [a for a in argv if a != "--seamfix"]
SRC = os.path.abspath(argv[0])
OUT = os.path.abspath(argv[1])
SPECS = {}
for s in argv[2:]:
    bits = s.split(":")
    # several specs may name the same part: they run in the order given
    if bits[1] == "squash":
        SPECS.setdefault(bits[0], []).append(("squash", float(bits[2]), float(bits[3]), bits[4]))
        continue
    SPECS.setdefault(bits[0], []).append((None if bits[1] == "all" else float(bits[1]), float(bits[2]),
                                          float(bits[3]) if len(bits) > 3 and bits[3] else None, bits[4] if len(bits) > 4 else None))

bpy.ops.wm.read_factory_settings(use_empty=True)




def pad_islands(img, steps=24):
    """Same as build_dino_parts.pad_islands: fill the black background between UV islands with the island edge colours, so it can't
    bleed into the seams. Owner 2026-12-14: "chocolate egg ... 2 identical mirrored halfs glued together, you can tell as a player"
    = the dark line down the middle of the chest and face."""
    import numpy as np
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    rgb = px[..., :3].copy()
    filled = rgb.sum(-1) > 0.03
    for _ in range(steps):
        acc = np.zeros_like(rgb)
        cnt = np.zeros((h, w), dtype=np.float32)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            m = np.roll(filled, (dy, dx), (0, 1))
            acc += np.roll(rgb, (dy, dx), (0, 1)) * m[..., None]
            cnt += m
        grow = (~filled) & (cnt > 0)
        rgb[grow] = acc[grow] / cnt[grow][:, None]
        filled |= grow
    px[..., :3] = rgb
    img.pixels.foreach_set(px.ravel())
    img.update()


def material(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(os.path.join(SRC, name + ".png"))
    if SEAMFIX:
        pad_islands(tex.image)
        tex.image.pack()
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


parts = []
for f in sorted(os.listdir(SRC)):
    if not f.endswith(".obj"):
        continue
    name = f[:-4]
    bpy.ops.wm.obj_import(filepath=os.path.join(SRC, f), forward_axis="NEGATIVE_Z", up_axis="Y")
    ob = bpy.context.selected_objects[0]
    ob.name = name
    ob.data.materials.clear()
    ob.data.materials.append(material(name))
    # the importer keeps the Y-up -> Z-up turn on the object; bake it so vertex z is height (x side to side, y front to back)
    ob.data.transform(ob.matrix_world)
    ob.matrix_world.identity()
    if SEAMFIX:
        # weld the halves (EditableMesh splits vertices at UV seams; UVs live on the loops, so the texture is kept) and shade smooth
        # across the middle, so no crease runs down the centre
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        for f in bm.faces:
            f.smooth = True
        bm.to_mesh(ob.data)
        bm.free()
        ob.data.set_sharp_from_angle(angle=0.7)
    parts.append(ob)
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=OUT + "-before.blend")


AXES = {"x": Vector((1, 0, 0)), "y": Vector((0, 1, 0)), "z": Vector((0, 0, 1))}


def squash(ob, factor, zmin, axis):
    """Scale the part's vertices above zmin (fraction of its height, faded in over 10%) along one axis towards the region's own centre
    line by factor: a slab sail or plate row becomes thin from the front, a round fan flat, spikes (axis z) short knobs. The silhouette
    the other way round is kept. Works on overlapping AI shells where the thickness rays fail."""
    me = ob.data
    a = "xyz".index(axis)
    zs = [v.co.z for v in me.vertices]
    z_lo, z_hi = min(zs), max(zs)
    edge = z_lo + zmin * (z_hi - z_lo)
    band = 0.1 * (z_hi - z_lo)
    region = [v for v in me.vertices if v.co.z > edge]
    centre = edge if axis == "z" else sum(v.co[a] for v in region) / len(region)
    for v in region:
        w = min(1.0, (v.co.z - edge) / band)
        s = 1 - (1 - factor) * w
        v.co[a] = centre + (v.co[a] - centre) * s
    me.update()
    print("SQUASH %-10s %d of %d verts, axis %s x%.2f above z %.2f (part %.2f..%.2f)" % (ob.name, len(region), len(me.vertices), axis,
                                                                                       factor, edge, z_lo, z_hi))


def thin(ob, tmax, k, zmin, axis):
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    bm.normal_update()
    tree = BVHTree.FromBMesh(bm)
    groups = {}
    for v in bm.verts:
        groups.setdefault(tuple(round(c, 4) for c in v.co), []).append(v)
    zs = [v.co.z for v in bm.verts]
    z_lo, z_hi = min(zs), max(zs)
    moves, ts = {}, []
    for key, vs in groups.items():
        co = vs[0].co.copy()
        if zmin is not None and co.z < z_lo + zmin * (z_hi - z_lo):
            continue
        n = Vector()
        for v in vs:
            n += v.normal
        if n.length < 1e-6:
            continue
        n.normalize()
        if axis:
            # flatten: squash only along one axis (a fat finger becomes a flat feather blade, a slab a thin sail)
            a = AXES[axis]
            share = n.dot(a)
            if abs(share) < 0.15:
                continue
            n = a * (1 if share > 0 else -1)
        hit = tree.ray_cast(co - n * 1e-3, -n)
        if hit[0] is None:
            continue
        t = hit[3] + 1e-3
        ts.append(t)
        w = 1.0
        if tmax is not None:
            if t >= tmax:
                continue
            w = min(1.0, (tmax - t) / (0.35 * tmax))
        if zmin is not None:
            edge = z_lo + zmin * (z_hi - z_lo)
            w *= min(1.0, (co.z - edge) / (0.08 * (z_hi - z_lo) + 1e-6))
        d = -n * (k * w * t)
        for v in vs:
            moves[v] = d
    for v, d in moves.items():
        v.co += d
    bm.to_mesh(me)
    bm.free()
    me.update()
    ts.sort()
    pct = [round(ts[int(len(ts) * q)], 3) for q in (0.1, 0.25, 0.5, 0.75, 0.9)] if ts else []
    print("THIN %-10s moved %4d of %4d points, thickness p10..p90 %s" % (ob.name, len(moves), len(groups), pct))


for ob in parts:
    for spec in SPECS.get(ob.name, []):
        if spec[0] == "squash":
            squash(ob, *spec[1:])
        else:
            thin(ob, *spec)
        print("THIN spec", ob.name, spec)
bpy.ops.wm.save_as_mainfile(filepath=OUT + "-after.blend")

os.makedirs(OUT + "-obj", exist_ok=True)
for ob in parts:
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.wm.obj_export(filepath=os.path.join(OUT + "-obj", ob.name + ".obj"), export_selected_objects=True, forward_axis="NEGATIVE_Z",
                          up_axis="Y", export_materials=False)
print("THIN saved", OUT)
