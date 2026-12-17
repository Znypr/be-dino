"""Preview a biome grove of kit meshes with their own textures (TODAY) or with palette variants (tools/veg_palette_bake.py), for a review sheet.

    blender -b --factory-startup -P tools/blender/preview_palette_grove.py -- --orig build/veg-hq/palette/orig \
        --variants build/veg-hq/palette/jungle --biome jungle --out build/veg-hq/palette/grove_jungle

Writes <out>_today.png and <out>_new.png from the same camera. Pieces: (asset id, height in studs, count); positions from a fixed seed.
Not the game renderer (Cycles, white sky + sun): a look check of the colours, not of Roblox lighting.
"""
import math
import os
import random
import sys

import bpy

PIECES = [("139306681391247", 20.0, 6), ("136970222010366", 4.5, 7), ("80843788267545", 3.6, 7), ("107416773840661", 2.6, 8),
          ("83786014984437", 2.8, 8)]


def args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = {}
    for i in range(0, len(argv) - 1, 2):
        out[argv[i].lstrip("-")] = argv[i + 1]
    return out


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_piece(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    objs = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return ob


def material(name, tex):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    img = nt.nodes.new("ShaderNodeTexImage")
    img.image = bpy.data.images.load(tex, check_existing=True)
    nt.links.new(img.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = .8
    return m


def main():
    a = args()
    reset()
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = int(a.get("samples", 48))
    sc.cycles.device = "CPU"
    sc.render.resolution_x, sc.render.resolution_y = 1400, 1050
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (.62, .74, .9, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = .9
    sc.world = world
    bpy.ops.object.light_add(type="SUN", rotation=(math.radians(50), 0, math.radians(35)))
    bpy.context.object.data.energy = 3.2
    bpy.ops.mesh.primitive_plane_add(size=400)
    ground = bpy.context.object
    gm = bpy.data.materials.new("ground")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (.16, .2, .08, 1)
    ground.data.materials.append(gm)
    rnd = random.Random(7)
    placed = []  # (template object, height, x, y, rot, variant index)
    templates = {}
    for aid, h, n in PIECES:
        ob = import_piece(os.path.join(a["orig"], aid, "mesh_0.gltf"))
        s = h / max(ob.dimensions.z, 1e-3)
        ob.scale = (s, s, s)
        bpy.ops.object.transform_apply(scale=True)
        zmin = min((ob.matrix_world @ v.co).z for v in ob.data.vertices)
        ob.location.z -= zmin
        ob.hide_render = True
        templates[aid] = ob
        reach = 34 if h > 10 else 30
        for _ in range(n):
            for _try in range(40):
                x, y = rnd.uniform(-reach, reach), rnd.uniform(-reach * .6, reach * 1.2)
                r = 7.5 if h > 10 else 2.2
                if all(math.hypot(x - p[2], y - p[3]) > r + p[5] for p in placed):
                    # the same pick weights as VegPalette (common colour first, rare accents last)
                    var = rnd.choices(range(8), weights=[.24, .17, .14, .12, .1, .09, .08, .06])[0]
                    placed.append((aid, h, x, y, rnd.uniform(0, 6.28), r, var))
                    break
    for mode in ("today", "new"):
        for o in [o for o in bpy.data.objects if o.get("grove")]:
            bpy.data.objects.remove(o, do_unlink=True)
        for i, (aid, h, x, y, rot, r, var) in enumerate(placed):
            t = templates[aid]
            o = t.copy()
            o.data = t.data.copy()
            o.hide_render = False
            o["grove"] = 1
            o.location = (x, y, t.location.z)
            o.rotation_euler = (0, 0, rot)
            bpy.context.collection.objects.link(o)
            tex = os.path.join(a["orig"], aid, "texture_0.png") if mode == "today" else \
                os.path.join(a["variants"], f"{aid}_{a['biome']}_{var + 1}.png")
            o.data.materials.clear()
            o.data.materials.append(material(f"{aid}_{mode}_{var}", tex))
        cam_data = bpy.data.cameras.new("cam")
        cam_data.lens = 26
        cam = bpy.data.objects.new("cam", cam_data)
        bpy.context.collection.objects.link(cam)
        cam.location = (0, -58, 11)
        cam.rotation_euler = (math.radians(82), 0, 0)
        sc.camera = cam
        sc.render.filepath = a["out"] + f"_{mode}.png"
        bpy.ops.render.render(write_still=True)
        print("RENDERED", sc.render.filepath)


main()
