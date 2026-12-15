"""World Art v1 (owner 2026-12-14, meadow + tundra slice): rebuild each lab model as ONE game mesh (headless Blender 5.1, CPU).

    python tools/blender/fetch_world_art_v1.py                      # sources -> build/world-art-v1/src (owner's own assets)
    blender -b --factory-startup -P tools/blender/build_world_art_v1.py -- [--only meadow_oak,meadow_bush_b] [--probe 1] [--render 0]
    python tools/blender_export_roblox.py assets/blender/world/world-art-v1/<key>.blend --out assets/blender/world/fbx_v3/world_art_v1_<key>.fbx --embed-textures --faces +Y

Per model of assets/blender/world/world-art-v1/lab_layouts.json:
  1. HIGH: imports every part's source mesh (Draco glTF from fetch_roblox_mesh.py), centres it on its bounding box (a Roblox MeshPart
     is centred there), scales it to the lab Size and places it with the lab CFrame relative to the model's base (bottom centre). Each part
     keeps its own full-size source texture (lab SurfaceAppearance tint multiplied in: CA/CC warm bark), read as emission for the bake.
     Meadow tree repair (BD-1512, 2026-12-15): SWAP / STRIP below give each crown one leaf style and hide the clumps' mini trunks.
  2. LOW: a copy of the merged parts, voxel-remeshed into one clean closed surface (generated meshes split every vertex on a UV seam, so
     a plain collapse tears them into shards), collapsed to the tri BUDGET, smart-UV unwrapped.
  3. BAKE: the HIGH colour onto the LOW (Cycles EMIT, selected to active) into one texture of BUDGET px; no lighting baked in.
  4. No vertex colours (Roblox multiplies them with the texture), smooth by angle, origin at the base centre (z = 0 = the ground);
     saves assets/blender/world/world-art-v1/<key>.blend (texture packed) and build/world-art-v1/out/<key>.json (+ a preview render).
Final art rule: this only cleans and merges the owner's generated meshes in Blender; nothing is code-drawn.
"""
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
LAYOUTS = os.path.join(ROOT, "assets", "blender", "world", "world-art-v1", "lab_layouts.json")
SRC = os.path.join(ROOT, "build", "world-art-v1", "src")
OUT = os.path.join(ROOT, "build", "world-art-v1", "out")
BLENDS = os.path.join(ROOT, "assets", "blender", "world", "world-art-v1")

# key -> (tri budget, texture px). Today's meadow/tundra kit pieces (VegetationV2.Assets): trees 1000-1500 tris (veg2_tree_* 1200-1500,
# veg2_tundra_pine 1198, frost_tree 1500, twisty 2500), bushes 900, rocks and boulders 600-1000.
BUDGET = {
    "meadow_oak": (3000, 512), "meadow_young": (2600, 512), "meadow_spread": (2800, 512), "meadow_twisted": (3000, 512),
    "meadow_blossom": (2800, 512), "meadow_windswept": (2400, 512), "tundra_pine": (2000, 512),
    "meadow_bush_b": (1200, 256), "meadow_bush_e": (1200, 256), "meadow_rock_j": (900, 256), "tundra_rock_o": (900, 256),
}
VOXEL_DIV = 140  # first voxel size = largest model extent / VOXEL_DIV
REMESH_X = 40  # coarsen the voxel until the remesh is at most ~1.5 x REMESH_X x the tri budget
SMOOTH = {"meadow_rock_j": 35, "tundra_rock_o": 35}  # smooth-by-angle degrees (default 60: foliage and bark)

# BD-1512 repair (owner 2026-12-15 "look like several mutated trees", picked "Repair only"). Two of the lab's canopy clumps are
# whole mini trees: their own little trunk pokes out under the canopy as a bare cut stub. And each crown mixed two leaf styles
# (CLUMP_SMOOTH teal/cream blobs next to CLUMP_LEAFY olive clumps). Repair, still only the owner's own meshes:
#   1. STRIP: the mini trunk of a clump mesh (faces whose texture colour is bark) is folded flat up into the canopy underside
#      (squash_faces; deleting it opens the shell and the voxel remesh shreds it), placed with the unedited bbox (same lab size).
#   2. SWAP: per tree, the smooth clump is replaced by the leafy clump (the Windswept look: one leaf style, one colour family),
#      sized and centred on the smooth clump's canopy (its box without the stripped trunk), so the crown keeps its footprint.
CLUMP_SMOOTH = ("81221154430623", "117128879408465")  # mesh, texture
CLUMP_LEAFY = ("87699406440220", "107299401866059")
CLUMP_BLOSSOM = "92891517735291"
STRIP = {  # mesh id -> bark test on (rgb, brightness, height fraction in the source mesh)
    CLUMP_SMOOTH[0]: lambda r, g, b, mx, zf: r > g * 1.15,
    CLUMP_BLOSSOM: lambda r, g, b, mx, zf: (r > g * 1.15) & (mx < 0.62) & (zf < 0.4),
}
SWAP = {k: {CLUMP_SMOOTH[0]: CLUMP_LEAFY} for k in ("meadow_oak", "meadow_young", "meadow_spread", "meadow_twisted")}
# Blossom: its thin two-stem trunk crossed under the crown; the Windswept trunk (one straight stem, its branches end inside the
# crown) replaces it at the same height, its branch spread narrowed (0.8x) so the tips end inside the crown
# (third item = Size; same base and rotation).
TRUNK_THIN, TRUNK_WINDSWEPT = "92329484155890", ("101098983311675", "119787842821206")
SWAP["meadow_blossom"] = {TRUNK_THIN: TRUNK_WINDSWEPT + ([8.2, 12.0, 8.5],)}
LEAF_GROW = 1.0  # extra scale on a swapped clump
SPECK_FACES = 24  # repaired trees: loose islands smaller than this are dropped after the collapse


def args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = {"only": "", "probe": 0, "render": 1, "budget": 0}
    for i in range(0, len(argv) - 1, 2):
        k = argv[i].lstrip("-")
        out[k] = int(argv[i + 1]) if k in ("probe", "render", "budget") else argv[i + 1]
    return out


def aid(uri):
    return "".join(ch for ch in uri if ch.isdigit())


def roblox_to_blender(v):
    return Vector((v[0], -v[2], v[1]))


def blender_to_roblox(v):
    return Vector((v[0], v[2], -v[1]))


def lin(c):
    def ch(v):
        v = v / 255
        return v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4
    return (ch(c[0]), ch(c[1]), ch(c[2]), 1.0)


def activate(ob, others=()):
    bpy.ops.object.select_all(action="DESELECT")
    for o in others:
        o.select_set(True)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def tris(ob):
    ob.data.calc_loop_triangles()
    return len(ob.data.loop_triangles)


def stats(ob):
    co = [v.co for v in ob.data.vertices]
    mn = [min(c[k] for c in co) for k in range(3)]
    mx = [max(c[k] for c in co) for k in range(3)]
    return {"tris": tris(ob), "size_roblox_xyz": [round(mx[0] - mn[0], 2), round(mx[2] - mn[2], 2), round(mx[1] - mn[1], 2)],
            "zmin": round(mn[2], 3)}


def import_part(mesh_id):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, mesh_id + ".gltf"))
    new = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    for o in [o for o in bpy.data.objects if o not in before and o.type != "MESH"]:
        bpy.data.objects.remove(o)
    ob = new[0]
    ob.data.transform(ob.matrix_world)  # bake any importer transform into the vertices
    ob.matrix_world = Matrix.Identity(4)
    return ob


def place_part(ob, part, box=None):
    """Vertices -> Roblox space, centre on the bbox, scale to Size, apply the lab CFrame (relative to the base), back to Blender.
    box = (min, max) of the unedited source mesh in Roblox axes, when vertices were moved before placing (SQUASH)."""
    me = ob.data
    rs = [blender_to_roblox(v.co) for v in me.vertices]
    mn = Vector([min(r[k] for r in rs) for k in range(3)])
    mx = Vector([max(r[k] for r in rs) for k in range(3)])
    if box:
        mn, mx = box
    c = (mn + mx) / 2
    ext = mx - mn
    size = part["size"]
    sc = Vector([size[k] / ext[k] if ext[k] > 1e-6 else 1.0 for k in range(3)])
    cf = part["cf"]
    pos = Vector(cf[0:3])
    rot = Matrix(((cf[3], cf[4], cf[5]), (cf[6], cf[7], cf[8]), (cf[9], cf[10], cf[11])))
    for v, r in zip(me.vertices, rs):
        local = Vector(((r[0] - c[0]) * sc[0], (r[1] - c[1]) * sc[1], (r[2] - c[2]) * sc[2]))
        v.co = roblox_to_blender(pos + rot @ local)
    me.update()
    return [round(e, 3) for e in ext]


def bark_faces(ob, mesh_id, tex_id):
    """Indices of the faces STRIP marks as the mini trunk (texture colour at each face's UV centre, height in the source mesh)."""
    import numpy as np
    img = bpy.data.images.load(os.path.join(SRC, tex_id + ".png"), check_existing=True)
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    uv = ob.data.uv_layers.active.data
    cols, zs = [], []
    for p in ob.data.polygons:
        u = sum(uv[i].uv[0] for i in p.loop_indices) / p.loop_total
        v = sum(uv[i].uv[1] for i in p.loop_indices) / p.loop_total
        cols.append(px[min(h - 1, max(0, int((v % 1.0) * h))), min(w - 1, max(0, int((u % 1.0) * w))), :3])
        zs.append(p.center.z)
    c = np.array(cols)
    z = np.array(zs)
    zf = (z - z.min()) / max(1e-6, z.max() - z.min())
    hit = STRIP[mesh_id](c[:, 0], c[:, 1], c[:, 2], c.max(1), zf)
    return [int(i) for i in np.nonzero(hit)[0]]


def delete_faces(ob, idx):
    import bmesh
    if not idx:
        return
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.faces[i] for i in idx], context="FACES")
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()


def squash_faces(ob, idx):
    """Keep the shell closed (the voxel remesh needs a closed volume; deleting faces shreds it): lift the STRIP faces' vertices
    that hang below the canopy up to the canopy's lowest point, so the mini trunk folds flat into the canopy underside.
    Returns the unedited bbox (Roblox axes) for place_part."""
    me = ob.data
    rs = [blender_to_roblox(v.co) for v in me.vertices]
    box = (Vector([min(r[k] for r in rs) for k in range(3)]), Vector([max(r[k] for r in rs) for k in range(3)]))
    if not idx:
        return box
    bark = set(idx)
    bark_v = {v for i in idx for v in me.polygons[i].vertices}
    keep_v = {v for p in me.polygons if p.index not in bark for v in p.vertices} - bark_v
    zc = min(me.vertices[v].co.z for v in keep_v)
    for v in bark_v:
        if me.vertices[v].co.z < zc:
            me.vertices[v].co.z = zc
    me.update()
    return box


def drop_specks(ob, min_faces=SPECK_FACES):
    """Delete loose islands of fewer than min_faces faces (the collapse leaves leaf crumbs floating by the crown)."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    seen, drop = set(), []
    for f in bm.faces:
        if f.index in seen:
            continue
        island, stack = [], [f]
        seen.add(f.index)
        while stack:
            g = stack.pop()
            island.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        stack.append(h)
        if len(island) < min_faces:
            drop.extend(island)
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bmesh.ops.dissolve_degenerate(bm, dist=1e-4, edges=bm.edges[:])  # zero-area slivers the collapse left (checker warn)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    return len(drop)


def canopy_box(mesh_id, tex_id, cache={}):
    """(centre offset, extent) of a clump's canopy (STRIP faces removed) as fractions of its full bbox, Roblox axes."""
    if mesh_id not in cache:
        ob = import_part(mesh_id)
        full = [blender_to_roblox(v.co) for v in ob.data.vertices]
        delete_faces(ob, bark_faces(ob, mesh_id, tex_id))
        can = [blender_to_roblox(v.co) for v in ob.data.vertices]  # delete(context=FACES) also drops the orphaned vertices
        fmn, fmx = [Vector([f(r[k] for r in full) for k in range(3)]) for f in (min, max)]
        cmn, cmx = [Vector([f(r[k] for r in can) for k in range(3)]) for f in (min, max)]
        ext = fmx - fmn
        cache[mesh_id] = (Vector([((cmn[k] + cmx[k]) / 2 - (fmn[k] + fmx[k]) / 2) / ext[k] for k in range(3)]),
                          Vector([(cmx[k] - cmn[k]) / ext[k] for k in range(3)]))
        me = ob.data
        bpy.data.objects.remove(ob)
        bpy.data.meshes.remove(me)
    return cache[mesh_id]


def swap_part(key, part):
    """SWAP: put the replacement clump where the old clump's canopy was (same rotation)."""
    rep = SWAP.get(key, {}).get(aid(part["mesh"]))
    if not rep:
        return part
    if len(rep) > 2:  # explicit Size, same rotation, bottom kept where the old part's bottom was
        cf = part["cf"]
        rot = Matrix(((cf[3], cf[4], cf[5]), (cf[6], cf[7], cf[8]), (cf[9], cf[10], cf[11])))
        pos = Vector(cf[0:3]) + rot @ Vector((0, (rep[2][1] - part["size"][1]) / 2, 0))
        new = dict(part, mesh="rbxassetid://" + rep[0], tex="rbxassetid://" + rep[1], swapped_from=aid(part["mesh"]), size=list(rep[2]),
                   cf=list(pos) + list(cf[3:]))
        new.pop("tint", None)
        return new
    off, frac = canopy_box(aid(part["mesh"]), aid(part["tex"]))
    size = Vector(part["size"])
    cf = part["cf"]
    rot = Matrix(((cf[3], cf[4], cf[5]), (cf[6], cf[7], cf[8]), (cf[9], cf[10], cf[11])))
    pos = Vector(cf[0:3]) + rot @ Vector([off[k] * size[k] for k in range(3)])
    new = dict(part, mesh="rbxassetid://" + rep[0], tex="rbxassetid://" + rep[1], swapped_from=aid(part["mesh"]))
    new.pop("tint", None)
    new["size"] = [size[k] * frac[k] * LEAF_GROW for k in range(3)]
    new["cf"] = list(pos) + list(cf[3:])
    return new


def source_material(part, cache):
    """Emission = source texture x lab tint (what the lab showed), for the bake."""
    tk = aid(part["tex"]) + ("_t%d_%d_%d" % tuple(part["tint"]) if part.get("tint") else "")
    if tk in cache:
        return cache[tk]
    mat = bpy.data.materials.new("src_" + tk)
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(os.path.join(SRC, aid(part["tex"]) + ".png"), check_existing=True)
    col = tex.outputs["Color"]
    if part.get("tint"):
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        nt.links.new(col, mix.inputs["A"])
        mix.inputs["B"].default_value = lin(part["tint"])
        col = mix.outputs["Result"]
    nt.links.new(col, em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    cache[tk] = mat
    return mat


def build(model, a):
    key = model["key"]
    budget, px = BUDGET[key]
    if a["budget"]:
        budget = a["budget"]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts, info, cache = [], [], {}
    for p in model["parts"]:
        p = swap_part(key, p)
        ob = import_part(aid(p["mesh"]))
        strip = bark_faces(ob, aid(p["mesh"]), aid(p["tex"])) if aid(p["mesh"]) in STRIP else []
        box = squash_faces(ob, strip)
        info.append({"mesh": aid(p["mesh"]), "tris": tris(ob), "raw_extent": place_part(ob, p, box), "squashed_faces": len(strip),
                     "swapped_from": p.get("swapped_from")})
        ob.data.materials.clear()
        ob.data.materials.append(source_material(p, cache))
        parts.append(ob)
    raw = sum(i["tris"] for i in info)
    if a["probe"]:
        print("PROBE", key, json.dumps({"raw_tris": raw, "parts": info}))
        return None
    activate(parts[0], parts[1:])
    bpy.ops.object.join()
    high = bpy.context.view_layer.objects.active
    high.name = key + "_high"
    # LOW: voxel remesh -> collapse -> smart UV
    low = high.copy()
    low.data = high.data.copy()
    low.name = key
    low.data.name = key
    bpy.context.scene.collection.objects.link(low)
    low.data.materials.clear()
    for attr in list(low.data.color_attributes):
        low.data.color_attributes.remove(attr)
    ext = max(high.dimensions)
    activate(low)
    # voxel size so the remesh lands near REMESH_X x the budget: a finer remesh keeps the deep cavities between leaves, which a
    # collapse can not simplify cleanly (shards); a coarser one closes them (the bake keeps the leaf look in the texture)
    voxel = ext / VOXEL_DIV
    base_data = low.data.copy()
    for _ in range(4):
        rem = low.modifiers.new("remesh", "REMESH")
        rem.mode = "VOXEL"
        rem.voxel_size = voxel
        rem.use_smooth_shade = True
        bpy.ops.object.modifier_apply(modifier=rem.name)
        remeshed = tris(low)
        if remeshed <= REMESH_X * budget * 1.5:
            break
        voxel *= math.sqrt(remeshed / (REMESH_X * budget))
        old = low.data
        low.data = base_data.copy()
        bpy.data.meshes.remove(old)
    bpy.data.meshes.remove(base_data)
    dec = low.modifiers.new("dec", "DECIMATE")
    dec.decimate_type = "COLLAPSE"
    dec.ratio = min(1.0, budget / max(1, remeshed))
    dec.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=dec.name)
    if key in SWAP:
        drop_specks(low)
    for uvl in list(low.data.uv_layers):
        low.data.uv_layers.remove(uvl)
    low.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.01)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(SMOOTH.get(key, 60)))
    # material with the bake target
    img = bpy.data.images.new(key + "_color", px, px, alpha=False)
    mat = bpy.data.materials.new(key)
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = img
    mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.85
    mat.node_tree.nodes.active = tex
    low.data.materials.append(mat)
    # BAKE high colour -> low
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 2
    sc.render.bake.use_selected_to_active = True
    sc.render.bake.cage_extrusion = ext * 0.02
    sc.render.bake.max_ray_distance = ext * 0.06
    sc.render.bake.margin = 4
    activate(low, [high])
    bpy.ops.object.bake(type="EMIT")
    img.filepath_raw = os.path.join(OUT, key + "_color.png")
    img.file_format = "PNG"
    img.save()
    bpy.data.objects.remove(high)
    # origin: base centre on the ground (z = 0), x/y centred on the footprint of the lowest 10% (the trunk foot)
    zs = [v.co.z for v in low.data.vertices]
    zmin = min(zs)
    zcut = zmin + 0.1 * (max(zs) - zmin)
    foot = [v.co for v in low.data.vertices if v.co.z <= zcut]
    cx = (min(c.x for c in foot) + max(c.x for c in foot)) / 2
    cy = (min(c.y for c in foot) + max(c.y for c in foot)) / 2
    low.data.transform(Matrix.Translation((-cx, -cy, -zmin)))
    st = stats(low)
    rep = {"key": key, "lab": model["lab"], "sources": sorted({i["mesh"] for i in info}), "raw_tris": raw, "remeshed_tris": remeshed,
           "budget": budget, "after": st, "texture_px": px, "vertex_colours": len(low.data.color_attributes)}
    shot = render(low, key) if a["render"] else None
    img.pack()
    img.filepath = "//" + key + "_color.png"  # packed; no absolute local path in the public repo
    for o in [o for o in bpy.data.objects if o != low]:
        bpy.data.objects.remove(o)
    for m in [m for m in bpy.data.materials if m != mat]:
        bpy.data.materials.remove(m)
    for im in [im for im in bpy.data.images if im != img]:
        bpy.data.images.remove(im)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BLENDS, key + ".blend"), compress=True, relative_remap=True)
    rep["render"] = os.path.basename(shot) if shot else None
    with open(os.path.join(OUT, key + ".json"), "w", encoding="utf-8") as f:
        json.dump(rep, f, indent=1)
    print("BUILT", json.dumps(rep))
    return rep


def render(ob, key):
    sc = bpy.context.scene
    sc.cycles.samples = 24
    sc.render.resolution_x = sc.render.resolution_y = 420
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w")
    w.node_tree.nodes["Background"].inputs["Color"].default_value = lin((170, 205, 235))
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    sc.world = w
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.2
    sun.rotation_euler = (math.radians(48), math.radians(6), math.radians(-35))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.angle = math.radians(35)
    sc.collection.objects.link(cam)
    sc.camera = cam
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, 0.01))
    ground = bpy.context.object
    gm = bpy.data.materials.new("ground")
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = lin((120, 168, 80))
    ground.data.materials.append(gm)
    st = stats(ob)
    h = st["size_roblox_xyz"][1]
    ext = max(st["size_roblox_xyz"])
    tgt = Vector((0, 0, h * 0.45))
    d = Vector((math.cos(math.radians(12)) * math.cos(math.radians(-70)), math.cos(math.radians(12)) * math.sin(math.radians(-70)),
                math.sin(math.radians(12))))
    cam.location = tgt + d * ext * 2.1
    cam.rotation_euler = (tgt - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(OUT, key + "_render.png")
    bpy.ops.render.render(write_still=True)
    return sc.render.filepath


def main():
    a = args()
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(BLENDS, exist_ok=True)
    with open(LAYOUTS, encoding="utf-8") as f:
        models = json.load(f)["models"]
    for m in models:
        if a["only"] and m["key"] not in a["only"].split(","):
            continue
        build(m, a)


main()
