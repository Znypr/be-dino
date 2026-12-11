#!/usr/bin/env python3
"""BD-1424 gold look, fix C (docs/265 s9): bake recoloured gold textures for the low-poly dinos OFFLINE.

    python tools/gold_bake.py --species compy,raptor          # download (cached), recolour, write build/gold-bake/<species>/ + sheets
    python tools/gold_bake.py --species compy --no-download   # recolour the cached originals only
    python tools/gold_bake.py --selftest                      # ramp maths on a few known pixels, no network

Sources: tools/gold_bake_sources.json (species -> MeshPart name -> TextureID). Originals are downloaded through the Open Cloud Asset
Delivery API (key from ROBLOX_OPEN_CLOUD_KEY only, never printed; tools/roblox_asset_upload.get_key) into build/gold-bake/src/.
Output (build/, ignored): build/gold-bake/gold/<species>/<part>.png and build/gold-bake/sheets/<species>.png (originals on top,
gold below). Uploading and binding are separate steps (tools/roblox_asset_upload.py, then tools/decal_image_ids.py).

Fix C, the ramp the lead approved in Studio (2026-12-10): every pixel is recoloured by its lightness onto the gold ramp
shadow 150,95,10 -> mid 246,190,24 -> light 255,236,140; neutral near-black pixels (max channel < 60 and low saturation: eyes,
claws, outlines) are kept, a dark COLOURED stripe goes gold too;
low-saturation pixels (a pale belly) have their lightness capped at 0.8 so they read pale gold, not white. Alpha is kept.
"""
from __future__ import annotations

import argparse
import gzip
import io
import json
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

SOURCES = ROOT / "tools" / "gold_bake_sources.json"
OUT = ROOT / "build" / "gold-bake"
API = "https://apis.roblox.com/asset-delivery-api/v1/assetId/%s"

SHADOW = np.array([150, 95, 10], dtype=np.float32)
MID = np.array([246, 190, 24], dtype=np.float32)
LIGHT = np.array([255, 236, 140], dtype=np.float32)
DARK_KEEP = 60  # max channel below this AND saturation below DARK_SAT = kept as it is (eyes, claws, outlines)
DARK_SAT = 0.45
PALE_SAT = 0.18  # saturation below this counts as "pale"
PALE_CAP = 0.8  # lightness cap for pale pixels


def recolour(rgba: np.ndarray, soften: float = 0.0) -> np.ndarray:
    """rgba uint8 (H, W, 4) -> gold rgba uint8 (fix C). soften (0..1) first blends each pixel toward its own grey (less saturation)."""
    rgb = rgba[..., :3].astype(np.float32)
    if soften > 0:
        grey = rgb.mean(axis=-1, keepdims=True)
        rgb = rgb + (grey - rgb) * float(soften)
    mx = rgb.max(axis=-1)
    mn = rgb.min(axis=-1)
    light = (mx + mn) / 510.0
    sat = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1), 0)
    light = np.where(sat < PALE_SAT, np.minimum(light, PALE_CAP), light)
    t = light[..., None]
    low = SHADOW + (MID - SHADOW) * np.clip(t / 0.5, 0, 1)
    high = MID + (LIGHT - MID) * np.clip((t - 0.5) / 0.5, 0, 1)
    gold = np.where(t < 0.5, low, high)
    keep = ((mx < DARK_KEEP) & (sat < DARK_SAT))[..., None]  # neutral darks only: a dark green stripe still turns gold
    out = np.where(keep, rgb, gold)
    return np.concatenate([np.clip(out, 0, 255).astype(np.uint8), rgba[..., 3:4]], axis=-1)


def fetch(url: str, headers: dict) -> tuple[int, bytes]:
    req = urllib.request.Request(url, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            return resp.status, resp.read()
    except urllib.error.HTTPError as exc:
        return exc.code, exc.read()


def download(asset_id: str, key: str) -> bytes:
    from roblox_asset_upload import scrub
    status, body = fetch(API % asset_id, {"x-api-key": key, "Accept": "application/json"})
    if status != 200:
        raise RuntimeError("asset delivery HTTP %d: %s" % (status, scrub(body[:200].decode("utf-8", "replace"), key)))
    location = json.loads(body.decode("utf-8")).get("location") or ""
    if not location.startswith("https://"):
        raise RuntimeError("no download location for %s" % asset_id)
    status, data = fetch(location, {})
    if status != 200:
        raise RuntimeError("download HTTP %d for %s" % (status, asset_id))
    if data[:2] == b"\x1f\x8b":
        data = gzip.decompress(data)
    return data


def safe(name: str) -> str:
    name = name.replace("\\", "")  # the raptor's generated part names carry literal backslashes ([\"body\"_geom)
    return "".join(c if c.isalnum() else "_" for c in name).strip("_") or "part"


def sheet(species: str, pairs: list[tuple[str, Image.Image, Image.Image]]) -> Path:
    cell = 256
    img = Image.new("RGB", (cell * len(pairs), cell * 2), (40, 40, 40))
    for i, (_, src, gold) in enumerate(pairs):
        for row, im in enumerate((src, gold)):
            thumb = im.convert("RGBA").resize((cell, cell))
            bg = Image.new("RGBA", (cell, cell), (40, 40, 40, 255))
            bg.alpha_composite(thumb)
            img.paste(bg.convert("RGB"), (i * cell, row * cell))
    path = OUT / "sheets" / f"{species}.png"
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path)
    return path


def selftest() -> int:
    px = np.array([[[0, 0, 0, 255], [255, 255, 255, 255], [200, 60, 40, 255], [128, 128, 128, 0], [10, 55, 12, 255]]], dtype=np.uint8)
    out = recolour(px)
    assert out[0, 0, :3].tolist() == [0, 0, 0], "near-black is kept"
    white = out[0, 1, :3].astype(int)
    assert white[2] < 140 and white[0] >= 246, "a white pixel is capped to pale gold, not white: %s" % white
    red = out[0, 2, :3].astype(int)
    assert red[0] > red[1] > red[2], "a coloured pixel lands on the gold ramp: %s" % red
    assert out[0, 3, 3] == 0, "alpha is kept"
    stripe = out[0, 4, :3].astype(int)
    assert stripe[0] > stripe[1] > stripe[2], "a dark green stripe turns dark gold: %s" % stripe
    assert recolour(px, 0.0).tolist() == out.tolist(), "soften 0 leaves the slice-1 output unchanged"
    sat = np.array([[[200, 60, 40, 255]]], dtype=np.uint8)
    base = recolour(sat).astype(int)[0, 0]
    soft = recolour(sat, 0.05).astype(int)[0, 0]
    assert abs(soft - base).max() <= 12 and (soft != base).any(), "soften 0.05 nudges, never jumps: %s vs %s" % (soft, base)
    assert recolour(px, 0.05)[0, 3, 3] == 0, "alpha is kept with soften"
    print("gold_bake selftest ok")
    return 0


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--species", default="")
    ap.add_argument("--no-download", action="store_true")
    ap.add_argument("--selftest", action="store_true")
    ap.add_argument("--soften", type=float, default=0.0, help="blend this share (e.g. 0.05) of each pixel toward its own grey before recolouring")
    args = ap.parse_args(argv)
    if args.selftest:
        return selftest()
    sources = {k: v for k, v in json.loads(SOURCES.read_text(encoding="utf-8")).items() if not k.startswith("_")}
    wanted = [s for s in args.species.split(",") if s] or list(sources)
    key = ""
    if not args.no_download:
        from roblox_asset_upload import get_key
        key = get_key() or ""
        if not key:
            print("ERROR: ROBLOX_OPEN_CLOUD_KEY is not set", file=sys.stderr)
            return 1
    ok = True
    for species in wanted:
        parts = sources.get(species)
        if not parts:
            print("ERROR: unknown species %s" % species, file=sys.stderr)
            ok = False
            continue
        pairs = []
        for part, tex in parts.items():
            src_path = OUT / "src" / species / f"{safe(part)}.png"
            if not src_path.exists():
                if args.no_download:
                    print("ERROR: %s/%s not cached" % (species, part), file=sys.stderr)
                    ok = False
                    continue
                src_path.parent.mkdir(parents=True, exist_ok=True)
                try:
                    data = download(tex, key)
                    Image.open(io.BytesIO(data)).convert("RGBA").save(src_path)
                except (RuntimeError, OSError, ValueError) as exc:
                    print("ERROR %s/%s (%s): %s" % (species, part, tex, exc), file=sys.stderr)
                    ok = False
                    continue
                time.sleep(0.3)
            src = Image.open(src_path).convert("RGBA")
            gold = Image.fromarray(recolour(np.asarray(src), args.soften), "RGBA")
            gold_path = OUT / "gold" / species / f"{safe(part)}.png"
            gold_path.parent.mkdir(parents=True, exist_ok=True)
            gold.save(gold_path)
            flat = OUT / "upload" / f"gold_{species}_{safe(part)}.png"  # one flat folder, unique names for the uploader
            flat.parent.mkdir(parents=True, exist_ok=True)
            gold.save(flat)
            pairs.append((part, src, gold))
        if pairs:
            print("%s: %d parts -> %s" % (species, len(pairs), sheet(species, pairs).relative_to(ROOT)))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
