#!/usr/bin/env python3
"""Run tools/blender/thin_details.py for the thick-details audit species, render before/after with render_parts_views.py, and write
one check sheet per species (build/dino-models-v2/thin/check-<name>.jpg). Headless Blender, CPU, a few seconds per species.

    python tools/blender/thin_batch.py [name ...]      (default: all in JOBS)
"""
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BLENDER = r"C:\Program Files\Blender Foundation\Blender 5.1\blender.exe"
OUT = ROOT / "build/dino-models-v2/thin"
JOBS = {
    # name: (dump folder, specs) - spec = Part:TMAX:K[:ZMIN[:AXIS]], see thin_details.py
    "cockatoo": ("thin_cockatoosaurus", ["Crest:0.6:0.25"]),
    "eagle": ("thin_eaglesaurus", ["Tail:squash:0.3:0.6:y"]),
    "spino": ("thin_spinosaurus", ["Body:squash:0.25:0.5:x"]),
    "stego": ("thin_stegosaurus", ["Body:squash:0.4:0.55:x"]),
    "pachy": ("thin_pachycephalosaurus", ["Head:squash:0.45:0.6:z", "Head:squash:0.6:0.78:x"]),
    "para": ("thin_parasaurolophus", ["Head:squash:0.5:0.62:x"]),
}


def blender(script, *args):
    r = subprocess.run([BLENDER, "--background", "--factory-startup", "--python", str(ROOT / "tools/blender" / script), "--", *args],
                       capture_output=True, text=True)
    for line in r.stdout.splitlines():
        if line.startswith(("THIN", "RENDER", "Error")) or "Traceback" in line:
            print("  ", line)
    if r.returncode:
        print(r.stderr[-2000:])
        raise SystemExit(r.returncode)


def main():
    # --seamfix: also pad texture islands and weld the mirrored halves (owner: "chocolate egg" centre line); writes <name>-seam* files
    seam = "--seamfix" in sys.argv
    names = [a for a in sys.argv[1:] if a != "--seamfix"] or list(JOBS)
    if seam:
        return seam_check(names)
    for name in names:
        dump, specs = JOBS[name]
        prefix = str(OUT / name)
        print(name, specs)
        blender("thin_details.py", str(ROOT / "build/dino-dump" / dump), prefix, *specs)
        for state in ("before", "after"):
            blender("render_parts_views.py", "%s-%s.blend" % (prefix, state), "%s-%s" % (prefix, state))
        subprocess.run([sys.executable, str(ROOT / "tools/blender/proposal_sheet.py"), str(OUT / ("check-%s.jpg" % name)),
                        "%s before=%s-before-front.png|%s-before-side.png|%s-before-head.png" % (name, prefix, prefix, prefix),
                        "%s after=%s-after-front.png|%s-after-side.png|%s-after-head.png" % (name, prefix, prefix, prefix)],
                       check=True, capture_output=True)
        print("   sheet", OUT / ("check-%s.jpg" % name))


def seam_check(names):
    """Before (raw dump) vs thinned + seam fix, straight-front and 3/4 views."""
    for name in names:
        dump, specs = JOBS[name]
        prefix = str(OUT / name)
        seam = prefix + "-seam"
        blender("thin_details.py", str(ROOT / "build/dino-dump" / dump), seam, *specs, "--seamfix")
        blender("render_parts_views.py", seam + "-after.blend", seam + "-after")
        subprocess.run([sys.executable, str(ROOT / "tools/blender/proposal_sheet.py"), str(OUT / ("seam-%s.jpg" % name)),
                        "%s now=%s-before-head.png|%s-before-front.png" % (name, prefix, prefix),
                        "%s fixed=%s-after-head.png|%s-after-front.png" % (name, seam, seam)], check=True, capture_output=True)
        print("   sheet", OUT / ("seam-%s.jpg" % name))


if __name__ == "__main__":
    main()
