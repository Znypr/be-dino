"""Copy a mesh_receiver dump folder with new part names (obj, png, parts.json keys).

    python rename_dump.py <src dir> <dst dir> Old=New [Old=New ...]
"""
import json
import os
import shutil
import sys

src, dst = sys.argv[1], sys.argv[2]
names = dict(a.split("=", 1) for a in sys.argv[3:])
os.makedirs(dst, exist_ok=True)
info = json.load(open(os.path.join(src, "parts.json")))
out = {}
for old, data in info.items():
    new = names.get(old, old)
    shutil.copyfile(os.path.join(src, old + ".png"), os.path.join(dst, new + ".png"))
    with open(os.path.join(src, old + ".obj")) as f:
        lines = f.read().split("\n")
    if lines and lines[0].startswith("o "):
        lines[0] = "o " + new
    with open(os.path.join(dst, new + ".obj"), "w") as f:
        f.write("\n".join(lines))
    out[new] = data
    print(old, "->", new)
json.dump(out, open(os.path.join(dst, "parts.json"), "w"))
