"""BD-1355 (docs/255 proposal 1; owner 2026-12-03): one calm skybox per biome, rendered in Blender (headless, CPU).

    blender -b -t 4 -P tools/blender_biome_sky.py -- [--out build/sky] [--size 512] [--samples 16] [--biome volcano]

Each biome is a Blender world shader: a soft vertical gradient (horizon -> mid -> zenith, the owner's colour words: meadow blue,
jungle teal, desert pale gold, tundra icy pale blue, volcano dusky purple-red) plus a band of soft toon clouds (lit tops, a tinted
shadow band underneath). No sun disc (Roblox draws the sun). A 90-degree camera renders the six cube faces Bk, Dn, Ft, Lf, Rt, Up.

Seam-safe by design (Roblox's exact face orientation is not documented): the gradient depends only on elevation, the clouds repeat
every 90 degrees of azimuth (so any face order or mirror still joins), stay between about 3 and 30 degrees of elevation (never
touching the top edge of a side face or the Up face), the Up face is a pure radial gradient and the Dn face one flat colour.
Output: <out>/<biome>/sky_<biome>_<Face>.png (RGB, 8 bit). Colours are sRGB numbers; the view transform is Standard so they come out unchanged.
"""
import math
import os
import sys

import bpy

# sRGB 0..255. horizon matches BiomeRotation.Looks[*].horizon family (the fog band sits on it); zenith = the owner's word.
BIOMES = {
    "meadow": {"horizon": (214, 238, 252), "mid": (150, 204, 250), "zenith": (88, 160, 236),
               "lit": (255, 255, 255), "shade": (196, 218, 242), "seed": 1.0, "cover": .50},
    "jungle": {"horizon": (190, 232, 218), "mid": (112, 190, 184), "zenith": (46, 128, 134),
               "lit": (238, 252, 244), "shade": (158, 204, 194), "seed": 7.0, "cover": .54},
    "desert": {"horizon": (252, 230, 180), "mid": (240, 210, 146), "zenith": (218, 178, 112),
               "lit": (255, 248, 230), "shade": (232, 200, 154), "seed": 13.0, "cover": .54},
    "tundra": {"horizon": (238, 248, 255), "mid": (200, 228, 248), "zenith": (150, 196, 232),
               "lit": (255, 255, 255), "shade": (206, 224, 242), "seed": 19.0, "cover": .47},
    "volcano": {"horizon": (206, 136, 112), "mid": (150, 84, 98), "zenith": (82, 50, 78),
                "lit": (224, 172, 156), "shade": (140, 90, 104), "seed": 29.0, "cover": .53},
}
FACES = {  # Blender camera Euler (radians); camera looks down its local -Z with +Y up
    "Ft": (math.pi / 2, 0, 0),             # +Y
    "Rt": (math.pi / 2, 0, -math.pi / 2),  # +X
    "Bk": (math.pi / 2, 0, math.pi),       # -Y
    "Lf": (math.pi / 2, 0, math.pi / 2),   # -X
    "Up": (math.pi, 0, 0),                 # +Z
    "Dn": (0, 0, 0),                       # -Z
}


def args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = {"out": "build/sky", "size": 512, "samples": 16, "biome": "all"}
    for i in range(0, len(argv) - 1, 2):
        key = argv[i].lstrip("-")
        out[key] = int(argv[i + 1]) if key in ("size", "samples") else argv[i + 1]
    return out


def lin(c):
    def ch(v):
        v = v / 255
        return v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4
    return (ch(c[0]), ch(c[1]), ch(c[2]), 1.0)


def sock(sockets, ident):
    for s in sockets:
        if s.identifier == ident:
            return s
    raise KeyError(ident)


class G:
    def __init__(self, tree):
        self.t, self.n, self.l = tree, tree.nodes, tree.links

    def node(self, kind, **props):
        nd = self.n.new(kind)
        for k, v in props.items():
            setattr(nd, k, v)
        return nd

    def math(self, op, a, b=None, clamp=False):
        nd = self.node("ShaderNodeMath", operation=op, use_clamp=clamp)
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                nd.inputs[i].default_value = v
            else:
                self.l.new(v, nd.inputs[i])
        return nd.outputs[0]

    def smooth(self, v, lo, hi):
        nd = self.node("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP", clamp=True)
        self.l.new(v, nd.inputs["Value"])
        nd.inputs["From Min"].default_value, nd.inputs["From Max"].default_value = lo, hi
        return nd.outputs["Result"]

    def mix(self, fac, a, b):
        nd = self.node("ShaderNodeMix", data_type="RGBA")
        self.l.new(fac, sock(nd.inputs, "Factor_Float"))
        for ident, v in (("A_Color", a), ("B_Color", b)):
            if isinstance(v, tuple):
                sock(nd.inputs, ident).default_value = v
            else:
                self.l.new(v, sock(nd.inputs, ident))
        return sock(nd.outputs, "Result_Color")


def build_world(look):
    world = bpy.data.worlds.new("Sky")
    world.use_nodes = True
    g = G(world.node_tree)
    g.n.clear()
    coord = g.node("ShaderNodeTexCoord")
    sep = g.node("ShaderNodeSeparateXYZ")
    g.l.new(coord.outputs["Generated"], sep.inputs[0])
    x, y, z = sep.outputs[0], sep.outputs[1], sep.outputs[2]
    elev = g.math("ARCSINE", g.math("MINIMUM", g.math("MAXIMUM", z, -1.0), 1.0))  # radians
    azim = g.math("ARCTAN2", y, x)

    # gradient by elevation only (the Up face is radial, the Dn face flat)
    ramp = g.node("ShaderNodeValToRGB")
    g.l.new(g.math("DIVIDE", g.math("MAXIMUM", elev, 0.0), math.pi / 2), ramp.inputs["Fac"])
    els = ramp.color_ramp.elements
    els[0].position, els[0].color = 0.0, lin(look["horizon"])
    els[1].position, els[1].color = .6, lin(look["zenith"])
    mid = els.new(.14)
    mid.color = lin(look["mid"])
    sky = ramp.outputs["Color"]

    # clouds: 4D noise on a 90-degree periodic azimuth ring x elevation
    a4 = g.math("MULTIPLY", azim, 4.0)
    ca, sa = g.math("COSINE", a4), g.math("SINE", a4)

    def cloud_at(drop):
        e = g.math("SUBTRACT", elev, drop)
        vec = g.node("ShaderNodeCombineXYZ")
        # one azimuth radian = 4 ring units, one elevation radian = 9 units: clouds come out about twice as wide as tall
        g.l.new(g.math("MULTIPLY", ca, 1.0), vec.inputs[0])
        g.l.new(g.math("MULTIPLY", sa, 1.0), vec.inputs[1])
        g.l.new(g.math("MULTIPLY", e, 9.0), vec.inputs[2])
        noise = g.node("ShaderNodeTexNoise", noise_dimensions="4D")
        noise.inputs["Scale"].default_value = .6
        noise.inputs["Detail"].default_value = 3.0
        noise.inputs["Roughness"].default_value = .45
        noise.inputs["W"].default_value = look["seed"]
        g.l.new(vec.outputs[0], noise.inputs["Vector"])
        # band: fade in above the horizon, fade out by about 30 degrees; flatter, fuller clouds low down
        band = g.math("MULTIPLY", g.smooth(e, .09, .18), g.math("SUBTRACT", 1.0, g.smooth(e, .36, .56)))
        c = g.math("SUBTRACT", noise.outputs["Fac"], g.math("MULTIPLY", g.math("SUBTRACT", 1.0, band), .5))
        return g.smooth(c, look["cover"], look["cover"] + .035)  # a soft toon edge, not a hard alias

    body = cloud_at(0.0)
    below = cloud_at(.035)  # the cloud's own underside: where the point below is open sky
    lit = g.math("MULTIPLY", body, below)
    col = g.mix(g.math("MULTIPLY", body, .94), sky, lin(look["shade"]))
    col = g.mix(g.math("MULTIPLY", lit, .96), col, lin(look["lit"]))

    bg = g.node("ShaderNodeBackground")
    g.l.new(col, bg.inputs["Color"])
    bg.inputs["Strength"].default_value = 1.0
    out = g.node("ShaderNodeOutputWorld")
    g.l.new(bg.outputs[0], out.inputs["Surface"])
    return world


def main():
    a = args()
    scene = bpy.context.scene
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = a["samples"]
    scene.cycles.use_denoising = False
    scene.render.resolution_x = scene.render.resolution_y = a["size"]
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.image_settings.color_depth = "8"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0
    scene.view_settings.gamma = 1
    cam_data = bpy.data.cameras.new("SkyCam")
    cam_data.lens_unit = "FOV"
    cam_data.angle = math.pi / 2
    cam_data.sensor_fit = "HORIZONTAL"
    cam = bpy.data.objects.new("SkyCam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    names = list(BIOMES) if a["biome"] == "all" else [a["biome"]]
    for name in names:
        scene.world = build_world(BIOMES[name])
        folder = os.path.join(os.path.abspath(a["out"]), name)
        os.makedirs(folder, exist_ok=True)
        for face, rot in FACES.items():
            cam.rotation_euler = rot
            scene.render.filepath = os.path.join(folder, "sky_%s_%s.png" % (name, face))  # the file stem is the upload name
            bpy.ops.render.render(write_still=True)
        print("SKY", name, folder)


main()
