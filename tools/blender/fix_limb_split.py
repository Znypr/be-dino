"""Dino models redo, Stage 2 cleanup: fix an AI part split where one limb was cut too short (its upper part ended up in the Body).

The good mirror limb shows where the limb should start. Body faces whose centre lies inside the MIRRORED box of the good limb (X flipped),
above the short limb's current top, move into the short limb. The moved faces keep their Body texture until a colour bake (Cycles, CPU,
one sample) paints the whole limb onto a fresh UV map and one new image, so the limb keeps one mesh and one texture (Roblox MeshPart).
Both open edges (the hole in the Body, the open top of the limb) are capped. The limb origin goes to the top centre of its new box
(the shoulder / hip joint, like build_dino_parts.py). Writes a NEW .blend; the input is never changed.

    blender --background --python tools/blender/fix_limb_split.py -- <in.blend> <out.blend> <ShortLimb> <GoodLimb> [tex px]
"""
import os
import sys

import bmesh
import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT, SHORT, GOOD = argv[:4]
PX = int(argv[4]) if len(argv) > 4 else 256
MARGIN = 0.02  # studs, grow the mirrored box a little so no sliver stays behind


def world_box(ob):
    pts = [ob.matrix_world @ v.co for v in ob.data.vertices]
    return Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts))), \
        Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))


def padded(img, steps=12, in_place=False):
    """Copy of an image whose black background (between UV islands) is filled by spreading the island edge colours outward.
    The AI textures have ~20% pure black there; baking samples it at island edges = dark specks (Trike shoulder 2026-12-14)."""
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
        filled = filled | grow
    px[..., :3] = rgb
    if in_place:
        img.pixels.foreach_set(px.ravel())
        img.update()
        return img
    out = bpy.data.images.new(img.name + "_pad", w, h, alpha=True)
    out.colorspace_settings.name = img.colorspace_settings.name
    out.pixels.foreach_set(px.ravel())
    return out


def drop_inner(ob, cut_z, facing, band=0.06):
    """Delete faces lying in a thin band around the old cut height whose normal points along `facing` (+1 up, -1 down)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    mw = ob.matrix_world
    rot = mw.to_3x3().normalized()
    gone = [f for f in bm.faces
            if all(abs((mw @ v.co).z - cut_z) < band for v in f.verts) and (rot @ f.normal).z * facing > 0.6]
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    bm.to_mesh(ob.data)
    bm.free()
    return len(gone)


def boundary_loops(bm):
    left = {e for e in bm.edges if e.is_boundary}
    loops = []
    while left:
        e = left.pop()
        ring = [e.verts[0], e.verts[1]]
        while True:
            nxt = [x for x in ring[-1].link_edges if x in left]
            if not nxt:
                break
            left.discard(nxt[0])
            v = nxt[0].other_vert(ring[-1])
            if v is ring[0]:
                break
            ring.append(v)
        loops.append(ring)
    return loops


def cap_holes(ob):
    """Close every open rim with a triangle fan to a centre point SUNK inside the part. A flat fill (holes_fill) of a curved,
    jagged rim pokes out through the surface (dark wedges on the Trike chest, 2026-12-14); a sunk fan stays hidden."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    uv = bm.loops.layers.uv.active
    rims = boundary_loops(bm)
    for ring in rims:
        if len(ring) < 3:
            continue
        centre = sum((v.co for v in ring), Vector()) / len(ring)
        normal = sum((f.normal for v in ring for f in v.link_faces), Vector())
        normal = normal.normalized() if normal.length > 1e-9 else Vector((0, 0, 1))
        radius = sum((v.co - centre).length for v in ring) / len(ring)
        c = bm.verts.new(centre - normal * radius * 0.6)
        rim_uv = None
        if uv:
            ls = [l for v in ring for l in v.link_loops]
            rim_uv = sum((l[uv].uv for l in ls), Vector((0, 0))) / max(1, len(ls))
        for i, v in enumerate(ring):
            try:
                f = bm.faces.new((ring[(i + 1) % len(ring)], v, c))
            except ValueError:
                continue
            f.smooth = False  # flat caps split the rim normals; smooth caps bend them inward = dark zigzag along the cut
            if uv:
                for l in f.loops:
                    l[uv].uv = rim_uv
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(ob.data)
    bm.free()
    return len(rims)


def main():
    bpy.ops.wm.open_mainfile(filepath=SRC)
    body, short, good = bpy.data.objects["Body"], bpy.data.objects[SHORT], bpy.data.objects[GOOD]
    gmin, gmax = world_box(good)
    smin, smax = world_box(short)
    lo = Vector((-gmax.x - MARGIN, gmin.y - MARGIN, smax.z - 0.05))
    hi = Vector((-gmin.x + MARGIN, gmax.y + MARGIN, gmax.z + MARGIN))
    print("FIX box", tuple(round(c, 3) for c in lo), tuple(round(c, 3) for c in hi), "short top", round(smax.z, 3), "good top", round(gmax.z, 3))

    # 1. split the Body faces inside the box off into a new object
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = body
    body.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bm = bmesh.from_edit_mesh(body.data)
    mw = body.matrix_world
    n = 0
    for f in bm.faces:
        c = mw @ f.calc_center_median()
        f.select = lo.x <= c.x <= hi.x and lo.y <= c.y <= hi.y and lo.z <= c.z <= hi.z
        n += f.select
    bmesh.update_edit_mesh(body.data)
    print("FIX moving", n, "body faces")
    if n == 0:
        bpy.ops.object.mode_set(mode="OBJECT")
        raise SystemExit("nothing to move: check the limb names")
    bpy.ops.mesh.separate(type="SELECTED")
    bpy.ops.object.mode_set(mode="OBJECT")
    piece = [o for o in bpy.context.selected_objects if o is not body][0]

    # 2a. drop the two layers that end up INSIDE the joined limb: the short limb's old top (faces up) and the body's underside that sat on it
    # (faces down). Left in, they meet the skin at the old cut and z-fight there = dark specks on the shoulder (2026-12-14).
    print("FIX inner faces dropped: limb top", drop_inner(short, smax.z, +1), "body underside", drop_inner(piece, smax.z, -1))

    # 2. join the piece into the short limb (keeps the Body material on those faces for the bake)
    keep_origin = short.matrix_world.translation.copy()
    bpy.ops.object.select_all(action="DESELECT")
    piece.select_set(True)
    short.select_set(True)
    bpy.context.view_layer.objects.active = short
    bpy.ops.object.join()
    print("FIX caps body", cap_holes(body), "limb", cap_holes(short))

    # 3. bake every material of the limb onto a fresh UV map and one image
    me = short.data
    old_uv = me.uv_layers.active.name
    new_uv = me.uv_layers.new(name="baked")
    me.uv_layers.active = new_uv
    bpy.ops.object.select_all(action="DESELECT")
    short.select_set(True)
    bpy.context.view_layer.objects.active = short
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")
    img = bpy.data.images.new(SHORT + "_baked", PX, PX)
    for slot in short.material_slots:
        mat = slot.material.copy()  # the Body material is shared with the Body: bake through a copy
        slot.material = mat
        nt = mat.node_tree
        for node in nt.nodes:
            if node.type == "TEX_IMAGE":  # source textures read the OLD uv map, from a padded copy
                if node.image:
                    node.image = padded(node.image)
                uvn = nt.nodes.new("ShaderNodeUVMap")
                uvn.uv_map = old_uv
                nt.links.new(uvn.outputs["UV"], node.inputs["Vector"])
        tgt = nt.nodes.new("ShaderNodeTexImage")
        tgt.image = img
        nt.nodes.active = tgt
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 1
    scene.render.bake.use_pass_direct = False
    scene.render.bake.use_pass_indirect = False
    scene.render.bake.use_pass_color = True
    scene.render.bake.margin = 16  # 4 px left dark hairlines on the chest seam in Studio (mip-mapping reads past the island edge)
    bpy.ops.object.bake(type="DIFFUSE")
    # the bake leaves black outside the UV islands; Roblox mip-maps pull it into island edges = dark specks on the shoulder (2026-12-14)
    padded(img, steps=64, in_place=True)
    img.pack()

    # 4. one plain material with the baked image on the new uv map, old uv map removed
    mat = bpy.data.materials.new(SHORT + "_baked")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 1.0
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    me.materials.clear()
    me.materials.append(mat)
    for p in me.polygons:
        p.material_index = 0  # smoothing kept as built (surface smooth, caps flat)
    me.uv_layers.remove(me.uv_layers[old_uv])

    # 5. origin to the top centre of the new limb box (the joint)
    lmin, lmax = world_box(short)
    pivot = Vector(((lmin.x + lmax.x) / 2, (lmin.y + lmax.y) / 2, lmax.z))
    scene.cursor.location = pivot
    bpy.ops.object.select_all(action="DESELECT")
    short.select_set(True)
    bpy.context.view_layer.objects.active = short
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    print("FIX limb", SHORT, "tris", sum(len(p.vertices) - 2 for p in me.polygons), "origin", tuple(round(c, 3) for c in pivot),
          "was", tuple(round(c, 3) for c in keep_origin), "top now", round(lmax.z, 3))
    os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
    print("SAVED", OUT)


main()
