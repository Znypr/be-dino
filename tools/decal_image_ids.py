#!/usr/bin/env python3
"""BD-1355: turn Decal asset ids (what tools/roblox_asset_upload.py returns for a .png) into IMAGE ids without Studio.

    python tools/decal_image_ids.py 105734972364798 [more ids...]      # prints  <decalId> <imageId>  per line

Reads the Decal through the Open Cloud Asset Delivery API (GET apis.roblox.com/asset-delivery-api/v1/assetId/<id>, key from
ROBLOX_OPEN_CLOUD_KEY only, never printed), downloads the small Decal model it points to and reads the Texture id out of it.
If the key lacks the asset-delivery permission, it says so and exits 1: then use tools/studio/decal_to_image.luau in a test Studio.
Standard library only; the downloaded bytes are only searched with a regex, never run.
"""
import json
import re
import sys
import urllib.error
import urllib.request

sys.path.insert(0, __import__("os").path.dirname(__file__))
from roblox_asset_upload import get_key, scrub  # noqa: E402

API = "https://apis.roblox.com/asset-delivery-api/v1/assetId/%s"
TEXTURE = re.compile(rb"(?:rbxassetid://|asset/?\?id=)(\d{6,})")


def fetch(url, headers):
    req = urllib.request.Request(url, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            return resp.status, resp.read()
    except urllib.error.HTTPError as exc:
        return exc.code, exc.read()


def image_id(decal_id, key):
    status, body = fetch(API % decal_id, {"x-api-key": key, "Accept": "application/json"})
    if status != 200:
        raise RuntimeError("asset delivery HTTP %d: %s" % (status, scrub(body[:300].decode("utf-8", "replace"), key)))
    location = json.loads(body.decode("utf-8")).get("location") or ""
    if not location.startswith("https://"):
        raise RuntimeError("no download location for %s" % decal_id)
    status, data = fetch(location, {})
    if status != 200:
        raise RuntimeError("download HTTP %d for %s" % (status, decal_id))
    if data[:2] == b"\x1f\x8b":  # BD-1424: the CDN can send the Decal model gzip-compressed
        data = __import__("gzip").decompress(data)
    ids = [m.decode() for m in TEXTURE.findall(data) if m.decode() != str(decal_id)]
    if not ids:
        raise RuntimeError("no texture id inside the Decal %s (%d bytes)" % (decal_id, len(data)))
    return ids[0]


def main(argv):
    key = get_key()
    if not key:
        print("ERROR: ROBLOX_OPEN_CLOUD_KEY is not set", file=sys.stderr)
        return 1
    ok = True
    for raw in argv:
        if not raw.isdigit():
            print("ERROR: not an id: %s" % raw, file=sys.stderr)
            ok = False
            continue
        try:
            print(raw, image_id(raw, key))
        except (RuntimeError, ValueError, OSError) as exc:
            print("ERROR %s: %s" % (raw, scrub(exc, key)), file=sys.stderr)
            ok = False
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
