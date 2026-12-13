"""Mutation variant pilot (lead brief 2026-12-13, OWNER "can we do this for mutations?"): Compy V4 in every variant, rendered with 3D FX.

Two steps, headless (Blender 5.1), on assets/blender/creatures/Compy_V4.blend (never saved back):
  1. position maps (once): every part's texture texels -> normalised model-space position, so tools/variant_bake.py can run gradients and
     sparkle in 3D (no seams, the same gradient across head, body and tail):
        blender --background assets/blender/creatures/Compy_V4.blend --python tools/blender/compy_variants.py -- --bake-pos build/variant-bake/pos
  2. the lineup: one shot per variant at one framing (front three-quarter, low, like the reference frame), textures from
     build/variant-bake/compy/<variant>/<part>.png ("base" = the original textures), plus that variant's 3D FX:
        blender --background assets/blender/creatures/Compy_V4.blend --python tools/blender/compy_variants.py -- --render build/variant-bake
     -> build/variant-bake/shots/<variant>.png (then tools/variant_bake.py --sheet)

FX are real 3D (OWNER: particle auras "too 2D", untextured Neon shells "really poor"): a halo = a torus with a two-colour gradient
emission and a soft glow shell, a ground light = an emissive radial-gradient disc on the ground plus a coloured point light, glints =
small four-point star meshes turned to the camera, smoke = a few stretched translucent wisps rising behind the dino. Mesh/material
recipes are the lab's; the game version would rebuild them as MeshParts with a gradient texture (rendered here) and Lights.
"""
import json
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
PALETTES = json.loads((ROOT / 'tools/variant_palettes.json').read_text(encoding='utf-8'))
PARTS = ['Body', 'Head', 'LeftArm', 'LeftLeg', 'RightArm', 'RightLeg', 'Tail']

argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []


def arg(name, default=None):
    return argv[argv.index(name) + 1] if name in argv else default


def lin(c):
    c = c / 255.0
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def rgba(c, a=1.0):
    return (lin(c[0]), lin(c[1]), lin(c[2]), a)


def meshes():
    return [bpy.data.objects[p] for p in PARTS]


def model_bounds():
    pts = [o.matrix_world @ Vector(c) for o in meshes() for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return lo, hi


def tex_node(obj):
    return next(n for n in obj.active_material.node_tree.nodes if n.type == 'TEX_IMAGE')


# ------------------------------------------------------------------ 1. position maps
def bake_pos(out):
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    lo, hi = model_bounds()
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 1
    scene.render.bake.margin = 6
    for o in meshes():
        size = tex_node(o).image.size[:]
        img = bpy.data.images.new(f'pos_{o.name}', size[0], size[1], float_buffer=True)
        img.colorspace_settings.name = 'Non-Color'
        mat = o.active_material.copy()
        o.active_material = mat
        nt = mat.node_tree
        for n in list(nt.nodes):
            nt.nodes.remove(n)
        outn = nt.nodes.new('ShaderNodeOutputMaterial')
        emi = nt.nodes.new('ShaderNodeEmission')
        geo = nt.nodes.new('ShaderNodeNewGeometry')
        mr = nt.nodes.new('ShaderNodeVectorMath')     # (p - lo) / (hi - lo)
        mr.operation = 'SUBTRACT'
        mr.inputs[1].default_value = lo
        dv = nt.nodes.new('ShaderNodeVectorMath')
        dv.operation = 'DIVIDE'
        dv.inputs[1].default_value = hi - lo
        nt.links.new(geo.outputs['Position'], mr.inputs[0])
        nt.links.new(mr.outputs[0], dv.inputs[0])
        nt.links.new(dv.outputs[0], emi.inputs['Color'])
        nt.links.new(emi.outputs[0], outn.inputs['Surface'])
        target = nt.nodes.new('ShaderNodeTexImage')
        target.image = img
        nt.nodes.active = target
        bpy.ops.object.select_all(action='DESELECT')
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.bake(type='EMIT')
        import numpy as np
        px = np.empty(size[0] * size[1] * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        # Blender rows run bottom-up; flip to image (top-down) order. Alpha 0 = no texel (outside every UV island).
        arr = px.reshape(size[1], size[0], 4)[::-1]
        np.save(out / f'{o.name.lower()}.npy', arr)
        print('baked', o.name, size)


# ------------------------------------------------------------------ 2. lineup
def emission_mat(name, col, strength=2.0, alpha=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    o = nt.nodes.new('ShaderNodeOutputMaterial')
    e = nt.nodes.new('ShaderNodeEmission')
    e.inputs['Color'].default_value = rgba(col)
    e.inputs['Strength'].default_value = strength
    if alpha < 1.0:
        t = nt.nodes.new('ShaderNodeBsdfTransparent')
        mx = nt.nodes.new('ShaderNodeMixShader')
        mx.inputs[0].default_value = alpha
        nt.links.new(t.outputs[0], mx.inputs[1])
        nt.links.new(e.outputs[0], mx.inputs[2])
        nt.links.new(mx.outputs[0], o.inputs['Surface'])
    else:
        nt.links.new(e.outputs[0], o.inputs['Surface'])
    return m


def gradient_halo_mat(a, b):
    """Halo: emission that runs a -> b -> a around the ring (object-space angle), with a bright core."""
    m = bpy.data.materials.new('halo')
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    o = nt.nodes.new('ShaderNodeOutputMaterial')
    e = nt.nodes.new('ShaderNodeEmission')
    e.inputs['Strength'].default_value = 3.0
    tc = nt.nodes.new('ShaderNodeTexCoord')
    sep = nt.nodes.new('ShaderNodeSeparateXYZ')
    ang = nt.nodes.new('ShaderNodeMath')
    ang.operation = 'ARCTAN2'
    mp = nt.nodes.new('ShaderNodeMapRange')
    mp.inputs['From Min'].default_value = -math.pi
    mp.inputs['From Max'].default_value = math.pi
    pp = nt.nodes.new('ShaderNodeMath')
    pp.operation = 'PINGPONG'
    pp.inputs[1].default_value = 0.5
    ramp = nt.nodes.new('ShaderNodeValToRGB')
    ramp.color_ramp.elements[0].color = rgba(a)
    ramp.color_ramp.elements[1].color = rgba(b)
    ramp.color_ramp.elements[1].position = 0.5
    nt.links.new(tc.outputs['Object'], sep.inputs[0])
    nt.links.new(sep.outputs['Y'], ang.inputs[0])
    nt.links.new(sep.outputs['X'], ang.inputs[1])
    nt.links.new(ang.outputs[0], mp.inputs['Value'])
    nt.links.new(mp.outputs['Result'], pp.inputs[0])
    nt.links.new(pp.outputs[0], ramp.inputs['Fac'])
    nt.links.new(ramp.outputs['Color'], e.inputs['Color'])
    nt.links.new(e.outputs[0], o.inputs['Surface'])
    return m


def disc_mat(col):
    """Ground light: emissive disc, strongest in the middle, fading to fully transparent at the rim."""
    m = bpy.data.materials.new('disc')
    m.use_nodes = True
    m.blend_method = 'BLEND' if hasattr(m, 'blend_method') else None
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    o = nt.nodes.new('ShaderNodeOutputMaterial')
    e = nt.nodes.new('ShaderNodeEmission')
    e.inputs['Color'].default_value = rgba(col)
    e.inputs['Strength'].default_value = 5.0
    t = nt.nodes.new('ShaderNodeBsdfTransparent')
    mx = nt.nodes.new('ShaderNodeMixShader')
    grad = nt.nodes.new('ShaderNodeTexGradient')
    grad.gradient_type = 'SPHERICAL'
    tc = nt.nodes.new('ShaderNodeTexCoord')
    pw = nt.nodes.new('ShaderNodeMath')
    pw.operation = 'POWER'
    pw.inputs[1].default_value = 1.6
    nt.links.new(tc.outputs['Object'], grad.inputs['Vector'])
    nt.links.new(grad.outputs['Fac'], pw.inputs[0])
    nt.links.new(pw.outputs[0], mx.inputs[0])
    nt.links.new(t.outputs[0], mx.inputs[1])
    nt.links.new(e.outputs[0], mx.inputs[2])
    nt.links.new(mx.outputs[0], o.inputs['Surface'])
    return m


def smoke_mat(col):
    """Real volumetric wisps (not flat cards): density = noise x a soft spherical falloff, a little self-glow in the variant colour."""
    m = bpy.data.materials.new('smoke')
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    o = nt.nodes.new('ShaderNodeOutputMaterial')
    v = nt.nodes.new('ShaderNodeVolumePrincipled')
    v.inputs['Color'].default_value = rgba(col)
    v.inputs['Emission Color'].default_value = rgba(col)
    v.inputs['Emission Strength'].default_value = 1.4
    tc = nt.nodes.new('ShaderNodeTexCoord')
    noise = nt.nodes.new('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value = 2.2
    noise.inputs['Detail'].default_value = 6.0
    grad = nt.nodes.new('ShaderNodeTexGradient')
    grad.gradient_type = 'SPHERICAL'
    mul = nt.nodes.new('ShaderNodeMath')
    mul.operation = 'MULTIPLY'
    sub = nt.nodes.new('ShaderNodeMath')
    sub.operation = 'SUBTRACT'
    sub.inputs[1].default_value = 0.42
    sc = nt.nodes.new('ShaderNodeMath')
    sc.operation = 'MULTIPLY'
    sc.inputs[1].default_value = 26.0
    nt.links.new(tc.outputs['Object'], noise.inputs['Vector'])
    nt.links.new(tc.outputs['Object'], grad.inputs['Vector'])
    nt.links.new(noise.outputs['Fac'], sub.inputs[0])
    nt.links.new(sub.outputs[0], mul.inputs[0])
    nt.links.new(grad.outputs['Fac'], mul.inputs[1])
    nt.links.new(mul.outputs[0], sc.inputs[0])
    nt.links.new(sc.outputs[0], v.inputs['Density'])
    nt.links.new(v.outputs[0], o.inputs['Volume'])
    return m


def star(name, loc, size, mat, cam):
    bm = bmesh.new()
    c = bm.verts.new((0, 0, 0))
    ring = []
    for i in range(8):
        a = math.pi * i / 4
        r = size if i % 2 == 0 else size * 0.18
        ring.append(bm.verts.new((r * math.cos(a), r * math.sin(a), 0)))
    for i in range(8):
        bm.faces.new([c, ring[i], ring[(i + 1) % 8]])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    ob.location = loc
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.append(mat)
    d = cam.location - Vector(loc)
    ob.rotation_euler = d.to_track_quat('Z', 'Y').to_euler()
    return ob


def build_scene(lo, hi):
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = int(arg('--samples', 64))
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 600, 440
    scene.render.film_transparent = False
    scene.view_settings.view_transform = 'Standard'   # AgX turned the gold olive; Standard is closer to Roblox's own look
    scene.view_settings.look = 'None'
    world = bpy.data.worlds.new('sky')
    world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == 'BACKGROUND')
    bg.inputs['Color'].default_value = rgba((176, 214, 246))
    bg.inputs['Strength'].default_value = 0.9
    scene.world = world
    # ground: grass with a dirt path under the dino (the reference frame's set)
    floor_z = lo.z
    bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, floor_z))
    g = bpy.context.active_object
    g.data.materials.append(matte('grass', (104, 178, 74)))
    bpy.ops.mesh.primitive_circle_add(vertices=64, radius=2.6, fill_type='NGON', location=(0, (lo.y + hi.y) / 2, floor_z + 0.003))
    p = bpy.context.active_object
    p.data.materials.append(matte('path', (196, 140, 86)))
    sun = bpy.data.lights.new('sun', 'SUN')
    sun.energy, sun.angle = 3.2, math.radians(6)
    so = bpy.data.objects.new('sun', sun)
    so.rotation_euler = (math.radians(50), math.radians(-18), math.radians(-35))
    scene.collection.objects.link(so)
    # camera: front three-quarter, slightly low, the dino filling the frame
    cam_d = bpy.data.cameras.new('cam')
    cam_d.lens = 50
    cam = bpy.data.objects.new('cam', cam_d)
    scene.collection.objects.link(cam)
    scene.camera = cam
    centre = (lo + hi) / 2
    cam.location = centre + Vector((2.9, 7.7, 1.1))
    cam.rotation_euler = (centre + Vector((0, 0, 0.5)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    return cam, floor_z


def matte(name, col):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    pr = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    pr.inputs['Base Color'].default_value = rgba(col)
    pr.inputs['Roughness'].default_value = 0.9
    return m


def add_fx(fx, lo, hi, cam, floor_z):
    made = []
    centre = (lo + hi) / 2
    head_top = Vector((0.0, bpy.data.objects['Head'].matrix_world.translation.y + 0.2, hi.z + 0.28))
    if 'halo' in fx:
        a, b = fx['halo']
        bpy.ops.mesh.primitive_torus_add(major_radius=0.5, minor_radius=0.06, major_segments=96, minor_segments=24, location=head_top)
        h = bpy.context.active_object
        h.rotation_euler = (math.radians(14), 0, 0)
        h.data.materials.append(gradient_halo_mat(a, b))
        bpy.ops.object.shade_smooth()
        bpy.ops.mesh.primitive_torus_add(major_radius=0.5, minor_radius=0.16, major_segments=96, minor_segments=24, location=head_top)
        s = bpy.context.active_object
        s.rotation_euler = h.rotation_euler
        s.data.materials.append(emission_mat('halo_glow', a, 1.5, alpha=0.18))
        s.visible_shadow = False
        made += [h, s]
    if 'disc' in fx:
        bpy.ops.mesh.primitive_circle_add(vertices=96, radius=1.9, fill_type='TRIFAN', location=(centre.x, centre.y, floor_z + 0.01))
        d = bpy.context.active_object
        d.data.materials.append(disc_mat(fx['disc']))
        d.visible_shadow = False
        pl = bpy.data.lights.new('disc_light', 'POINT')
        pl.energy, pl.color, pl.shadow_soft_size = 60, tuple(lin(c) for c in fx['disc']), 1.0
        plo = bpy.data.objects.new('disc_light', pl)
        plo.location = (centre.x, centre.y + 0.6, floor_z + 0.45)
        bpy.context.scene.collection.objects.link(plo)
        made += [d, plo]
    if 'glints' in fx:
        gm = emission_mat('glint', fx['glints'], 6.0)
        spots = [(0.85, 0.5, 0.75), (-0.8, 0.3, 0.2), (0.6, 0.2, -0.45), (-0.55, 0.4, 1.0), (0.2, 0.7, 1.25)]
        for i, (sx, sy, sz) in enumerate(spots):
            loc = centre + Vector((sx * (hi.x - lo.x), sy, sz))
            made.append(star(f'glint{i}', loc, 0.09 + 0.04 * (i % 2), gm, cam))
    if 'smoke' in fx:
        sm = smoke_mat(fx['smoke'])
        for i, (sx, sz, sc) in enumerate([(-0.75, 0.0, 0.42), (0.8, 0.3, 0.36), (-0.55, 1.0, 0.32), (0.6, 1.2, 0.28), (0.05, 1.75, 0.26),
                                          (-0.95, 0.6, 0.3)]):
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1, location=centre + Vector((sx, -0.3, sz - 0.5)))
            w = bpy.context.active_object
            w.scale = (sc, sc, sc * 1.9)
            w.rotation_euler = (0, math.radians(14 * (i % 3 - 1)), 0)
            w.data.materials.append(sm)
            w.visible_shadow = False
            made.append(w)
    return made


def render(root):
    root = Path(root)
    lo, hi = model_bounds()
    cam, floor_z = build_scene(lo, hi)
    for o in meshes():
        # glossy plastic like the game's MeshPart (SurfaceAppearance-less), textures swapped per variant
        pr = next((n for n in o.active_material.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
        if pr:
            pr.inputs['Roughness'].default_value = 0.55
    originals = {o.name: tex_node(o).image.filepath for o in meshes()}
    only = set(arg('--only', '').split(',')) - {''}
    out = root / 'shots'
    out.mkdir(parents=True, exist_ok=True)
    for key, spec in PALETTES.items():
        if key.startswith('_') or (only and key not in only):
            continue
        for o in meshes():
            node = tex_node(o)
            path = originals[o.name] if spec.get('keep') else str(root / 'compy' / key / f'{o.name.lower()}.png')
            node.image = bpy.data.images.load(bpy.path.abspath(path), check_existing=False)
        made = add_fx(spec.get('fx', {}), lo, hi, cam, floor_z)
        bpy.context.scene.render.filepath = str(out / f'{key}.png')
        bpy.ops.render.render(write_still=True)
        print('shot', key)
        for ob in made:
            bpy.data.objects.remove(ob, do_unlink=True)


if '--bake-pos' in argv:
    bake_pos(arg('--bake-pos'))
elif '--render' in argv:
    render(arg('--render'))
else:
    print('nothing to do: pass --bake-pos DIR or --render ROOT')
