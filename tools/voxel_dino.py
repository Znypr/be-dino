"""Build a blocky voxel dino in headless Blender from a turnaround sheet sampled to block grids.

Run:  blender -b --factory-startup --python tools/voxel_dino.py -- tools/voxel_specs/<species>.json build/voxel-dinos/<species>

Spec (see tools/voxel_specs/triceratops.json): `left`, `front`, `top` (and `right`, `back`)
letter grids sampled from the sheet's orthographic views, a letter -> hex `palette`, the
target block counts `length`, `height`, `width` and `block` (metres per block).

Method: visual hull. A voxel (x, y, z) is kept when it is inside the left-view silhouette at
(x, z), the front-view silhouette at (y, z) and the top-view silhouette at (x, y). Each view
is scaled by its own silhouette box, so the sheet's views need not share one scale. The model
is built for y >= 0 and mirrored, so it is always symmetric. Every exposed face takes its colour
from the view that looks at it (+x front, -x back, +-y left, +z top, -z left), and is UV-mapped
to one tile of a small palette atlas whose tiles have a dark rim and a light top edge, which
gives the bevelled toy-block look without extra triangles.

Optional spec keys:
  "add":    [[x, y, z, letter], ...]  extra voxels (y >= 0 half, mirrored), e.g. eyes
  "paint":  [[x, y, z, letter], ...]  recolour every face of an existing voxel
  "remove": [[x, y, z], ...]

Outputs: <name>.blend, <name>.fbx, atlas.png, views/*.png, and prints one VOXEL_DINO line.
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Vector

TILE = 32


def srgb_to_lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_rgb(h):
    h = h.lstrip("#")
    return [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]


class View:
    """A letter grid with its silhouette box; rows[0] is the bottom row unless top_down."""

    def __init__(self, rows, bg, top_down=False, flip_u=False):
        rows = list(reversed(rows)) if top_down else list(rows)
        self.rows = rows
        self.bg = bg
        self.flip_u = flip_u
        cells = [(u, v) for v, r in enumerate(rows) for u, ch in enumerate(r) if ch not in bg]
        cells = self._largest_component(set(cells))
        self.mask = cells
        us = [u for u, _ in cells]
        vs = [v for _, v in cells]
        self.u0, self.u1 = min(us), max(us) + 1
        self.v0, self.v1 = min(vs), max(vs) + 1

    @staticmethod
    def _largest_component(cells):
        best, seen = set(), set()
        for c in cells:
            if c in seen:
                continue
            comp, stack = set(), [c]
            while stack:
                p = stack.pop()
                if p in seen or p not in cells:
                    continue
                seen.add(p)
                comp.add(p)
                u, v = p
                stack += [(u + 1, v), (u - 1, v), (u, v + 1), (u, v - 1),
                          (u + 1, v + 1), (u - 1, v - 1), (u + 1, v - 1), (u - 1, v + 1)]
            if len(comp) > len(best):
                best = comp
        return best

    def cell(self, fu, fv):
        """fu, fv in 0..1 across the silhouette box -> grid cell."""
        if self.flip_u:
            fu = 1 - fu
        u = int(self.u0 + fu * (self.u1 - self.u0))
        v = int(self.v0 + fv * (self.v1 - self.v0))
        return min(u, self.u1 - 1), min(v, self.v1 - 1)

    def inside(self, fu, fv):
        return self.cell(fu, fv) in self.mask

    def letter(self, fu, fv):
        u, v = self.cell(fu, fv)
        if (u, v) in self.mask:
            return self.rows[v][u]
        # nearest silhouette cell (sheet views never line up exactly)
        best, bd = None, 1e9
        for (mu, mv) in self.mask:
            d = (mu - u) ** 2 + (mv - v) ** 2
            if d < bd:
                best, bd = (mu, mv), d
        return self.rows[best[1]][best[0]]


def build_parts(spec):
    """Parts mode: voxels rasterised from simple shapes on the y >= 0 half (y index 0 is the
    column next to the middle), mirrored. Later parts overwrite earlier ones. Shapes, in blocks:
      box:     "min": [x,y,z], "max": [x,y,z]   (max inclusive)
      ell:     "c": [x,y,z], "r": [rx,ry,rz]   (ellipsoid; y measured from the mid plane)
      line:    "pts": [[x,y,z],...], "rad": r or [r0, r1]  (tube through points, tapering)
      plate:   "x": [x0,x1], "c": [y,z], "r": [ry,rz], "zmin": z, "rim": n, "rimc": letter
    Every part has "col" (a letter). "where" (a python expression of x, y, z) limits it.
    "rules": [{"if": expr, "col": letter, "on": letters}] recolour finished voxels, e.g. belly
    and spots; "on" limits a rule to voxels that currently have one of those letters.
    """
    vox = {}

    def cond(expr, x, y, z):
        # spec files are our own checked-in data; expressions get no builtins, only x, y, z, abs
        return eval(expr, {"__builtins__": {}}, {"x": x, "y": y, "z": z, "abs": abs})

    def put(x, y, z, col, where):
        if y < 0 or z < 0:
            return
        if where and not cond(where, x, y, z):
            return
        vox[(x, y, z)] = col

    for p in spec["parts"]:
        col, where = p["col"], p.get("where")
        if p["shape"] == "box":
            (x0, y0, z0), (x1, y1, z1) = p["min"], p["max"]
            for x in range(x0, x1 + 1):
                for y in range(y0, y1 + 1):
                    for z in range(z0, z1 + 1):
                        put(x, y, z, col, where)
        elif p["shape"] == "ell":
            (cx, cy, cz), (rx, ry, rz) = p["c"], p["r"]
            for x in range(math.floor(cx - rx), math.ceil(cx + rx) + 1):
                for y in range(0, math.ceil(cy + ry) + 1):
                    for z in range(math.floor(cz - rz), math.ceil(cz + rz) + 1):
                        # y index i covers the band i..i+1 from the mid plane
                        if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 + ((z + 0.5 - cz) / rz) ** 2 <= 1:
                            put(x, y, z, col, where)
        elif p["shape"] == "line":
            pts = [Vector(q) for q in p["pts"]]
            rad = p["rad"] if isinstance(p["rad"], list) else [p["rad"], p["rad"]]
            total = sum((pts[i + 1] - pts[i]).length for i in range(len(pts) - 1))
            run = 0.0
            for i in range(len(pts) - 1):
                a, b = pts[i], pts[i + 1]
                seg = (b - a).length
                steps = max(2, int(seg * 4))
                for s in range(steps + 1):
                    t = s / steps
                    q = a.lerp(b, t)
                    r = rad[0] + (rad[1] - rad[0]) * ((run + seg * t) / total)
                    for x in range(math.floor(q.x - r), math.ceil(q.x + r) + 1):
                        for y in range(0, math.ceil(q.y + r) + 1):
                            for z in range(math.floor(q.z - r), math.ceil(q.z + r) + 1):
                                if max(abs(x + 0.5 - q.x), abs(y + 0.5 - q.y), abs(z + 0.5 - q.z)) <= r:
                                    put(x, y, z, col, where)
                run += seg
        elif p["shape"] == "plate":
            (x0, x1), (cy, cz), (ry, rz) = p["x"], p["c"], p["r"]
            rim, rimc = p.get("rim", 0), p.get("rimc", col)
            for y in range(0, math.ceil(cy + ry) + 1):
                for z in range(max(p.get("zmin", 0), math.floor(cz - rz)), math.ceil(cz + rz) + 1):
                    d = ((y + 0.5 - cy) / ry) ** 2 + ((z + 0.5 - cz) / rz) ** 2
                    if d > 1:
                        continue
                    inner = ((y + 0.5 - cy) / max(ry - rim, 0.1)) ** 2 + ((z + 0.5 - cz) / max(rz - rim, 0.1)) ** 2
                    c = rimc if inner > 1 else col
                    shift = round((z - cz) * p.get("lean", 0))   # lean < 0 tilts the top backwards
                    for x in range(x0, x1 + 1):
                        put(x + shift, y, z, c, where)
    for r in spec.get("rules", []):
        for (x, y, z), c in list(vox.items()):
            if r.get("on") and c not in r["on"]:
                continue
            if cond(r["if"], x, y, z):
                vox[(x, y, z)] = r["col"]
    full = {}
    for (x, y, z), c in vox.items():
        full[(x, y, z)] = (x, y, z)
        full[(x, -1 - y, z)] = (x, y, z)
    return full, (lambda x, y, z, d: vox[(x, y, z)])


def build_voxels(spec):
    if "parts" in spec:
        return build_parts(spec)
    L, H, W = spec["length"], spec["height"], spec["width"]
    bg = spec.get("background", ".")
    left = View(spec["left"], bg, flip_u=True)       # head on the left of the image -> flip so u grows with x
    front = View(spec["front"], bg)                  # image right = +y
    back = View(spec["back"], bg, flip_u=True)       # image right = -y
    top = View(spec["top"], bg)                      # rows go top-down from the tail (x=0) to the head
    half = W // 2
    vox = {}
    for x in range(L):
        fx = (x + 0.5) / L
        for y in range(half):
            fy = 0.5 + (y + 0.5) / W           # 0.5..1 = dino's left half in the front view
            for z in range(H):
                fz = (z + 0.5) / H
                # top view: u = width (image right = +y), v = length
                if left.inside(fx, fz) and front.inside(fy, fz) and top.inside(fy, fx):
                    vox[(x, y, z)] = None
    for x, y, z in spec.get("remove", []):
        vox.pop((x, y, z), None)
    for x, y, z, ch in spec.get("add", []):
        vox[(x, y, z)] = ch
    paint = {(x, y, z): ch for x, y, z, ch in spec.get("paint", [])}

    def face_letter(x, y, z, d):
        if (x, y, z) in paint:
            return paint[(x, y, z)]
        if vox.get((x, y, z)):
            return vox[(x, y, z)]
        fx, fy, fz = (x + 0.5) / L, 0.5 + (y + 0.5) / W, (z + 0.5) / H
        if d == (1, 0, 0):
            return front.letter(fy, fz)
        if d == (-1, 0, 0):
            return back.letter(fy, fz)
        if d == (0, 0, 1):
            return top.letter(fy, fx)
        return left.letter(fx, fz)

    # mirror to the full model: half index y -> world column y (>= 0) and -1 - y
    full = {}
    for (x, y, z), ch in vox.items():
        full[(x, y, z)] = (x, y, z)
        full[(x, -1 - y, z)] = (x, y, z)
    return full, face_letter


DIRS = [(1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)]


def make_atlas(letters, palette, path):
    n = len(letters)
    cols = math.ceil(math.sqrt(n))
    rows = math.ceil(n / cols)
    img = bpy.data.images.new("atlas", cols * TILE, rows * TILE, alpha=False)
    px = [0.0] * (cols * TILE * rows * TILE * 4)
    uv = {}
    for i, ch in enumerate(letters):
        r, g, b = hex_rgb(palette[ch])
        tc, tr = i % cols, i // cols
        for yy in range(TILE):
            for xx in range(TILE):
                edge = min(xx, yy, TILE - 1 - xx, TILE - 1 - yy)
                k = 1.0
                if edge < 2:
                    k = 0.78                      # dark rim between blocks
                elif yy >= TILE - 5 or xx < 4:
                    k = 1.10                      # light top/left bevel
                elif yy < 5 or xx >= TILE - 5:
                    k = 0.92                      # soft bottom/right bevel
                col = [min(1.0, c * k) for c in (r, g, b)]
                o = (((tr * TILE + yy) * cols * TILE) + tc * TILE + xx) * 4
                px[o:o + 4] = [col[0], col[1], col[2], 1.0]   # byte image: pixels are sRGB
        pu, pv = 0.5 / (cols * TILE), 0.5 / (rows * TILE)
        u0, v0 = tc / cols + pu, tr / rows + pv
        u1, v1 = (tc + 1) / cols - pu, (tr + 1) / rows - pv
        uv[ch] = (u0, v0, u1, v1)
    img.pixels = px
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    return img, uv


def despeckle(faces, passes, keep):
    """Mode filter on faces that share a direction and lie side by side: a face whose colour
    matches at most one of its 8 neighbours takes the most common neighbour colour. Letters in
    `keep` (eyes, pupils) are never changed. Removes the blend noise of sheet sampling."""
    from collections import Counter
    for _ in range(passes):
        col = {(v, d): ch for v, d, ch in faces}
        out = []
        for v, d, ch in faces:
            if ch in keep:
                out.append((v, d, ch))
                continue
            ax = [i for i in range(3) if d[i] != 0][0]
            a, b = [i for i in range(3) if i != ax]
            nb = []
            for da in (-1, 0, 1):
                for db in (-1, 0, 1):
                    if da == db == 0:
                        continue
                    p = list(v)
                    p[a] += da
                    p[b] += db
                    c = col.get((tuple(p), d))
                    if c:
                        nb.append(c)
            cnt = Counter(nb)
            if nb and cnt[ch] <= 1:
                best, n = cnt.most_common(1)[0]
                if n >= 3:
                    ch = best
            out.append((v, d, ch))
        faces = out
    return faces


def build_mesh(spec, outdir):
    full, face_letter = build_voxels(spec)
    blk = spec.get("block", 0.25)
    L = spec["length"]
    faces = []
    for (x, y, z), src in full.items():
        for d in DIRS:
            if (x + d[0], y + d[1], z + d[2]) in full:
                continue
            sd = (d[0], -d[1], d[2]) if y < 0 else d     # mirrored half reads the mirrored face
            faces.append(((x, y, z), d, face_letter(*src, sd)))
    faces = despeckle(faces, spec.get("despeckle", 2), set(spec.get("keep", "")))
    letters = sorted({f[2] for f in faces})
    img, uvmap = make_atlas(letters, spec["palette"], os.path.join(outdir, "atlas.png"))

    me = bpy.data.meshes.new(spec["name"])
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    vcache = {}

    def vert(p):
        if p not in vcache:
            vcache[p] = bm.verts.new(((p[0] - L / 2) * blk, p[1] * blk, p[2] * blk))
        return vcache[p]

    for (x, y, z), d, ch in faces:
        ax = [i for i in range(3) if d[i] != 0][0]
        o = [x, y, z]
        if d[ax] > 0:
            o[ax] += 1
        a, b = [i for i in range(3) if i != ax]
        quad = []
        for da, db in ((0, 0), (1, 0), (1, 1), (0, 1)):
            p = list(o)
            p[a] += da
            p[b] += db
            quad.append(tuple(p))
        f = bm.faces.new([vert(p) for p in quad])
        # winding must face outward
        n = Vector(d)
        f.normal_update()
        if f.normal.dot(n) < 0:
            f.normal_flip()
        u0, v0, u1, v1 = uvmap[ch]
        for loop, (uu, vv) in zip(f.loops, ((u0, v0), (u1, v0), (u1, v1), (u0, v1))):
            loop[uvl].uv = (uu, vv)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(spec["name"], me)
    bpy.context.scene.collection.objects.link(ob)

    mat = bpy.data.materials.new(spec["name"] + "_mat")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.6
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    me.materials.append(mat)
    voxels = len(full)
    return ob, voxels, len(faces) * 2


def build_chunky(spec):
    """Chunky mode: a few big bevelled pieces (Roblox-part look). Each piece is either
      {"min": [x,y,z], "max": [x,y,z]}                       axis box, or
      {"base": [x,y,z], "size": [sx,sy,len], "rot": [rx,ry,rz], "taper": t}  post grown from
      its base along local +z, rotated (degrees) about the base, top face scaled by t.
    plus "col", optional "mirror" (also at -y) and "studs" (round studs on the top face, one
    per block). Units are blocks; `block` metres per block. One material per palette colour."""
    blk = spec.get("block", 0.5)
    bevel = spec.get("bevel", 0.07)
    mats = {}
    for k, v in spec["palette"].items():
        m = bpy.data.materials.new(k)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*[srgb_to_lin(c) for c in hex_rgb(v)], 1)
        b.inputs["Roughness"].default_value = 0.5
        mats[k] = m
    obs = []

    def stud_grid(ob, col):
        # studs on every upward face of the (unrotated) box, one per whole block
        pts = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
        x0, x1 = min(p.x for p in pts), max(p.x for p in pts)
        y0, y1 = min(p.y for p in pts), max(p.y for p in pts)
        ztop = max(p.z for p in pts)
        pitch = spec.get("stud_pitch", 1.0) * blk          # spacing between studs
        nx, ny = max(1, round((x1 - x0) / pitch)), max(1, round((y1 - y0) / pitch))
        sx, sy = (x1 - x0) / nx, (y1 - y0) / ny
        rad, h = pitch * 0.25, pitch * 0.12
        for i in range(nx):
            for j in range(ny):
                bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=rad, depth=h,
                                                    location=(x0 + (i + 0.5) * sx, y0 + (j + 0.5) * sy, ztop + h / 2))
                s = bpy.context.active_object
                s.data.materials.append(mats[col])
                obs.append(s)

    for p in spec["pieces"]:
        variants = [1, -1] if p.get("mirror") else [1]
        for sgn in variants:
            if "min" in p:
                mn = Vector(p["min"])
                mx = Vector(p["max"])
                if sgn < 0:
                    mn.y, mx.y = -mx.y, -mn.y
                bpy.ops.mesh.primitive_cube_add(size=1, location=(mn + mx) / 2 * blk)
                ob = bpy.context.active_object
                ob.scale = (mx - mn) * blk
                bpy.ops.object.transform_apply(scale=True)
            else:
                base = Vector(p["base"])
                rot = list(p.get("rot", [0, 0, 0]))
                if sgn < 0:
                    base.y = -base.y
                    rot = [-rot[0], rot[1], -rot[2]]
                sx, sy, ln = p["size"]
                bpy.ops.mesh.primitive_cube_add(size=1)
                ob = bpy.context.active_object
                me = ob.data
                t = p.get("taper", 1.0)
                for v in me.vertices:
                    zt = v.co.z + 0.5                     # 0 at base, 1 at top
                    k = 1 + (t - 1) * zt
                    v.co = Vector((v.co.x * sx * k, v.co.y * sy * k, zt * ln)) * blk
                ob.location = base * blk
                ob.rotation_euler = Euler([math.radians(a) for a in rot])
                bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
            if bevel:
                mod = ob.modifiers.new("bevel", "BEVEL")
                mod.width = bevel * blk
                mod.segments = 2
                bpy.ops.object.modifier_apply(modifier=mod.name)
            ob.data.materials.append(mats[p["col"]])
            obs.append(ob)
            big_box = "min" in p and min(p["max"][0] - p["min"][0], p["max"][1] - p["min"][1]) >= 0.9 \
                and p["max"][2] - p["min"][2] >= 0.35
            if p.get("studs") or (spec.get("studs") and big_box):
                stud_grid(ob, p["col"])
    bpy.ops.object.select_all(action="DESELECT")
    for ob in obs:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = spec["name"]
    for poly in ob.data.polygons:
        poly.use_smooth = False
    ob.data.calc_loop_triangles()
    return ob, len(spec["pieces"]), len(ob.data.loop_triangles)


def add_studs(spec, ob, blk):
    """Studded variant of a voxel model: a low round stud on every upward face."""
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    uvl = bm.loops.layers.uv.active
    tops = [f for f in bm.faces if f.normal.z > 0.9]
    for f in tops:
        c = f.calc_center_median()
        uv = sum((l[uvl].uv for l in f.loops), Vector((0, 0))) / 4
        ret = bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=blk * 0.3, radius2=blk * 0.3,
                                    depth=blk * 0.16)
        for v in ret["verts"]:
            v.co += c + Vector((0, 0, blk * 0.08))
            for l in v.link_loops:
                l[uvl].uv = uv
    bm.to_mesh(me)
    bm.free()
    me.calc_loop_triangles()
    return len(me.loop_triangles)


def setup_scene():
    scn = bpy.context.scene
    engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    scn.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else "BLENDER_EEVEE"
    scn.render.resolution_x = 560
    scn.render.resolution_y = 560
    scn.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("w")
    scn.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.62, 0.63, 0.66, 1)
    for name, energy, rot in (("key", 3.0, (40, 10, 30)), ("fill", 1.0, (65, 0, -150))):
        lt = bpy.data.objects.new(name, bpy.data.lights.new(name, "SUN"))
        lt.data.energy = energy
        lt.rotation_euler = Euler([math.radians(a) for a in rot])
        scn.collection.objects.link(lt)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    scn.collection.objects.link(cam)
    scn.camera = cam
    return cam


VIEWS = {
    "front": Vector((1, 0, 0)), "back": Vector((-1, 0, 0)),
    "left": Vector((0, 1, 0)), "right": Vector((0, -1, 0)),
    "top": Vector((0, 0, 1)), "three_quarter": Vector((1, 0.9, 0.55)),
}


def render_views(cam, ob, outdir):
    pts = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
    mn = Vector([min(p[i] for p in pts) for i in range(3)])
    mx = Vector([max(p[i] for p in pts) for i in range(3)])
    centre = (mn + mx) / 2
    span = max(mx - mn) * 1.2
    cam.data.ortho_scale = span
    os.makedirs(os.path.join(outdir, "views"), exist_ok=True)
    for name, d in VIEWS.items():
        d = d.normalized()
        cam.location = centre + d * span * 3
        if name == "top":
            cam.rotation_euler = Euler((0, 0, math.radians(-90)))   # head points down the image, like the sheet
        else:
            cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        bpy.context.scene.render.filepath = os.path.join(outdir, "views", f"{name}.png")
        bpy.ops.render.render(write_still=True)
    # hero shot: perspective 3/4 from slightly below head height, like a game camera close-up
    scn = bpy.context.scene
    cam.data.type = "PERSP"
    cam.data.lens = 50
    d = Vector((1.0, 0.75, 0.35)).normalized()
    cam.location = centre + d * span * 1.75
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    scn.render.resolution_x, scn.render.resolution_y = 900, 900
    scn.render.filepath = os.path.join(outdir, "hero.png")
    bpy.ops.render.render(write_still=True)
    cam.data.type = "ORTHO"
    scn.render.resolution_x, scn.render.resolution_y = 560, 560
    return mx - mn


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    spec_path, outdir = os.path.abspath(argv[0]), os.path.abspath(argv[1])
    with open(spec_path, encoding="utf-8") as f:
        spec = json.load(f)
    os.makedirs(outdir, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if "--studs" in argv:
        spec["studs"] = True
    if "pieces" in spec:
        ob, voxels, tris = build_chunky(spec)
    else:
        ob, voxels, tris = build_mesh(spec, outdir)
        if spec.get("studs"):
            tris = add_studs(spec, ob, spec.get("block", 0.25))
    cam = setup_scene()
    size = render_views(cam, ob, outdir)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(outdir, spec["name"] + ".blend"))
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.export_scene.fbx(filepath=os.path.join(outdir, spec["name"] + ".fbx"), use_selection=True,
                             object_types={"MESH"}, path_mode="COPY", embed_textures=False)
    print(f"VOXEL_DINO {spec['name']}: voxels={voxels} tris={tris} size_m=({size.x:.2f},{size.y:.2f},{size.z:.2f})")


main()
