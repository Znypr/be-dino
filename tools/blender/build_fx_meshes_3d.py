"""Be Dino! 3D anime FX meshes (BD-1378, docs/259). Real Blender geometry, headless, exported as FBX for Roblox MeshParts.

The owner judged the particle auras "too 2D". Top Roblox combat games build their anime effects from real 3D shells
(a twisted swirl, a ring of flame tongues, a crown of spikes, a slash crescent, a tornado, a ground shock ring) that the
game spins, pulses and fades with tweens, worn with ForceField or Neon material. This script makes those shells.

    "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --factory-startup \
        --python tools/blender/build_fx_meshes_3d.py -- --out assets/blender/fx3d [--blend build/fx3d/fx3d.blend] [--shots build/fx3d]

Units: 1 Blender unit = 1 stud, Z up (exported Y up). Every mesh fits about 4 studs across so the game scales it with Size.
UV: u runs around (or along) the shape, v = 0 at the root and 1 at the tip, so a gradient texture fades the tip.
Thin surfaces (ribbons, slash, tornado, ring) are doubled with the winding flipped: Roblox draws one side only.
"""
import json
import math
import sys
from pathlib import Path

import bpy
import bmesh
from mathutils import Vector


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    opts = {"out": Path("assets/blender/fx3d"), "blend": None, "shots": None}
    i = 0
    while i < len(argv):
        k = argv[i].lstrip("-")
        opts[k] = Path(argv[i + 1])
        i += 2
    return opts


def surface(name, nu, nv, fn, closed_u=False, double=False, uv_fn=None):
    """Grid surface. fn(u, v) -> (x, y, z) with u, v in 0..1. closed_u joins the last column to the first (the seam keeps its
    own UV column). double adds a back copy with the winding flipped, pushed 0.01 studs along the normal."""
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    cols = nu + 1
    grid = [[bm.verts.new(fn(i / nu, j / nv)) for i in range(cols)] for j in range(nv + 1)]
    bm.verts.ensure_lookup_table()
    if closed_u:
        for row in grid:
            row[-1].co = row[0].co.copy()

    def uvof(i, j):
        return uv_fn(i / nu, j / nv) if uv_fn else (i / nu, j / nv)
    front = []
    for j in range(nv):
        for i in range(nu):
            q = [grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]]
            if len({id(v) for v in q}) < 4 or len({tuple(round(c, 5) for c in v.co) for v in q}) < 3:
                continue
            try:
                f = bm.faces.new(q)
            except ValueError:
                continue
            for loop, (a, b) in zip(f.loops, [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]):
                loop[uvl].uv = uvof(a, b)
            front.append(f)
    if closed_u:
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
    bm.normal_update()
    if double:
        bm.faces.ensure_lookup_table()
        src = list(bm.faces)
        for f in src:
            n = f.normal.copy()
            nv_ = [bm.verts.new(l.vert.co - n * 0.01) for l in reversed(f.loops)]
            g = bm.faces.new(nv_)
            for loop, sl in zip(g.loops, reversed(f.loops)):
                loop[uvl].uv = sl[uvl].uv.copy()
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return bpy.data.objects.new(name, me)


def join(name, objs):
    bm = bmesh.new()
    for ob in objs:
        bm.from_mesh(ob.data)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return bpy.data.objects.new(name, me)


def ease_in_out(s):
    return s * s * (3 - 2 * s)


# ---------- shapes ----------

def swirl_helix():
    """Two twisted ribbons climbing around the dino: radius 2 -> 1.3, 4.2 studs tall, 1.6 turns each, width swells then thins."""
    parts = []
    for k in range(2):
        ph = math.pi * k

        def fn(u, v, ph=ph):
            ang = ph + v * 1.6 * 2 * math.pi
            r = 2.0 - 0.7 * v
            w = 0.95 * math.sin(math.pi * min(1.0, v * 1.15)) ** 0.7 + 0.05
            tilt = 0.55                                   # ribbon leans inward: reads as a cone of wind, not a fence
            off = (u - 0.5) * w
            rr = r + off * tilt
            z = v * 4.2 + off * 0.85
            return (rr * math.cos(ang), rr * math.sin(ang), z - 0.2)
        parts.append(surface(f"helix{k}", 4, 64, fn, double=True, uv_fn=lambda u, v: (u, v)))
    return join("fx3d_swirl", parts)


def flame_crown():
    """Seven fat flame tongues in a ring (radius 1.6), each a closed tube that leans out then curls back in at the tip."""
    parts = []
    n = 7
    for k in range(n):
        a0 = 2 * math.pi * k / n
        h = 3.2 + 0.7 * math.sin(k * 2.3)
        rmax = 0.62
        twist = 0.35 * (1 if k % 2 else -1)

        def fn(u, v, a0=a0, h=h, rmax=rmax, twist=twist):
            s = v
            prof = (s ** 0.45) * (1 - s) ** 1.1 / (0.29 ** 0.45 * 0.71 ** 1.1)
            r = rmax * prof
            out = 1.6 + 0.55 * math.sin(math.pi * s * 0.8) - 0.45 * s ** 2.2
            ang = a0 + twist * s ** 1.5
            cx, cy = out * math.cos(ang), out * math.sin(ang)
            # tube cross section in the plane spanned by the radial direction and the tangent around the ring
            rx, ry = math.cos(ang), math.sin(ang)
            tx, ty = -ry, rx
            t = 2 * math.pi * u
            px = cx + (rx * math.cos(t) * 0.75 + tx * math.sin(t)) * r
            py = cy + (ry * math.cos(t) * 0.75 + ty * math.sin(t)) * r
            return (px, py, s * h)
        parts.append(surface(f"tongue{k}", 12, 22, fn, closed_u=True))
    return join("fx3d_flame_crown", parts)


def spike_crown():
    """Ten sharp curved spikes (ki spikes) on a ring of radius 1.4, alternating tall and short, bending outward."""
    parts = []
    n = 10
    for k in range(n):
        a0 = 2 * math.pi * k / n
        h = 3.6 if k % 2 == 0 else 2.4
        base_r = 0.38 if k % 2 == 0 else 0.3

        def fn(u, v, a0=a0, h=h, base_r=base_r):
            s = v
            r = base_r * (1 - s) ** 1.25
            out = 1.4 + 1.1 * s ** 1.8
            cx, cy = out * math.cos(a0), out * math.sin(a0)
            rx, ry = math.cos(a0), math.sin(a0)
            tx, ty = -ry, rx
            t = 2 * math.pi * u
            px = cx + (rx * math.cos(t) * 0.6 + tx * math.sin(t)) * r
            py = cy + (ry * math.cos(t) * 0.6 + ty * math.sin(t)) * r
            return (px, py, s * h)
        parts.append(surface(f"spike{k}", 6, 10, fn, closed_u=True))
    return join("fx3d_spike_crown", parts)


def crescent_slash():
    """A slash crescent: 200 degrees of arc, radius 2, thick (0.9) in the middle, hair-thin at both ends, a little cupped."""
    def fn(u, v):
        a = math.radians(-100 + 200 * v)
        w = 0.9 * math.sin(math.pi * v) ** 1.3
        r = 2.0 - (u - 0.5) * w * 0.5 - 0.15 * w
        z = (u - 0.5) * w * 0.35 + 0.25 * math.cos(math.pi * (u - 0.5)) * w
        return (r * math.cos(a), r * math.sin(a), z)
    return surface("fx3d_slash", 6, 48, fn, double=True)


def tornado():
    """A twisting open cone: 1.2 radius at the ground, 2.2 at the top, 4.5 tall; u twists 1.2 turns from bottom to top so a
    scrolling texture spirals. Inside is drawn too (doubled)."""
    def fn(u, v):
        a = 2 * math.pi * u + v * 1.2 * 2 * math.pi
        r = 0.9 + 1.3 * v ** 1.4 + 0.08 * math.sin(6 * a)
        return (r * math.cos(a), r * math.sin(a), v * 4.5)
    return surface("fx3d_tornado", 32, 24, fn, closed_u=True, double=True, uv_fn=lambda u, v: (u, v))


def shock_ring():
    """A ground shock ring: a squashed half torus (radius 2, tube 0.35 wide, 0.45 tall lip) that the game scales out and fades."""
    def fn(u, v):
        a = 2 * math.pi * u
        t = math.pi * v
        R = 2.0 + 0.35 * math.cos(math.pi - t)
        z = 0.45 * math.sin(t) * (1 - 0.3 * v)
        return (R * math.cos(a), R * math.sin(a), z)
    return surface("fx3d_shock_ring", 40, 8, fn, closed_u=True, double=True)


def burst_star():
    """A spiky 3D star burst (hit flash / level-up pop): 14 thin cones out of a small core, random-ish directions, 2 studs reach."""
    parts = []
    dirs = []
    golden = math.pi * (3 - math.sqrt(5))
    n = 14
    for k in range(n):
        y = 1 - 2 * (k + 0.5) / n
        rr = math.sqrt(1 - y * y)
        th = golden * k
        dirs.append(Vector((math.cos(th) * rr, math.sin(th) * rr, y)))
    for k, d in enumerate(dirs):
        L = 2.0 if k % 3 else 1.3
        side = d.orthogonal().normalized()
        up = d.cross(side).normalized()

        def fn(u, v, d=d, L=L, side=side, up=up):
            r = 0.22 * (1 - v)
            t = 2 * math.pi * u
            p = d * (0.2 + v * L) + (side * math.cos(t) + up * math.sin(t)) * r
            return tuple(p)
        parts.append(surface(f"ray{k}", 5, 3, fn, closed_u=True))
    return join("fx3d_burst", parts)


SHAPES = {
    "swirl.fbx": swirl_helix,
    "flame-crown.fbx": flame_crown,
    "spike-crown.fbx": spike_crown,
    "slash.fbx": crescent_slash,
    "tornado.fbx": tornado,
    "shock-ring.fbx": shock_ring,
    "burst.fbx": burst_star,
}


def tri_count(ob):
    me = ob.data
    me.calc_loop_triangles()
    return len(me.loop_triangles)


def export(objs, out_dir):
    out_dir.mkdir(parents=True, exist_ok=True)
    manifest = {}
    sc = bpy.context.scene
    for fname, ob in objs.items():
        sc.collection.objects.link(ob)
        for o in bpy.context.selected_objects:
            o.select_set(False)
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        path = out_dir / fname
        bpy.ops.export_scene.fbx(filepath=str(path.resolve()), use_selection=True, object_types={"MESH"}, apply_unit_scale=True,
                                 axis_forward="-Z", axis_up="Y", mesh_smooth_type="FACE", add_leaf_bones=False, bake_anim=False)
        ob.select_set(False)
        bb = [Vector(c) for c in ob.bound_box]
        mn = [min(v[i] for v in bb) for i in range(3)]
        mx = [max(v[i] for v in bb) for i in range(3)]
        manifest[fname] = {"tris": tri_count(ob), "verts": len(ob.data.vertices), "size_studs": [round(mx[i] - mn[i], 3) for i in range(3)],
                           "min": [round(x, 3) for x in mn], "max": [round(x, 3) for x in mx]}
        print("exported", path, manifest[fname])
    (out_dir / "fx3d-meshes.json").write_text(json.dumps(manifest, indent=1) + "\n", encoding="utf-8")


def preview(objs, shots):
    """One Workbench contact sheet render per mesh: flat cyan on dark, from a 3/4 view."""
    shots.mkdir(parents=True, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.render.resolution_x = sc.render.resolution_y = 360
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "SINGLE"
    sc.display.shading.single_color = (0.3, 0.85, 1.0)
    sc.display.shading.show_backface_culling = True
    sc.world = sc.world or bpy.data.worlds.new("w")
    cam_data = bpy.data.cameras.new("cam")
    cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam
    for fname, ob in objs.items():
        for o in objs.values():
            o.hide_render = o is not ob
        bb = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
        centre = sum(bb, Vector()) / 8
        cam.location = centre + Vector((6.5, -6.5, 4.5))
        cam.rotation_euler = (centre - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = str((shots / f"fx3d-{fname[:-4]}.png").resolve())
        bpy.ops.render.render(write_still=True)
        print("preview", fname)


def main():
    opts = parse_args()
    for ob in list(bpy.data.objects):                  # factory startup brings a cube, a light and a camera
        bpy.data.objects.remove(ob)
    objs ={fname: fn() for fname, fn in SHAPES.items()}
    export(objs, opts["out"])
    if opts["shots"]:
        preview(objs, opts["shots"])
    if opts["blend"]:
        opts["blend"].parent.mkdir(parents=True, exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath=str(opts["blend"].resolve()), compress=True)


main()
