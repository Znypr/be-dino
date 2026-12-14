"""Render a short motion preview of a parts model (frames for a GIF), for the owner's clip check before anything goes to Studio.

    blender --background --factory-startup --python tools/blender/clip_preview.py -- in.blend out_dir motion [seconds] [fps]

motion
  game-idle   the game's own Water idle today (LowPolyPose.sample, class Water, speed 0): small sine drift of flippers and head
  game-swim   the game's own Water swim today (LowPolyPose.sample, class Water, speed 0.5, LowPolyPose.stepRate): short rows
  turtle-idle proposal: slow front-flipper scull (sea turtle hovering), back flippers trail, head slowly looks around
  turtle-swim proposal: sea-turtle power stroke: front flippers beat up and down like wings and twist (feather) on the way up,
              back flippers steer with a small paddle, the body rises a little on each downstroke, the head stays calm

Pivots as tools/blender/pose_preview.py (= LowPolyAnimator.pivotFor): flippers at the inner edge of their box, head at its origin (neck joint).
Blender axes: parts face +Y, X = sideways (pitch axis), Y = forward (roll axis), Z = up (yaw axis).
Writes out_dir/f0000.png ... at 480x360, a fixed 3/4 front camera.
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SRC, OUT, MOTION = os.path.abspath(argv[0]), os.path.abspath(argv[1]), argv[2]
SECONDS = float(argv[3]) if len(argv) > 3 else 3.2
FPS = int(argv[4]) if len(argv) > 4 else 15
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.open_mainfile(filepath=SRC)
scene = bpy.context.scene
parts = [o for o in scene.objects if o.type == "MESH"]
rest = {o.name: o.matrix_world.copy() for o in parts}


def box(ob):
    pts = [ob.matrix_world @ v.co for v in ob.data.vertices]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return lo, hi


info = {}
for ob in parts:
    lo, hi = box(ob)
    n = ob.name
    side = -1 if (lo.x + hi.x) / 2 < 0 else 1
    if "Flipper" in n:
        inner = hi.x if side < 0 else lo.x
        piv = Vector((inner, (lo.y + hi.y) / 2, (lo.z + hi.z) / 2))
        role = "front" if "Front" in n else "back"
    elif "Head" in n or "Tail" in n:
        piv, role = ob.matrix_world.translation.copy(), "head" if "Head" in n else "tail"
    else:
        piv, role = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, (lo.z + hi.z) / 2)), "body"
    info[n] = (role, side, piv)
allpts = [box(o) for o in parts]
LO = Vector((min(b[0].x for b in allpts), min(b[0].y for b in allpts), min(b[0].z for b in allpts)))
HI = Vector((max(b[1].x for b in allpts), max(b[1].y for b in allpts), max(b[1].z for b in allpts)))
HEIGHT = HI.z - LO.z
D = math.radians


def game(t, swim):
    """LowPolyPose.sample + Pose.bob for class Water (stride 0.5), amp 1. Returns {role/side: (pitch, roll, yaw)} radians and bob (fraction)."""
    w = 0.5 if swim else 0.0
    idle = 1 - w
    phase = t * (5 + 7 * w)  # Pose.stepRate
    out = {}
    for s in (-1, 1):
        row = math.sin(phase + (math.pi if s < 0 else 0))
        p = idle * math.sin(t * 1.1 + 0.3) * 0.08 + w * row * 0.25 * 0.5
        r = s * (idle * math.sin(t * 0.8) * 0.06 + w * row * 0.08)
        out[("front", s)] = out[("back", s)] = (p, r, 0)
    sw = math.sin(phase)
    u = (math.sin(phase * 2 - 0.8) + 1) / 2
    out[("head", 0)] = (idle * math.sin(t * 1.7 + 1.1) * 0.02 - w * u * 0.12, idle * math.sin(t * 0.55) * 0.05 + w * -sw * 0.02,
                        idle * math.sin(t * 0.38 + 1) * 0.04)
    bob = (1 - w) * math.sin(t * 1.7) * 0.008 + w * abs(math.sin(phase)) * 0.008 - 0.015
    return out, bob


def turtle(t, swim):
    out = {}
    if swim:
        period = 1.6
        ph = 2 * math.pi * t / period
        beat = math.sin(ph)                     # +1 = flipper tips up
        feather = math.cos(ph)                  # twist leads the beat by a quarter turn
        for s in (-1, 1):
            out[("front", s)] = (D(16) * feather, D(34) * beat, D(-8) * (beat + 1) / 2)   # pitch = feather, roll = beat (up), yaw = sweep back on the way up
            out[("back", s)] = (D(10) * math.sin(ph + 1.2 + (0 if s < 0 else math.pi)), D(6) * math.sin(ph + 1.2), 0)
        out[("head", 0)] = (D(3) * math.sin(ph - 0.6), 0, D(2) * math.sin(ph * 0.5))
        bob = 0.025 * (1 - beat) / 2            # rises a little on the downstroke
    else:
        period = 3.2
        ph = 2 * math.pi * t / period
        for s in (-1, 1):
            out[("front", s)] = (D(9) * math.cos(ph + (0 if s < 0 else 0.5)), D(8) * math.sin(ph + (0 if s < 0 else 0.5)), D(-4) * math.sin(ph))
            out[("back", s)] = (D(4) * math.sin(ph + 2), D(3) * math.sin(ph + 2), 0)
        out[("head", 0)] = (D(4) * math.sin(ph * 0.5 + 0.5), D(4) * math.sin(ph * 0.5), D(14) * math.sin(ph * 0.5))
        bob = 0.008 * (math.sin(ph) + 1) / 2
    return out, bob


def up_roll(side, a):
    """roll that lifts the flipper tip by a on either side (rotation about +Y lifts a -X tip for a > 0)."""
    return -side * a if side > 0 else a


def pose(t):
    swim = MOTION.endswith("swim")
    ang, bob = (game if MOTION.startswith("game") else turtle)(t, swim)
    lift = Matrix.Translation((0, 0, bob * HEIGHT))
    for ob in parts:
        role, side, piv = info[ob.name]
        key = (role, side) if role in ("front", "back") else (role, 0)
        m = Matrix.Identity(4)
        if key in ang:
            p, r, y = ang[key]
            if role in ("front", "back"):
                r = up_roll(side, r)
                y = -side * y
            rot = Matrix.Rotation(y, 4, "Z") @ Matrix.Rotation(r, 4, "Y") @ Matrix.Rotation(p, 4, "X")
            m = Matrix.Translation(piv) @ rot @ Matrix.Translation(-piv)
        ob.matrix_world = lift @ m @ rest[ob.name]


for ob in list(scene.objects):
    if ob.type in {"CAMERA", "LIGHT"}:
        bpy.data.objects.remove(ob, do_unlink=True)
cam_data = bpy.data.cameras.new("clip")
cam_data.type = "ORTHO"
size = max(HI.x - LO.x, HI.y - LO.y) * 1.35
cam_data.ortho_scale = size
cam = bpy.data.objects.new("clip", cam_data)
scene.collection.objects.link(cam)
target = (LO + HI) / 2
cam.location = target + Vector((1, 1.1, 0.75)).normalized() * size * 4
cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
cam_data.clip_end = size * 20
scene.camera = cam
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "STUDIO"
scene.display.shading.color_type = "TEXTURE"
scene.render.resolution_x, scene.render.resolution_y = 480, 360
n = int(round(SECONDS * FPS))
for i in range(n):
    pose(i / FPS)
    scene.render.filepath = os.path.join(OUT, "f%04d.png" % i)
    bpy.ops.render.render(write_still=True)
print("CLIP %s %d frames at %d fps -> %s" % (MOTION, n, FPS, OUT))
