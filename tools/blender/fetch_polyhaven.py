"""Download a CC0 Poly Haven model (glTF at a chosen resolution, plus its extra alpha maps) into build/veg-hq/src/<id>/.

    python tools/blender/fetch_polyhaven.py fern_02 jacaranda_tree searsia_lucida [--res 1k]

Poly Haven assets are CC0 (https://polyhaven.com/license): free for any use, no credit needed. Only api.polyhaven.com and
dl.polyhaven.org are contacted; files land in an ignored build folder and are only ever read as data by Blender scripts.
"""
import argparse
import json
import os
import urllib.request

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "build", "veg-hq", "src")
UA = {"User-Agent": "be-dino-asset-fetch"}
ALLOWED = ("https://dl.polyhaven.org/", "https://api.polyhaven.com/")


def get(url):
    if not url.startswith(ALLOWED):
        raise SystemExit(f"refusing non Poly Haven url: {url}")
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120) as r:
        return r.read()


def save(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)


def fetch(asset, res):
    files = json.loads(get(f"https://api.polyhaven.com/files/{asset}"))
    folder = os.path.join(OUT, asset)
    gltf = files["gltf"][res]["gltf"]
    save(os.path.join(folder, os.path.basename(gltf["url"])), get(gltf["url"]))
    for rel, item in gltf.get("include", {}).items():
        target = os.path.normpath(os.path.join(folder, rel))
        if not target.startswith(folder):
            raise SystemExit(f"bad include path {rel}")
        save(target, get(item["url"]))
    extra = 0
    for key, entry in files.items():  # alpha maps are not part of the glTF include list
        if key.lower().endswith("alpha") and isinstance(entry, dict) and res in entry:
            fmt = entry[res].get("png") or next(iter(entry[res].values()))
            save(os.path.join(folder, "textures", os.path.basename(fmt["url"])), get(fmt["url"]))
            extra += 1
    print(f"{asset}: glTF {res} + {len(gltf.get('include', {}))} includes + {extra} alpha maps -> {folder}")


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("assets", nargs="+")
    p.add_argument("--res", default="1k")
    a = p.parse_args()
    for name in a.assets:
        fetch(name, a.res)
