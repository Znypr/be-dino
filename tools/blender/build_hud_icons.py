"""HUD icons: one outline (owner 2026-12-13: "eggs outline is differnt from dino outline. really incohesive"; BD-1484 paw icon).

ONE shared Blender setup for every icon of the HUD v3 right column, so they read as one set (docs/267 s2 "HUD icons: one outline"):
the same camera, the same three lights, the same canvas, the same padding and ONE dark outline plate of a fixed width behind every
silhouette. The symbol is scaled to fit; the outline is NOT scaled with it, so its pixel width is identical on every icon.

Run headless (no Studio, no MCP session):
    "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" --background --python tools/blender/build_hud_icons.py
Optional: `-- --samples 128`, `-- --only hud_egg,hud_paw`, `-- --out <folder>` (default resources/ui/v2/icons). Outputs:
    resources/ui/v2/icons/hud-egg-v2.png    512 x 512 RGBA, the EGG square (green-spotted egg, the same egg as BD-047)
    resources/ui/v2/icons/hud-paw-v2.png    512 x 512 RGBA, the PAW square / Dinos inventory (BD-1484: a chunky three-toed dino paw)
    tools/blender/hud_icons.blend           the scene, one collection per icon (only on a full run)

The rule (numbers also in docs/267):
    canvas 512 px square, transparent; camera orthographic, scale 2.6 world units across the canvas
    outline: one flat plate, colour #10100B (UiTokens.Outline.icon), width OUT_PX = 30 px at 512 (5.9 % of the canvas), round joins
    padding: the outlined silhouette's longer side = 88 % of the canvas, centred (6 % free on each side)
    light (v2, shaded): crisp warm key sun 3.0 from the top-left (10 deg = a tight highlight), cool fill 0.4 from the right, warm rim 2.4
          from behind lower-right, world ambient 0.28 (the lower-right side falls into real shade); Standard view
    surface: glossy coated plastic, colour darkened toward the silhouette (painted edge shade) and multiplied by AO where parts meet;
          round parts are ellipsoids (real volume), never flat extrusions (v1 was flat and was rejected in the lead review)
No text is baked in. The 2D outlines are point lists; Blender models and renders everything, nothing is drawn per pixel. The helpers are
those of build_shop_tiles.py (BD-047), copied on purpose: that script renders on import.
"""
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
BLEND = ROOT / 'tools/blender/hud_icons.blend'

argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
SAMPLES = int(argv[argv.index('--samples') + 1]) if '--samples' in argv else 128
ONLY = set(argv[argv.index('--only') + 1].split(',')) if '--only' in argv else None
OUT = Path(argv[argv.index('--out') + 1]) if '--out' in argv else ROOT / 'resources/ui/v2/icons'

# ---------------------------------------------------------------- THE rule (one place; docs/267 s2 "HUD icons: one outline")
PX = 512                     # canvas
ORTHO = 2.6                  # world units across the canvas
OUT_PX = 30                  # outline width in canvas pixels
OUT_W = OUT_PX * ORTHO / PX  # ... in world units
FILL = 0.88                  # the outlined silhouette's longer side, as a share of the canvas
OUTLINE = (16, 16, 11)       # #10100B = UiTokens.Outline.icon

# docs/114 s5 palette
CREAM = (247, 234, 196)      # Cream egg #F7EAC4
EGG_GREEN = (29, 175, 75)    # Green egg #1DAF4B
DINO_GREEN = (58, 172, 50)   # the dino green of the DINOS icon family (deeper than the accent green so it holds on orange)
CLAW = (255, 246, 214)


def lin(c):
    c = c / 255.0
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def rgba(rgb255, a=1.0):
    return (lin(rgb255[0]), lin(rgb255[1]), lin(rgb255[2]), a)


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def lighter(c, t):
    return mix(c, (255, 255, 255), t)


# ---------------------------------------------------------------- 2D outline helpers
def area(pts):
    return 0.5 * sum(pts[i][0] * pts[(i + 1) % len(pts)][1] - pts[(i + 1) % len(pts)][0] * pts[i][1] for i in range(len(pts)))


def ccw(pts):
    return pts if area(pts) > 0 else pts[::-1]


def chaikin(pts, n):
    for _ in range(n):
        out = []
        for i in range(len(pts)):
            a, b = pts[i], pts[(i + 1) % len(pts)]
            out.append((0.75 * a[0] + 0.25 * b[0], 0.75 * a[1] + 0.25 * b[1]))
            out.append((0.25 * a[0] + 0.75 * b[0], 0.25 * a[1] + 0.75 * b[1]))
        pts = out
    return pts


def transform(pts, scale=1.0, dx=0.0, dy=0.0, rot=0.0):
    c, s = math.cos(rot), math.sin(rot)
    return [((x * c - y * s) * scale + dx, (x * s + y * c) * scale + dy) for x, y in pts]


def ellipse(cx, cy, rx, ry, n=48, rot=0.0):
    c, s = math.cos(rot), math.sin(rot)
    out = []
    for i in range(n):
        t = 2 * math.pi * i / n
        x, y = rx * math.cos(t), ry * math.sin(t)
        out.append((cx + x * c - y * s, cy + x * s + y * c))
    return out


def capsule(x0, y0, x1, y1, half, seg=10):
    ang = math.atan2(y1 - y0, x1 - x0)
    pts = []
    for i in range(seg + 1):
        a = ang + math.pi / 2 + math.pi * i / seg
        pts.append((x1 + half * math.cos(a + math.pi), y1 + half * math.sin(a + math.pi)))
    for i in range(seg + 1):
        a = ang + math.pi / 2 + math.pi * i / seg
        pts.append((x0 + half * math.cos(a), y0 + half * math.sin(a)))
    return pts


def egg_profile(R, H, n=40):
    """Right-to-left outline of an egg (pointed end up): x = R sin t (1 - 0.2 cos t), y = H cos t."""
    out = []
    for i in range(n + 1):
        t = math.pi * i / n
        out.append((R * math.sin(t) * (1 - 0.2 * math.cos(t)), H * math.cos(t)))
    return out


# ---------------------------------------------------------------- materials and meshes
def shade_of(c, t):
    """The painted shadow tone: darker and a touch more saturated / cooler, not grey."""
    return tuple(max(0.0, c[i] * (1 - t) - (12 * t if i == 0 else 0)) for i in range(3))


def material(name, rgb255, rough=0.32, emit=0.0, edge=0.45):
    """Glossy toy plastic with a PAINTED edge: the colour darkens toward the silhouette (Layer Weight facing -> ramp -> mix with
    the shadow tone), which gives the rounded, shaded depth of the owner-picked painted icons; AO darkens where parts meet."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    p = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    p.inputs['Roughness'].default_value = rough
    for key, val in (('Specular IOR Level', 0.55), ('Coat Weight', 0.25), ('Coat Roughness', 0.18)):
        if key in p.inputs:
            p.inputs[key].default_value = val
    if emit > 0:
        p.inputs['Emission Color'].default_value = rgba(rgb255)
        p.inputs['Emission Strength'].default_value = emit
    lw = nt.nodes.new('ShaderNodeLayerWeight')
    lw.inputs['Blend'].default_value = 0.5
    ramp = nt.nodes.new('ShaderNodeValToRGB')
    ramp.color_ramp.elements[0].position = 0.2
    ramp.color_ramp.elements[1].position = 0.92
    ao = nt.nodes.new('ShaderNodeAmbientOcclusion')
    ao.inputs['Distance'].default_value = 0.25
    mix = nt.nodes.new('ShaderNodeMix')
    mix.data_type = 'RGBA'
    mix.inputs[6].default_value = rgba(rgb255)
    mix.inputs[7].default_value = rgba(shade_of(rgb255, edge))
    nt.links.new(lw.outputs['Facing'], ramp.inputs['Fac'])
    nt.links.new(ramp.outputs['Color'], mix.inputs['Factor'])
    aomix = nt.nodes.new('ShaderNodeMix')
    aomix.data_type = 'RGBA'
    aomix.blend_type = 'MULTIPLY'
    aomix.inputs['Factor'].default_value = 0.85
    nt.links.new(mix.outputs[2], aomix.inputs[6])
    nt.links.new(ao.outputs['AO'], aomix.inputs[7])
    nt.links.new(aomix.outputs[2], p.inputs['Base Color'])
    return mat


def flat_material(name, rgb255):
    """Unlit plate: the outline colour comes out exactly (Standard view transform, emission 1)."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    emi = nt.nodes.new('ShaderNodeEmission')
    emi.inputs['Color'].default_value = rgba(rgb255)
    emi.inputs['Strength'].default_value = 1.0
    nt.links.new(emi.outputs[0], out.inputs['Surface'])
    return mat


def link(obj, coll):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    coll.objects.link(obj)


def prism(name, pts, z0, depth, mat, coll, bevel=0.0, segments=6):
    """Extruded 2D outline as a smooth mesh with a soft bevel (the chunky toy look)."""
    pts = ccw(pts)
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    face = bm.faces.new([bm.verts.new((x, y, z0)) for x, y in pts])
    bmesh.ops.recalc_face_normals(bm, faces=[face])
    ext = bmesh.ops.extrude_face_region(bm, geom=[face])
    for v in [v for v in ext['geom'] if isinstance(v, bmesh.types.BMVert)]:
        v.co.z += depth
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    coll.objects.link(obj)
    obj.data.materials.append(mat)
    for poly in mesh.polygons:
        poly.use_smooth = True
    if bevel > 0:
        mod = obj.modifiers.new('Bevel', 'BEVEL')
        mod.width, mod.segments, mod.profile = bevel, segments, 0.62
        mod.limit_method, mod.angle_limit = 'ANGLE', math.radians(35)
    return obj


def outline_plate(name, polys, d, z, coll):
    """THE outline: the silhouette grown by d (a capsule along every edge = round joins), one flat unlit dark plate behind the symbol."""
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()

    def add(pts):
        try:
            bm.faces.new([bm.verts.new((x, y, z)) for x, y in ccw(pts)])
        except ValueError:
            pass
    for pts in polys:
        add(pts)
        for i in range(len(pts)):
            a, b = pts[i], pts[(i + 1) % len(pts)]
            if math.hypot(b[0] - a[0], b[1] - a[1]) > 1e-6:
                add(capsule(a[0], a[1], b[0], b[1], d, seg=8))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    coll.objects.link(obj)
    obj.data.materials.append(flat_material('outline', OUTLINE))
    obj.visible_shadow = False
    obj.visible_glossy = False
    return obj


def sphere(name, loc, scale, mat, coll, rot=None, seg=24):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=seg // 2, radius=1.0, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    if rot is not None:
        obj.rotation_mode = 'QUATERNION'
        obj.rotation_quaternion = rot
    link(obj, coll)
    obj.data.materials.append(mat)
    bpy.ops.object.shade_smooth()
    return obj


def egg_mesh(name, R, H, mat, coll, loc):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=64, v_segments=40, radius=1.0)
    for v in bm.verts:
        ux, uy, uz = v.co.x, v.co.y, v.co.z
        k = 1 - 0.2 * uz
        v.co = Vector((R * k * ux, H * uz, R * k * uy))
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for poly in mesh.polygons:
        poly.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    coll.objects.link(obj)
    obj.data.materials.append(mat)
    return obj


def egg_spots(R, H, spots, mat, coll, loc):
    for i, (phi, tdeg, rad) in enumerate(spots):
        t, p = math.radians(tdeg), math.radians(phi)
        k = 1 - 0.2 * math.cos(t)
        pos = Vector((R * k * math.sin(t) * math.sin(p), H * math.cos(t), R * k * math.sin(t) * math.cos(p)))
        nrm = Vector((pos.x / (R * k) ** 2, pos.y / H ** 2, pos.z / (R * k) ** 2)).normalized()
        d = sphere(f'egg_spot{i}', pos - nrm * rad * 0.10, (rad, rad, rad * 0.30), mat, coll, rot=nrm.to_track_quat('Z', 'Y'), seg=32)
        d.location += Vector(loc)


def fit(coll, polys):
    """Scale and centre everything in `coll` so the OUTLINED silhouette's longer side = FILL of the canvas. Returns the moved polys."""
    xs = [x for p in polys for x, _ in p]
    ys = [y for p in polys for _, y in p]
    w, h = max(xs) - min(xs), max(ys) - min(ys)
    s = (FILL * ORTHO - 2 * OUT_W) / max(w, h)
    cx, cy = (max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2
    em = bpy.data.objects.new('fit', None)
    coll.objects.link(em)
    for o in [o for o in coll.objects if o.parent is None and o is not em]:
        o.parent = em
    em.scale = (s, s, s)
    em.location = (-cx * s, -cy * s, 0.0)
    return [transform(p, scale=s, dx=-cx * s, dy=-cy * s) for p in polys]


# ---------------------------------------------------------------- the symbols
def build_egg(coll):
    """The green-spotted egg (the BD-047 egg: revolved cream egg, green domes), tilted 10 degrees like the shop egg."""
    R, H = 0.70, 0.93
    loc = (0.0, 0.0, R + 0.04)
    egg_mesh('egg', R, H, material('egg_body', CREAM, rough=0.34, edge=0.55), coll, loc)
    # bigger spots than the BD-047 shop egg: at phone size (~36 px) small spots vanish and the egg reads as a blank pale oval
    spots = [(10, 60, 0.28), (-50, 48, 0.17), (62, 98, 0.2), (-26, 112, 0.29), (26, 146, 0.2), (-66, 140, 0.15), (56, 34, 0.14),
             (-60, 88, 0.13), (40, 120, 0.12)]
    egg_spots(R, H, spots, material('egg_spot', EGG_GREEN, rough=0.28, edge=0.5), coll, loc)
    tilt = math.radians(-10)
    em = bpy.data.objects.new('tilt', None)
    coll.objects.link(em)
    for o in [o for o in coll.objects if o.parent is None and o is not em]:
        o.parent = em
    em.rotation_euler.z = tilt
    prof = egg_profile(R, H, 64)
    sil = prof + [(-x, y) for x, y in prof[::-1]][1:-1]
    return [transform(sil, rot=tilt)]


def build_paw(coll, body=DINO_GREEN, pad=None):
    """BD-1484: our own chunky three-toed DINO paw (not a cat paw): a rounded palm, three fat toes fanned out, a cream claw on each toe."""
    pad = pad or lighter(body, 0.30)
    m_body = material('paw_body', body, rough=0.3, edge=0.5)
    m_pad = material('paw_pad', pad, rough=0.28, edge=0.35)
    m_claw = material('paw_claw', CLAW, rough=0.2, edge=0.4)
    polys = []
    # palm: a fat squashed ellipsoid (round volume like the toes; a flat extrusion read as clipart in the v1 review)
    palm = ellipse(0.0, -0.40, 0.70, 0.48, 72)
    sphere('paw_palm', (0.0, -0.40, 0.26), (0.70, 0.48, 0.30), m_body, coll, seg=56)
    sphere('paw_palm_pad', (0.0, -0.44, 0.50), (0.38, 0.24, 0.09), m_pad, coll, seg=40)
    polys.append(palm)
    # three fat round toes on an arc (ellipsoids: real volume), a domed pad on each, a glossy cone claw pointing outward
    for k, a_deg in enumerate((-40, 0, 40)):
        a = math.radians(a_deg)
        dx, dy = math.sin(a), math.cos(a)
        cx, cy = 0.0 + dx * 0.84, -0.30 + dy * 0.84
        toe = ellipse(cx, cy, 0.23, 0.29, 56, rot=-a)
        t = sphere(f'paw_toe{k}', (cx, cy, 0.22), (0.23, 0.29, 0.24), m_body, coll, seg=40)
        t.rotation_euler.z = -a
        tp = sphere(f'paw_toe_pad{k}', (cx - dx * 0.03, cy - dy * 0.03, 0.42), (0.12, 0.15, 0.06), m_pad, coll, seg=32)
        tp.rotation_euler.z = -a
        # claw: a cone lying in the picture plane, base hidden inside the toe tip, tip outward
        bpy.ops.mesh.primitive_cone_add(vertices=40, radius1=0.16, radius2=0.0, depth=0.58,
                                        location=(cx + dx * 0.39, cy + dy * 0.39, 0.16))
        c = bpy.context.active_object
        c.name = f'paw_claw{k}'
        c.rotation_mode = 'QUATERNION'
        c.rotation_quaternion = Vector((dx, dy, 0.0)).to_track_quat('Z', 'Y')
        c.scale = (1.0, 0.75, 1.0)
        link(c, coll)
        c.data.materials.append(m_claw)
        bpy.ops.object.shade_smooth()
        px, py = -dy, dx   # perpendicular
        base = (cx + dx * 0.10, cy + dy * 0.10)
        tip = (cx + dx * 0.68, cy + dy * 0.68)
        claw = [(base[0] + px * 0.16, base[1] + py * 0.16), (tip[0], tip[1]), (base[0] - px * 0.16, base[1] - py * 0.16)]
        polys += [toe, claw]
    return polys


# ---------------------------------------------------------------- scene
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    cy = scene.cycles
    cy.device = 'CPU'
    cy.samples = SAMPLES
    cy.use_denoising = True
    cy.filter_width = 1.5
    scene.render.resolution_x = scene.render.resolution_y = PX
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.render.image_settings.color_depth = '8'
    scene.view_settings.view_transform = 'Standard'
    scene.view_settings.look = 'None'
    world = bpy.data.worlds.new('soft fill')
    world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == 'BACKGROUND')
    bg.inputs['Color'].default_value = (0.86, 0.9, 1.0, 1)
    bg.inputs['Strength'].default_value = 0.28   # low ambient: the lower-right side falls into a real shade
    scene.world = world
    return scene


def lights(scene):
    """The shaded rig (v2, lead review 2026-12-13): a crisp warm key from the top-left (small angle = a tight specular highlight),
    a weak cool fill so shadows stay coloured, and a strong rim from behind-right that rings the lower-right edge."""
    # `src` = where the light comes FROM (x right, y up, z toward the camera); a sun shines along -src
    for name, energy, ang, col, src in (
            ('key', 3.0, 10, (1.0, 0.97, 0.92), (-1.0, 1.1, 1.5)),
            ('fill', 0.4, 60, (0.72, 0.82, 1.0), (1.0, -0.2, 1.0)),
            ('rim', 2.4, 12, (1.0, 0.96, 0.88), (1.0, -1.0, -0.35))):
        ld = bpy.data.lights.new(name, 'SUN')
        ld.energy, ld.angle, ld.color = energy, math.radians(ang), col
        lo = bpy.data.objects.new(name, ld)
        lo.rotation_euler = (-Vector(src)).normalized().to_track_quat('-Z', 'Y').to_euler()
        scene.collection.objects.link(lo)


# key -> (file name, builder). v1 (flat, 2026-12-13) was rejected by the lead review; v2 = the shaded rig.
ICONS = [
    ('hud_egg', 'hud-egg-v2.png', build_egg),
    ('hud_paw', 'hud-paw-v2.png', build_paw),
]


def main():
    scene = reset()
    lights(scene)
    OUT.mkdir(parents=True, exist_ok=True)
    todo = [a for a in ICONS if ONLY is None or a[0] in ONLY]
    cams, colls = {}, {}
    for i, (key, _fn, builder) in enumerate(todo):
        coll = bpy.data.collections.new(key)
        scene.collection.children.link(coll)
        colls[key] = coll
        polys = fit(coll, builder(coll))
        outline_plate(f'{key}_outline', polys, OUT_W, -0.6, coll)
        # every icon in its own cell so the cameras never see each other
        for o in [o for o in coll.objects if o.parent is None]:
            o.location.x += i * 10.0
        cd = bpy.data.cameras.new(f'cam_{key}')
        cd.type, cd.ortho_scale = 'ORTHO', ORTHO
        cam = bpy.data.objects.new(f'cam_{key}', cd)
        cam.location = (i * 10.0, 0.0, 10.0)
        scene.collection.objects.link(cam)
        cams[key] = cam
    for key, fn, _b in todo:
        for other, coll in colls.items():
            for o in coll.all_objects:
                o.hide_render = other != key
        scene.camera = cams[key]
        scene.render.filepath = str(OUT / fn)
        bpy.ops.render.render(write_still=True)
        print('rendered', OUT / fn)
    for coll in colls.values():
        for o in coll.all_objects:
            o.hide_render = False
    if ONLY is None:
        bpy.ops.wm.save_as_mainfile(filepath=str(BLEND), compress=True)
        print('saved', BLEND)


main()
