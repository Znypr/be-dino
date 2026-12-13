"""Mutation FX round 2 (docs/270 s7): cost table, budget self-test and clip assembly for tools/variant_fx_recipes.json.

    python tools/variant_fx.py --costs                  # markdown table: pieces and particles per dino vs the per-dino budget
    python tools/variant_fx.py --selftest               # every recipe fits the phone/desktop budget and uses only real textures
    python tools/variant_fx.py --assemble build/variant-bake [--out docs/evidence/...]
        # frames from tools/blender/compy_fx_clips.py -> one labelled 5x2 grid clip (MP4 + GIF) and a still, plus one MP4 per variant

The per-dino budget is the game's own (src/shared/FxRecipes.luau R.Devices): phone 3 emitters, 3 beams, 2 trails, 1 part, 1 light,
18 particles alive after rateScale 0.5; desktop 45 alive. A recipe is written at desktop rates and must stay at or under 36 alive so
the phone (x0.5) lands at or under 18.
"""
import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RECIPES = ROOT / 'tools/variant_fx_recipes.json'
ASSETS = ROOT / 'src/shared/EffectAssets.luau'
ORDER = ['void', 'ember', 'frost', 'charged', 'dewdrop', 'seismic', 'aurora', 'bloodmoon', 'gold', 'shadow']
BUDGET = {'emitters': 3, 'beams': 3, 'trails': 2, 'parts': 1, 'lights': 1, 'alive': 36, 'phone_alive': 18}
PHONE_RATE = 0.5
LOOP = 2.5


def load():
    return {k: v for k, v in json.loads(RECIPES.read_text(encoding='utf-8')).items() if not k.startswith('_')}


def cost(spec):
    c = {'emitters': 0, 'beams': 0, 'trails': 0, 'parts': 1 if spec.get('part') else 0, 'lights': 1 if spec.get('light') else 0, 'alive': 0.0, 'phone_alive': 0.0}
    for layer in spec['layers']:
        t = layer['type']
        if t == 'ParticleEmitter':
            c['emitters'] += 1
            life = sum(layer['Lifetime']) / 2
            peak_burst = max([n for _, n in layer.get('Bursts', [])] or [0])   # worst moment: a whole burst alive at once
            c['alive'] += layer['Rate'] * life + peak_burst
            c['phone_alive'] += layer['Rate'] * PHONE_RATE * life + peak_burst * PHONE_RATE
        elif t == 'Beam':
            c['beams'] += 1
        elif t == 'Trail':
            c['trails'] += 1
    c['alive'] = round(c['alive'], 1)
    c['phone_alive'] = round(c['phone_alive'], 1)
    return c


def known_textures():
    text = ASSETS.read_text(encoding='utf-8')
    keys = set(re.findall(r'^\s*(\w+)\s*=\s*\{id\s*=\s*"rbxassetid://\d+"', text, re.M))
    keys |= set(re.findall(r'^\s*(\w+)\s*=\s*"rbxassetid://\d+"', text, re.M))
    return keys


def textures(spec):
    out = []
    for layer in spec['layers']:
        out.append(layer['Texture'])
    return out


def table():
    rows = ['| Variant | Pieces (Roblox) | Emitters | Beams | Trails | Part | Light | Alive desktop | Alive phone |', '|---|---|--:|--:|--:|--:|--:|--:|--:|']
    for key in ORDER:
        spec = load()[key]
        c = cost(spec)
        pieces = '; '.join(f"{l['type']} {l['name']} ({l['Texture']})" for l in spec['layers'])
        if spec.get('part'):
            pieces += f"; MeshPart {spec['part']['kind']} ({spec['part']['Material']})"
        rows.append(f"| {spec['name']} | {pieces} | {c['emitters']} | {c['beams']} | {c['trails']} | {c['parts']} | {c['lights']} | {c['alive']} | {c['phone_alive']} |")
    rows.append(f"| **Budget per dino** | | {BUDGET['emitters']} | {BUDGET['beams']} | {BUDGET['trails']} | {BUDGET['parts']} | {BUDGET['lights']} | {BUDGET['alive']} (of 45) | {BUDGET['phone_alive']} |")
    return '\n'.join(rows)


def selftest():
    data = load()
    known = known_textures()
    new = set(json.loads(RECIPES.read_text(encoding='utf-8')).get('_textures_new', {}))
    bad = []
    assert set(ORDER) == set(data), f'ORDER and recipes differ: {set(ORDER) ^ set(data)}'
    for key, spec in data.items():
        c = cost(spec)
        for k, cap in BUDGET.items():
            if c[k] > cap:
                bad.append(f'{key}: {k} {c[k]} > {cap}')
        for tex in textures(spec):
            if tex not in known and tex not in new:
                bad.append(f'{key}: texture {tex} is not an uploaded EffectAssets key')
        for layer in spec['layers']:
            if layer['type'] == 'ParticleEmitter' and max(layer['Lifetime']) > LOOP:
                bad.append(f"{key}/{layer['name']}: Lifetime over the {LOOP} s loop")
    # the cost model itself
    assert cost({'layers': [{'type': 'ParticleEmitter', 'Rate': 10, 'Lifetime': [1, 2]}]})['alive'] == 15.0
    assert cost({'layers': [{'type': 'ParticleEmitter', 'Rate': 0, 'Lifetime': [1, 1], 'Bursts': [[0, 4], [1, 6]]}]})['alive'] == 6.0
    if bad:
        print('\n'.join(bad))
        sys.exit(1)
    print(f'variant_fx selftest ok: {len(data)} recipes inside the per-dino budget, textures all uploaded (+{len(new)} new)')


def assemble(root, out):
    from PIL import Image, ImageDraw, ImageFont
    root, out = Path(root), Path(out)
    out.mkdir(parents=True, exist_ok=True)
    ffmpeg = shutil.which('ffmpeg')
    if not ffmpeg:
        sys.exit('ffmpeg not found')
    data = load()
    clips = root / 'clips'
    frames = sorted((clips / ORDER[0]).glob('f*.png'))
    n = len(frames)
    tw, th = 384, 282
    grid = root / 'grid'
    grid.mkdir(exist_ok=True)
    try:
        font = ImageFont.truetype('arialbd.ttf', 20)
    except OSError:
        font = ImageFont.load_default()
    for i in range(n):
        sheet = Image.new('RGB', (tw * 5, th * 2), (20, 20, 24))
        d = ImageDraw.Draw(sheet)
        for j, key in enumerate(ORDER):
            im = Image.open(clips / key / f'f{i:03d}.png').convert('RGB').resize((tw, th), Image.LANCZOS)
            x, y = (j % 5) * tw, (j // 5) * th
            sheet.paste(im, (x, y))
            label = data[key]['name']
            d.rectangle([x, y, x + 12 + int(d.textlength(label, font=font)), y + 30], fill=(16, 16, 11))
            d.text((x + 6, y + 4), label, fill=(255, 255, 255), font=font)
        sheet.save(grid / f'g{i:03d}.png')
        if i == n // 3:
            sheet.save(out / 'fx-sheet.png')
    run = lambda *a: subprocess.run([ffmpeg, '-y', '-loglevel', 'error', *a], check=True)
    run('-framerate', '30', '-i', str(grid / 'g%03d.png'), '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '20', '-movflags', '+faststart', str(out / 'fx-sheet.mp4'))
    pal = grid / 'pal.png'
    run('-i', str(grid / 'g%03d.png'), '-vf', 'fps=15,scale=1280:-1:flags=lanczos,palettegen=max_colors=192', str(pal))
    run('-framerate', '30', '-i', str(grid / 'g%03d.png'), '-i', str(pal), '-lavfi', 'fps=15,scale=1280:-1:flags=lanczos[x];[x][1:v]paletteuse=dither=bayer:bayer_scale=4', '-loop', '0', str(out / 'fx-sheet.gif'))
    clip_dir = out / 'clips'
    clip_dir.mkdir(exist_ok=True)
    for key in ORDER:
        run('-framerate', '30', '-i', str(clips / key / 'f%03d.png'), '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '22', '-movflags', '+faststart', str(clip_dir / f'{key}.mp4'))
    print('assembled', n, 'frames ->', out)


if __name__ == '__main__':
    a = sys.argv[1:]
    if '--costs' in a:
        print(table())
    elif '--selftest' in a:
        selftest()
    elif '--assemble' in a:
        assemble(a[a.index('--assemble') + 1], a[a.index('--out') + 1] if '--out' in a else ROOT / 'docs/evidence/2026-12-13-mutation-variants/round2')
    else:
        print(__doc__)
