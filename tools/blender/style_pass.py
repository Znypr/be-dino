"""Dino models redo, style proposals (owner 2026-12-14: "Try different art styles that fit our game with blender and Roblox ai").
Headless Blender pass on a finished parts .blend (built by build_dino_parts.py: one mesh per part, origins at joints, one packed
texture per part). Writes a NEW .blend; the input is never changed.

    blender --background --python tools/blender/style_pass.py -- <in.blend> <out.blend> <style>

styles:
  lowpoly  faceted low-poly look: each part decimated (collapse to RATIO of its triangles), flat shaded.
  toon     cel look: texture brightness quantised into BANDS with a little more saturation, plus an ink outline made as an
           inverted hull (a copy of each part pushed out along the normals with reversed winding; Roblox culls back faces, so
           only the dark rim shows). The hull's UVs point at a small black block painted into the texture's corner, so each
           part keeps one mesh and one texture.
"""
import os
import sys

import bmesh
import bpy
import numpy as np

RATIO = 0.2
BANDS = 4
OUTLINE = 0.045  # studs
INK = 6  # px of black in the texture corner the hull samples


def meshes():
    return [o for o in bpy.data.objects if o.type == "MESH"]


def part_image(ob):
    for slot in ob.material_slots:
        if slot.material and slot.material.use_nodes:
            for n in slot.material.node_tree.nodes:
                if n.type == "TEX_IMAGE" and n.image:
                    return n.image
    return None


def lowpoly():
    for ob in meshes():
        mod = ob.modifiers.new("lp", "DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = RATIO
        mod.use_collapse_triangulate = True
        with bpy.context.temp_override(object=ob, active_object=ob):
            bpy.ops.object.modifier_apply(modifier=mod.name)
        for p in ob.data.polygons:
            p.use_smooth = False
        print("LOWPOLY", ob.name, len(ob.data.polygons))


def toon_texture(img):
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    rgb = px[..., :3]
    mx = rgb.max(axis=2, keepdims=True)
    mn = rgb.min(axis=2, keepdims=True)
    v = mx
    chroma = rgb - mn
    # quantise brightness into bands (keep the hue), a little more saturation
    vq = np.clip(np.round(v * BANDS) / BANDS, 0.18, 1.0)
    scale = np.where(v > 1e-4, vq / np.maximum(v, 1e-4), 0.0)
    sat = 1.15
    grey = mn * scale
    rgb2 = np.clip(grey + chroma * scale * sat - (sat - 1.0) * 0.0, 0.0, 1.0)
    px[..., :3] = rgb2
    px[0:INK, 0:INK, :3] = 0.06  # ink block, bottom-left corner (Blender pixel rows start at the bottom)
    img.pixels[:] = px.ravel()
    img.pack()


def toon():
    done = set()
    for ob in meshes():
        img = part_image(ob)
        if img and img.name not in done:
            toon_texture(img)
            done.add(img.name)
        w = img.size[0] if img else 256
        corner = (INK * 0.5) / w
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bm.normal_update()
        uv = bm.loops.layers.uv.active
        faces = list(bm.faces)
        copy = bmesh.ops.duplicate(bm, geom=faces)
        vmap = copy["vert_map"]
        for v_old, v_new in vmap.items():
            if isinstance(v_old, bmesh.types.BMVert):
                v_new.co = v_old.co + v_old.normal * OUTLINE
        new_faces = [f for f in copy["geom"] if isinstance(f, bmesh.types.BMFace)]
        bmesh.ops.reverse_faces(bm, faces=new_faces)
        if uv:
            for f in new_faces:
                for loop in f.loops:
                    loop[uv].uv = (corner, corner)
        bm.to_mesh(ob.data)
        bm.free()
        print("TOON", ob.name, len(ob.data.polygons))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    src, out, style = argv
    bpy.ops.wm.open_mainfile(filepath=src)
    {"lowpoly": lowpoly, "toon": toon}[style]()
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=out, compress=True)
    print("SAVED", out)


main()
