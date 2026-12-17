#!/usr/bin/env python3
"""Biome palette textures for the vegetation kit, end to end (owner 2026-12-14/16: palette per biome, more variance, greens only, natural
browns; "OK, all biomes"). One resumable tool; every step skips what is already done.

    python tools/veg_palette_upload.py plan                 # the mesh x biome pairs and variant counts
    python tools/veg_palette_upload.py fetch                # download each kit mesh's own texture (Asset Delivery, key from env)
    python tools/veg_palette_upload.py bake                 # tools/veg_palette_bake.py per pair -> build/veg-hq/palette/<biome>/
    python tools/veg_palette_upload.py upload [--limit 40]  # PNG -> Decal (Open Cloud), state in build/veg-hq/palette/uploads.json
    python tools/veg_palette_upload.py resolve-luau         # writes the Studio snippet that turns the Decal ids into image ids
    python tools/veg_palette_upload.py images FILE          # reads the snippet's output (png=rbxassetid://id lines) into the state
    python tools/veg_palette_upload.py write                # src/shared/VegPaletteTextures.luau from the state

Pairs: only leafy kit meshes (rocks, bones, ice, crystals, snow mounds, stumps and red / fire plants keep their own texture). Trees get
TREE_VARIANTS copies with leaves AND bark recoloured; small plants SMALL_VARIANTS copies, leaves only (warm pixels there are flowers).
Textures are 512 px (phones: a biome loads at most ~110 textures, streamed by the engine as plants come into view).
"""
import argparse
import json
import re
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
sys.path.insert(0, str(ROOT / "tools" / "blender"))

WORK = ROOT / "build" / "veg-hq" / "palette"
ORIG = WORK / "orig"
STATE = WORK / "uploads.json"
OUT_LUAU = ROOT / "src" / "shared" / "VegPaletteTextures.luau"
TREE_VARIANTS, SMALL_VARIANTS = 6, 4

TREES = {
    "meadow": ["veg2_tree_flower", "veg2_tree_fruit", "veg2_tree_oak", "veg2_tree_twisty", "veg2_pine_fir", "veg2_pine_cypress",
               "veg2_pine_bonsai", "veg2_palm_coconut", "veg2_palm_flower"],
    "jungle": ["veg2_jungle_canopy", "veg2_tree_twisty", "veg2_palm_flower"],
    "desert": ["veg2_desert_acacia"],
    "tundra": ["veg2_tundra_pine", "veg2_tundra_frost_tree"],
    "volcano": ["veg2_volcano_charred_tree"],
}
SMALL = {
    "meadow": ["veg2_bush_red", "veg2_bush_blue", "veg2_bush_grape", "veg2_fern_a", "veg2_fern_b", "veg2_flowers_daisy",
               "veg2_flowers_hibiscus", "veg2_grass_a", "veg2_grass_b"],
    "jungle": ["veg2_jungle_elephant_ear", "veg2_jungle_monstera", "veg2_fern_a", "veg2_fern_b", "veg2_jungle_hibiscus",
               "veg2_flowers_hibiscus"],
    "desert": ["veg2_desert_saguaro", "veg2_desert_barrel", "veg2_desert_fruit_cactus", "veg2_desert_cactus_cluster",
               "veg2_desert_flowers"],
    "tundra": ["veg2_tundra_berry_bush", "veg2_tundra_grass", "veg2_tundra_snowdrops"],
    "volcano": ["veg2_volcano_ash_grass"],
}


def asset_ids():
    src = (ROOT / "src/shared/VegetationV2.luau").read_text(encoding="utf-8")
    return dict(re.findall(r'^\s+(veg2_\w+) = \{assetId = "(\d+)"', src, re.M))


def pairs():
    """[(biome, key, assetId, variants, bark)] in a fixed order."""
    ids = asset_ids()
    out = []
    for table, n, bark in ((TREES, TREE_VARIANTS, True), (SMALL, SMALL_VARIANTS, False)):
        for biome, keys in table.items():
            for key in keys:
                if key not in ids:
                    sys.exit("unknown kit key %s (not in VegetationV2.Assets)" % key)
                out.append((biome, key, ids[key], n, bark))
    return out


def variant_png(biome, aid, n):
    return WORK / biome / ("%s_%s_%d.png" % (aid, biome, n))


def load_state():
    return json.loads(STATE.read_text(encoding="utf-8")) if STATE.is_file() else {}


def save_state(state):
    STATE.parent.mkdir(parents=True, exist_ok=True)
    STATE.write_text(json.dumps(state, indent=1, sort_keys=True) + "\n", encoding="utf-8")


def cmd_plan(_a):
    ps = pairs()
    for biome, key, aid, n, bark in ps:
        print("%-8s %-28s %s  %d variants%s" % (biome, key, aid, n, " + bark" if bark else ""))
    print("%d pairs, %d textures" % (len(ps), sum(p[3] for p in ps)))


def cmd_fetch(_a):
    import fetch_roblox_mesh
    need = sorted({aid for _b, _k, aid, _n, _bk in pairs() if not (ORIG / aid / "texture_0.png").is_file()})
    print("fetching %d meshes" % len(need))
    for aid in need:
        fetch_roblox_mesh.main(["--out", str(ORIG), aid])


def cmd_bake(_a):
    import veg_palette_bake
    for biome, key, aid, n, bark in pairs():
        src = ORIG / aid / "texture_0.png"
        if not src.is_file():
            print("SKIP %s %s: no texture (run fetch)" % (biome, key))
            continue
        argv = ["--biome", biome, "--variants", str(n)] + (["--bark"] if bark else []) + [str(src), str(WORK / biome)]
        veg_palette_bake.main(argv)


def cmd_upload(a):
    import roblox_asset_upload as up
    key = up.get_key()
    if not key:
        sys.exit("ROBLOX_OPEN_CLOUD_KEY is not set")
    creator = up.load_creator()
    state = load_state()
    done = 0
    for biome, kit, aid, n, _bark in pairs():
        for i in range(1, n + 1):
            png = variant_png(biome, aid, i)
            name = png.name
            if name in state or not png.is_file():
                continue
            if done >= a.limit:
                print("limit %d reached; run again for the rest" % a.limit)
                return
            entry = up.upload_one(str(png), "veg palette %s %s %d" % (biome, kit, i), "Be Dino! vegetation palette texture "
                                  "(tools/veg_palette_upload.py)", creator, key, log=lambda *_: None)
            state[name] = {"decal": entry["assetId"], "moderation": entry["moderation"]}
            save_state(state)
            done += 1
            print("%s -> decal %s" % (name, entry["assetId"]))
            time.sleep(up.PAUSE_BETWEEN_FILES)
    print("uploaded %d this run; %d in state" % (done, len(state)))


def cmd_resolve_luau(_a):
    state = load_state()
    lines = ["-- generated by tools/veg_palette_upload.py resolve-luau: Decal ids -> image ids (run in Studio, execute_luau)",
             "local IDS = {"]
    for name, e in sorted(state.items()):
        if "image" not in e:
            lines.append('    ["%s"] = %s,' % (name, e["decal"]))
    lines += ["}", 'local InsertService = game:GetService("InsertService")', "local out = {}",
              "for name, id in IDS do",
              "    local ok, model = pcall(function() return InsertService:LoadAsset(id) end)",
              "    if ok then",
              '        local decal = model:FindFirstChildWhichIsA("Decal", true)',
              '        if decal then table.insert(out, name .. "=" .. decal.Texture) end',
              "        model:Destroy()",
              "    end",
              "end",
              'return table.concat(out, "\\n")']
    path = WORK / "resolve.luau"
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("wrote %s (%d ids)" % (path, len(lines) - 14))


def cmd_images(a):
    state = load_state()
    n = 0
    for line in Path(a.file).read_text(encoding="utf-8").splitlines():
        m = re.fullmatch(r"\s*(\S+\.png)=\S*?(\d{6,})\s*", line)
        if m and m.group(1) in state:
            state[m.group(1)]["image"] = m.group(2)
            n += 1
    save_state(state)
    print("image ids read: %d; missing: %d" % (n, sum(1 for e in state.values() if "image" not in e)))


def cmd_write(_a):
    state = load_state()
    table = {}
    missing = 0
    for biome, key, aid, n, _bark in pairs():
        ids = []
        for i in range(1, n + 1):
            e = state.get(variant_png(biome, aid, i).name)
            if e and e.get("image"):
                ids.append(e["image"])
            else:
                missing += 1
        if ids:
            table.setdefault(key, {})[biome] = ids
    out = ["--!strict",
           "-- GENERATED by tools/veg_palette_upload.py write (do not edit): biome palette texture variants per vegetation kit mesh.",
           "-- [kit key][biome] = image ids of recoloured copies of the mesh's own texture, palette order (VegPalette.Biomes). Read by",
           "-- VegPalette.textureFor; the client sets MeshPart.TextureID per plant (BiomeKits, Config.VegPaletteEnabled).",
           "return table.freeze({"]
    for key in sorted(table):
        parts = ", ".join('%s = {%s}' % (b, ", ".join('"%s"' % i for i in table[key][b])) for b in sorted(table[key]))
        out.append("    %s = {%s}," % (key, parts))
    out.append("})")
    OUT_LUAU.write_text("\n".join(out) + "\n", encoding="utf-8")
    print("wrote %s: %d keys; %d variants still missing an image id" % (OUT_LUAU.relative_to(ROOT), len(table), missing))


def main(argv=None):
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("plan")
    sub.add_parser("fetch")
    sub.add_parser("bake")
    u = sub.add_parser("upload")
    u.add_argument("--limit", type=int, default=40)
    sub.add_parser("resolve-luau")
    i = sub.add_parser("images")
    i.add_argument("file")
    sub.add_parser("write")
    a = ap.parse_args(argv)
    {"plan": cmd_plan, "fetch": cmd_fetch, "bake": cmd_bake, "upload": cmd_upload, "resolve-luau": cmd_resolve_luau,
     "images": cmd_images, "write": cmd_write}[a.cmd](a)
    return 0


if __name__ == "__main__":
    sys.exit(main())
