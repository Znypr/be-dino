"""Vegetation HQ slice 1 (owner 2026-12-14: meadow kit "really low LOD ... too low poly, colours quite flat, not that immersive"; plus
"a colour palette for each biome, more variance ... reuse same models"): a tree, a bush and a fern for phones, from CC0 Poly Haven models.

    python tools/blender/fetch_polyhaven.py fern_02 jacaranda_tree searsia_lucida
    blender -b --factory-startup -P tools/blender/build_veg_hq.py -- [--only tree,bush,fern] [--samples 48]

Route (headless Blender 5.1, CPU; no code-drawn art: every pixel is a render of the CC0 photo-scanned models):
  * CARDS: the HQ crown (millions of real leaf triangles) is rendered from outside at a few spots with an orthographic camera into
    256 px cells: colour (lit by a uniform white sky, so leaves keep their own self-shadow depth, no sun direction baked in), and a
    tangent-space normal (OpenGL, the Roblox convention). A soft round mask cuts each cell into a leaf clump. Low mesh = k-means
    clusters of the HQ leaves, each one two crossed double-sided quads facing out of the crown, using a random cell.
  * CORE: a shrunken, decimated hull of the leaves, UV'd to an opaque darker clump cell, so the crown never reads see-through.
  * TRUNK (tree): the HQ trunk and branches decimated and baked (diffuse colour + normal) into its own 512 px map, its own MeshPart.
  * FERN: one Poly Haven fern variant kept as is (already ~2.4k tris of leaf cards), maps scaled to 512.
  * NEUTRAL leaves: leaf colour maps are desaturated and lifted, so SurfaceAppearance.Color (runtime-writable, unlike the maps) sets the
    hue per biome palette and per plant (src/shared/VegPalette.luau); bark keeps its colour.
Outputs build/veg-hq/out/<key>/ : <part>_color.png (RGBA), <part>_normal.png, <part>_rough.png, <key>.blend, preview.png, report.json.
"""
import json
import math
import os
import random
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "build", "veg-hq", "src")
OUT = os.path.join(ROOT, "build", "veg-hq", "out")
CELL = 256

# key -> source, wanted height in studs, clusters, triangle budget notes
MODELS = {
    "tree": {"src": "jacaranda_tree/jacaranda_tree_1k.gltf", "object": "jacaranda_tree_LOD0", "height": 17.0, "clusters": 150,
             "frame": 4.0, "trunk_tris": 1000, "core_tris": 120, "leaf_min": 0.4},
    "bush": {"src": "searsia_lucida/searsia_lucida_1k.gltf", "object": "searsia_lucida_b_LOD0", "height": 5.0, "clusters": 90, "frame": 4.0,
             "trunk_tris": 0, "core_tris": 120},
    "fern": {"src": "fern_02/fern_02_1k.gltf", "object": "fern_02_b", "height": 3.2},
}


def args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = {"only": "tree,bush,fern", "samples": 48}
    for i in range(0, len(argv) - 1, 2):
        k = argv[i].lstrip("-")
        out[k] = int(argv[i + 1]) if k == "samples" else argv[i + 1]
    return out


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def activate(ob, others=()):
    bpy.ops.object.select_all(action="DESELECT")
    for o in others:
        o.select_set(True)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_source(spec):
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, spec["src"]))
    keep = bpy.data.objects[spec["object"]]
    for ob in list(bpy.context.scene.objects):
        if ob != keep:
            bpy.data.objects.remove(ob, do_unlink=True)
    keep.parent = None
    # some Poly Haven materials keep the cut-out in the colour map's alpha without linking it (Cycles then renders the leaf card's
    # dark border): link it
    for slot in keep.material_slots:
        m = slot.material
        if not m:
            continue
        bsdf = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        img = next((n for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image and "diff" in n.image.name), None)
        tex_dir = os.path.join(SRC, os.path.dirname(spec["src"]), "textures")
        alpha_png = next((os.path.join(tex_dir, f) for f in os.listdir(tex_dir) if "alpha" in f.lower()), None)
        if bsdf and img and alpha_png:
            a_node = m.node_tree.nodes.new("ShaderNodeTexImage")
            a_node.image = bpy.data.images.load(alpha_png, check_existing=True)
            a_node.image.colorspace_settings.name = "Non-Color"
            if img.inputs[0].is_linked:
                m.node_tree.links.new(img.inputs[0].links[0].from_socket, a_node.inputs[0])
            m.node_tree.links.new(a_node.outputs["Color"], bsdf.inputs["Alpha"])
    # apply transforms, base centre at the origin, scale to the wanted height (1 Blender unit = 1 stud for the exporter)
    activate(keep)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    co = np.array([v.co[:] for v in keep.data.vertices])
    lo, hi = co.min(0), co.max(0)
    s = spec["height"] / (hi[2] - lo[2])
    keep.data.transform(Matrix.Translation(Vector((-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, -lo[2]))))
    keep.data.transform(Matrix.Scale(s, 4))
    keep.data.update()
    return keep


def split_by_material(ob):
    activate(ob)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.separate(type="MATERIAL")
    bpy.ops.object.mode_set(mode="OBJECT")
    parts = {}
    for o in bpy.context.selected_objects:
        name = o.data.materials[0].name if o.data.materials else o.name
        parts[name] = o
    return parts


def face_centres(ob):
    me = ob.data
    n = len(me.polygons)
    c = np.empty(n * 3)
    me.polygons.foreach_get("center", c)
    a = np.empty(n)
    me.polygons.foreach_get("area", a)
    return c.reshape(n, 3), a


def kmeans(points, weights, k, iters=12, seed=3):
    rng = np.random.default_rng(seed)
    idx = rng.choice(len(points), size=min(len(points), 60000), replace=False, p=weights / weights.sum())
    pts = points[idx]
    cent = pts[rng.choice(len(pts), k, replace=False)]
    for _ in range(iters):
        d = ((pts[:, None, :] - cent[None, :, :]) ** 2).sum(-1)
        lab = d.argmin(1)
        for j in range(k):
            m = pts[lab == j]
            if len(m):
                cent[j] = m.mean(0)
    d = ((pts[:, None, :] - cent[None, :, :]) ** 2).sum(-1)
    lab = d.argmin(1)
    radius = np.array([np.sqrt(np.percentile(((pts[lab == j] - cent[j]) ** 2).sum(-1), 80)) if (lab == j).sum() > 3 else 0 for j in range(k)])
    return cent, radius, pts


# ---------- rendering the leaf clump cells ----------

def setup_render(samples):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.render.film_transparent = True
    sc.render.resolution_x = sc.render.resolution_y = CELL
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("sky") if not sc.world else sc.world
    sc.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (1, 1, 1, 1)
    bg.inputs[1].default_value = 1.0


def alpha_socket(mat):
    for n in mat.node_tree.nodes:
        if n.type == "BSDF_PRINCIPLED" and n.inputs["Alpha"].is_linked:
            return n.inputs["Alpha"].links[0].from_socket
    return None


def make_normal_material(src):
    """Camera-space normal as emission (x right, y up, z to the camera) with the source alpha cut: a tangent-space map for a card that
    faces the camera."""
    m = bpy.data.materials.new(src.name + "_nrm")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    # copy the alpha source image node
    a_src = alpha_socket(src)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    flip = nt.nodes.new("ShaderNodeVectorMath")
    flip.operation = "SCALE"
    sign = nt.nodes.new("ShaderNodeMath")
    sign.operation = "MULTIPLY_ADD"  # backfacing ? -1 : 1  ->  bf * -2 + 1
    sign.inputs[1].default_value = -2
    sign.inputs[2].default_value = 1
    nt.links.new(geo.outputs["Backfacing"], sign.inputs[0])
    nt.links.new(geo.outputs["Normal"], flip.inputs[0])
    nt.links.new(sign.outputs[0], flip.inputs["Scale"])
    vt = nt.nodes.new("ShaderNodeVectorTransform")
    vt.vector_type = "NORMAL"
    vt.convert_from = "WORLD"
    vt.convert_to = "CAMERA"
    nt.links.new(flip.outputs[0], vt.inputs[0])
    # Blender camera space looks down -Z; a normal facing the camera has z < 0 here, so flip z (and keep x right, y up)
    fz = nt.nodes.new("ShaderNodeVectorMath")
    fz.operation = "MULTIPLY"
    fz.inputs[1].default_value = (1, 1, -1)
    nt.links.new(vt.outputs[0], fz.inputs[0])
    sc_ = nt.nodes.new("ShaderNodeVectorMath")
    sc_.operation = "MULTIPLY_ADD"
    sc_.inputs[1].default_value = (.5, .5, .5)
    sc_.inputs[2].default_value = (.5, .5, .5)
    nt.links.new(fz.outputs[0], sc_.inputs[0])
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(sc_.outputs[0], em.inputs["Color"])
    mix = nt.nodes.new("ShaderNodeMixShader")
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    if a_src is not None:
        img_node = a_src.node
        copy = nt.nodes.new("ShaderNodeTexImage")
        copy.image = img_node.image
        uv = nt.nodes.new("ShaderNodeUVMap")
        nt.links.new(uv.outputs[0], copy.inputs[0])
        nt.links.new(copy.outputs[a_src.name], mix.inputs[0])
    else:
        mix.inputs[0].default_value = 1
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    return m


def ortho_camera():
    cam = bpy.data.cameras.new("cell")
    cam.type = "ORTHO"
    ob = bpy.data.objects.new("cell", cam)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.scene.camera = ob
    return ob


def aim(cam_ob, target, direction, size, depth):
    d = Vector(direction).normalized()
    cam_ob.location = Vector(target) + d * (depth + 1)
    cam_ob.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    cam_ob.data.ortho_scale = size
    cam_ob.data.clip_start = 1
    cam_ob.data.clip_end = 1 + depth * 2


def render_to(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def render_cells(objs, centre, cent, radius, folder, samples, n_cells=4, frame=2.4):
    """Render n_cells clumps (colour + normal) from cluster spots on the crown's outer side."""
    setup_render(samples)
    cam = ortho_camera()
    outward = cent - centre
    score = np.linalg.norm(outward, axis=1) + cent[:, 2] * .3
    order = np.argsort(-score)
    picks = [order[i] for i in np.linspace(0, len(order) // 3, n_cells).astype(int)]
    originals = {o: [s.material for s in o.material_slots] for o in objs}
    normal_mats = {}
    files = []
    for i, j in enumerate(picks):
        d = outward[j] / (np.linalg.norm(outward[j]) + 1e-6)
        size = float(radius[j] * frame)
        aim(cam, cent[j], d, size, size * .6)
        c_path = os.path.join(folder, f"cell{i}_c.png")
        render_to(c_path)
        for o in objs:
            for s in o.material_slots:
                if s.material and s.material.name not in normal_mats:
                    normal_mats[s.material.name] = make_normal_material(s.material)
                if s.material:
                    s.material = normal_mats[s.material.name]
        n_path = os.path.join(folder, f"cell{i}_n.png")
        render_to(n_path)
        for o in objs:
            for s, m in zip(o.material_slots, originals[o]):
                s.material = m
        files.append((c_path, n_path, size))
    bpy.data.objects.remove(cam, do_unlink=True)
    return files


# ---------- low mesh building ----------

def card_mesh(name, cent, radius, centre, cells_uv, core_uv_rect, core_pts, core_tris, seed=5, card_scale=2.0, core_shrink=.6):
    """Two crossed double-sided quads per cluster + a dark core hull."""
    rng = random.Random(seed)
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")

    def quad(c, right, up, rect):
        u0, v0, u1, v1 = rect
        vs = [bm.verts.new(c + (-right - up)), bm.verts.new(c + (right - up)), bm.verts.new(c + (right + up)), bm.verts.new(c + (-right + up))]
        uvs = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
        f = bm.faces.new(vs)
        for lp, uv in zip(f.loops, uvs):
            lp[uvl].uv = uv
        back = bm.faces.new([bm.verts.new(v.co) for v in reversed(vs)])  # double-sided: a reversed copy on its own verts
        for lp, uv in zip(back.loops, list(reversed(uvs))):
            lp[uvl].uv = uv

    for j in range(len(cent)):
        r = float(radius[j])
        if r <= 0:
            continue
        c = Vector(cent[j])
        out = (c - Vector(centre))
        out.z *= .6
        out = (out.normalized() + Vector((0, 0, .5))).normalized()
        ref = Vector((0, 0, 1)) if abs(out.z) < .9 else Vector((1, 0, 0))
        right = out.cross(ref).normalized()
        up = right.cross(out).normalized()
        ang = rng.uniform(0, math.tau)
        right, up = right * math.cos(ang) + up * math.sin(ang), up * math.cos(ang) - right * math.sin(ang)
        s = r * card_scale
        rect = cells_uv[rng.randrange(len(cells_uv))]
        quad(c, right * s, up * s, rect)
        # second card: turned 90 degrees about the clump's up so the clump has volume from the side
        right2 = out * s
        quad(c, right2 * .85, up * s * .85, cells_uv[rng.randrange(len(cells_uv))])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    cards = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(cards)

    # core: convex hull of the clump centres pulled in, decimated to core_tris
    bm = bmesh.new()
    cc = Vector(centre)
    for p in core_pts:
        bm.verts.new(cc + (Vector(p) - cc) * core_shrink)
    bmesh.ops.convex_hull(bm, input=bm.verts)
    cme = bpy.data.meshes.new(name + "_core")
    bm.to_mesh(cme)
    bm.free()
    core = bpy.data.objects.new(name + "_core", cme)
    bpy.context.scene.collection.objects.link(core)
    if tris(core) > core_tris:
        mod = core.modifiers.new("dec", "DECIMATE")
        mod.ratio = core_tris / tris(core)
        activate(core)
        bpy.ops.object.modifier_apply(modifier="dec")
    u0, v0, u1, v1 = core_uv_rect
    core.data.uv_layers.new(name="UVMap")
    activate(core)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.sphere_project()
    bpy.ops.object.mode_set(mode="OBJECT")
    for lp in core.data.uv_layers[0].data:
        lp.uv = (u0 + (u1 - u0) * lp.uv[0], v0 + (v1 - v0) * lp.uv[1])
    activate(cards, [core])
    bpy.ops.object.join()
    cards.name = name
    return cards


def bake_trunk(high_objs, budget, folder, samples):
    """Decimate a copy of trunk + branches to the budget, smart-UV it and bake colour + normal from the HQ into 512 px maps."""
    activate(high_objs[0], high_objs[1:])
    bpy.ops.object.duplicate()
    bpy.ops.object.join()
    low = bpy.context.active_object
    low.name = "Trunk"
    # thousands of loose twigs cannot collapse below a few tris each: keep only the trunk and the big limbs (loose pieces longer than
    # 15% of the tree height); the cards hide where the small twigs were
    bm = bmesh.new()
    bm.from_mesh(low.data)
    height = max(v.co.z for v in bm.verts)
    seen, drop = set(), []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack, group = [v], []
        seen.add(v.index)
        while stack:
            cur = stack.pop()
            group.append(cur)
            for e in cur.link_edges:
                o = e.other_vert(cur)
                if o.index not in seen:
                    seen.add(o.index)
                    stack.append(o)
        co = np.array([g.co[:] for g in group])
        if (co.max(0) - co.min(0)).max() < .15 * height:
            drop.extend(group)
    bmesh.ops.delete(bm, geom=drop, context="VERTS")
    bm.to_mesh(low.data)
    bm.free()
    print("trunk pieces kept, tris", tris(low))
    # a plain collapse turns thin open bark tubes into slivers: voxel-remesh into one closed volume first (limbs thinner than a voxel
    # drop out, the cards cover them), then collapse
    activate(low)
    # the scanned bark is an open shell: give it thickness so the voxel remesh sees a closed volume
    so = low.modifiers.new("solid", "SOLIDIFY")
    so.thickness = height * .008
    so.offset = -1
    bpy.ops.object.modifier_apply(modifier="solid")
    rm = low.modifiers.new("remesh", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = height / 240
    bpy.ops.object.modifier_apply(modifier="remesh")
    # slightly chunkier limbs: thin real-world stems vanish at game distance on a phone screen
    inf = low.modifiers.new("inflate", "DISPLACE")
    inf.strength = height * .006
    bpy.ops.object.modifier_apply(modifier="inflate")
    print("trunk after remesh, tris", tris(low))
    mod = low.modifiers.new("dec", "DECIMATE")
    mod.ratio = min(1.0, budget / max(1, tris(low)))
    bpy.ops.object.modifier_apply(modifier="dec")
    for m in list(low.data.materials):
        pass
    low.data.materials.clear()
    for uv in list(low.data.uv_layers):
        low.data.uv_layers.remove(uv)
    low.data.uv_layers.new(name="UVMap")
    activate(low)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=.02)
    bpy.ops.object.mode_set(mode="OBJECT")
    bake_mat = bpy.data.materials.new("trunk_bake")
    bake_mat.use_nodes = True
    low.data.materials.append(bake_mat)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = max(8, samples // 4)
    results = {}
    for kind in ("DIFFUSE", "NORMAL"):
        img = bpy.data.images.new("trunk_" + kind.lower(), 512, 512, alpha=False)
        if kind == "NORMAL":
            img.colorspace_settings.name = "Non-Color"
        node = bake_mat.node_tree.nodes.new("ShaderNodeTexImage")
        node.image = img
        bake_mat.node_tree.nodes.active = node
        activate(low, high_objs)
        kw = dict(type=kind, use_selected_to_active=True, cage_extrusion=.08, margin=6)
        if kind == "DIFFUSE":
            kw["pass_filter"] = {"COLOR"}
        bpy.ops.object.bake(**kw)
        path = os.path.join(folder, "trunk_" + ("color" if kind == "DIFFUSE" else "normal") + ".png")
        img.filepath_raw = path
        img.file_format = "PNG"
        img.save()
        results[kind] = path
        bake_mat.node_tree.nodes.remove(node)
    return low, results


def finish_material(ob, color_png, normal_png, alpha):
    """Preview material: the exported maps (so preview.png shows what Roblox gets)."""
    ob.data.materials.clear()
    m = bpy.data.materials.new(ob.name + "_mat")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(color_png, check_existing=False)
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    if alpha:
        nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    nrm = nt.nodes.new("ShaderNodeTexImage")
    nrm.image = bpy.data.images.load(normal_png, check_existing=False)
    nrm.image.colorspace_settings.name = "Non-Color"
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(nrm.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Roughness"].default_value = .8
    ob.data.materials.append(m)


def smooth(ob, deg=60):
    activate(ob)
    try:
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(deg))
    except Exception:  # noqa: BLE001
        bpy.ops.object.shade_smooth()


def write_json(path, data):
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2)


def build_cards_model(key, spec, a):
    folder = os.path.join(OUT, key)
    os.makedirs(folder, exist_ok=True)
    reset()
    src = import_source(spec)
    parts = split_by_material(src)
    leaf_objs = [o for n, o in parts.items() if "leaves" in n]
    wood_objs = [o for n, o in parts.items() if "leaves" not in n]
    lc = np.concatenate([face_centres(o)[0] for o in leaf_objs])
    la = np.concatenate([face_centres(o)[1] for o in leaf_objs])
    if spec.get("leaf_min"):
        # trees: no cards on the lowest leaves, so the crown sits up on a visible trunk instead of reading as a bush
        z0, z1 = lc[:, 2].min(), lc[:, 2].max()
        keep = lc[:, 2] >= z0 + spec["leaf_min"] * (z1 - z0)
        lc, la = lc[keep], la[keep]
    centre = lc.mean(0)
    centre[2] = np.percentile(lc[:, 2], 55)
    cent, radius, pts = kmeans(lc, la, spec["clusters"])
    cells = render_cells(leaf_objs + wood_objs, centre, cent, radius, folder, a["samples"], frame=spec.get("frame", 2.4))
    report = {"key": key, "source": spec["src"], "license": "CC0 (Poly Haven)", "cells": [os.path.basename(c[0]) for c in cells]}
    trunk = None
    if spec["trunk_tris"]:
        # the low trunk comes from the thick "trunk" material only; thin branch networks shred when collapsed to ~1k tris
        thick = [o for n, o in parts.items() if "trunk" in n] or wood_objs
        trunk, maps = bake_trunk(thick, spec["trunk_tris"], folder, a["samples"])
        report["trunk_maps"] = {k: os.path.basename(v) for k, v in maps.items()}
    # 2x2 atlas: cells 0-2 cards; cell 3 = the core (composited opaque over dark leaf green in post)
    half = .5
    cells_uv = [(0, half, half, 1), (half, half, 1, 1), (0, 0, half, half)]
    core_rect = (half + .05, .05, 1 - .05, half - .05)
    crown = card_mesh("Crown", cent, radius, centre, cells_uv, core_rect, cent, spec["core_tris"])
    for o in leaf_objs + wood_objs:
        o.hide_render = True
        o.hide_set(True)
    smooth(crown, 180)
    report["tris"] = {"Crown": tris(crown)}
    if trunk:
        smooth(trunk, 60)
        report["tris"]["Trunk"] = tris(trunk)
    report["size"] = [round(v, 2) for v in crown.dimensions]
    report["cell_sizes"] = [round(c[2], 2) for c in cells]
    write_json(os.path.join(folder, "report.json"), report)
    for o in leaf_objs + wood_objs:
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(folder, key + ".blend"))
    print("BUILT", key, report["tris"])


def build_fern(key, spec, a):
    folder = os.path.join(OUT, key)
    os.makedirs(folder, exist_ok=True)
    reset()
    ob = import_source(spec)
    ob.name = "Fern"
    report = {"key": key, "source": spec["src"], "license": "CC0 (Poly Haven)", "tris": {"Fern": tris(ob)},
              "size": [round(v, 2) for v in ob.dimensions]}
    # phone budget: the frond strips are finely cut for their curve; dissolve near-flat edges, then collapse to half the cap (the
    # double-sided copy below doubles it)
    activate(ob)
    mod = ob.modifiers.new("planar", "DECIMATE")
    mod.decimate_type = "DISSOLVE"
    mod.angle_limit = math.radians(7)
    mod.delimit = {"UV"}
    bpy.ops.object.modifier_apply(modifier="planar")
    mod = ob.modifiers.new("tri", "TRIANGULATE")
    bpy.ops.object.modifier_apply(modifier="tri")
    if tris(ob) > spec.get("tris", 1200):
        mod = ob.modifiers.new("dec", "DECIMATE")
        mod.ratio = spec.get("tris", 1200) / tris(ob)
        bpy.ops.object.modifier_apply(modifier="dec")
    # double-sided: Roblox culls back faces unless DoubleSided; add reversed copies when the source is single-sided
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.duplicate()
    bpy.ops.mesh.flip_normals()
    bpy.ops.object.mode_set(mode="OBJECT")
    report["tris"]["Fern"] = tris(ob)
    write_json(os.path.join(folder, "report.json"), report)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(folder, key + ".blend"))
    print("BUILT", key, report["tris"])


if __name__ == "__main__":
    a = args()
    for key in a["only"].split(","):
        spec = MODELS[key]
        if key == "fern":
            build_fern(key, spec, a)
        else:
            build_cards_model(key, spec, a)
