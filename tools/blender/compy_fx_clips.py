"""Mutation FX round 2 (OWNER 2026-12-13 'Try more effects like the void one'): Compy V4 in every variant, a 2.5 s looping clip each.

The effects are read from tools/variant_fx_recipes.json, which holds ONLY Roblox pieces with Roblox property names (ParticleEmitter,
Beam, Trail, one MeshPart, one PointLight) and only textures we already uploaded (EffectAssets keys, files in resources/effects/).
This script plays those recipes the way the engine does, so the preview cannot show anything the game cannot build:
  * a particle = a camera-facing quad (or flat, Orientation VelocityPerpendicular) with the flipbook cell, Size / Transparency /
    Color sequences over its life, Speed along EmissionDirection with SpreadAngle, Acceleration, Drag, Rotation and RotSpeed,
    unlit, LightEmission 0 = alpha blend, 1 = additive;
  * a Beam = a strip along a cubic Bezier between two attachments (CurveSize), FaceCamera, texture stretched along it, Width0/1,
    Color and Transparency along its length; 'Reroll' = a script picks a new CurveSize and TextureOffset every N seconds (lightning);
  * a Trail = the same strip along the last Lifetime seconds of an attachment's path;
  * the extra MeshPart (Frost crystals, Shadow double) and the PointLight.
Everything is periodic over the clip (every particle is born at a fixed time modulo the loop), so each clip loops without a seam.

    blender --background assets/blender/creatures/Compy_V4.blend --python tools/blender/compy_fx_clips.py -- --clips build/variant-bake [--only ember,frost] [--frames 75]
    -> build/variant-bake/clips/<variant>/f000.png ... (then: python tools/variant_fx.py --assemble build/variant-bake)

Body colours come from round 1 (build/variant-bake/compy/<variant>/, tools/variant_bake.py --bake). Lab tool: never saves the .blend.
"""
import json
import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Quaternion, Vector

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE))
import compy_variants as cv  # noqa: E402  (reuses the round-1 set, lights, camera and texture swap)

RECIPES = json.loads((ROOT / 'tools/variant_fx_recipes.json').read_text(encoding='utf-8'))
FX_DIRS = [ROOT / 'resources/effects/fx-v2', ROOT / 'resources/effects/fx-v3']
FX_FILES = {'swirl': 'swirl.png', 'smokeSheet': 'smokeSheet.png', 'sparkSheet': 'sparkSheet.png'}
SINGLE = {'lightningBolt', 'ribbonSoft', 'bloodMoonDisc', 'shellEdge', 'glowPlate'}   # not 4x4 sheets
LOOP_FPS = 10        # EffectAssets.LoopFps
FPS = 30
argv = cv.argv
arg = cv.arg


def lerp(a, b, t):
    return a + (b - a) * t


def seq(keys, t):
    """NumberSequence / ColorSequence value at t (0..1); values may be numbers or [r,g,b]."""
    t = min(max(t, 0.0), 1.0)
    for (t0, v0), (t1, v1) in zip(keys, keys[1:]):
        if t <= t1:
            f = 0 if t1 == t0 else (t - t0) / (t1 - t0)
            if isinstance(v0, list):
                return [lerp(a, b, f) for a, b in zip(v0, v1)]
            return lerp(v0, v1, f)
    return keys[-1][1]


def tex_image(key):
    name = FX_FILES.get(key, f'{key}.png')
    for d in FX_DIRS:
        p = d / name
        if p.exists():
            img = bpy.data.images.load(str(p), check_existing=True)
            img.alpha_mode = 'STRAIGHT'
            return img
    raise FileNotFoundError(key)


# ------------------------------------------------------------------ materials
def fx_material(name, key, light_emission, ribbon=None):
    """Unlit sprite material. Particle: tint = object colour, opacity = object alpha, flipbook cell = object pass index.
    Ribbon: UVMap u along the strip (scrolls), 'len' u = 0..1 along the length for Color / Transparency sequences."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    if hasattr(m, 'surface_render_method'):
        m.surface_render_method = 'BLENDED'
    if hasattr(m, 'use_backface_culling'):
        m.use_backface_culling = False
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    N, L = nt.nodes.new, nt.links.new
    out = N('ShaderNodeOutputMaterial')
    info = N('ShaderNodeObjectInfo')
    tex = N('ShaderNodeTexImage')
    tex.image = tex_image(key)
    tex.extension = 'CLIP' if ribbon is None else 'REPEAT'
    grid = 1 if key in SINGLE else 4
    if ribbon is None:
        uv = N('ShaderNodeUVMap')
        uv.uv_map = 'UVMap'
        sep = N('ShaderNodeSeparateXYZ')
        L(uv.outputs['UV'], sep.inputs[0])
        col = N('ShaderNodeMath'); col.operation = 'MODULO'; col.inputs[1].default_value = grid
        row = N('ShaderNodeMath'); row.operation = 'DIVIDE'; row.inputs[1].default_value = grid
        flo = N('ShaderNodeMath'); flo.operation = 'FLOOR'
        inv = N('ShaderNodeMath'); inv.operation = 'SUBTRACT'; inv.inputs[0].default_value = grid - 1
        L(info.outputs['Object Index'], col.inputs[0])
        L(info.outputs['Object Index'], row.inputs[0])
        L(row.outputs[0], flo.inputs[0])
        L(flo.outputs[0], inv.inputs[1])
        u = N('ShaderNodeMath'); u.operation = 'ADD'
        v = N('ShaderNodeMath'); v.operation = 'ADD'
        L(sep.outputs['X'], u.inputs[0]); L(col.outputs[0], u.inputs[1])
        L(sep.outputs['Y'], v.inputs[0]); L(inv.outputs[0], v.inputs[1])
        u2 = N('ShaderNodeMath'); u2.operation = 'DIVIDE'; u2.inputs[1].default_value = grid
        v2 = N('ShaderNodeMath'); v2.operation = 'DIVIDE'; v2.inputs[1].default_value = grid
        L(u.outputs[0], u2.inputs[0]); L(v.outputs[0], v2.inputs[0])
        comb = N('ShaderNodeCombineXYZ')
        L(u2.outputs[0], comb.inputs[0]); L(v2.outputs[0], comb.inputs[1])
        L(comb.outputs[0], tex.inputs['Vector'])
        tint = info.outputs['Color']
        opacity = info.outputs['Alpha']
    else:
        uv = N('ShaderNodeUVMap'); uv.uv_map = 'UVMap'
        L(uv.outputs['UV'], tex.inputs['Vector'])
        ln = N('ShaderNodeUVMap'); ln.uv_map = 'len'
        lsep = N('ShaderNodeSeparateXYZ')
        L(ln.outputs['UV'], lsep.inputs[0])
        cr = N('ShaderNodeValToRGB')        # Color along the length
        ar = N('ShaderNodeValToRGB')        # 1 - Transparency along the length
        for ramp, keys, f in ((cr, ribbon['Color'], lambda v: cv.rgba(v)), (ar, ribbon['Transparency'], lambda v: (1 - v,) * 3 + (1,))):
            els = ramp.color_ramp.elements
            while len(els) < len(keys):
                els.new(0.5)
            for e, (t, val) in zip(els, keys):
                e.position, e.color = t, f(val)
        L(lsep.outputs['X'], cr.inputs['Fac'])
        L(lsep.outputs['X'], ar.inputs['Fac'])
        mul = N('ShaderNodeMath'); mul.operation = 'MULTIPLY'
        L(ar.outputs['Color'], mul.inputs[0])            # colour -> value (grey)
        L(info.outputs['Alpha'], mul.inputs[1])          # global flicker
        tint = cr.outputs['Color']
        opacity = mul.outputs[0]
    rgb = N('ShaderNodeMix'); rgb.data_type = 'RGBA'; rgb.blend_type = 'MULTIPLY'; rgb.inputs['Factor'].default_value = 1.0
    L(tex.outputs['Color'], rgb.inputs['A']); L(tint, rgb.inputs['B'])
    fac = N('ShaderNodeMath'); fac.operation = 'MULTIPLY'
    L(tex.outputs['Alpha'], fac.inputs[0]); L(opacity, fac.inputs[1])
    # alpha-blended part: Mix(Transparent, Emission, fac * (1 - e)); additive part: Emission(rgb * fac * e)
    e = float(light_emission)
    trans = N('ShaderNodeBsdfTransparent')
    em1 = N('ShaderNodeEmission')
    L(rgb.outputs['Result'], em1.inputs['Color'])
    f1 = N('ShaderNodeMath'); f1.operation = 'MULTIPLY'; f1.inputs[1].default_value = 1 - e
    L(fac.outputs[0], f1.inputs[0])
    mix = N('ShaderNodeMixShader')
    L(f1.outputs[0], mix.inputs[0]); L(trans.outputs[0], mix.inputs[1]); L(em1.outputs[0], mix.inputs[2])
    shader = mix.outputs[0]
    if e > 0:
        f2 = N('ShaderNodeMath'); f2.operation = 'MULTIPLY'; f2.inputs[1].default_value = e
        L(fac.outputs[0], f2.inputs[0])
        em2 = N('ShaderNodeEmission')
        L(rgb.outputs['Result'], em2.inputs['Color'])
        L(f2.outputs[0], em2.inputs['Strength'])
        add = N('ShaderNodeAddShader')
        L(shader, add.inputs[0]); L(em2.outputs[0], add.inputs[1])
        shader = add.outputs[0]
    L(shader, out.inputs['Surface'])
    return m


# ------------------------------------------------------------------ rig: anchors on the dino
class Rig:
    def __init__(self, cam):
        self.cam = cam
        lo, hi = cv.model_bounds()
        self.lo, self.hi = lo, hi
        self.stud = (hi.z - lo.z) / 2.6
        body = bpy.data.objects['Body']
        bv = [body.matrix_world @ v.co for v in body.data.vertices]
        bc = sum(bv, Vector()) / len(bv)
        head = bpy.data.objects['Head']
        hv = [head.matrix_world @ v.co for v in head.data.vertices]
        hc = sum(hv, Vector()) / len(hv)
        fwd = Vector((hc.x - bc.x, hc.y - bc.y, 0)).normalized()
        self.fwd = fwd
        away = Vector((bc.x - cam.location.x, bc.y - cam.location.y, 0)).normalized()
        self.away = away

        def verts(name):
            o = bpy.data.objects[name]
            return [o.matrix_world @ v.co for v in o.data.vertices]

        def tip(name):
            vs = verts(name)
            zmin = min(p.z for p in vs)
            low = [p for p in vs if p.z < zmin + 0.06 * (hi.z - lo.z)]
            return max(low, key=lambda p: p.dot(fwd))

        tail = max(verts('Tail'), key=lambda p: (p - bc).length)
        self.anchors = {
            'body': bc.copy(),
            'feet': Vector((bc.x, bc.y, lo.z + 0.35 * self.stud)),   # the ground Attachment sits a little up: sprites do not cut the floor
            'ground': Vector((bc.x, bc.y, lo.z + 0.06 * self.stud)),  # flat (VelocityPerpendicular) ground fog lies just above the floor
            'back': max(bv, key=lambda p: p.z),
            'head': hc,
            'lhand': min(verts('LeftArm'), key=lambda p: p.z),
            'rhand': min(verts('RightArm'), key=lambda p: p.z),
            'lfoot': tip('LeftLeg'),
            'rfoot': tip('RightLeg'),
            'tail': tail,
            'behind': bc + away * 1.8 * self.stud + Vector((0, 0, 1.2 * self.stud)),
        }
        ext = Vector((hi.x - lo.x, hi.y - lo.y, 0))
        m = max(ext.x, ext.y)
        self.ellipse = (max(0.6, ext.x / m), max(0.6, ext.y / m))
        self.parts = cv.meshes()
        self.rest = {o.name: o.location.copy() for o in self.parts}
        self.bob_amp = 0.012 * (hi.z - lo.z)

    def bob(self, t, T, lag=0.0):
        return self.bob_amp * math.sin(2 * math.pi * (2 * (t - lag) / T))

    def pose(self, t, T):
        dz = self.bob(t, T)
        for o in self.parts:
            o.location = self.rest[o.name] + Vector((0, 0, dz))

    def point(self, name, t, T):
        p = self.anchors[name].copy()
        if name not in ('feet', 'ground', 'behind'):
            p.z += self.bob(t, T)
        return p

    def orbit(self, spec, t, T, phase_extra=0.0):
        c = self.point(spec['orbit'], t, T)
        th = 2 * math.pi * (t / spec.get('period', T) + spec.get('phase', 0) + phase_extra)
        r = spec['radius'] * self.stud
        z = spec.get('height', 0) + spec.get('rise', 0) * (0.5 + 0.5 * math.sin(2 * th))
        return c + Vector((r * self.ellipse[0] * math.cos(th), r * self.ellipse[1] * math.sin(th), z * self.stud)), th


# ------------------------------------------------------------------ pieces
def quad_mesh():
    me = bpy.data.meshes.get('fx_quad')
    if me:
        return me
    me = bpy.data.meshes.new('fx_quad')
    me.from_pydata([(-0.5, -0.5, 0), (0.5, -0.5, 0), (0.5, 0.5, 0), (-0.5, 0.5, 0)], [], [(0, 1, 2, 3)])
    uv = me.uv_layers.new(name='UVMap')
    for i, c in enumerate([(0, 0), (1, 0), (1, 1), (0, 1)]):
        uv.data[i].uv = c
    me.materials.append(None)      # one slot; every particle links its emitter's material on the object
    return me


def unit(rng):
    while True:
        v = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))
        if 0.01 < v.length <= 1:
            return v.normalized()


def cone(rng, d, deg):
    if deg <= 0:
        return d
    a = math.radians(deg) * math.sqrt(rng.random())
    perp = d.orthogonal().normalized()
    q = Quaternion(d, rng.uniform(0, 2 * math.pi))
    return (q @ (Quaternion(perp, a) @ d)).normalized()


class Emitter:
    def __init__(self, spec, rig, T, idx):
        self.s, self.rig, self.T = spec, rig, T
        prev = spec.get('Preview', {})
        key = prev.get('Texture', spec['Texture'])
        self.key = key
        self.cells = prev.get('Cells')
        self.mat = fx_material(f"fx_{idx}_{spec['name']}", key, spec.get('LightEmission', 0))
        rng = random.Random(1000 + idx * 7919)
        births = [i * T / max(1, round(spec['Rate'] * T)) + rng.uniform(0, 0.6 * T / max(1, spec['Rate'] * T))
                  for i in range(round(spec['Rate'] * T))]
        for bt, n in spec.get('Bursts', []):
            births += [bt + rng.uniform(0, 0.03) for _ in range(n)]
        self.ps = []
        me = quad_mesh()
        for i, b in enumerate(births):
            o = bpy.data.objects.new(f"p{idx}_{i}", me)
            bpy.context.scene.collection.objects.link(o)
            o.material_slots[0].link = 'OBJECT'
            o.material_slots[0].material = self.mat
            o.visible_shadow = False
            o.rotation_mode = 'QUATERNION'
            lo_l, hi_l = spec['Lifetime']
            p = {'o': o, 'birth': b % T, 'life': rng.uniform(lo_l, hi_l), 'rng_seed': rng.random(),
                 'speed': rng.uniform(*spec.get('Speed', [0, 0])), 'rot0': rng.uniform(*spec.get('Rotation', [0, 0])),
                 'rotv': rng.uniform(*spec.get('RotSpeed', [0, 0])), 'cell': rng.randrange(16) if not self.cells else rng.randint(self.cells[0], self.cells[1]) - 1,
                 'u': unit(rng), 'r': rng.random(), 'a': rng.uniform(0, 2 * math.pi), 'side': rng.random() < 0.5, 'bobp': rng.uniform(0, 2 * math.pi)}
            p['spawn'], p['dir'] = None, None
            self.ps.append(p)

    def anchor_at(self, t, p):
        a = self.s['anchor']
        if isinstance(a, dict):
            pos, th = self.rig.orbit(a, t, self.T)
            return pos, th
        if a == 'hands':
            return self.rig.point('lhand' if p['side'] else 'rhand', t, self.T), 0.0
        return self.rig.point(a, t, self.T), 0.0

    def spawn(self, p, tb):
        s, st = self.s, self.rig.stud
        c, th = self.anchor_at(tb, p)
        if s.get('LockedToPart') and isinstance(s['anchor'], dict):   # spun helper: the ring sits around the spin centre
            c = self.rig.point(s['anchor']['orbit'], tb, self.T) + Vector((0, 0, s['anchor'].get('height', 0) * self.rig.stud))
        shape = s.get('Shape', 'Point')
        if shape == 'Box':
            w, h, d = s['Area']
            off = Vector(((p['u'].x) * 0.5 * w, (p['u'].y) * 0.5 * d, (p['u'].z) * 0.5 * h)) * st
            # align the box's depth with the dino's length
            ang = math.atan2(self.rig.fwd.y, self.rig.fwd.x) - math.pi / 2
            off = Quaternion((0, 0, 1), ang) @ off
            pos = c + off
        elif shape == 'Ring':
            r = s.get('Radius', 0.5) * st
            pos = c + Vector((r * math.cos(p['a']) * self.rig.ellipse[0], r * math.sin(p['a']) * self.rig.ellipse[1], 0))
        else:
            pos = c.copy()
        d = s.get('EmissionDirection', 'Top')
        if d == 'Top':
            v = Vector((0, 0, 1))
        elif d == 'Bottom':
            v = Vector((0, 0, -1))
        elif d == 'Radial':
            v = Vector((math.cos(p['a']), math.sin(p['a']), 0))
        elif d == 'Back':
            v = self.rig.away.copy()
        else:
            v = p['u'].copy()
        spread = max(s.get('SpreadAngle', [0, 0]))
        if spread:
            v = cone(random.Random(p['rng_seed']), v, spread)
        return pos, v, c, th

    def update(self, t):
        s, T, st = self.s, self.T, self.rig.stud
        cam_q = self.rig.cam.rotation_euler.to_quaternion()   # matrix_world is stale in background mode
        acc = Vector((s.get('Acceleration', [0, 0, 0])[0], 0, s.get('Acceleration', [0, 0, 0])[1])) * st
        drag = s.get('Drag', 0)
        for p in self.ps:
            age = (t - p['birth']) % T
            o = p['o']
            if age >= p['life']:
                o.hide_render = True
                continue
            o.hide_render = False
            tl = age / p['life']
            tb = t - age
            pos, v, c, th0 = self.spawn(p, tb)
            sp = p['speed'] * st
            dist = sp * (age if drag == 0 else (1 - math.exp(-drag * age)) / drag)
            if s.get('LockedToPart') and isinstance(s['anchor'], dict):
                c_now, th_now = self.anchor_at(t, p)
                centre = self.rig.point(s['anchor']['orbit'], t, T)
                rel = Quaternion((0, 0, 1), th_now - th0) @ (pos - self.rig.point(s['anchor']['orbit'], tb, T))
                pos = centre + rel + Vector((0, 0, s.get('Bob', 0) * st * math.sin(4 * math.pi * age / T + p['bobp'])))
            loc = pos + v * dist + 0.5 * acc * age * age
            o.location = loc
            size = seq(s['Size'], tl) * st
            o.scale = (size, size, size)
            roll = math.radians(p['rot0'] + p['rotv'] * age)
            if s.get('Orientation') == 'VelocityPerpendicular':
                o.rotation_quaternion = Quaternion((0, 0, 1), roll)
            else:
                o.rotation_quaternion = cam_q @ Quaternion((0, 0, 1), roll)
            col = seq(s['Color'], tl)
            o.color = (cv.lin(col[0]), cv.lin(col[1]), cv.lin(col[2]), 1 - seq(s['Transparency'], tl))
            mode = s.get('FlipbookMode', 'Random')
            if self.key in SINGLE:
                cell = 0
            elif self.cells:
                cell = p['cell']
            elif mode == 'OneShot':
                cell = min(15, int(tl * 16))
            elif mode == 'Loop':
                cell = int(age * LOOP_FPS + p['cell']) % 16
            else:
                cell = p['cell']
            o.pass_index = cell


class Ribbon:
    """Beam (between two attachments, Bezier) or Trail (the anchor's path over Lifetime), FaceCamera strip."""

    def __init__(self, spec, rig, T, idx):
        self.s, self.rig, self.T = spec, rig, T
        self.n = 16 if spec['type'] == 'Trail' else max(2, spec.get('Segments', 10) + 1)
        me = bpy.data.meshes.new(f"rib{idx}")
        verts = [(0, 0, 0)] * (2 * self.n)
        faces = [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(self.n - 1)]
        me.from_pydata(verts, [], faces)
        me.uv_layers.new(name='UVMap')
        me.uv_layers.new(name='len')
        self.me = me
        self.o = bpy.data.objects.new(f"rib{idx}", me)
        bpy.context.scene.collection.objects.link(self.o)
        self.o.data.materials.append(fx_material(f"fxr_{idx}", spec['Texture'], spec.get('LightEmission', 0), ribbon=spec))
        self.o.visible_shadow = False

    def points(self, t):
        s, st, T = self.s, self.rig.stud, self.T
        if s['type'] == 'Trail':
            life = s['Lifetime']
            return [self.rig.orbit(s['anchor'], t - life * i / (self.n - 1), T)[0] for i in range(self.n)], 0.0, False
        if s.get('Disc'):
            c = self.rig.point(s['from'], t, T)
            h = 0.5 * s['Disc'] * st
            return [c + Vector((0, 0, -h + 2 * h * i / (self.n - 1))) for i in range(self.n)], 0.0, False
        a, b = self.rig.point(s['from'], t, T), self.rig.point(s['to'], t, T)
        step = int((t % T) / s.get('Reroll', 1e9)) if s.get('Reroll') else 0
        rng = random.Random(hash((s['name'], step)) & 0xffffffff)
        lo_c, hi_c = s.get('CurveSize', [0, 0])
        ax = (b - a).normalized()
        n = ax.orthogonal().normalized()
        n = Quaternion(ax, rng.uniform(0, 2 * math.pi)) @ n
        c0 = rng.uniform(lo_c, hi_c) * st * (1 if rng.random() < 0.5 else -1)
        c1 = rng.uniform(lo_c, hi_c) * st * (1 if rng.random() < 0.5 else -1)
        p1, p2 = a + n * c0 + ax * 0.3 * (b - a).length, b + n * c1 - ax * 0.3 * (b - a).length
        pts = []
        for i in range(self.n):
            u = i / (self.n - 1)
            pts.append((1 - u) ** 3 * a + 3 * (1 - u) ** 2 * u * p1 + 3 * (1 - u) * u ** 2 * p2 + u ** 3 * b)
        return pts, rng.random(), rng.random() < 0.5

    def update(self, t):
        s, st = self.s, self.rig.stud
        pts, offset, flip = self.points(t)
        cam = self.rig.cam.location
        w0, w1 = s.get('Width0', s.get('Disc', 1)), s.get('Width1', s.get('Disc', 1))
        co, uv, ln = [], [], []
        for i, p in enumerate(pts):
            u = i / (len(pts) - 1)
            tan = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            side = tan.cross((cam - p).normalized()).normalized()
            w = lerp(w0, w1, u) * st * 0.5
            co += [p - side * w, p + side * w]
            uu = u + offset
            uv += [(uu, 1.0 if flip else 0.0), (uu, 0.0 if flip else 1.0)]
            ln += [(u, 0), (u, 1)]
        flat = [c for v in co for c in v]
        self.me.vertices.foreach_set('co', flat)
        for layer, vals in (('UVMap', uv), ('len', ln)):
            data = self.me.uv_layers[layer].data
            for li, loop in enumerate(self.me.loops):
                data[li].uv = vals[loop.vertex_index]
        self.me.update()
        flick = 1.0
        if s.get('Reroll'):
            step = int((t % self.T) / s['Reroll'])
            flick = 0.55 + 0.45 * random.Random(step * 31 + len(s['name'])).random()
        self.o.color = (1, 1, 1, flick)


# ------------------------------------------------------------------ the extra MeshPart
def ice_crystals(rig, spec):
    """Five pointed hexagonal ice crystals along the spine, leaning back (one MeshPart in the game)."""
    # Compy stands upright: its spine is the BACK surface of the body (away from the snout), from the hips up to the shoulders.
    body = bpy.data.objects['Body']
    vs = [body.matrix_world @ v.co for v in body.data.vertices]
    f = rig.fwd
    zlo, zhi = min(p.z for p in vs), max(p.z for p in vs)
    bm = bmesh.new()
    st = rig.stud
    for k, (u, length) in enumerate([(0.30, 0.34), (0.44, 0.48), (0.58, 0.56), (0.72, 0.46), (0.84, 0.32)]):
        target = lerp(zlo, zhi, u)
        near = [p for p in vs if abs(p.z - target) < 0.04 * (zhi - zlo)]
        spot = min(near, key=lambda p: p.dot(f))
        L = length * st
        r = 0.08 * st * (0.8 + 0.4 * (k % 2))
        geom = bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=r, radius2=r, depth=L * 0.7)
        tipg = bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=r, radius2=0.0, depth=L * 0.3)
        axis = (-f * 0.85 + Vector((0, 0, 0.55))).normalized()
        q = Vector((0, 0, 1)).rotation_difference(axis)
        side = Quaternion(axis, math.radians((-14, 10, -6, 14, -10)[k])) @ Quaternion(f, math.radians((-18, 14, -8, 18, -12)[k]))
        for vv in geom['verts']:
            vv.co = (side @ q) @ (vv.co + Vector((0, 0, L * 0.35))) + spot + f * 0.04 * st
        for vv in tipg['verts']:
            vv.co = (side @ q) @ (vv.co + Vector((0, 0, L * 0.85))) + spot + f * 0.04 * st
    me = bpy.data.meshes.new('ice')
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new('ice', me)
    bpy.context.scene.collection.objects.link(o)
    m = bpy.data.materials.new('ice')
    m.use_nodes = True
    pr = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    pr.inputs['Base Color'].default_value = cv.rgba(spec['Color'])
    pr.inputs['Roughness'].default_value = 0.08
    pr.inputs['Emission Color'].default_value = cv.rgba((140, 200, 255))
    pr.inputs['Emission Strength'].default_value = 0.35
    pr.inputs['Alpha'].default_value = 1 - spec['Transparency']
    if hasattr(m, 'surface_render_method'):
        m.surface_render_method = 'BLENDED'
    o.data.materials.append(m)
    return [o]


def shadow_double(rig, spec):
    """A dark ForceField-style copy of the dino just behind it, lagging the idle bob; the texture scrolls (one merged MeshPart in the game)."""
    m = bpy.data.materials.new('shadow_double')
    m.use_nodes = True
    if hasattr(m, 'surface_render_method'):
        m.surface_render_method = 'BLENDED'
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    N, L = nt.nodes.new, nt.links.new
    out = N('ShaderNodeOutputMaterial')
    tc = N('ShaderNodeTexCoord')
    mp = N('ShaderNodeMapping')
    mp.name = 'scroll'
    tex = N('ShaderNodeTexImage')
    tex.image = tex_image('shellEdge')
    tex.extension = 'REPEAT'
    L(tc.outputs['Generated'], mp.inputs['Vector'])
    L(mp.outputs['Vector'], tex.inputs['Vector'])
    lw = N('ShaderNodeLayerWeight')
    lw.inputs['Blend'].default_value = 0.35
    mul = N('ShaderNodeMath'); mul.operation = 'MULTIPLY'
    add = N('ShaderNodeMath'); add.operation = 'MULTIPLY_ADD'
    add.inputs[1].default_value = 0.55
    add.inputs[2].default_value = 0.25
    L(tex.outputs['Color'], add.inputs[0])
    L(lw.outputs['Facing'], mul.inputs[0])
    L(add.outputs[0], mul.inputs[1])
    cl = N('ShaderNodeClamp')
    L(mul.outputs[0], cl.inputs[0])
    em = N('ShaderNodeEmission')
    em.inputs['Color'].default_value = cv.rgba(spec['Color'])
    em.inputs['Strength'].default_value = 1.0
    tr = N('ShaderNodeBsdfTransparent')
    mix = N('ShaderNodeMixShader')
    base = N('ShaderNodeMath'); base.operation = 'ADD'; base.inputs[1].default_value = 0.35
    L(cl.outputs[0], base.inputs[0])
    L(base.outputs[0], mix.inputs[0]); L(tr.outputs[0], mix.inputs[1]); L(em.outputs[0], mix.inputs[2])
    L(mix.outputs[0], out.inputs['Surface'])
    made = []
    for o in rig.parts:
        d = o.copy()
        d.name = f'shadow_{o.name}'
        bpy.context.scene.collection.objects.link(d)
        d.material_slots[0].link = 'OBJECT'
        d.material_slots[0].material = m
        d.visible_shadow = False
        d['rest'] = list(o.location)
        made.append(d)
    return made


def update_part(objs, rig, spec, t, T):
    if spec['kind'] == 'ice crystals':
        for o in objs:
            o.location = Vector((0, 0, rig.bob(t, T)))
        return
    st = rig.stud
    off = rig.away * (-spec['Offset'][2]) * st + Vector((0, 0, spec['Offset'][1] * st))
    for o in objs:
        o.location = Vector(o['rest']) + off + Vector((0, 0, rig.bob(t, T, lag=spec['Lag'])))
        o.scale = (1.03, 1.03, 1.03)
        for mslot in o.material_slots:
            mp = mslot.material.node_tree.nodes.get('scroll')
            if mp:
                mp.inputs['Location'].default_value = (0, -t / T, 0)


# ------------------------------------------------------------------ light
def add_light(rig, spec):
    L = bpy.data.lights.new('fx_light', 'POINT')
    L.color = tuple(cv.lin(c) for c in spec['color'])
    L.shadow_soft_size = 0.6
    if hasattr(L, 'use_shadow'):
        L.use_shadow = False
    o = bpy.data.objects.new('fx_light', L)
    bpy.context.scene.collection.objects.link(o)
    o.location = rig.anchors['body'] + Vector((0, 0, 1.0 * rig.stud)) - rig.away * 1.5 * rig.stud   # off the body: no hot spot
    return o


def update_light(o, spec, t, T):
    e = 55.0 * spec['brightness']
    fl = spec.get('flicker', 0)
    if fl:
        w = sum(math.sin(2 * math.pi * (k * t / T) + k * 1.7) / k for k in (3, 7, 11, 17))
        e *= max(0.2, 1 + fl * 0.6 * w)
    for p in spec.get('pulse', []):
        dt = (t - p) % T
        e *= 1 + 1.6 * math.exp(-dt / 0.18)
    o.data.energy = e


# ------------------------------------------------------------------ main
def set_engine(scene):
    for name in ('BLENDER_EEVEE', 'BLENDER_EEVEE_NEXT'):
        try:
            scene.render.engine = name
            return name
        except TypeError:
            continue
    raise RuntimeError('no EEVEE')


def clips(root):
    root = Path(root)
    frames = int(arg('--frames', 75))
    T = frames / FPS
    lo, hi = cv.model_bounds()
    cam, floor_z = cv.build_scene(lo, hi)
    scene = bpy.context.scene
    print('engine', set_engine(scene))
    if hasattr(scene, 'eevee'):
        scene.eevee.taa_render_samples = int(arg('--samples', 24))
    scene.render.resolution_x, scene.render.resolution_y = 480, 352
    # three-quarter side view (not round 1's front view): the back, the tail and the space behind the dino are where effects live
    centre = (lo + hi) / 2
    cam.data.lens = 44
    cam.location = centre + Vector((6.0, 5.6, 1.7))
    cam.rotation_euler = (centre + Vector((0, 0, 0.35)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    rig = Rig(cam)
    print('stud', rig.stud, 'anchors', {k: tuple(round(c, 2) for c in v) for k, v in rig.anchors.items()})
    prs = {}
    for o in rig.parts:
        pr = next((n for n in o.active_material.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
        if pr:
            pr.inputs['Roughness'].default_value = 0.55
            prs[o.name] = pr
    originals = {o.name: cv.tex_node(o).image.filepath for o in rig.parts}
    only = set(arg('--only', '').split(',')) - {''}
    for key, spec in RECIPES.items():
        if key.startswith('_') or (only and key not in only):
            continue
        for o in rig.parts:
            path = root / 'compy' / key / f'{o.name.lower()}.png'
            cv.tex_node(o).image = bpy.data.images.load(str(path if path.exists() else originals[o.name]), check_existing=False)
        sheen = spec.get('sheen')
        for pr in prs.values():
            pr.inputs['Roughness'].default_value = 0.12 if sheen else 0.55
            if 'Coat Weight' in pr.inputs:
                pr.inputs['Coat Weight'].default_value = 0.8 if sheen else 0.0
        pieces = []
        for i, layer in enumerate(spec['layers']):
            pieces.append(Emitter(layer, rig, T, i) if layer['type'] == 'ParticleEmitter' else Ribbon(layer, rig, T, i))
        part_objs = []
        if spec.get('part'):
            part_objs = ice_crystals(rig, spec['part']) if spec['part']['kind'] == 'ice crystals' else shadow_double(rig, spec['part'])
        light = add_light(rig, spec['light'])
        out = root / 'clips' / key
        out.mkdir(parents=True, exist_ok=True)
        pick = {int(x) for x in arg('--pick', '').split(',') if x}     # test: render only these frames
        for f in range(frames):
            if pick and f not in pick:
                continue
            t = f / FPS
            rig.pose(t, T)
            for pc in pieces:
                pc.update(t)
            if part_objs:
                update_part(part_objs, rig, spec['part'], t, T)
            update_light(light, spec['light'], t, T)
            scene.render.filepath = str(out / f'f{f:03d}.png')
            bpy.ops.render.render(write_still=True)
        print('clip', key, frames)
        trash = [light] + part_objs
        for pc in pieces:
            trash += [p['o'] for p in pc.ps] if isinstance(pc, Emitter) else [pc.o]
        for ob in trash:
            bpy.data.objects.remove(ob, do_unlink=True)
        for o in rig.parts:
            o.location = rig.rest[o.name]


if '--clips' in argv:
    clips(arg('--clips'))
