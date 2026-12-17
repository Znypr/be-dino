"""Stylised clump trees (owner 2026-12-14): the kit trees read "too geometric and symmetric", the HQ leaf-card tree "too detailed, the
leaves looked pixelated". In between: the crown is a few soft leaf CLUMPS that sit where the real tree's leaf masses are (so the shape
is as uneven as a real tree), with a soft painted surface (light top, shaded underside and creases, two greens, scalloped leaf-mass
bumps in the normal map) instead of photo leaves. Trunk = the real trunk and big limbs as one solid low mesh, painted to match.

    python tools/blender/fetch_polyhaven.py jacaranda_tree
    blender -b --factory-startup -P tools/blender/build_veg_clump.py -- [--only a,b,c] [--samples 32]

Route: k-means clusters of the CC0 Poly Haven leaf triangles -> one metaball per cluster (radius from the cluster spread) -> mesh ->
voxel remesh -> big soft noise lumps -> decimate to the budget -> smart UV -> bake a painted colour (emission bake of a height gradient,
two-green noise and ambient occlusion) and a tangent normal (bump from Voronoi leaf masses) into 512 px maps.
Outputs build/veg-hq/clump/<key>/ : crown_color.png, crown_normal.png, trunk_color.png, trunk_normal.png, <key>.blend, report.json.
"""
import json
import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_veg_hq as hq  # noqa: E402

OUT = os.path.join(hq.ROOT, "build", "veg-hq", "clump")
BASE = {"src": "jacaranda_tree/jacaranda_tree_1k.gltf", "object": "jacaranda_tree_LOD0", "height": 17.0}
# key -> clusters, ball size (x cluster spread), lump strength (x height), crown triangle budget, lowest leaf share kept out
VARIANTS = {
    "a": {"clusters": 16, "ball": 1.75, "lump": .025, "tris": 1200, "leaf_min": .4, "cards": 0, "what": "soft clumps, plain"},
    "b": {"clusters": 30, "ball": 1.9, "lump": .02, "tris": 2000, "leaf_min": .38, "cards": 0, "scallop": .045, "voxel": 110,
          "smooth": 2, "what": "scalloped leaf masses, no cards"},
    # owner 2026-12-14 picked B; b2 = B without the crumpled shards: bigger, rounder leaf masses, finer voxels, smoothed after the scallop
    "b2": {"clusters": 30, "ball": 1.6, "lump": .008, "tris": 2400, "leaf_min": .38, "cards": 0, "puffs": 5,
           "voxel": 120, "smooth": 3, "smooth_factor": .5, "what": "B polished: rounded leaf-mass puffs"},
    "c": {"clusters": 22, "ball": 1.8, "lump": .03, "tris": 1000, "leaf_min": .42, "cards": 220, "card": .16,
          "what": "soft clumps + leaf cluster cards"},
}
LEAF_LO, LEAF_HI, LEAF_ALT = (.035, .09, .025), (.30, .50, .11), (.36, .44, .07)
BARK_LO, BARK_HI = (.10, .06, .035), (.30, .2, .12)


def args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = {"only": ",".join(VARIANTS), "samples": 32}
    for i in range(0, len(argv) - 1, 2):
        k = argv[i].lstrip("-")
        out[k] = int(argv[i + 1]) if k == "samples" else argv[i + 1]
    return out


def crown_from_clusters(cent, radius, height, spec):
    mb = bpy.data.metaballs.new("crown_mb")
    mb.resolution = height / 45
    mb.render_resolution = height / 45
    mb.threshold = .6
    rng = np.random.default_rng(7)
    for c, r in zip(cent, radius):
        if r <= 0:
            continue
        el = mb.elements.new(type="BALL")
        el.co = c
        el.radius = r * spec["ball"]
        # puffs: smaller balls on the clump's upper/outer surface = rounded leaf masses (no creases, unlike a displacement)
        for _ in range(spec.get("puffs", 0)):
            d = rng.normal(size=3)
            d[2] = abs(d[2]) * .8 + .2
            d /= np.linalg.norm(d)
            p = mb.elements.new(type="BALL")
            p.co = c + d * r * spec["ball"] * .55
            p.radius = r * spec["ball"] * rng.uniform(.38, .55)
    ob = bpy.data.objects.new("Crown", mb)
    bpy.context.collection.objects.link(ob)
    hq.activate(ob)
    bpy.ops.object.convert(target="MESH")
    ob = bpy.context.active_object
    ob.name = "Crown"
    rm = ob.modifiers.new("remesh", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = height / spec.get("voxel", 70)
    bpy.ops.object.modifier_apply(modifier="remesh")
    tex = bpy.data.textures.new("lumps", "CLOUDS")
    tex.noise_scale = height * .09
    dp = ob.modifiers.new("lumps", "DISPLACE")
    dp.texture = tex
    dp.strength = height * spec["lump"]
    bpy.ops.object.modifier_apply(modifier="lumps")
    if spec.get("scallop"):
        # Voronoi F1 is low at cell centres and high at the borders: pushing borders in leaves a rounded bump per cell = a leaf mass
        vt = bpy.data.textures.new("scallop", "VORONOI")
        vt.noise_scale = height * spec.get("scallop_scale", .055)
        vt.distance_metric = "DISTANCE"
        sc = ob.modifiers.new("scallop", "DISPLACE")
        sc.texture = vt
        sc.mid_level = 0
        sc.strength = -height * spec["scallop"]
        bpy.ops.object.modifier_apply(modifier="scallop")
    sm = ob.modifiers.new("smooth", "SMOOTH")
    sm.iterations = spec.get("smooth", 6)
    sm.factor = spec.get("smooth_factor", .5)
    bpy.ops.object.modifier_apply(modifier="smooth")
    dec = ob.modifiers.new("dec", "DECIMATE")
    dec.ratio = min(1.0, spec["tris"] / max(1, hq.tris(ob)))
    bpy.ops.object.modifier_apply(modifier="dec")
    return ob


def leaf_sprite(folder, samples, seed=11):
    """A 512 x 256 atlas of two stylised leaf clusters, modelled in Blender (7-9 big folded leaves each) and rendered top-down with alpha.
    Big leaves on purpose: on a 2-stud card each leaf is a few hundred pixels, so nothing reads pixelated."""
    import bmesh
    import random
    rnd = random.Random(seed)
    hq.reset()
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.render.film_transparent = True
    sc.render.resolution_x, sc.render.resolution_y = 512, 256
    sc.view_settings.view_transform = "Standard"
    # flat white sky only: the sprite keeps the leaf colours (+ soft overlap shade); the crown's normals do the lighting in game
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    sc.world = world

    def leaf(name, length, width, colour):
        bm = bmesh.new()
        n = 9
        right, left = [], []
        for i in range(n + 1):
            y = i / n
            w = width * math.sin(math.pi * min(1, y * 1.08)) ** .75
            right.append(bm.verts.new((w, y * length, w * .35)))
            left.append(bm.verts.new((-w, y * length, w * .35)))
        mid = [bm.verts.new((0, (i / n) * length, 0)) for i in range(n + 1)]
        for i in range(n):
            bm.faces.new((mid[i], right[i], right[i + 1], mid[i + 1]))
            bm.faces.new((mid[i], mid[i + 1], left[i + 1], left[i]))
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(name, me)
        sc.collection.objects.link(ob)
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        b = m.node_tree.nodes.get("Principled BSDF")
        b.inputs["Base Color"].default_value = (*colour, 1)
        b.inputs["Roughness"].default_value = .7
        ob.data.materials.append(m)
        for p in ob.data.polygons:
            p.use_smooth = True
        return ob

    shades = [LEAF_HI, LEAF_ALT, tuple(c * .85 for c in LEAF_HI), tuple(c * 1.1 for c in LEAF_HI)]
    for cx in (-1.0, 1.0):
        count = rnd.randint(7, 9)
        for i in range(count):
            ang = i / count * math.tau + rnd.uniform(-.3, .3)
            ln = rnd.uniform(.55, .85)
            ob = leaf(f"leaf{cx}_{i}", ln, ln * rnd.uniform(.28, .38), rnd.choice(shades))
            ob.location = (cx + math.cos(ang) * .08, math.sin(ang) * .08, rnd.uniform(0, .05))
            ob.rotation_euler = (rnd.uniform(-.25, .25), rnd.uniform(-.25, .25), ang - math.pi / 2)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 4.0
    cam.location = (0, 0, 5)
    sc.collection.objects.link(cam)
    sc.camera = cam
    path = os.path.join(folder, "fringe_color.png")
    sc.render.filepath = path
    sc.render.image_settings.color_mode = "RGBA"
    bpy.ops.render.render(write_still=True)
    return path


def fringe_cards(crown, count, size, seed=5):
    """`count` double-sided leaf-cluster cards on the crown surface, tilted out of it, each using one of the two atlas halves."""
    import bmesh
    import random
    from mathutils import Vector
    rnd = random.Random(seed)
    me = crown.data
    faces = list(me.polygons)
    weights = [f.area for f in faces]
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    for _ in range(count):
        f = rnd.choices(faces, weights)[0]
        n = Vector(f.normal)
        p = Vector(f.center) + n * size * .15
        # the card faces mostly outward, tilted at random; up = a random tangent
        tilt = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))) * .55
        fn = (n + tilt).normalized()
        t = fn.orthogonal().normalized()
        t.rotate(__import__("mathutils").Quaternion(fn, rnd.uniform(0, math.tau)))
        b = fn.cross(t).normalized()
        s = size * rnd.uniform(.75, 1.25)
        corners = [p + (t * x + b * y) * s * .5 for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        half = rnd.randrange(2)
        uvs = [(half * .5, 0), (half * .5 + .5, 0), (half * .5 + .5, 1), (half * .5, 1)]
        for flip in (False, True):
            vs = [bm.verts.new(c) for c in corners]
            order = [0, 1, 2, 3] if not flip else [3, 2, 1, 0]
            face = bm.faces.new([vs[i] for i in order])
            for loop, i in zip(face.loops, order):
                loop[uvl].uv = uvs[i]
    out = bpy.data.meshes.new("Fringe")
    bm.to_mesh(out)
    bm.free()
    ob = bpy.data.objects.new("Fringe", out)
    bpy.context.collection.objects.link(ob)
    # the classic stylised-foliage trick: cards take the crown's normals, so they shade like the crown volume and never read as flat stickers
    dt = ob.modifiers.new("crown_normals", "DATA_TRANSFER")
    dt.object = crown
    dt.use_loop_data = True
    dt.data_types_loops = {"CUSTOM_NORMAL"}
    dt.loop_mapping = "POLYINTERP_NEAREST"
    hq.activate(ob)
    bpy.ops.object.modifier_apply(modifier="crown_normals")
    return ob


def fringe_material(path):
    m = bpy.data.materials.new("fringe_preview")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = .8
    img = nt.nodes.new("ShaderNodeTexImage")
    img.image = bpy.data.images.load(path, check_existing=False)
    nt.links.new(img.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(img.outputs["Alpha"], bsdf.inputs["Alpha"])
    return m


def uv(ob):
    for layer in list(ob.data.uv_layers):
        ob.data.uv_layers.remove(layer)
    ob.data.uv_layers.new(name="UVMap")
    hq.activate(ob)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=.03)
    bpy.ops.object.mode_set(mode="OBJECT")


def trim_trunk(trunk, crown, height):
    """Thicker limbs, and no branch tip poking out of the crown: above the crown's base, trunk vertices outside the crown go."""
    import bmesh
    from mathutils.bvhtree import BVHTree
    hq.activate(trunk)
    inf = trunk.modifiers.new("inflate", "DISPLACE")
    inf.strength = height * .008
    bpy.ops.object.modifier_apply(modifier="inflate")
    bm_c = bmesh.new()
    bm_c.from_mesh(crown.data)
    tree = BVHTree.FromBMesh(bm_c)
    zmin = min(v.co.z for v in crown.data.vertices)
    bm = bmesh.new()
    bm.from_mesh(trunk.data)
    drop = []
    for v in bm.verts:
        if v.co.z <= zmin + height * .04:
            continue
        hit = tree.find_nearest(v.co)
        if hit[0] is not None and (v.co - hit[0]).dot(hit[1]) > 0:
            drop.append(v)
    bmesh.ops.delete(bm, geom=drop, context="VERTS")
    bm.to_mesh(trunk.data)
    bm.free()
    bm_c.free()


def paint_material(name, lo, hi, alt, height, bump_scale, ao_dist):
    """Emission = height gradient lo->hi, mixed with alt by soft noise, times ambient occlusion; normal = bump of Voronoi masses."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(geo.outputs["Position"], sep.inputs[0])
    div = nt.nodes.new("ShaderNodeMath")
    div.operation = "DIVIDE"
    div.inputs[1].default_value = height
    nt.links.new(sep.outputs["Z"], div.inputs[0])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = .4
    ramp.color_ramp.elements[0].color = (*lo, 1)
    ramp.color_ramp.elements[1].position = 1.0
    ramp.color_ramp.elements[1].color = (*hi, 1)
    nt.links.new(div.outputs[0], ramp.inputs[0])
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 6.0 / height
    noise.inputs["Detail"].default_value = 2.0
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.inputs["B"].default_value = (*alt, 1)
    fac = nt.nodes.new("ShaderNodeMapRange")
    fac.inputs["From Min"].default_value = .48
    fac.inputs["From Max"].default_value = .6
    nt.links.new(noise.outputs["Fac"], fac.inputs["Value"])
    nt.links.new(fac.outputs["Result"], mix.inputs["Factor"])
    nt.links.new(ramp.outputs["Color"], mix.inputs["A"])
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.inputs["Distance"].default_value = ao_dist
    ao.samples = 16
    aomap = nt.nodes.new("ShaderNodeMapRange")
    aomap.inputs["To Min"].default_value = .3
    nt.links.new(ao.outputs["AO"], aomap.inputs["Value"])
    mul = nt.nodes.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    mul.inputs["Factor"].default_value = 1.0
    nt.links.new(mix.outputs["Result"], mul.inputs["A"])
    comb = nt.nodes.new("ShaderNodeCombineColor")
    for s in ("Red", "Green", "Blue"):
        nt.links.new(aomap.outputs["Result"], comb.inputs[s])
    nt.links.new(comb.outputs["Color"], mul.inputs["B"])
    emit = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(mul.outputs["Result"], emit.inputs["Color"])
    # normal: Voronoi leaf masses as a bump on a plain diffuse (baked as NORMAL)
    vor = nt.nodes.new("ShaderNodeTexVoronoi")
    vor.feature = "SMOOTH_F1"
    vor.inputs["Scale"].default_value = bump_scale
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 1.0
    nt.links.new(vor.outputs["Distance"], bump.inputs["Height"])
    bsdf = nt.nodes.new("ShaderNodeBsdfDiffuse")
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    m["emit"], m["bsdf"], m["out"] = emit.name, bsdf.name, out.name
    return m


def bake(ob, mat, folder, prefix, samples):
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    nt = mat.node_tree
    out, emit, bsdf = nt.nodes[mat["out"]], nt.nodes[mat["emit"]], nt.nodes[mat["bsdf"]]
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    paths = {}
    for kind, shader in (("EMIT", emit), ("NORMAL", bsdf)):
        nt.links.new(shader.outputs[0], out.inputs["Surface"])
        img = bpy.data.images.new(f"{prefix}_{kind}", 512, 512, alpha=False)
        if kind == "NORMAL":
            img.colorspace_settings.name = "Non-Color"
        node = nt.nodes.new("ShaderNodeTexImage")
        node.image = img
        nt.nodes.active = node
        hq.activate(ob)
        bpy.ops.object.bake(type=kind, margin=8)
        path = os.path.join(folder, f"{prefix}_{'color' if kind == 'EMIT' else 'normal'}.png")
        img.filepath_raw = path
        img.file_format = "PNG"
        img.save()
        nt.nodes.remove(node)
        paths[kind] = path
    return paths


def preview_material(ob, color, normal):
    m = bpy.data.materials.new(ob.name + "_preview")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = .85
    c = nt.nodes.new("ShaderNodeTexImage")
    c.image = bpy.data.images.load(color, check_existing=False)
    nt.links.new(c.outputs["Color"], bsdf.inputs["Base Color"])
    n = nt.nodes.new("ShaderNodeTexImage")
    n.image = bpy.data.images.load(normal, check_existing=False)
    n.image.colorspace_settings.name = "Non-Color"
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(n.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    ob.data.materials.clear()
    ob.data.materials.append(m)


def build(key, spec, a):
    folder = os.path.join(OUT, key)
    os.makedirs(folder, exist_ok=True)
    sprite = leaf_sprite(folder, a["samples"]) if spec["cards"] else None
    hq.reset()
    src = hq.import_source(BASE)
    parts = hq.split_by_material(src)
    leaf_objs = [o for n, o in parts.items() if "leaves" in n]
    thick = [o for n, o in parts.items() if "trunk" in n] or [o for n, o in parts.items() if "leaves" not in n]
    h = BASE["height"]
    lc = np.concatenate([hq.face_centres(o)[0] for o in leaf_objs])
    la = np.concatenate([hq.face_centres(o)[1] for o in leaf_objs])
    z0, z1 = lc[:, 2].min(), lc[:, 2].max()
    keep = lc[:, 2] >= z0 + spec["leaf_min"] * (z1 - z0)
    cent, radius, _pts = hq.kmeans(lc[keep], la[keep], spec["clusters"])
    crown = crown_from_clusters(cent, radius, h, spec)
    trunk, _maps = hq.bake_trunk(thick, 900, folder, a["samples"])
    for o in [o for o in bpy.data.objects if o not in (crown, trunk)]:
        bpy.data.objects.remove(o, do_unlink=True)
    trim_trunk(trunk, crown, h)
    hq.smooth(crown, 180)
    hq.smooth(trunk, 70)
    uv(crown)
    uv(trunk)
    cm = bake(crown, paint_material("crown_paint", LEAF_LO, LEAF_HI, LEAF_ALT, h, .6, h * .15), folder, "crown", a["samples"])
    tm = bake(trunk, paint_material("trunk_paint", BARK_LO, BARK_HI, BARK_LO, h, 3.0, h * .05), folder, "trunk", a["samples"])
    preview_material(crown, cm["EMIT"], cm["NORMAL"])
    preview_material(trunk, tm["EMIT"], tm["NORMAL"])
    counts = {"Crown": hq.tris(crown), "Trunk": hq.tris(trunk)}
    if sprite:
        fringe = fringe_cards(crown, spec["cards"], h * spec.get("card", .12))
        fringe.data.materials.append(fringe_material(sprite))
        counts["Fringe"] = hq.tris(fringe)
    report = {"key": key, "source": BASE["src"], "license": "CC0 (Poly Haven)", "spec": spec,
              "tris": counts, "size": [round(v, 2) for v in crown.dimensions]}
    with open(os.path.join(folder, "report.json"), "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(folder, key + ".blend"))
    print("BUILT", key, report["tris"])


if __name__ == "__main__":
    a = args()
    for k in a["only"].split(","):
        build(k, VARIANTS[k], a)
