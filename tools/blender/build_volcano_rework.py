"""BD-1390 volcano style rework (headless Blender 5.1, CPU): three replacement meshes made from the published originals.

    python tools/blender/fetch_roblox_mesh.py --out build/style-rework/orig 107214976859144 136574200915810 98605517737411
    blender -b -P tools/blender/build_volcano_rework.py -- --orig build/style-rework/orig --out build/style-rework/out [--only crystals]

Owner rule (src/shared/VegetationV2.luau volcano kit, 2026-11-23): no painted fire, embers, glow or lava; cooled volcanic land.
World style: chunky, glossy, rounded toy shapes. Each piece keeps the original shape, UVs, size and triangle budget; only the colour is
redone, by a Blender shader that reads the original texture (hue masks, luminance ramps, per-loose-part attributes) and is baked
(Cycles, EMIT) into a new 1024 texture. No vertex colours are exported (Roblox multiplies them with the texture).

1. volcano_crystals_v2 (was 107214976859144, 700 tris, 5.7 x 6 x 5.5 studs): the purple rock base becomes warm charcoal basalt,
   the pink crystals become amber stone: deep amber edges, a lighter honey core (translucent amber look, not emissive). The bright
   orange spots on the rock (painted glow) become dark basalt.
2. volcano_charred_tree_v2 (was 136574200915810, 1500 tris, 11 x 11.8 x 8.5 studs): lush green crown -> ash-olive crown with
   rust-brown shadows; brown trunk -> charred dark wood; the salmon root lumps at the foot -> charred roots going into the ground.
   (This mesh never had a turf disc or mushrooms; those are on veg2_tree_flower.)
3. lagoon_arch_volcano (variant of 98605517737411, 4998 tris, 28.3 x 27 x 22 studs): sandstone -> warm dark basalt with banding
   from the original bricks and a few dark cooled cracks (noise-bent Voronoi edges, object space, patchy); moss -> darker ash crust;
   the small dark-green grass tufts and leaves (loose parts) become charred dry grass (kept: the surface under them has holes);
   light-blue texels -> basalt. Geometry unchanged (4998 tris).
Writes <out>/<name>.fbx (embedded texture, 1 unit = 1 stud, global_scale 0.01 like tools/blender_biome_art.py), <out>/<name>.png,
<out>/<name>.json (tris, size) and renders <out>/render_<name>_<view>.png; saves assets/blender/world/<name>.blend.
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))


def args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = {"orig": "build/style-rework/orig", "out": "build/style-rework/out", "only": "", "size": 640, "samples": 32}
    for i in range(0, len(argv) - 1, 2):
        k = argv[i].lstrip("-")
        out[k] = int(argv[i + 1]) if k in ("size", "samples") else argv[i + 1]
    return out


def lin(c):
    def ch(v):
        v = v / 255
        return v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4
    return (ch(c[0]), ch(c[1]), ch(c[2]), 1.0)


# ------------------------------------------------------------------ mesh helpers
def import_original(orig_dir):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(orig_dir, "mesh_0.gltf"))
    ob = [o for o in bpy.data.objects if o.type == "MESH"][0]
    img = bpy.data.images.load(os.path.join(orig_dir, "texture_0.png"))
    return ob, img


def islands(ob, img):
    """Loose parts with tris, z range and mean texture colour (sRGB 0..1)."""
    px = list(img.pixels)
    W, H = img.size
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    uvl = bm.loops.layers.uv.active
    seen = set()
    out = []
    for f in bm.faces:
        if f.index in seen:
            continue
        stack, isl = [f], []
        seen.add(f.index)
        while stack:
            cur = stack.pop()
            isl.append(cur.index)
            for e in cur.edges:
                for nf in e.link_faces:
                    if nf.index not in seen:
                        seen.add(nf.index)
                        stack.append(nf)
        col, n = [0.0, 0.0, 0.0], 0
        zs, verts = [], set()
        bm.faces.ensure_lookup_table()
        for fi in isl:
            fa = bm.faces[fi]
            for lp in fa.loops:
                u, v = lp[uvl].uv
                x = min(W - 1, max(0, int(u * W)))
                y = min(H - 1, max(0, int(v * H)))
                i = (y * W + x) * 4
                for k in range(3):
                    col[k] += px[i + k]
                n += 1
                zs.append(lp.vert.co.z)
                verts.add(lp.vert.index)
        out.append({"faces": isl, "verts": sorted(verts), "tris": sum(len(bm.faces[fi].verts) - 2 for fi in isl),
                    "zmin": min(zs), "zmax": max(zs), "rgb": [c / n for c in col]})
    bm.free()
    return out


def set_point_attr(ob, name, values):
    attr = ob.data.attributes.get(name) or ob.data.attributes.new(name, "FLOAT", "POINT")
    attr.data.foreach_set("value", values)


# ------------------------------------------------------------------ node helpers
class G:
    def __init__(self, mat):
        self.nt = mat.node_tree
        self.n = self.nt.nodes
        self.l = self.nt.links

    def node(self, kind, **props):
        nd = self.n.new(kind)
        for k, v in props.items():
            setattr(nd, k, v)
        return nd

    def math(self, op, a, b=None, clamp=False):
        nd = self.node("ShaderNodeMath", operation=op, use_clamp=clamp)
        self._in(nd.inputs[0], a)
        if b is not None:
            self._in(nd.inputs[1], b)
        return nd.outputs[0]

    def _in(self, sock, v):
        if isinstance(v, (int, float)):
            sock.default_value = v
        else:
            self.l.new(v, sock)

    def band(self, x, lo, hi, soft=30.0):
        """~1 when lo < x < hi (soft edges)."""
        a = self.math("MULTIPLY", self.math("SUBTRACT", x, lo), soft, clamp=True)
        b = self.math("MULTIPLY", self.math("SUBTRACT", hi, x), soft, clamp=True)
        return self.math("MULTIPLY", a, b)

    def ramp(self, x, stops):
        nd = self.node("ShaderNodeValToRGB")
        els = nd.color_ramp.elements
        while len(els) > len(stops):
            els.remove(els[-1])
        while len(els) < len(stops):
            els.new(0.5)
        for el, (pos, col) in zip(els, stops):
            el.position = pos
            el.color = lin(col)
        self._in(nd.inputs[0], x)
        return nd.outputs[0]

    def mix(self, fac, a, b):
        nd = self.node("ShaderNodeMix", data_type="RGBA", blend_type="MIX")
        self._in(nd.inputs[0], fac)
        self.l.new(a, nd.inputs[6])
        self.l.new(b, nd.inputs[7])
        return nd.outputs[2]

    def attr(self, name):
        return self.node("ShaderNodeAttribute", attribute_name=name, attribute_type="GEOMETRY").outputs["Fac"]


def source(g, img):
    tex = g.node("ShaderNodeTexImage", image=img)
    hsv = g.node("ShaderNodeSeparateColor", mode="HSV")
    g.l.new(tex.outputs["Color"], hsv.inputs[0])
    bw = g.node("ShaderNodeRGBToBW")
    g.l.new(tex.outputs["Color"], bw.inputs[0])
    return hsv.outputs[0], hsv.outputs[1], hsv.outputs[2], bw.outputs[0]


def recolour_material(ob, img, build):
    """build(g, h, s, v, lum) -> colour socket; baked to a new image; returns (final material, baked image)."""
    mat = bpy.data.materials.new(ob.name + "_bake")
    g = G(mat)
    out = g.n["Material Output"]
    for nd in list(g.n):
        if nd != out:
            g.n.remove(nd)
    h, s, v, lum = source(g, img)
    col = build(g, h, s, v, lum)
    em = g.node("ShaderNodeEmission")
    g.l.new(col, em.inputs["Color"])
    g.l.new(em.outputs[0], out.inputs["Surface"])
    baked = bpy.data.images.new(ob.name + "_tex", 1024, 1024, alpha=False)
    baked.colorspace_settings.name = "sRGB"
    target = g.node("ShaderNodeTexImage", image=baked)
    g.n.active = target
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 1
    sc.render.bake.margin = 8
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.bake(type="EMIT")
    final = bpy.data.materials.new(ob.name)
    gf = G(final)
    bsdf = gf.n["Principled BSDF"]
    t = gf.node("ShaderNodeTexImage", image=baked)
    gf.l.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.45  # glossy toy look in the preview; Roblox decides the real shine
    ob.data.materials.clear()
    ob.data.materials.append(final)
    return final, baked


# ------------------------------------------------------------------ pieces
def crystals(ob, img):
    parts = islands(ob, img)
    vals = [0.0] * len(ob.data.vertices)
    for p in parts:
        rock = 1.0 if p["rgb"][2] > p["rgb"][1] else 0.0  # purple base: blue > green; pink/salmon crystals: green > blue
        for vi in p["verts"]:
            vals[vi] = rock
    set_point_attr(ob, "rock", vals)

    def build(g, h, s, v, lum):
        rock = g.attr("rock")
        # rock: warm charcoal basalt, the texture's own shading kept as luminance detail; hot orange spots -> dark hollows
        hot = g.math("MULTIPLY", g.band(h, -0.2, 0.12, 40), g.math("MULTIPLY", g.math("SUBTRACT", s, 0.62), 6, clamp=True))
        rock_lum = g.math("SUBTRACT", lum, g.math("MULTIPLY", hot, 0.25), clamp=True)
        rock_col = g.ramp(rock_lum, [(0.0, (24, 21, 20)), (0.07, (40, 36, 33)), (0.16, (64, 58, 53)), (0.3, (92, 84, 76))])
        # crystals: amber stone, deep amber at the dark edges, lighter honey core where the original was brightest
        cry_col = g.ramp(lum, [(0.12, (120, 50, 12)), (0.3, (170, 78, 18)), (0.42, (212, 118, 30)),
                               (0.55, (240, 168, 70)), (0.7, (252, 210, 128)), (0.85, (255, 232, 170))])
        return g.mix(rock, cry_col, rock_col)
    return build, {"rock_parts": sum(1 for p in parts if p["rgb"][2] > p["rgb"][1]), "parts": len(parts)}


def charred_tree(ob, img):
    parts = islands(ob, img)
    root = [0.0] * len(ob.data.vertices)
    for p in parts:
        for vi in p["verts"]:
            root[vi] = 1.0 if p["zmax"] < -4.5 else 0.0  # the salmon root lumps at the foot
    set_point_attr(ob, "root", root)

    def build(g, h, s, v, lum):
        leaf = g.band(h, 0.16, 0.5, 30)  # green texels
        # one ash-olive crown; its shadows go rust-brown (dry, singed) instead of deeper green
        crown_col = g.ramp(lum, [(0.08, (78, 44, 24)), (0.2, (104, 72, 38)), (0.35, (112, 104, 56)),
                                 (0.5, (136, 128, 74)), (0.7, (164, 154, 102))])
        wood_lum = g.math("MULTIPLY", lum, g.math("SUBTRACT", 1.0, g.math("MULTIPLY", g.attr("root"), 0.55)))
        wood = g.ramp(wood_lum, [(0.0, (22, 19, 18)), (0.06, (36, 30, 28)), (0.14, (58, 48, 42)), (0.28, (80, 68, 58))])
        return g.mix(leaf, wood, crown_col)
    return build, {"root_parts": sum(1 for p in parts if p["zmax"] < -4.5)}


def lagoon_arch(ob, img):
    parts = islands(ob, img)
    tufts = []
    vals = [0.0] * len(ob.data.vertices)
    for p in parts:
        r, gch, b = p["rgb"]
        dark_leaf = gch > r * 1.3 and gch > b and r < 0.35 and gch < 0.68  # grass tufts / leaves; the pads' light-green skirts stay
        if dark_leaf and p["tris"] <= 40 and p["zmax"] - p["zmin"] > 0.9:
            tufts.append(p)
            for vi in p["verts"]:
                vals[vi] = 1.0
    # kept, not deleted: the surfaces under them have holes. They become charred dry grass like the volcano ash grass.
    set_point_attr(ob, "tuft", vals)

    def build(g, h, s, v, lum):
        green = g.math("MAXIMUM", g.band(h, 0.14, 0.47, 30), g.attr("tuft"))
        blue = g.band(h, 0.47, 0.64, 30)
        rock = g.ramp(lum, [(0.05, (40, 36, 34)), (0.2, (58, 52, 48)), (0.4, (76, 68, 62)), (0.7, (98, 88, 80))])
        ash = g.ramp(lum, [(0.05, (62, 57, 54)), (0.3, (86, 80, 76)), (0.6, (108, 101, 96))])  # cooled crust, a step lighter
        col = g.mix(green, rock, ash)
        col = g.mix(blue, col, g.ramp(lum, [(0.2, (52, 47, 44)), (0.8, (70, 63, 58))]))
        # cooled cracks: few thin dark lines (noise-bent Voronoi edges, object space), patchy, only on rock (not on the ash crust)
        coord = g.node("ShaderNodeTexCoord").outputs["Object"]
        warp = g.node("ShaderNodeTexNoise")
        warp.inputs["Scale"].default_value = 0.35
        warp.inputs["Detail"].default_value = 3.0
        g.l.new(coord, warp.inputs["Vector"])
        bent = g.node("ShaderNodeVectorMath", operation="MULTIPLY_ADD")
        g.l.new(warp.outputs["Color"], bent.inputs[0])
        bent.inputs[1].default_value = (2.2, 2.2, 2.2)
        g.l.new(coord, bent.inputs[2])
        vor = g.node("ShaderNodeTexVoronoi", feature="DISTANCE_TO_EDGE")
        vor.inputs["Scale"].default_value = 0.11
        vor.inputs["Randomness"].default_value = 1.0
        g.l.new(bent.outputs[0], vor.inputs["Vector"])
        crack = g.math("SUBTRACT", 1.0, g.math("MULTIPLY", vor.outputs["Distance"], 1.0 / 0.028), clamp=True)
        patch = g.node("ShaderNodeTexNoise")
        patch.inputs["Scale"].default_value = 0.12
        g.l.new(coord, patch.inputs["Vector"])
        crack = g.math("MULTIPLY", crack, g.math("MULTIPLY", g.math("SUBTRACT", patch.outputs["Fac"], 0.42), 8, clamp=True))
        crack = g.math("MULTIPLY", crack, g.math("SUBTRACT", 1.0, green))
        dark = g.node("ShaderNodeRGB")
        dark.outputs[0].default_value = lin((20, 17, 16))
        col = g.mix(g.math("MULTIPLY", crack, 0.85), col, dark.outputs[0])
        charred = g.ramp(lum, [(0.0, (30, 26, 24)), (0.2, (48, 41, 36)), (0.5, (70, 60, 52))])
        return g.mix(g.attr("tuft"), col, charred)
    return build, {"charred_tufts": len(tufts), "tuft_tris": sum(p["tris"] for p in tufts)}


PIECES = [
    ("crystals", "volcano_crystals_v2", "107214976859144", crystals),
    ("tree", "volcano_charred_tree_v2", "136574200915810", charred_tree),
    ("arch", "lagoon_arch_volcano", "98605517737411", lagoon_arch),
]


# ------------------------------------------------------------------ render + export
def stats(ob):
    me = ob.data
    me.calc_loop_triangles()
    co = [v.co for v in me.vertices]
    mn = [min(c[k] for c in co) for k in range(3)]
    mx = [max(c[k] for c in co) for k in range(3)]
    return {"tris": len(me.loop_triangles), "verts": len(me.vertices),
            "size_xyz_blender": [round(mx[k] - mn[k], 3) for k in range(3)],
            "size_roblox_xyz": [round(mx[0] - mn[0], 3), round(mx[2] - mn[2], 3), round(mx[1] - mn[1], 3)], "zmin": round(mn[2], 3)}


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


def render(ob, out, name, size, samples):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.render.resolution_x = sc.render.resolution_y = size
    sc.render.image_settings.file_format = "PNG"
    sc.view_settings.view_transform = "Standard"
    st = stats(ob)
    zmin = st["zmin"]
    ext = max(st["size_xyz_blender"])
    bpy.ops.mesh.primitive_plane_add(size=ext * 6, location=(0, 0, zmin))
    ground = bpy.context.object
    gm = bpy.data.materials.new("ground_volcano")
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = lin((196, 112, 64))  # red/ochre volcano ground
    gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
    ground.data.materials.append(gm)
    w = bpy.data.worlds.new("w")
    w.node_tree.nodes["Background"].inputs["Color"].default_value = lin((214, 150, 120))  # red-orange volcano sky light
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8
    sc.world = w
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.4
    sun.data.color = (1.0, .9, .8)
    sun.rotation_euler = (math.radians(48), math.radians(6), math.radians(-35))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.angle = math.radians(35)
    sc.collection.objects.link(cam)
    sc.camera = cam
    tgt = Vector((0, 0, zmin + st["size_xyz_blender"][2] * 0.45))
    paths = []
    for view, az, el in (("a", -60, 22), ("b", 120, 14)):
        d = Vector((math.cos(math.radians(el)) * math.cos(math.radians(az)),
                    math.cos(math.radians(el)) * math.sin(math.radians(az)), math.sin(math.radians(el))))
        cam.location = tgt + d * ext * 2.3
        cam.rotation_euler = (tgt - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(out, "render_%s_%s.png" % (name, view))
        bpy.ops.render.render(write_still=True)
        paths.append(sc.render.filepath)
    bpy.data.objects.remove(ground)
    return paths


def main():
    a = args()
    orig = os.path.abspath(a["orig"])
    out = os.path.abspath(a["out"])
    os.makedirs(out, exist_ok=True)
    blend_dir = os.path.join(ROOT, "assets", "blender", "world")
    for key, name, aid, fn in PIECES:
        if a["only"] and a["only"] != key:
            continue
        ob, img = import_original(os.path.join(orig, aid))
        ob.name = name
        before = stats(ob)
        build, notes = fn(ob, img)
        final, baked = recolour_material(ob, img, build)
        baked.filepath_raw = os.path.join(out, name + ".png")
        baked.file_format = "PNG"
        baked.save()
        export(ob, os.path.join(out, name + ".fbx"))
        after = stats(ob)
        bpy.data.images.remove(img)
        for m in list(bpy.data.materials):
            if m.name.endswith("_bake"):
                bpy.data.materials.remove(m)
        baked.pack()
        baked.filepath = "//" + name + ".png"  # packed; no local absolute path in the public repo
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(blend_dir, name + ".blend"), compress=True, relative_remap=True)
        shots = render(ob, out, name, a["size"], a["samples"])
        rep = {"name": name, "original": aid, "before": before, "after": after, "notes": notes, "renders": shots}
        with open(os.path.join(out, name + ".json"), "w", encoding="utf-8") as f:
            json.dump(rep, f, indent=1)
        print("REWORK", json.dumps(rep))


main()
