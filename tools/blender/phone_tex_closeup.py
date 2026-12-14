"""Phone texture memory proof (lead 2026-12-14): one dino part rendered close up with its shipped 1024 px texture and with the phone copy.

blender -b --factory-startup -P tools/blender/phone_tex_closeup.py -- OUT_DIR species:part [species:part ...]

Reads build/phone-tex/<species>/model.rbxm (downloaded by tools/qa/dino_texture_sizes.py) to pair the part's mesh with its texture, the
phone copy from build/phone-tex/upload/phone_<species>_<part>.png (tools/qa/phone_dino_textures.py --make). Writes
OUT_DIR/<species>_<part>_{orig,phone}.png at 720 x 720, the part filling about two thirds of the frame (closer than any game camera).
"""
import io
import math
import re
import sys
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools' / 'blender'))
import fetch_roblox_mesh as frm  # noqa: E402

ID = re.compile(rb'(\d{6,})')


def lists(raw):
    meshes = textures = names = None
    for payload in frm.chunks(raw):
        for key in (b'MeshId', b'TextureID', b'Name'):
            i = payload.find(key)
            if i == -1 or i >= 12:
                continue
            if key == b'Name' and names is None:
                names = [n.decode().removesuffix('_geom') for n in re.findall(rb'[A-Za-z][A-Za-z _]{2,30}', payload[i + 4:]) if n != b'geom']
            elif key == b'MeshId':
                meshes = [m.decode() for m in ID.findall(payload)]
            elif key == b'TextureID':
                textures = [m.decode() for m in ID.findall(payload)]
    return meshes, textures, names


def build(verts, faces, image):
    me = bpy.data.meshes.new('part')
    me.from_pydata([(v[0], -v[2], v[1]) for v in verts], [], [tuple(f) for f in faces])
    uv = me.uv_layers.new()
    for loop in me.loops:
        v = verts[loop.vertex_index]
        uv.data[loop.index].uv = (v[6], 1.0 - v[7])
    me.shade_flat()
    ob = bpy.data.objects.new('part', me)
    bpy.context.scene.collection.objects.link(ob)
    mat = bpy.data.materials.new('m')
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes['Principled BSDF']
    bsdf.inputs['Roughness'].default_value = 0.8
    tex = nt.nodes.new('ShaderNodeTexImage')
    tex.image = image
    tex.interpolation = 'Linear'
    nt.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
    me.materials.append(mat)
    return ob


def main():
    argv = sys.argv[sys.argv.index('--') + 1:]
    out = Path(argv[0])
    out.mkdir(parents=True, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_EEVEE'
    sc.render.resolution_x = sc.render.resolution_y = 720
    sc.view_settings.view_transform = 'Standard'
    sc.world = bpy.data.worlds.new('w')
    sc.world.color = (0.35, 0.42, 0.5)
    for spec in argv[1:]:
        sp, part = spec.split(':', 1)
        for ob in list(bpy.data.objects):
            bpy.data.objects.remove(ob)
        raw = (ROOT / 'build' / 'phone-tex' / sp / 'model.rbxm').read_bytes()
        meshes, textures, names = lists(raw)
        i = names.index(part)
        _, verts, faces = frm.parse_mesh((ROOT / 'build' / 'phone-tex' / sp / f'{meshes[i]}.bin').read_bytes())
        lo = Vector([min(v[k] for v in verts) for k in range(3)])
        hi = Vector([max(v[k] for v in verts) for k in range(3)])
        c = (lo + hi) / 2
        centre = Vector((c.x, -c.z, c.y))
        size = (hi - lo).length
        sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN'))
        sun.data.energy = 3.2
        sun.rotation_euler = (math.radians(50), 0, math.radians(30))
        sc.collection.objects.link(sun)
        cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam'))
        cam.data.lens = 50
        sc.collection.objects.link(cam)
        sc.camera = cam
        d = Vector((0.75, -1.0, 0.45)).normalized()   # in front: Roblox -Z forward = Blender -Y after the axis swap
        cam.location = centre + d * size * 1.35
        cam.rotation_euler = (centre - cam.location).to_track_quat('-Z', 'Y').to_euler()
        orig = (ROOT / 'build' / 'phone-tex' / sp / f'{textures[i]}.bin').read_bytes()
        tmp = out / f'_{sp}_orig_src.png'
        tmp.write_bytes(orig)
        safe = re.sub(r'[^A-Za-z0-9]+', '_', part).strip('_').lower()
        for tag, path in (('orig', tmp), ('phone', ROOT / 'build' / 'phone-tex' / 'upload' / f'phone_{sp}_{safe}_geom.png')):
            if not path.exists():
                path = ROOT / 'build' / 'phone-tex' / 'upload' / f'phone_{sp}_{safe}.png'
            img = bpy.data.images.load(str(path))
            ob = build(verts, faces, img)
            sc.render.filepath = str(out / f'{sp}_{safe}_{tag}.png')
            bpy.ops.render.render(write_still=True)
            bpy.data.objects.remove(ob)
        tmp.unlink()


main()
