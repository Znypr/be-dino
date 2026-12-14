"""Dino models redo (owner 2026-12-14): the Compy V4 route (tools/blender/build_compy_v4.py, docs/169 s8.1) for any species.

Input: a folder written by tools/blender/mesh_receiver.py from a Studio generation (Roblox generate_mesh, explicit parts named with the
animator's words): <Part>.obj in MODEL space (Roblox axes, studs, feet at y = 0, head at -Z, about 3 studs tall), <Part>.png (1024 px),
parts.json. Output: a parts model with
  * origins on the joints: Head and Tail (and Neck) at the centre of the seam where they meet the Body (found from the vertices that
    touch the body), arms / legs / wings / flippers at the top centre of their box (LowPolyAnimator.pivotFor);
  * tiny loose islands (floating debris) removed;
  * textures resized to the game sizes (Head/Body 512 px, the rest 256 px), packed, no vertex colours;
then exported by tools/blender_export_roblox.py --embed-textures --faces +Y.

Run (headless, CPU):
  blender --background --factory-startup --python tools/blender/build_dino_parts.py -- <dump dir> <out.blend> <texture prefix>
"""
import json
import os
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.kdtree import KDTree

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SRC = os.path.abspath(argv[0])
OUT = os.path.abspath(argv[1])
PREFIX = argv[2]  # e.g. raptor_v6
# optional: stretch the Tail part along its own length (from the joint outwards). Owner verdict "thick tapering tail of real length": the
# generator keeps tails short; Raptor V6 uses 1.45 (tail about half the body length, like the real animal).
TAIL_STRETCH = float(argv[3]) if len(argv) > 3 else 1.0
TEX_DIR = os.path.join(os.path.dirname(OUT), "textures", PREFIX)
BIG = {"Head": 512, "Body": 512}
SEAM_PARTS = ("Head", "Tail", "Neck")
SEAM_DIST = 0.08  # studs: a vertex this close to the body is on the seam
MIN_ISLAND_FACES = 24


def to_blender(v):
    return Vector((v.x, -v.z, v.y))


def pad_islands(img, steps=24):
    """Fill the black background between UV islands with the island edge colours, in place. The dumped AI textures have ~20%
    pure black there; scaling 1024 -> 512/256 and Roblox mip-maps mix it into the island edges = dark specks along UV seams
    (Trike shoulder and tail base, 2026-12-14; the Studio original shows none)."""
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
    mat = bpy.data.materials.new(PREFIX + "_" + name)
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 1.0
    for key in ("Specular IOR Level", "Specular"):
        if key in bsdf.inputs:
            bsdf.inputs[key].default_value = 0.0
    tex = nt.nodes.new("ShaderNodeTexImage")
    img = bpy.data.images.load(os.path.join(SRC, name + ".png"), check_existing=False)
    pad_islands(img)
    px = BIG.get(name, 256)
    if img.size[0] != px:
        img.scale(px, px)
    os.makedirs(TEX_DIR, exist_ok=True)
    rel = "%s_%s.png" % (PREFIX, name.lower())
    img.filepath_raw = os.path.join(TEX_DIR, rel)
    img.file_format = "PNG"
    img.save()
    img.pack()
    img.filepath_raw = "//textures/%s/%s" % (PREFIX, rel)  # public repo: no local paths in the .blend
    tex.image = img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def drop_debris(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    # EditableMesh splits vertices at UV seams; weld them (UVs live on the loops, so the texture is kept) or every UV chart counts as an island
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    seen, islands = set(), []
    for f in bm.faces:
        if f in seen:
            continue
        stack, isle = [f], []
        seen.add(f)
        while stack:
            cur = stack.pop()
            isle.append(cur)
            for e in cur.edges:
                for nb in e.link_faces:
                    if nb not in seen:
                        seen.add(nb)
                        stack.append(nb)
        islands.append(isle)
    islands.sort(key=len, reverse=True)
    dropped = [isle for isle in islands[1:] if len(isle) < MIN_ISLAND_FACES]
    gone = 0
    for isle in dropped:
        gone += len(isle)
        bmesh.ops.delete(bm, geom=isle, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()
    return len(islands), gone


def _inside(tree, p):
    hit = tree.find_nearest(p)
    return hit[0] is not None and (p - hit[0]).dot(hit[1]) < -0.004


def tuck_ball(ball_verts, part_me, body, pivot):
    """Pull every ball vertex that would show OUTSIDE both the part and the body back towards the joint until it is hidden. The ellipsoid
    is sized from the seam ring's widest extents, so on a wide slanted cut (Trike neck and tail) it poked through the skin as dark specks
    at the shoulder and the tail base (2026-12-14 Trike V4 check; the Studio original shows none)."""
    from mathutils.bvhtree import BVHTree
    part_tree = BVHTree.FromPolygons([v.co + pivot for v in part_me.vertices], [p.vertices[:] for p in part_me.polygons])
    body_tree = BVHTree.FromPolygons([v.co + body.location for v in body.data.vertices], [p.vertices[:] for p in body.data.polygons])
    tucked = 0
    for v in ball_verts:
        q = v.co + pivot
        if _inside(part_tree, q) or _inside(body_tree, q):
            continue
        lo, hi = 0.0, 1.0  # binary search the largest share of the way out that is still hidden
        for _ in range(12):
            mid = (lo + hi) / 2
            p = pivot + (q - pivot) * mid
            if _inside(part_tree, p) or _inside(body_tree, p):
                lo = mid
            else:
                hi = mid
        # the joint sits ON the seam, so a whole direction can test "outside": keep a small core ball there (no collapsed, zero-area faces)
        v.co = (q - pivot) * max(lo * 0.97, 0.35)
        tucked += 1
    return tucked


def joint_ball(ob, seam_idx, body, scale=0.92):
    """docs/169 JOINT_BALLS: a ball centred on the joint (the origin) inside the part, so a turned head or tail shows a rounded neck, never the
    dark gap of the cut. Rotation about its own centre leaves a ball unchanged, so it covers the seam in every pose. Each ball vertex takes
    the UV of the nearest seam vertex of the part, so it carries the colours the part has at the cut (cream throat, striped back)."""
    me = ob.data
    pts = [me.vertices[i].co.copy() for i in seam_idx]
    r = scale * sum(p.length for p in pts) / len(pts)
    uv_of = {}
    uvl = me.uv_layers.active
    for loop in me.loops:
        if loop.vertex_index in seam_idx and loop.vertex_index not in uv_of:
            uv_of[loop.vertex_index] = uvl.data[loop.index].uv.copy()
    kd = KDTree(len(seam_idx))
    for i in seam_idx:
        kd.insert(me.vertices[i].co, i)
    kd.balance()
    bm = bmesh.new()
    bm.from_mesh(me)
    uv = bm.loops.layers.uv.active
    ball = bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=12, radius=1.0)
    # an ellipsoid as wide as the seam ring on every axis (a neck cut is a slanted oval, not a circle): a round ball of the mean radius left
    # the back of a raptor's neck open when the head nodded (2026-12-14 gate)
    half = Vector([max(abs(p[i]) for p in pts) for i in range(3)]) * scale
    half = Vector([max(h, r) for h in half])
    for v in ball["verts"]:
        v.co = Vector((v.co.x * half.x, v.co.y * half.y, v.co.z * half.z))
    print("DINO joint ball %s tucked %d of %d verts under the skin" % (ob.name, tuck_ball(ball["verts"], me, body, ob.location.copy()),
                                                                     len(ball["verts"])))
    for f in {f for v in ball["verts"] for f in v.link_faces}:
        # ONE uv per face (the seam vertex nearest the face centre): per-corner lookups spanned different UV islands and smeared the
        # atlas into a striped band (2026-12-14 gate)
        co, idx, _ = kd.find(f.calc_center_median() / scale)
        for loop in f.loops:
            loop[uv].uv = uv_of.get(idx, loop[uv].uv)
    bm.to_mesh(me)
    bm.free()
    return r


SLEEVE_BAND = 0.18   # studs (model at 3 studs tall): how far up the part the sleeve blends out
SLEEVE_PUSH = 0.10   # how far the part's rim reaches into the body
STUMP_SHRINK = 0.88  # the body's stump under the rim is pulled in to this share of its radius, so it hides inside the sleeve


def sleeve(ob, body, pivot):
    """2026-12-14 Raptor gate: with the joint at the seam, a nodding head lifted its back rim off the body's neck stump and showed the cut
    (a dark ledge). The part's rim now overlaps into the body (a sleeve) and the body's stump under it is pulled in a little, so the rim
    always covers the stump in the poses the clips reach (head pitch up to about 22 degrees)."""
    me, bme = ob.data, body.data
    centre = sum((v.co for v in me.vertices), Vector()) / len(me.vertices)
    into = (pivot - centre).normalized()  # from the part towards the body
    ptree = KDTree(len(me.vertices))
    for i, v in enumerate(me.vertices):
        ptree.insert(v.co, i)
    ptree.balance()
    btree = KDTree(len(bme.vertices))
    for i, v in enumerate(bme.vertices):
        btree.insert(v.co, i)
    btree.balance()
    moved = 0
    for v in me.vertices:
        d = btree.find(v.co)[2]
        if d < SLEEVE_BAND:
            v.co += into * SLEEVE_PUSH * (1 - d / SLEEVE_BAND)
            moved += 1
    tucked = 0
    for v in bme.vertices:
        d = ptree.find(v.co)[2]
        along = (v.co - pivot).dot(into)
        if d < SLEEVE_BAND and along < SLEEVE_PUSH:  # stump vertices near the rim, on the part's side of the body
            axis_pt = pivot + into * along
            k = 1 - (1 - STUMP_SHRINK) * (1 - d / SLEEVE_BAND)
            v.co = axis_pt + (v.co - axis_pt) * k
            tucked += 1
    print("DINO sleeve %s rim verts %d stump verts %d" % (ob.name, moved, tucked))


def main():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    info = json.load(open(os.path.join(SRC, "parts.json")))
    objs = {}
    for name in info:
        bpy.ops.wm.obj_import(filepath=os.path.join(SRC, name + ".obj"), forward_axis="NEGATIVE_Z", up_axis="Y")
        ob = bpy.context.selected_objects[0]
        ob.name = ob.data.name = name
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        objs[name] = ob
    body = objs["Body"]
    tree = KDTree(len(body.data.vertices))
    for i, v in enumerate(body.data.vertices):
        tree.insert(v.co, i)
    tree.balance()
    cleaned = {name: drop_debris(ob) for name, ob in objs.items()}
    # seam parts first (all in model space): joint = centre of the seam ring, then the sleeve
    seams = {}
    for name, ob in objs.items():
        if name not in SEAM_PARTS:
            continue
        me = ob.data
        seam_idx = [v.index for v in me.vertices if tree.find(v.co)[2] < SEAM_DIST]
        if len(seam_idx) < 6:  # no touching seam: use the end of the part that faces the body
            bc = Vector([sum(v.co[i] for v in body.data.vertices) / len(body.data.vertices) for i in range(3)])
            seam_idx = [v.index for v in sorted(me.vertices, key=lambda v: (v.co - bc).length)[:20]]
        pivot = sum((me.vertices[i].co for i in seam_idx), Vector()) / len(seam_idx)
        sleeve(ob, body, pivot)
        if name == "Tail" and TAIL_STRETCH != 1.0:
            centre = sum((v.co for v in me.vertices), Vector()) / len(me.vertices)
            out = (centre - pivot).normalized()
            for v in me.vertices:
                along = (v.co - pivot).dot(out)
                if along > 0:
                    v.co += out * along * (TAIL_STRETCH - 1)
            print("DINO tail stretched x%.2f" % TAIL_STRETCH)
        seams[name] = (set(seam_idx), pivot)
    total = 0
    for name, ob in objs.items():
        me = ob.data
        islands, gone = cleaned[name]
        lo = Vector([min(v.co[i] for v in me.vertices) for i in range(3)])
        hi = Vector([max(v.co[i] for v in me.vertices) for i in range(3)])
        if name == "Body":
            pivot = (lo + hi) / 2
        elif name in SEAM_PARTS:
            seam_idx, pivot = seams[name]
        else:
            pivot = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, hi.z))
        for v in me.vertices:
            v.co = v.co - pivot
        ob.location = pivot
        if name in SEAM_PARTS:
            print("DINO joint ball %s radius %.3f" % (name, joint_ball(ob, set(seam_idx), body)))
        for attr in list(me.color_attributes):
            me.color_attributes.remove(attr)
        me.materials.clear()
        me.materials.append(material(name))
        # smooth shading: the OBJ dump carries no normals, so Blender imports flat faces and the exporter (normals only) writes one
        # normal per face; in Studio that shows every triangle (Trike V4 check 2026-12-14). The Studio original is smooth.
        for p in me.polygons:
            p.use_smooth = True
        tris = sum(len(p.vertices) - 2 for p in me.polygons)
        total += tris
        print("DINO part %-8s tris %5d islands %d dropped faces %d origin %s size %s" % (
            name, tris, islands, gone, tuple(round(x, 3) for x in pivot), tuple(round(x, 3) for x in (hi - lo))))
    bpy.context.view_layer.update()
    zs = [(ob.matrix_world @ v.co).z for ob in objs.values() for v in ob.data.vertices]
    ys = [(ob.matrix_world @ v.co).y for ob in objs.values() for v in ob.data.vertices]
    print("DINO total tris %d height %.3f length %.3f" % (total, max(zs) - min(zs), max(ys) - min(ys)))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
    print("DINO saved", OUT)


main()
