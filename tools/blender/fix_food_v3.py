"""V3 food fix (owner 2026-12-14: leaves "too thick, looks more like banana"; the apple's white painted patch; ambers/orange tints ignored on
textured MeshParts so they show raw texture colour). Edits the published generate_mesh food in Blender, nothing new is drawn:

    python tools/blender/fetch_roblox_mesh.py --out build/food-v3-fix/orig <the 8 Generated.Food asset ids>
    blender -b --factory-startup -P tools/blender/fix_food_v3.py -- [--only berry_a,fruit_a]

Per food (build/food-v3-fix/orig/<assetId>/mesh_0.gltf + texture_0.png -> build/food-v3-fix/out/<key>.blend, .png, before/after renders):
  * leaf faces = faces whose texture colour at the face centre is leaf green; connected leaf islands are flattened toward their own mid plane
    (THIN x their thickness) and slightly narrowed, only on vertices that belong to leaf faces alone (the fruit body never moves);
  * berry_a (a blueberry has no leaf): leaf faces deleted, the hole filled and given the berry colour;
  * fruit_a: the white painted highlight patches in the texture are filled with the surrounding apple red (tools/food_v3_textures.py);
  * TINT: fruit_b and the ambers carried a colour in WorldGeneratedMeshes.Food.tint that a textured MeshPart ignores; the colour is
    multiplied into the texture instead (tools/food_v3_textures.py), so the pickup looks right wherever it is loaded.
"""
import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
ORIG = os.path.join(ROOT, "build", "food-v3-fix", "orig")
OUT = os.path.join(ROOT, "build", "food-v3-fix", "out")

FOODS = {
    "berry_a": {"asset": "99045170762079", "leaf": "delete"},
    "berry_b": {"asset": "139581304104090", "leaf": "keep"},  # raspberry: owner "fine"
    "fruit_a": {"asset": "129705634874362", "leaf": "thin"},
    "fruit_b": {"asset": "88917163545445", "leaf": "thin"},
    "egg_a": {"asset": "117479980654305", "leaf": "thin"},
    "egg_b": {"asset": "84298170121399", "leaf": "thin"},
    "amber_a": {"asset": "89498247826218", "leaf": "keep"},
    "amber_b": {"asset": "113390214356638", "leaf": "keep"},
}
THIN = .3     # leaf thickness kept
NARROW = .9   # leaf width kept (a touch slimmer, less "banana")


def args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = {"only": ",".join(FOODS)}
    for i in range(0, len(argv) - 1, 2):
        out[argv[i].lstrip("-")] = argv[i + 1]
    return out


def is_leaf(rgb):
    r, g, b = rgb
    return g > .25 and g > r * 1.25 and g > b * 1.2


def sample(img, w, h, uv):
    x = min(w - 1, max(0, int(uv[0] % 1 * w)))
    y = min(h - 1, max(0, int(uv[1] % 1 * h)))
    return img[y, x, :3]


def leaf_faces(ob, img):
    h, w = img.shape[:2]
    me = ob.data
    uvl = me.uv_layers.active.data
    out = set()
    for p in me.polygons:
        u = sum((uvl[li].uv for li in p.loop_indices), Vector((0, 0))) / p.loop_total
        if is_leaf(sample(img, w, h, u)):
            out.add(p.index)
    return out


def islands(bm, faces):
    faces = {bm.faces[i] for i in faces}
    seen, groups = set(), []
    for f in faces:
        if f in seen:
            continue
        stack, g = [f], []
        seen.add(f)
        while stack:
            c = stack.pop()
            g.append(c)
            for e in c.edges:
                for o in e.link_faces:
                    if o in faces and o not in seen:
                        seen.add(o)
                        stack.append(o)
        groups.append(g)
    return groups


def thin_leaves(ob, leaf):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    moved = 0
    for g in islands(bm, leaf):
        if len(g) < 4:
            continue
        verts = {v for f in g for v in f.verts}
        own = [v for v in verts if all(lf.index in leaf for lf in v.link_faces)]
        if len(own) < 4:
            continue
        co = np.array([v.co[:] for v in verts])
        c = co.mean(0)
        _, _, vt = np.linalg.svd(co - c)
        n = Vector(vt[2])          # thinnest axis: the leaf's thickness
        wdir = Vector(vt[1])       # width
        for v in own:
            d = v.co - Vector(c)
            v.co = v.co - n * d.dot(n) * (1 - THIN) - wdir * d.dot(wdir) * (1 - NARROW)
            moved += 1
    bm.to_mesh(ob.data)
    bm.free()
    return moved


def delete_leaves(ob, leaf):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.faces[i] for i in leaf], context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    edges = [e for e in bm.edges if e.is_boundary]
    filled = bmesh.ops.holes_fill(bm, edges=edges, sides=0)
    bm.to_mesh(ob.data)
    bm.free()
    return len(filled.get("faces", []))


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def main():
    a = args()
    os.makedirs(OUT, exist_ok=True)
    report = {}
    for key in a["only"].split(","):
        spec = FOODS[key]
        folder = os.path.join(ORIG, spec["asset"])
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=os.path.join(folder, "mesh_0.gltf"))
        ob = next(o for o in bpy.context.scene.objects if o.type == "MESH")
        ob.name = "Food_" + key
        tex_png = os.path.join(OUT, key + ".png")
        if not os.path.exists(tex_png):
            tex_png = os.path.join(folder, "texture_0.png")
        im = bpy.data.images.load(tex_png)
        img = np.array(im.pixels[:], dtype=np.float32).reshape(im.size[1], im.size[0], 4)
        before = tris(ob)
        leaf = leaf_faces(ob, img)
        info = {"asset": spec["asset"], "tris_before": before, "leaf_faces": len(leaf)}
        if spec["leaf"] == "thin":
            info["verts_moved"] = thin_leaves(ob, leaf)
        elif spec["leaf"] == "delete":
            info["hole_faces"] = delete_leaves(ob, leaf)
        info["tris_after"] = tris(ob)
        # material with the (fixed) texture, so the FBX export can embed it
        ob.data.materials.clear()
        m = bpy.data.materials.new("Food_" + key)
        m.use_nodes = True
        t = m.node_tree.nodes.new("ShaderNodeTexImage")
        t.image = im
        m.node_tree.links.new(t.outputs["Color"], m.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
        ob.data.materials.append(m)
        for attr in list(ob.data.color_attributes):
            ob.data.color_attributes.remove(attr)
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, key + ".blend"))
        report[key] = info
        print("FOOD", key, info)
    with open(os.path.join(OUT, "report.json"), "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)


main()
