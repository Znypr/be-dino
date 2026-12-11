"""BD-1390 follow-up: veg2_tree_flower without the turf disc and mushrooms at its foot (headless Blender 5.1, CPU).

    python tools/blender/fetch_roblox_mesh.py --out build/flower-disc/orig 77092440397911
    blender -b -P tools/blender/build_flower_tree_nodisc.py -- --orig build/flower-disc/orig/77092440397911 --out build/flower-disc/out [--probe 1]

Owner rule (2026-11-23): "no pots, no stone rings/ground discs at plant bases". The published flower tree (77092440397911, 1498 tris,
13 x 14 x 12.6 studs) stands on a green turf disc with a clay rim and red mushrooms. This script keeps the crown, the blossoms and the
trunk exactly as they are (same mesh, same UVs, the original baked texture), and:
  1. deletes the clutter loose parts (is_clutter): the turf top, the clay rim and the dark patches on it (top below DISC_Z), and the
     mushroom / grass clusters standing round the trunk (centre farther than TRUNK_R, top below STRETCH_TOP); roots stay;
  2. stretches the lowest part of the trunk/roots down to the old disc bottom, so the tree keeps its height (and its fit in the kit box)
     and the roots go straight into the ground;
  3. closes the foot from below with one flat, downward-facing bark plate on the ground plane (2D convex hull of the foot vertices;
     the foot edges are open soup edges, not closed loops). Renders cull back faces like Roblox, so an open surface would show as a
     see-through gap in the low foot views.
No vertex colours are exported (Roblox multiplies them with the texture). Writes <out>/veg2_tree_flower_v2.fbx (embedded texture,
global_scale 0.01 like build_volcano_rework.py), <out>/veg2_tree_flower_v2.json (before/after tris and size), before/after renders
<out>/render_{before,after}_{a,b,top}.png on a meadow-green ground; saves assets/blender/world/veg2_tree_flower_v2.blend.
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
NAME = "veg2_tree_flower_v2"
DISC_Z = -5.3       # loose parts whose top is below this are the disc, its rim and the dark patches on it
TRUNK_R = 2.75      # low parts centred farther than this from the trunk axis are mushrooms / grass (the roots sit within ~2.2)
STRETCH_TOP = -3.5  # trunk vertices below this are stretched down so the foot reaches the old bottom
GROUND_EPS = 0.3    # open edges this close to the new bottom are the foot rings that get closed


def args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = {"orig": "build/flower-disc/orig/77092440397911", "out": "build/flower-disc/out", "probe": 0, "size": 640, "samples": 32}
    for i in range(0, len(argv) - 1, 2):
        k = argv[i].lstrip("-")
        out[k] = int(argv[i + 1]) if k in ("probe", "size", "samples") else argv[i + 1]
    return out


def lin(c):
    def ch(v):
        v = v / 255
        return v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4
    return (ch(c[0]), ch(c[1]), ch(c[2]), 1.0)


def import_original(orig_dir):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(orig_dir, "mesh_0.gltf"))
    ob = [o for o in bpy.data.objects if o.type == "MESH"][0]
    img = bpy.data.images.load(os.path.join(orig_dir, "texture_0.png"))
    mat = bpy.data.materials.new(NAME)
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = img
    mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.45
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    return ob, img


def islands(bm, img):
    px = list(img.pixels)
    W, H = img.size
    uvl = bm.loops.layers.uv.active
    bm.faces.ensure_lookup_table()
    seen, out = set(), []
    for f in bm.faces:
        if f.index in seen:
            continue
        stack, isl = [f], []
        seen.add(f.index)
        while stack:
            cur = stack.pop()
            isl.append(cur)
            for e in cur.edges:
                for nf in e.link_faces:
                    if nf.index not in seen:
                        seen.add(nf.index)
                        stack.append(nf)
        col, n, zs = [0.0, 0.0, 0.0], 0, []
        for fa in isl:
            for lp in fa.loops:
                u, v = lp[uvl].uv
                i = (min(H - 1, max(0, int(v * H))) * W + min(W - 1, max(0, int(u * W)))) * 4
                for k in range(3):
                    col[k] += px[i + k]
                n += 1
                zs.append(lp.vert.co.z)
        xs = [lp.vert.co.x for fa in isl for lp in fa.loops]
        ys = [lp.vert.co.y for fa in isl for lp in fa.loops]
        out.append({"faces": isl, "tris": sum(len(fa.verts) - 2 for fa in isl), "zmin": min(zs), "zmax": max(zs),
                    "x": [round(min(xs), 2), round(max(xs), 2)], "y": [round(min(ys), 2), round(max(ys), 2)],
                    "rgb": [round(c / n, 2) for c in col]})
    return out


def stats(ob):
    me = ob.data
    me.calc_loop_triangles()
    co = [v.co for v in me.vertices]
    mn = [min(c[k] for c in co) for k in range(3)]
    mx = [max(c[k] for c in co) for k in range(3)]
    return {"tris": len(me.loop_triangles), "verts": len(me.vertices),
            "size_xyz_blender": [round(mx[k] - mn[k], 3) for k in range(3)],
            "size_roblox_xyz": [round(mx[0] - mn[0], 3), round(mx[2] - mn[2], 3), round(mx[1] - mn[1], 3)],
            "zmin": round(mn[2], 3), "zmax": round(mx[2], 3)}


def convex_hull_2d(pts):
    """Andrew's monotone chain; counter-clockwise, no repeated end point."""
    pts = sorted(set((round(x, 4), round(y, 4)) for x, y in pts))

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lower, upper = [], []
    for p in pts:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 0:
            lower.pop()
        lower.append(p)
    for p in reversed(pts):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 0:
            upper.pop()
        upper.append(p)
    return lower[:-1] + upper[:-1]


def is_clutter(p):
    """Disc / rim / dark patches (top below DISC_Z) and the mushroom + grass clusters around the trunk (centre farther than
    TRUNK_R from the axis, top below STRETCH_TOP). The root pieces lying close round the trunk stay."""
    if p["zmax"] < DISC_Z:
        return True
    cx, cy = (p["x"][0] + p["x"][1]) / 2, (p["y"][0] + p["y"][1]) / 2
    return math.hypot(cx, cy) > TRUNK_R and p["zmax"] < STRETCH_TOP


def boundary_count(bm):
    return sum(1 for e in bm.edges if e.is_boundary)


def rework(ob, img, probe):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    zbottom = min(v.co.z for v in bm.verts)
    parts = islands(bm, img)
    low = [p for p in parts if p["zmin"] < STRETCH_TOP]
    for p in sorted(low, key=lambda q: q["zmax"]):
        print("LOW", json.dumps({k: (round(v, 2) if isinstance(v, float) else v) for k, v in p.items() if k != "faces"}))
    if probe:
        bm.free()
        return {}
    drop = [p for p in parts if is_clutter(p)]
    keep_low = [p for p in low if not is_clutter(p)]
    boundary_before = boundary_count(bm)
    bmesh.ops.delete(bm, geom=list({f for p in drop for f in p["faces"]}), context="FACES")
    # stretch the trunk/root foot down to the old bottom: z in [foot, STRETCH_TOP] -> [zbottom, STRETCH_TOP]
    foot = min(v.co.z for v in bm.verts)
    scale = (STRETCH_TOP - zbottom) / (STRETCH_TOP - foot)
    for v in bm.verts:
        if v.co.z < STRETCH_TOP:
            v.co.z = STRETCH_TOP - (STRETCH_TOP - v.co.z) * scale
    # close the open boundaries at the foot (trunk/root bottoms that sat on the disc)
    uvl = bm.loops.layers.uv.active
    low_edges = [e for e in bm.edges if e.is_boundary and max(v.co.z for v in e.verts) < zbottom + GROUND_EPS]
    other_boundary = sum(1 for e in bm.edges if e.is_boundary) - len(low_edges)
    # the foot rings are open soup edges, not closed loops (holes_fill finds nothing), so the whole foot gets one flat bottom
    # plate on the ground plane: the 2D convex hull of the foot vertices, facing down, bark UV. It closes the trunk from below.
    foot_vs = [v for v in bm.verts if v.co.z < zbottom + 0.05]
    hull = convex_hull_2d([(v.co.x, v.co.y) for v in foot_vs])
    bark_uv = None
    for lp in foot_vs[0].link_loops:
        bark_uv = lp[uvl].uv.copy()
        break
    cap_vs = [bm.verts.new((x, y, zbottom)) for x, y in reversed(hull)]  # hull is counter-clockwise; reversed -> normal -z
    cap = bm.faces.new(cap_vs)
    caps = bmesh.ops.triangulate(bm, faces=[cap])["faces"]
    for f in caps:
        for lp in f.loops:
            lp[uvl].uv = bark_uv
    bm.to_mesh(ob.data)
    left = boundary_count(bm)
    bm.free()
    ob.data.update()
    return {"dropped_parts": len(drop), "dropped_tris": sum(p["tris"] for p in drop),
            "dropped": [{"tris": p["tris"], "z": [round(p["zmin"], 2), round(p["zmax"], 2)], "rgb": p["rgb"]} for p in drop],
            "trunk_parts_stretched": len(keep_low), "foot_z_before": round(foot, 3), "foot_z_after": round(zbottom, 3),
            "stretch_scale": round(scale, 3), "cap_faces": len(caps), "boundary_edges_original": boundary_before,
            "boundary_edges_at_foot_filled": len(low_edges), "boundary_edges_left_total": left,
            "boundary_edges_elsewhere_untouched": other_boundary}


def export(ob, path):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    for a in list(ob.data.color_attributes):
        ob.data.color_attributes.remove(a)
    bpy.ops.export_scene.fbx(
        filepath=path, use_selection=True, object_types={"MESH"}, apply_unit_scale=True, global_scale=0.01,
        axis_forward="-Z", axis_up="Y", colors_type="NONE", mesh_smooth_type="OFF", add_leaf_bones=False,
        path_mode="COPY", embed_textures=True)


def setup_scene():
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.render.image_settings.file_format = "PNG"
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w")
    w.node_tree.nodes["Background"].inputs["Color"].default_value = lin((170, 205, 235))  # meadow sky
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8
    sc.world = w
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.4
    sun.rotation_euler = (math.radians(48), math.radians(6), math.radians(-35))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.angle = math.radians(35)
    sc.collection.objects.link(cam)
    sc.camera = cam
    return sc, cam


def cull_backfaces(ob, on):
    """Render-only: back faces see-through, like Roblox (single-sided). An open surface then shows as a see-through gap."""
    nt = ob.active_material.node_tree
    out, bsdf = nt.nodes["Material Output"], nt.nodes["Principled BSDF"]
    if on:
        geo, tr, mix = nt.nodes.new("ShaderNodeNewGeometry"), nt.nodes.new("ShaderNodeBsdfTransparent"), nt.nodes.new("ShaderNodeMixShader")
        mix.name = "cull_mix"
        nt.links.new(geo.outputs["Backfacing"], mix.inputs[0])
        nt.links.new(bsdf.outputs[0], mix.inputs[1])
        nt.links.new(tr.outputs[0], mix.inputs[2])
        nt.links.new(mix.outputs[0], out.inputs["Surface"])
    else:
        mix = nt.nodes["cull_mix"]
        for nd in [mix] + [lk.from_node for lk in mix.inputs[0].links] + [lk.from_node for lk in mix.inputs[2].links]:
            nt.nodes.remove(nd)
        nt.links.new(bsdf.outputs[0], out.inputs["Surface"])


def render(ob, out, tag, size, samples):
    sc, cam = bpy.context.scene, bpy.context.scene.camera
    cull_backfaces(ob, True)
    sc.cycles.samples = samples
    sc.render.resolution_x = sc.render.resolution_y = size
    st = stats(ob)
    zmin, ext = st["zmin"], max(st["size_xyz_blender"])
    bpy.ops.mesh.primitive_plane_add(size=ext * 6, location=(0, 0, zmin + 0.02))  # ground a hair above the foot, like the game
    ground = bpy.context.object
    gm = bpy.data.materials.new("ground_meadow")
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = lin((120, 168, 80))
    gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
    ground.data.materials.append(gm)
    tgt = Vector((0, 0, zmin + st["size_xyz_blender"][2] * 0.4))
    paths = []
    for view, az, el, dist in (("a", -60, 22, 2.3), ("b", 120, 14, 2.3), ("foot", 30, 32, 1.2), ("footlow1", -30, 6, 1.0),
                               ("footlow2", 150, 6, 1.0)):
        d = Vector((math.cos(math.radians(el)) * math.cos(math.radians(az)),
                    math.cos(math.radians(el)) * math.sin(math.radians(az)), math.sin(math.radians(el))))
        t = tgt if not view.startswith("foot") else Vector((0, 0, zmin + 1.5))
        cam.location = t + d * ext * dist
        cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(out, "render_%s_%s.png" % (tag, view))
        bpy.ops.render.render(write_still=True)
        paths.append(sc.render.filepath)
    # no ground: the open-surface check from below/side (a hole would show the sky through the trunk)
    ground.hide_render = True
    d = Vector((math.cos(math.radians(-20)) * math.cos(math.radians(200)), math.cos(math.radians(-20)) * math.sin(math.radians(200)),
                math.sin(math.radians(-20))))
    t = Vector((0, 0, zmin + 1.5))
    cam.location = t + d * ext * 1.3
    cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(out, "render_%s_below.png" % tag)
    bpy.ops.render.render(write_still=True)
    paths.append(sc.render.filepath)
    bpy.data.objects.remove(ground)
    cull_backfaces(ob, False)
    return paths


def main():
    a = args()
    orig = os.path.abspath(a["orig"])
    out = os.path.abspath(a["out"])
    os.makedirs(out, exist_ok=True)
    ob, img = import_original(orig)
    ob.name = NAME
    before = stats(ob)
    if a["probe"]:
        rework(ob, img, True)
        print("BEFORE", json.dumps(before))
        return
    setup_scene()
    shots_before = render(ob, out, "before", a["size"], a["samples"])
    notes = rework(ob, img, False)
    after = stats(ob)
    export(ob, os.path.join(out, NAME + ".fbx"))
    shots_after = render(ob, out, "after", a["size"], a["samples"])
    img.pack()
    img.filepath = "//" + NAME + ".png"  # packed; no local absolute path in the public repo
    for o in [o for o in bpy.data.objects if o.type != "MESH"]:
        bpy.data.objects.remove(o)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "assets", "blender", "world", NAME + ".blend"), compress=True,
                                relative_remap=True)
    rep = {"name": NAME, "original": "77092440397911", "before": before, "after": after, "notes": notes,
           "renders": [os.path.basename(p) for p in shots_before + shots_after]}
    with open(os.path.join(out, NAME + ".json"), "w", encoding="utf-8") as f:
        json.dump(rep, f, indent=1)
    print("REWORK", json.dumps(rep))


main()
