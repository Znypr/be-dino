#!/usr/bin/env python3
"""World Art v1 (owner 2026-12-14, meadow + tundra slice): download the source meshes and textures named in
assets/blender/world/world-art-v1/lab_layouts.json (the owner's own generated assets) for the Blender rebuild.

    python tools/blender/fetch_world_art_v1.py [--out build/world-art-v1/src]

Writes <out>/<meshId>.obj (or .gltf for Draco v6/v7 meshes) and <out>/<textureId>.png, plus <out>/index.json.
Read only: Asset Delivery API through tools/blender/fetch_roblox_mesh.py; key from ROBLOX_OPEN_CLOUD_KEY only, never printed.
"""
import json
import os
import re
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, ".."))
import fetch_roblox_mesh as frm  # noqa: E402
from roblox_asset_upload import get_key, scrub  # noqa: E402

ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
LAYOUTS = os.path.join(ROOT, "assets", "blender", "world", "world-art-v1", "lab_layouts.json")


def asset_id(uri):
    m = re.search(r"(\d{6,})", uri or "")
    return m.group(1) if m else None


def main(argv):
    out = os.path.join(ROOT, "build", "world-art-v1", "src")
    if len(argv) >= 2 and argv[0] == "--out":
        out = argv[1]
    key = get_key()
    if not key:
        print("ERROR: ROBLOX_OPEN_CLOUD_KEY is not set", file=sys.stderr)
        return 1
    with open(LAYOUTS, encoding="utf-8") as f:
        layouts = json.load(f)
    meshes, textures = set(), set()
    for m in layouts["models"]:
        for p in m["parts"]:
            meshes.add(asset_id(p["mesh"]))
            textures.add(asset_id(p["tex"]))
    os.makedirs(out, exist_ok=True)
    index = {"meshes": {}, "textures": {}}
    bad = 0
    for mid in sorted(meshes):
        try:
            data = frm.download(mid, key)
        except (RuntimeError, OSError, ValueError) as exc:
            print("ERROR mesh %s: %s" % (mid, scrub(exc, key)), file=sys.stderr)
            bad += 1
            continue
        if not data.startswith(b"version "):
            print("ERROR mesh %s: not a mesh file (head %s)" % (mid, data[:12].hex()), file=sys.stderr)
            bad += 1
            continue
        ver = data[8:12].decode("ascii", "replace")
        if data[8:9] in (b"6", b"7"):
            ch = frm.mesh_chunks(data)
            cv, core = ch["COREMESH"]
            if cv != 2:
                print("ERROR mesh %s: v%s COREMESH version %d not handled" % (mid, ver, cv), file=sys.stderr)
                bad += 1
                continue
            blob = core[4:4 + struct.unpack_from("<I", core, 0)[0]]
            frm.write_draco_gltf(os.path.join(out, mid + ".gltf"), blob)
            index["meshes"][mid] = {"version": ver, "file": mid + ".gltf"}
        else:
            v, verts, faces = frm.parse_mesh(data)
            frm.write_obj(os.path.join(out, mid + ".obj"), verts, faces)
            index["meshes"][mid] = {"version": v, "file": mid + ".obj", "tris": len(faces)}
        print("mesh %s v%s ok" % (mid, ver))
    for tid in sorted(textures):
        try:
            data = frm.download(tid, key)
        except (RuntimeError, OSError, ValueError) as exc:
            print("ERROR texture %s: %s" % (tid, scrub(exc, key)), file=sys.stderr)
            bad += 1
            continue
        if data[:8] != b"\x89PNG\r\n\x1a\n":
            print("ERROR texture %s: not a PNG (head %s)" % (tid, data[:8].hex()), file=sys.stderr)
            bad += 1
            continue
        with open(os.path.join(out, tid + ".png"), "wb") as f:
            f.write(data)
        index["textures"][tid] = {"file": tid + ".png", "bytes": len(data)}
        print("texture %s ok (%d bytes)" % (tid, len(data)))
    with open(os.path.join(out, "index.json"), "w", encoding="utf-8") as f:
        json.dump(index, f, indent=1)
    print("done: %d meshes, %d textures, %d errors" % (len(index["meshes"]), len(index["textures"]), bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
