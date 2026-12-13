"""Patterns x mutation colours (docs/270 s7): Compy V4 once per baked look of tools/pattern_variant_grid.py --bake, one framing (side
three-quarter so the flanks carry the pattern), meadow set of compy_variants, no FX. Headless, the .blend is never saved:
    blender --background assets/blender/creatures/Compy_V4.blend --python tools/blender/compy_pattern_grid.py -- --root build/variant-bake/patterns
-> <root>/shots/<mode>/<pattern>/<column>.png (then python tools/pattern_variant_grid.py --sheet)
"""
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import compy_variants as cv  # noqa: E402

root = Path(cv.arg('--root', str(cv.ROOT / 'build/variant-bake/patterns')))
lo, hi = cv.model_bounds()
cam, floor_z = cv.build_scene(lo, hi)
scene = bpy.context.scene
scene.render.engine = 'BLENDER_EEVEE'
scene.render.resolution_x = scene.render.resolution_y = 400
centre = (lo + hi) / 2
cam.location = centre + Vector((6.4, 4.2, 1.6))
cam.rotation_euler = (centre + Vector((0, 0, 0.15)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
cam.data.lens = 68  # the whole dino about 85 % of the frame height, so the marks read at sheet and phone size
for o in cv.meshes():
    pr = next((n for n in o.active_material.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
    if pr:
        pr.inputs['Roughness'].default_value = 0.55
n = 0
for mode_dir in sorted(p for p in root.iterdir() if p.is_dir() and p.name in ('repaint', 'keep')):
    for pat in sorted(p for p in mode_dir.iterdir() if p.is_dir()):
        for col in sorted(p for p in pat.iterdir() if p.is_dir()):
            for o in cv.meshes():
                cv.tex_node(o).image = bpy.data.images.load(str(col / f'{o.name.lower()}.png'), check_existing=False)
            out = root / 'shots' / mode_dir.name / pat.name / f'{col.name}.png'
            out.parent.mkdir(parents=True, exist_ok=True)
            scene.render.filepath = str(out)
            bpy.ops.render.render(write_still=True)
            for img in list(bpy.data.images):
                if img.users == 0:
                    bpy.data.images.remove(img)
            n += 1
print('PATTERN GRID shots', n)
