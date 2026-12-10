"""BD-1438 (docs/266 s4): the crystal pen kit, made in Blender (headless, CPU). Final art rule: Blender, never code-built.

    blender -b -P tools/blender_pen_kit.py -- --out build/pen-kit [--size 640] [--samples 32]

OWNER 2026-12-10: "pens should look like in comparable games like steal an egg" -> one big pen per player with a low brown 2-rail
wooden fence (posts + two rails), the lead's notes on the room mock: warm wood brown (not bright orange), a lighter wood sign board
with big text (the text is a SurfaceGui the game draws on the board's flat front), one PENS sign at the tunnel.

Pieces (1 Blender unit = 1 stud; FBX global_scale 0.01 like tools/blender_export_roblox.py; flat-shaded low poly; colour from a small
palette atlas embedded in each FBX, no vertex colours - Roblox multiplies them with the texture and darkens it):
  pen_fence_post   square post 0.9 x 0.9, 3.8 high, a low pyramid top; origin = base centre
  pen_fence_rails  the two rails of one 6-stud span (x 0..6, from one post centre to the next); origin = x 0 at the ground.
                   The game scales it along X for shorter spans and puts a post at every node; the gate gap is simply a span
                   without rails.
  pen_sign_board   12 x 4.5 board of three planks in a darker frame; the FRONT (-Y in Blender, -Z in Roblox) is flat so the
                   game's SurfaceGui sits on it; origin = centre
  pen_sign_post    a tall octagonal pole 0.8 thick, 12 high, with a small cap; origin = base centre
  pen_tunnel_arch  two log posts 16 apart (inside), 15 high, and a crossbeam log with lighter end rings; the game hangs a
                   pen_sign_board ("PENS") under the beam; origin = base centre
Writes <out>/<piece>.fbx, <out>/pen_kit_atlas.png, <out>/report.json and preview renders <out>/preview/*.png.
"""
import json
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector

# sRGB 0..255: calm, low-saturation wood browns. Picked in Studio under the cave look (CaveLightingRules.Look: warm grade and
# colour shift), which pushes saturated browns to orange-red (the lead's note on the room mock): plain-part swatches set A (112,70,40 /
# 150,98,56 / 204,160,108) read orange, set C below reads as the reference's warm brown rails, darker posts and a light board.
PALETTE = {
    "post": (74, 58, 46),
    "post_top": (92, 72, 56),
    "rail": (106, 84, 66),
    "rail_edge": (88, 70, 56),
    "board": (184, 168, 148),
    "board_dark": (170, 152, 132),
    "frame": (80, 62, 50),
    "log": (80, 62, 50),
    "log_end": (156, 138, 116),
    "log_ring": (108, 88, 70),
}
KEYS = list(PALETTE)
SWATCH = 8


def args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = {"out": "build/pen-kit", "size": 640, "samples": 32}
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


class Builder:
    """Collects faces with a palette tag into one bmesh."""

    def __init__(self, seed):
        self.bm = bmesh.new()
        self.tags = {}
        self.rnd = random.Random(seed)

    def box(self, lo, hi, tag, side_tag=None, jitter=0.0):
        """Axis box from lo to hi (x, y, z); top/bottom faces get `tag`, the sides `side_tag` (or tag)."""
        r = self.rnd
        xs, ys, zs = (lo[0], hi[0]), (lo[1], hi[1]), (lo[2], hi[2])
        v = {}
        for i in (0, 1):
            for j in (0, 1):
                for k in (0, 1):
                    jx = r.uniform(-jitter, jitter) if jitter else 0
                    jz = r.uniform(-jitter, jitter) if jitter else 0
                    v[i, j, k] = self.bm.verts.new((xs[i] + jx, ys[j], zs[k] + jz))
        faces = [
            ((0, 0, 0), (0, 1, 0), (1, 1, 0), (1, 0, 0), "bottom"),
            ((0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1), "top"),
            ((0, 0, 0), (1, 0, 0), (1, 0, 1), (0, 0, 1), "front"),
            ((0, 1, 0), (0, 1, 1), (1, 1, 1), (1, 1, 0), "back"),
            ((0, 0, 0), (0, 0, 1), (0, 1, 1), (0, 1, 0), "left"),
            ((1, 0, 0), (1, 1, 0), (1, 1, 1), (1, 0, 1), "right"),
        ]
        for a, b, c, d, name in faces:
            f = self.bm.faces.new((v[a], v[b], v[c], v[d]))
            self.tags[f] = tag if name in ("top", "bottom") else (side_tag or tag)
        return v

    def prism(self, center, radius, z0, z1, sides, tag, end_tag=None, ring_tag=None, axis="z", wobble=0.0):
        """An n-sided log/pole between z0 and z1 along `axis` ('z' up or 'x'); ends get end_tag with an inner ring_tag."""
        r = self.rnd
        rings = []
        for z in (z0, z1):
            ring = []
            for s in range(sides):
                a = (s + .5) / sides * math.tau
                rr = radius * (1 + (r.uniform(-wobble, wobble) if wobble else 0))
                p, q = rr * math.cos(a), rr * math.sin(a)
                if axis == "z":
                    ring.append(self.bm.verts.new((center[0] + p, center[1] + q, z)))
                else:  # along x: z is the x coordinate, (p, q) are y and z offsets
                    ring.append(self.bm.verts.new((z, center[0] + p, center[1] + q)))
            rings.append(ring)
        lo, hi = rings
        for s in range(sides):
            f = self.bm.faces.new((lo[s], lo[(s + 1) % sides], hi[(s + 1) % sides], hi[s]))
            self.tags[f] = tag
        for ring, flip in ((lo, True), (hi, False)):
            # end cap: an outer band in end_tag and an inner disc in ring_tag reads as a sawn log end
            if end_tag and ring_tag:
                c = sum((v.co for v in ring), Vector()) / sides
                inner = [self.bm.verts.new(c + (v.co - c) * .55) for v in ring]
                for s in range(sides):
                    quad = (ring[s], ring[(s + 1) % sides], inner[(s + 1) % sides], inner[s])
                    f = self.bm.faces.new(tuple(reversed(quad)) if flip else quad)
                    self.tags[f] = end_tag
                f = self.bm.faces.new(tuple(reversed(inner)) if flip else tuple(inner))
                self.tags[f] = ring_tag
            else:
                f = self.bm.faces.new(tuple(reversed(ring)) if flip else tuple(ring))
                self.tags[f] = end_tag or tag
        return rings

    def finish(self, name):
        bm = self.bm
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.faces.ensure_lookup_table()
        tag_list = [self.tags.get(f, KEYS[0]) for f in bm.faces]
        uv = bm.loops.layers.uv.new("UVMap")
        for f, tag in zip(bm.faces, tag_list):
            u = (KEYS.index(tag) + .5) / len(KEYS)
            for loop in f.loops:
                loop[uv].uv = (u, .5)
        mesh = bpy.data.meshes.new(name)
        bm.to_mesh(mesh)
        bm.free()
        for p in mesh.polygons:
            p.use_smooth = False
        ob = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def build_post():
    b = Builder(1438)
    h, w = 3.8, .45
    b.box((-w, -w, 0), (w, w, h - .35), "post", jitter=0.0)
    # low pyramid top (a cut post end)
    bm = b.bm
    base = [bm.verts.new((x, y, h - .35)) for x, y in ((-w, -w), (w, -w), (w, w), (-w, w))]
    tip = bm.verts.new((0, 0, h))
    for s in range(4):
        f = bm.faces.new((base[s], base[(s + 1) % 4], tip))
        b.tags[f] = "post_top"
    f = bm.faces.new(tuple(reversed(base)))
    b.tags[f] = "post"
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    return b.finish("pen_fence_post")


def build_rails():
    b = Builder(14381)
    for zc in (1.4, 2.9):
        # one plank from post centre to post centre (a little proud of each post so there is never a gap), a slight
        # hand-cut wobble at the ends, front/back faces darker than the top so the rails read at the game camera
        b.box((0, -.22, zc - .28), (6, .22, zc + .28), "rail", side_tag="rail", jitter=.05)
        # a thin darker underside strip (shadow line) so two rails read as separate planks from above
        b.box((.05, -.23, zc - .30), (5.95, .23, zc - .22), "rail_edge")
    return b.finish("pen_fence_rails")


def build_board():
    b = Builder(14382)
    W, H, T = 12.0, 4.5, .4
    fr = .45
    # frame (darker) as four bars, flush with the planks on the front (y = -T/2) so the front is one flat plane
    b.box((-W / 2, -T / 2, H / 2 - fr), (W / 2, T / 2, H / 2), "frame")
    b.box((-W / 2, -T / 2, -H / 2), (W / 2, T / 2, -H / 2 + fr), "frame")
    b.box((-W / 2, -T / 2, -H / 2 + fr), (-W / 2 + fr, T / 2, H / 2 - fr), "frame")
    b.box((W / 2 - fr, -T / 2, -H / 2 + fr), (W / 2, T / 2, H / 2 - fr), "frame")
    # three planks in two light woods
    inner = H - 2 * fr
    for i in range(3):
        z0 = -H / 2 + fr + inner * i / 3
        z1 = -H / 2 + fr + inner * (i + 1) / 3 - .04
        tag = "board" if i != 1 else "board_dark"
        b.box((-W / 2 + fr, -T / 2, z0), (W / 2 - fr, T / 2 - .06, z1), tag)
    return b.finish("pen_sign_board")


def build_sign_post():
    b = Builder(14383)
    b.prism((0, 0), .4, 0, 11.6, 8, "post", end_tag="post_top")
    b.prism((0, 0), .55, 11.6, 12.0, 8, "post_top", end_tag="post_top")
    return b.finish("pen_sign_post")


def build_arch():
    b = Builder(14384)
    gap, height = 16.0, 15.0
    for x in (-gap / 2 - .8, gap / 2 + .8):
        b.prism((x, 0), .8, 0, height, 9, "log", end_tag="log_end", ring_tag="log_ring", wobble=.05)
    # crossbeam along x, resting on the posts and sticking out a little at both ends
    b.prism((0, height + .3), .85, -gap / 2 - 2.6, gap / 2 + 2.6, 9, "log", end_tag="log_end", ring_tag="log_ring", axis="x", wobble=.04)
    return b.finish("pen_tunnel_arch")


def atlas_image(path):
    w, h = len(KEYS) * SWATCH, SWATCH
    img = bpy.data.images.new("pen_kit_atlas", w, h, alpha=False)
    img.colorspace_settings.name = "sRGB"
    img.pixels = [(PALETTE[KEYS[((i // 4) % w) // SWATCH]][i % 4] / 255) if i % 4 != 3 else 1.0 for i in range(w * h * 4)]
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    return img


def kit_material(img):
    mat = bpy.data.materials.new("pen_kit")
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


def export(ob, path):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.fbx(
        filepath=path, use_selection=True, object_types={"MESH"}, apply_unit_scale=True, global_scale=0.01,
        axis_forward="-Z", axis_up="Y", colors_type="NONE", mesh_smooth_type="OFF", add_leaf_bones=False,
        path_mode="COPY", embed_textures=True)


def dims(ob):
    xs = [v.co.x for v in ob.data.vertices]
    ys = [v.co.y for v in ob.data.vertices]
    zs = [v.co.z for v in ob.data.vertices]
    # Roblox axes: X = x, Y (up) = z, Z = -y
    return [round(max(xs) - min(xs), 2), round(max(zs) - min(zs), 2), round(max(ys) - min(ys), 2)]


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def instance(ob, loc, rot_z=0.0, scale=(1, 1, 1)):
    c = ob.copy()
    c.data = ob.data
    c.location = loc
    c.rotation_euler = (0, 0, rot_z)
    c.scale = scale
    bpy.context.scene.collection.objects.link(c)
    return c


def stage_preview(scene, pieces, size, samples):
    """A 44 x 32 pen like the game will build it (posts every ~6 studs, a 10-stud gate gap in front), the sign behind, and the
    tunnel arch to one side, on the hub's soft cave-tone grass. Render only; nothing here is exported."""
    post, rails, board, spost, arch = pieces
    W, D, GAP = 44.0, 32.0, 10.0
    hw, hd = W / 2, D / 2
    segs = [((-hw, -hd), (-GAP / 2, -hd)), ((GAP / 2, -hd), (hw, -hd)), ((hw, -hd), (hw, hd)), ((hw, hd), (-hw, hd)), ((-hw, hd), (-hw, -hd))]
    for (ax, ay), (bx, by) in segs:
        length = math.hypot(bx - ax, by - ay)
        n = max(1, math.ceil(length / 6))
        ang = math.atan2(by - ay, bx - ax)
        for k in range(n + 1):
            x, y = ax + (bx - ax) * k / n, ay + (by - ay) * k / n
            instance(post, (x, y, 0))
            if k < n:
                instance(rails, (x, y, 0), ang, (length / n / 6, 1, 1))
    for sx in (-7, 7):
        instance(spost, (sx, hd + 1.2, 0), 0, (1, 1, 1.25))
    instance(board, (0, hd + .9, 12.0))
    instance(arch, (-hw - 30, -hd - 6, 0))
    instance(board, (-hw - 30, -hd - 6.5, 12.4), 0, (.75, 1, .75))
    for ob in (post, rails, board, spost, arch):
        ob.hide_render = True
    bpy.ops.mesh.primitive_plane_add(size=220, location=(0, 0, 0))
    ground = bpy.context.object
    gm = bpy.data.materials.new("ground")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = lin((118, 150, 84))  # soft cave-tone grass
    gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
    ground.data.materials.append(gm)
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = lin((200, 176, 150))
    bg.inputs["Strength"].default_value = 0.8
    scene.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.0
    sun.data.color = (1.0, .9, .78)
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(-30))
    scene.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.angle = math.radians(50)
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.resolution_x = size
    scene.render.resolution_y = int(size * 9 / 16)
    scene.cycles.samples = samples
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    return cam


def aim(cam, loc, target):
    cam.location = Vector(loc)
    cam.rotation_euler = (Vector(target) - cam.location).to_track_quat("-Z", "Y").to_euler()


def main():
    a = args()
    out = os.path.abspath(a["out"])
    os.makedirs(os.path.join(out, "preview"), exist_ok=True)
    scene = reset_scene()
    img = atlas_image(os.path.join(out, "pen_kit_atlas.png"))
    mat = kit_material(img)
    pieces = [build_post(), build_rails(), build_board(), build_sign_post(), build_arch()]
    report = {"palette": PALETTE, "pieces": {}}
    for ob in pieces:
        ob.data.materials.append(mat)
        path = os.path.join(out, ob.name + ".fbx")
        export(ob, path)
        report["pieces"][ob.name] = {"fbx": os.path.relpath(path), "tris": tris(ob), "size_studs_xyz": dims(ob)}
    cam = stage_preview(scene, pieces, a["size"], a["samples"])
    # the game camera from the walkway (like room mock picture 17), the reference-like 3/4 view (frame 01), and the tunnel arch
    views = {"walkway": ((-6, -52, 22), (0, 0, 3)), "three_quarter": ((34, -44, 26), (0, 2, 2)),
             "close_fence": ((-14, -28, 7), (-14, -16, 2)), "arch": ((-44, -66, 11), (-52, -22, 8))}
    for name, (loc, target) in views.items():
        aim(cam, loc, target)
        scene.render.filepath = os.path.join(out, "preview", name + ".png")
        bpy.ops.render.render(write_still=True)
    with open(os.path.join(out, "report.json"), "w") as f:
        json.dump(report, f, indent=1)
    print("PEN KIT", json.dumps(report["pieces"]))


main()
