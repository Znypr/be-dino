"""BD-1347 (docs/253): biome identity art, made in Blender (headless, CPU).

    blender -b -P tools/blender_biome_art.py -- --out build/biome-art [--draft 1] [--size 400] [--samples 24]

1. Steam vent (volcano): a low rocky mound that grows out of the ground (no plate, no ring, no base disc, nothing pot or stand
   shaped), dark basalt, a small crater opening in the top, a few lumpy rocks heaped on one side so the outline is not a perfect
   cone. About 6 x 6 studs and 2.5 high, flat shaded low poly like the world kit. Colour comes from a tiny palette atlas texture
   (one swatch per face, NEAREST) embedded in the FBX; no vertex colours are exported (Roblox multiplies them with the texture and
   darkens it). No glow is painted: glow = lights and particles (docs/250 section 8), so the crater floor is plain near-black.
   Writes <out>/steam_vent.fbx (1 Blender unit = 1 stud, global_scale 0.01 like tools/blender_export_roblox.py), the atlas
   <out>/steam_vent_atlas.png, a report JSON and the preview renders <out>/preview/vent_<view>.png.
2. Mirage shimmer (desert): a soft, mostly transparent horizontal strip, 512 x 128 RGBA, wavy pale-warm light bands that fade to fully
   transparent on every edge. A Blender shader (noise-bent sine bands x edge window) on an orthographic plane, rendered with a
   transparent film. Writes <out>/mirage_shimmer.png.
Pillow is not needed here; tools/biome_art_contact_sheet.py lays the sheet out.
"""
import json
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector

# sRGB 0..255. Volcano terrain = BiomeRotation.Terrain volcano (Rock 72,66,72 / Basalt 44,38,44); the vent stays a little lighter than
# the ground so it reads on it, with a warmer, lighter crater lip.
PALETTE = {
    "base": (62, 56, 68),     # lower flanks, nearest the ground
    "flank": (82, 74, 86),    # mid mound
    "shoulder": (104, 92, 102),  # upper mound
    "rim": (146, 128, 122),   # crater lip, the lightest stone
    "inner": (36, 29, 35),    # inside the crater wall
    "floor": (18, 14, 18),    # crater floor, near black (no painted glow)
    "rock": (92, 84, 94),     # heaped lumps
    "rock_top": (118, 106, 112),
}
KEYS = list(PALETTE)
SWATCH = 8


def args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = {"out": "build/biome-art", "draft": "1", "size": 400, "samples": 24}
    for i in range(0, len(argv) - 1, 2):
        key = argv[i].lstrip("-")
        out[key] = int(argv[i + 1]) if key in ("size", "samples") else argv[i + 1]
    return out


def lin(c):
    def ch(v):
        v = v / 255
        return v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4
    return (ch(c[0]), ch(c[1]), ch(c[2]), 1.0)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.use_denoising = False
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    return scene


# ---------------------------------------------------------------- vent mesh
PROFILE = [  # (radius, height) from the ground up to the crater lip and down into the crater
    (3.00, 0.00),  # base, flush with the ground (sink about 0.2 stud when placing)
    (2.70, 0.65),
    (2.15, 1.40),
    (1.60, 2.00),
    (1.10, 2.40),  # lip crest
    (0.70, 2.15),  # inner lip
    (0.50, 1.35),  # crater wall
]
SEG = 11
FLOOR_Z = 1.05


def build_vent(draft):
    rnd = random.Random(1347 + int(draft))
    bm = bmesh.new()
    rings = []
    for ri, (r, z) in enumerate(PROFILE):
        ring = []
        for s in range(SEG):
            # irregular angle and radius so no ring looks lathe-turned; the outer rings wobble most, the lip a little
            wob = (0.16 if ri <= 2 else 0.09)
            a = (s + rnd.uniform(-.22, .22)) / SEG * math.tau
            rr = r * (1 + rnd.uniform(-wob, wob))
            # one side of the mound sags lower (a lava-slumped lean) so the silhouette is not symmetrical
            lean = 1 + .10 * math.cos(a - 1.1) * (ri / len(PROFILE))
            zz = z * lean + rnd.uniform(-.06, .06) * (ri > 0)
            ring.append(bm.verts.new((rr * math.cos(a), rr * math.sin(a), zz)))
        rings.append(ring)
    floor = bm.verts.new((0.04, -0.03, FLOOR_Z))
    bottom = bm.verts.new((0, 0, 0))
    tags = {}

    def quad_strip(lo, hi, tag):
        for s in range(SEG):
            a, b = lo[s], lo[(s + 1) % SEG]
            c, d = hi[(s + 1) % SEG], hi[s]
            for tri in ((a, b, c), (a, c, d)):
                f = bm.faces.new(tri)
                tags[f] = tag

    names = ["base", "flank", "shoulder", "rim", "rim", "inner"]
    for i in range(len(rings) - 1):
        quad_strip(rings[i], rings[i + 1], names[i])
    for s in range(SEG):  # crater floor fan
        f = bm.faces.new((rings[-1][s], rings[-1][(s + 1) % SEG], floor))
        tags[f] = "floor"
    for s in range(SEG):  # closed underside (buried), so the mesh is watertight
        f = bm.faces.new((rings[0][(s + 1) % SEG], rings[0][s], bottom))
        tags[f] = "base"
    # heaped lumps: two low squashed icospheres half buried on the lean side, different sizes (never an even ring)
    for (ang, dist, size, sq) in ((0.35, 2.55, 0.95, .62), (1.25, 2.45, 0.65, .7), (-0.55, 2.7, 0.55, .6)):
        ang += rnd.uniform(-.12, .12)
        res = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=size)
        verts = res["verts"]
        for v in verts:
            v.co.z *= sq
            v.co.x += dist * math.cos(ang) + rnd.uniform(-.06, .06)
            v.co.y += dist * math.sin(ang) + rnd.uniform(-.06, .06)
            v.co.z += size * sq * .35
            v.co.x += rnd.uniform(-.08, .08) * size
            v.co.y += rnd.uniform(-.08, .08) * size
        for f in {f for v in verts for f in v.link_faces}:
            tags[f] = "rock_top" if f.calc_center_median().z > size * sq * .45 else "rock"
    bm.faces.ensure_lookup_table()
    mesh = bpy.data.meshes.new("steam_vent")
    tag_list = [tags.get(f, "flank") for f in bm.faces]
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uv = bm.loops.layers.uv.new("UVMap")
    for f, tag in zip(bm.faces, tag_list):
        u = (KEYS.index(tag) + .5) * SWATCH / (len(KEYS) * SWATCH)
        for loop in f.loops:
            loop[uv].uv = (u, .5)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = False
    ob = bpy.data.objects.new("steam_vent", mesh)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def atlas_image(path):
    w, h = len(KEYS) * SWATCH, SWATCH
    img = bpy.data.images.new("steam_vent_atlas", w, h, alpha=False)
    img.colorspace_settings.name = "sRGB"
    # byte images take display-space (sRGB-encoded) floats, so the swatch numbers go in as they are
    img.pixels = [(PALETTE[KEYS[((i // 4) % w) // SWATCH]][i % 4] / 255) if i % 4 != 3 else 1.0 for i in range(w * h * 4)]
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    return img


def vent_material(img):
    mat = bpy.data.materials.new("steam_vent")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 1.0
    bsdf.inputs["Specular IOR Level"].default_value = 0.0
    return mat


def export_vent(ob, out):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.fbx(
        filepath=out, use_selection=True, object_types={"MESH"}, apply_unit_scale=True, global_scale=0.01,
        axis_forward="-Z", axis_up="Y", colors_type="NONE", mesh_smooth_type="OFF", add_leaf_bones=False,
        path_mode="COPY", embed_textures=True)


def stage_scene(scene, size, samples):
    scene.render.resolution_x = scene.render.resolution_y = size
    scene.cycles.samples = samples
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    # the game ground under the vent: volcano Rock colour, big flat disc (render only, never exported)
    bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, 0))
    ground = bpy.context.object
    gm = bpy.data.materials.new("ground")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = lin((72, 66, 72))
    gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
    ground.data.materials.append(gm)
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = lin((176, 150, 160))  # dusky ambient like the volcano light
    bg.inputs["Strength"].default_value = 0.9
    scene.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.2
    sun.data.color = (1.0, .86, .74)
    sun.rotation_euler = (math.radians(52), math.radians(8), math.radians(-35))
    scene.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.angle = math.radians(35)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return cam


def aim(cam, az, elev, dist, target=(0, 0, 1.0)):
    t = Vector(target)
    d = Vector((math.cos(math.radians(elev)) * math.cos(math.radians(az)),
                math.cos(math.radians(elev)) * math.sin(math.radians(az)), math.sin(math.radians(elev))))
    cam.location = t + d * dist
    cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()


def render_vent_views(scene, cam, out, size):
    os.makedirs(os.path.join(out, "preview"), exist_ok=True)
    # three angles at the game's high-ish camera pitch, and a close-up from lower and nearer
    views = {"a0": (20, 38, 17), "a1": (140, 38, 17), "a2": (260, 38, 17), "close": (200, 24, 10.5), "top": (60, 70, 17)}
    for name, (az, el, dist) in views.items():
        aim(cam, az, el, dist)
        scene.render.filepath = os.path.join(out, "preview", "vent_%s.png" % name)
        bpy.ops.render.render(write_still=True)


# ---------------------------------------------------------------- mirage
def sock(sockets, ident):
    for s in sockets:
        if s.identifier == ident:
            return s
    raise KeyError(ident)


def build_mirage(scene, out, draft):
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 32
    scene.render.film_transparent = True
    scene.render.resolution_x, scene.render.resolution_y = 512, 128
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "8"
    bpy.ops.mesh.primitive_plane_add(size=1)
    plane = bpy.context.object
    plane.scale = (4.0, 1.0, 1.0)
    mat = bpy.data.materials.new("mirage")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    n, l = nt.nodes, nt.links

    def node(kind, **props):
        nd = n.new(kind)
        for k, v in props.items():
            setattr(nd, k, v)
        return nd

    def mth(op, a, b=None, clamp=False):
        nd = node("ShaderNodeMath", operation=op, use_clamp=clamp)
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                nd.inputs[i].default_value = v
            else:
                l.new(v, nd.inputs[i])
        return nd.outputs[0]

    def smooth(v, lo, hi):
        nd = node("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP", clamp=True)
        l.new(v, nd.inputs["Value"])
        nd.inputs["From Min"].default_value, nd.inputs["From Max"].default_value = lo, hi
        return nd.outputs["Result"]

    uvn = node("ShaderNodeTexCoord")
    sep = node("ShaderNodeSeparateXYZ")
    l.new(uvn.outputs["UV"], sep.inputs[0])
    u, v = sep.outputs[0], sep.outputs[1]
    # slow horizontal wander: a noise field bends the bands, stretched along x so the waves are long and lazy
    vec = node("ShaderNodeCombineXYZ")
    l.new(mth("MULTIPLY", u, 2.2), vec.inputs[0])
    l.new(mth("MULTIPLY", v, 1.1), vec.inputs[1])
    vec.inputs[2].default_value = float(draft)
    noise = node("ShaderNodeTexNoise", noise_dimensions="3D")
    noise.inputs["Scale"].default_value = 1.6
    noise.inputs["Detail"].default_value = 2.0
    noise.inputs["Roughness"].default_value = .5
    l.new(vec.outputs[0], noise.inputs["Vector"])
    bend = mth("MULTIPLY", mth("SUBTRACT", noise.outputs["Fac"], .5), 3.2)
    # bands: sine of (v * count + bend + a gentle x ripple), thin crests only
    ripple = mth("MULTIPLY", mth("SINE", mth("MULTIPLY", u, 11.0)), .22)
    phase = mth("ADD", mth("ADD", mth("MULTIPLY", v, 4.5 * math.tau), mth("MULTIPLY", bend, math.tau * .5)), ripple)
    wave = mth("MULTIPLY", mth("ADD", mth("SINE", phase), 1.0), .5)  # 0..1
    bands = smooth(wave, .40, .97)
    # a second slower, fainter set of bands for depth
    wave2 = mth("MULTIPLY", mth("ADD", mth("SINE", mth("ADD", mth("MULTIPLY", v, 2.3 * math.tau), mth("MULTIPLY", bend, 2.0))), 1.0), .5)
    bands = mth("ADD", mth("MULTIPLY", bands, .62), mth("MULTIPLY", smooth(wave2, .6, .98), .35))
    # edge window: fully transparent on all four edges (0 at the border, ramps in over the outer ~22% of height / ~18% of width)
    win_v = smooth(mth("MULTIPLY", mth("MINIMUM", v, mth("SUBTRACT", 1.0, v)), 1.0), .0, .26)
    win_u = smooth(mth("MINIMUM", u, mth("SUBTRACT", 1.0, u)), .0, .14)
    alpha = mth("MULTIPLY", mth("MULTIPLY", bands, win_v), mth("MULTIPLY", win_u, .5))  # peak about 0.3: a faint shimmer
    alpha = mth("MINIMUM", alpha, 0.30)
    emit = node("ShaderNodeEmission")
    emit.inputs["Color"].default_value = lin((255, 246, 224))  # pale warm white, heat haze over gold sand
    emit.inputs["Strength"].default_value = 1.0
    trans = node("ShaderNodeBsdfTransparent")
    mixs = node("ShaderNodeMixShader")
    l.new(alpha, mixs.inputs[0])
    l.new(trans.outputs[0], mixs.inputs[1])
    l.new(emit.outputs[0], mixs.inputs[2])
    outn = node("ShaderNodeOutputMaterial")
    l.new(mixs.outputs[0], outn.inputs["Surface"])
    plane.data.materials.append(mat)
    cam = bpy.data.objects.new("mcam", bpy.data.cameras.new("mcam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 4.0
    cam.location = (0, 0, 5)
    scene.collection.objects.link(cam)
    scene.camera = cam
    world = bpy.data.worlds.new("mw")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.0
    scene.world = world
    scene.render.filepath = os.path.join(out, "mirage_shimmer.png")
    bpy.ops.render.render(write_still=True)


def main():
    a = args()
    out = os.path.abspath(a["out"])
    os.makedirs(out, exist_ok=True)
    # ---- vent
    scene = reset_scene()
    ob = build_vent(a["draft"])
    img = atlas_image(os.path.join(out, "steam_vent_atlas.png"))
    ob.data.materials.append(vent_material(img))
    export_vent(ob, os.path.join(out, "steam_vent.fbx"))
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    dims = [round(x, 2) for x in ob.dimensions]
    json.dump({"tris": tris, "dimensions_studs": dims, "draft": a["draft"], "palette": PALETTE},
              open(os.path.join(out, "steam_vent.report.json"), "w"), indent=1)
    print("VENT tris", tris, "dims", dims)
    cam = stage_scene(scene, a["size"], a["samples"])
    render_vent_views(scene, cam, out, a["size"])
    # ---- mirage
    scene = reset_scene()
    build_mirage(scene, out, a["draft"])
    print("MIRAGE done")


main()
