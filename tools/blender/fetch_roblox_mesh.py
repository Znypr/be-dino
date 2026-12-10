#!/usr/bin/env python3
"""BD-1390: download a published Roblox Model (generate_mesh output) and turn its MeshPart into OBJ + texture PNG.

    python tools/blender/fetch_roblox_mesh.py --out build/style-rework/orig 107214976859144 [more ids...]

Per id writes <out>/<id>/model.rbxm (raw), mesh_<n>.bin, mesh_<n>.obj, texture_<n>.png (+ info.json with the ids found).
Asset Delivery API (GET apis.roblox.com/asset-delivery-api/v1/assetId/<id>); key from ROBLOX_OPEN_CLOUD_KEY only, never printed.
The rbxm is only searched/decompressed (LZ4 / zstd / gzip), never run. Mesh formats: version 2.00, 3.0x, 4.0x, 5.00 (LOD 0 only).
"""
import gzip
import json
import os
import re
import struct
import sys
import urllib.error
import urllib.request

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from roblox_asset_upload import get_key, scrub  # noqa: E402

API = "https://apis.roblox.com/asset-delivery-api/v1/assetId/%s"
ID_RE = re.compile(rb"(?:rbxassetid://|asset/?\?id=)(\d{6,})")


def fetch(url, headers):
    req = urllib.request.Request(url, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=90) as resp:
            data = resp.read()
            status = resp.status
    except urllib.error.HTTPError as exc:
        return exc.code, exc.read()
    if data[:2] == b"\x1f\x8b":
        data = gzip.decompress(data)
    return status, data


def download(asset_id, key):
    status, body = fetch(API % asset_id, {"x-api-key": key, "Accept": "application/json"})
    if status != 200:
        raise RuntimeError("asset delivery HTTP %d: %s" % (status, scrub(body[:300].decode("utf-8", "replace"), key)))
    location = json.loads(body.decode("utf-8")).get("location") or ""
    if not location.startswith("https://"):
        raise RuntimeError("no download location for %s" % asset_id)
    status, data = fetch(location, {})
    if status != 200:
        raise RuntimeError("download HTTP %d for %s" % (status, asset_id))
    return data


# ------------------------------------------------------------------ rbxm binary chunks
def lz4_block(src, size):
    out = bytearray()
    i = 0
    n = len(src)
    while i < n:
        tok = src[i]
        i += 1
        lit = tok >> 4
        if lit == 15:
            while True:
                b = src[i]
                i += 1
                lit += b
                if b != 255:
                    break
        out += src[i:i + lit]
        i += lit
        if i >= n:
            break
        off = src[i] | (src[i + 1] << 8)
        i += 2
        ml = tok & 15
        if ml == 15:
            while True:
                b = src[i]
                i += 1
                ml += b
                if b != 255:
                    break
        ml += 4
        start = len(out) - off
        for k in range(ml):
            out.append(out[start + k])
    return bytes(out[:size])


def chunks(data):
    if not data.startswith(b"<roblox!"):
        return [data]
    pos = 32
    out = []
    while pos < len(data):
        name = data[pos:pos + 4]
        clen, ulen = struct.unpack_from("<II", data, pos + 4)
        pos += 16
        if clen == 0:
            payload = data[pos:pos + ulen]
            pos += ulen
        else:
            raw = data[pos:pos + clen]
            pos += clen
            if raw[:4] == b"\x28\xb5\x2f\xfd":
                import zstandard  # only when a chunk is zstd
                payload = zstandard.ZstdDecompressor().decompress(raw, max_output_size=ulen)
            else:
                payload = lz4_block(raw, ulen)
        out.append(payload)
        if name == b"END\x00":
            break
    return out


# ------------------------------------------------------------------ mesh
def parse_mesh(data):
    head = data[:12].decode("ascii", "replace")
    if not head.startswith("version "):
        raise RuntimeError("not a Roblox mesh: %r" % head)
    ver = head[8:12]
    nl = data.index(b"\n")
    p = nl + 1
    if ver.startswith("1."):
        raise RuntimeError("mesh version 1 not handled")
    if ver.startswith("2."):
        hs, vs, fs, nv, nf = struct.unpack_from("<HBBII", data, p)
        nlod = 0
    elif ver.startswith("3."):
        hs, vs, fs, ls, nlod, nv, nf = struct.unpack_from("<HBBHHII", data, p)
    elif ver.startswith("4.") or ver.startswith("5."):
        hs, = struct.unpack_from("<H", data, p)
        _lt, nv, nf, nlod, _nb, _nnames, _nsk, _nsub = struct.unpack_from("<HIIHHIHH", data, p + 2)
        vs, fs = 40, 12
        if ver.startswith("5."):
            pass
    else:
        raise RuntimeError("mesh version %s not handled" % ver)
    p += hs
    verts = []
    for i in range(nv):
        px, py, pz, nx, ny, nz, u, v = struct.unpack_from("<8f", data, p + i * vs)
        verts.append((px, py, pz, nx, ny, nz, u, v))
    p += nv * vs
    if ver.startswith("4.") or ver.startswith("5."):
        if _nb > 0:
            p += nv * 8
    faces = [struct.unpack_from("<3I", data, p + i * 12) for i in range(nf)]
    p += nf * 12
    lods = [struct.unpack_from("<I", data, p + i * 4)[0] for i in range(nlod)] if nlod else []
    if len(lods) >= 2:
        faces = faces[lods[0]:lods[1]]
    return ver, verts, faces


def mesh_chunks(data):
    """Version 6/7 meshes: 8-byte name, u32 version, u32 size, payload. Returns {name: (version, payload)}."""
    p = data.index(b"\n") + 1
    out = {}
    while p + 16 <= len(data):
        name = data[p:p + 8].rstrip(b"\x00").decode("ascii", "replace")
        ver, size = struct.unpack_from("<II", data, p + 8)
        out[name] = (ver, data[p + 16:p + 16 + size])
        p += 16 + size
    return out


def write_draco_gltf(path, draco):
    """Minimal glTF 2.0 with KHR_draco_mesh_compression so Blender's own Draco decoder imports it (attribute ids 0,1,2 guessed)."""
    gl = {
        "asset": {"version": "2.0"},
        "extensionsUsed": ["KHR_draco_mesh_compression"], "extensionsRequired": ["KHR_draco_mesh_compression"],
        "buffers": [{"byteLength": len(draco), "uri": os.path.basename(path) + ".bin"}],
        "bufferViews": [{"buffer": 0, "byteOffset": 0, "byteLength": len(draco)}],
        "accessors": [
            {"componentType": 5126, "count": 0, "type": "VEC3", "min": [-1e4] * 3, "max": [1e4] * 3},
            {"componentType": 5126, "count": 0, "type": "VEC3"},
            {"componentType": 5126, "count": 0, "type": "VEC2"},
            {"componentType": 5125, "count": 0, "type": "SCALAR"},
        ],
        "meshes": [{"primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3, "mode": 4,
                                    "extensions": {"KHR_draco_mesh_compression": {
                                        "bufferView": 0, "attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}}}}]}],
        "nodes": [{"mesh": 0}], "scenes": [{"nodes": [0]}], "scene": 0,
    }
    with open(path + ".bin", "wb") as f:
        f.write(draco)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(gl, f)


def write_obj(path, verts, faces):
    with open(path, "w", encoding="ascii") as f:
        for v in verts:
            f.write("v %.5f %.5f %.5f\n" % v[:3])
        for v in verts:
            f.write("vt %.5f %.5f\n" % (v[6], 1.0 - v[7]))
        for v in verts:
            f.write("vn %.5f %.5f %.5f\n" % v[3:6])
        for a, b, c in faces:
            f.write("f %d/%d/%d %d/%d/%d %d/%d/%d\n" % (a + 1, a + 1, a + 1, b + 1, b + 1, b + 1, c + 1, c + 1, c + 1))


def main(argv):
    out = "build/style-rework/orig"
    ids = []
    i = 0
    while i < len(argv):
        if argv[i] == "--out":
            out = argv[i + 1]
            i += 2
            continue
        ids.append(argv[i])
        i += 1
    key = get_key()
    if not key:
        print("ERROR: ROBLOX_OPEN_CLOUD_KEY is not set", file=sys.stderr)
        return 1
    for aid in ids:
        d = os.path.join(out, aid)
        os.makedirs(d, exist_ok=True)
        try:
            raw = download(aid, key)
        except (RuntimeError, OSError, ValueError) as exc:
            print("ERROR %s: %s" % (aid, scrub(exc, key)), file=sys.stderr)
            continue
        with open(os.path.join(d, "model.rbxm"), "wb") as f:
            f.write(raw)
        found = []
        for payload in chunks(raw):
            for m in ID_RE.findall(payload):
                if m.decode() not in found and m.decode() != aid:
                    found.append(m.decode())
        info = {"asset": aid, "bytes": len(raw), "ids": found, "meshes": [], "textures": []}
        for sub in found:
            try:
                data = download(sub, key)
            except (RuntimeError, OSError, ValueError) as exc:
                print("  sub %s: %s" % (sub, scrub(exc, key)))
                continue
            if data.startswith(b"version "):
                n = len(info["meshes"])
                with open(os.path.join(d, "mesh_%d.bin" % n), "wb") as f:
                    f.write(data)
                if data[8:9] in (b"6", b"7"):
                    ch = mesh_chunks(data)
                    entry = {"id": sub, "version": data[8:12].decode(), "chunks": {k: [v[0], len(v[1])] for k, v in ch.items()}}
                    cv, core = ch["COREMESH"]
                    if cv == 2:
                        blob = core[4:4 + struct.unpack_from("<I", core, 0)[0]]
                        write_draco_gltf(os.path.join(d, "mesh_%d.gltf" % n), blob)
                    if "LODS" in ch:
                        lv, lod = ch["LODS"]
                        entry["lods_raw"] = lod.hex()
                    info["meshes"].append(entry)
                    continue
                ver, verts, faces = parse_mesh(data)
                write_obj(os.path.join(d, "mesh_%d.obj" % n), verts, faces)
                xs = [v[0] for v in verts]
                ys = [v[1] for v in verts]
                zs = [v[2] for v in verts]
                info["meshes"].append({"id": sub, "version": ver, "verts": len(verts), "tris": len(faces),
                                       "size": [max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)]})
            elif data[:8] == b"\x89PNG\r\n\x1a\n":
                n = len(info["textures"])
                with open(os.path.join(d, "texture_%d.png" % n), "wb") as f:
                    f.write(data)
                info["textures"].append({"id": sub, "bytes": len(data)})
            else:
                info.setdefault("other", []).append({"id": sub, "head": data[:16].hex()})
        with open(os.path.join(d, "info.json"), "w", encoding="utf-8") as f:
            json.dump(info, f, indent=1)
        print(json.dumps(info))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
