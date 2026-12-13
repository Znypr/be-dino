"""Context shot packs (QA, docs/160 s6, owner 2026-12-13).

Pictures of the REAL current build as a player sees it: the Compy in front of the camera in every zone, at home, in a
catch run, with each menu open over the world, Run Complete and the event mutations. The owner reviews assets in
context from the contact sheets.

The Studio MCP cannot be driven from Python, so a pack is shot by an agent in a hidden Studio (docs/160 s6):
  1. python tools/context_shots.py plan                  -> the shot list (JSON): id, area, how to set it up
  2. paste tools/studio/context_shots_server.luau (Server) and tools/studio/context_shots_client.luau (Client)
     into execute_luau once per play session, then per shot: _G.ctx.place / shared.ctx.cam / menus, screen_capture
  3. python tools/context_shots.py save <capture.jpg> <out_dir> <shot_id> <size> [--note "weather: blizzard"]
     -> <out_dir>/<size>/<shot_id>.png with a label strip (shot, size, note)
  4. python tools/context_shots.py sheet <out_dir>       -> <out_dir>/sheet-<area>-<size>.png, one per area and size
Output goes to build/context-shots/<date>/ (ignored, never committed). --selftest checks the plan and the sheet maker.
"""
from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path

CENTER_X, CENTER_Z = 0.0, 30.0  # WorldV3.CenterX / CenterZ (the spawn plaza)
# The whole island wears one biome at a time (BiomeRotation.Order, workspace CurrentBiome). In Studio the server reads the
# test offset workspace.BiomeTestOffset, so _G.ctx.biome(id) jumps to the calm middle of that biome (never live).
BIOMES = ["meadow", "jungle", "desert", "tundra", "volcano"]
# Two fixed spots per biome (WorldV3 sectors: angle in degrees around the plaza, radius in studs); the dino faces outward.
SPOTS = [("open", -15, 95), ("lagoon", 205, 225)]
MUTATIONS = ["dewdrop", "charged", "frost", "seismic", "ember", "aurora", "bloodmoon"]  # MutationLook.Order
WILD_MUTATIONS = ["ember", "frost", "aurora"]
# Menus are shot IN A RUN (over the island): at home "Teleport to shops" is off, so a rail button only starts the moss
# trail ("Follow the glow") instead of opening. Click positions are GUI coordinates (screen y minus the 58 px top bar).
MENUS = [
    ("menu-shop-potions", "click the potion tile (right rail): Shop, Potions tab"),
    ("menu-shop", "Shop open: click the Featured tab (Crystal Shop)"),
    ("menu-shop-auras", "Shop open: click the Auras tab"),
    ("menu-shop-trails", "Shop open: click the Trails tab"),
    ("menu-shop-eggs", "Shop open: click the Eggs tab"),
    ("menu-index", "close menus, press C (Dino Index)"),
    ("menu-eggs", "close menus, press B (eggs)"),
    ("menu-settings", "click the gear tile (right rail)"),
]
SIZES = {"desktop1280": (1280, 720), "phone667": (667, 375)}


def polar(angle: float, r: float) -> tuple[float, float]:
    a = math.radians(angle)
    return CENTER_X + math.cos(a) * r, CENTER_Z + math.sin(a) * r


def outward_yaw(angle: float) -> float:
    """CFrame.Angles(0, yaw, 0) faces (-sin yaw, -cos yaw); facing outward along `angle` means yaw = atan2(-dx, -dz)."""
    a = math.radians(angle)
    return round(math.degrees(math.atan2(-math.cos(a), -math.sin(a))), 1)


def plan() -> list[dict]:
    shots: list[dict] = []
    for biome in BIOMES:
        for spot, angle, r in SPOTS:
            x, z = polar(angle, r)
            shots.append({"id": f"biome-{biome}-{spot}", "area": "biomes", "run": True, "biome": biome,
                          "place": [round(x, 1), round(z, 1), outward_yaw(angle)], "cam": [14, 6, 0]})
    shots.append({"id": "run-wilds", "area": "run", "run": True, "setup": "stand 20 studs from the nearest wild dino, facing it"})
    shots.append({"id": "run-complete", "area": "run", "run": True, "setup": "RequestEndRun, shoot the Run Complete card"})
    shots.append({"id": "hub-spawn", "area": "hub", "run": False, "setup": "after Back home: the cave hub as it opens"})
    shots.append({"id": "hub-cave", "area": "hub", "run": False, "setup": "close the Sanctuary card with its X: the cave and the hub HUD"})
    shots.append({"id": "hub-pens", "area": "hub", "run": False, "setup": "camera on the player's pen (BeDinoPens.HomePlot1 board)"})
    shots.append({"id": "hub-boards", "area": "hub", "run": False, "setup": "camera on the three cave leaderboards"})
    for sid, how in MENUS:
        shots.append({"id": sid, "area": "menus", "run": False, "setup": how + "; never the Escape key (docs/160 s6)"})
    x, z = polar(-15, 90)
    for m in MUTATIONS:
        shots.append({"id": f"mut-compy-{m}", "area": "mutations", "run": True, "mutation": m, "biome": "meadow",
                      "place": [round(x, 1), round(z, 1), outward_yaw(-15)], "portrait": [10, 3, 35],
                      "setup": "_G.ctx.mutation(m, 30), shared.ctx.portrait(10, 3, 35); only the ring shows until BD-1510"})
    for m in WILD_MUTATIONS:
        shots.append({"id": f"mut-wild-{m}", "area": "mutations", "run": True, "wildMutation": m,
                      "setup": "a naturally spawned mutated wild (_G.ctx.nearestWild(true)); forcing needs BD-1510"})
    return shots


def _font(size: int):
    from PIL import ImageFont
    for name in ("arialbd.ttf", "arial.ttf", "DejaVuSans-Bold.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def save(src: Path, out_dir: Path, shot_id: str, size: str, note: str = "") -> Path:
    from PIL import Image, ImageDraw
    img = Image.open(src).convert("RGB")
    strip_h = 28
    canvas = Image.new("RGB", (img.width, img.height + strip_h), (24, 24, 28))
    canvas.paste(img, (0, 0))
    draw = ImageDraw.Draw(canvas)
    label = f"{shot_id}  |  {size} ({img.width}x{img.height})" + (f"  |  {note}" if note else "")
    draw.text((8, img.height + 6), label, fill=(240, 240, 240), font=_font(15))
    dst = out_dir / size / f"{shot_id}.png"
    dst.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(dst)
    return dst


def sheet(out_dir: Path, cols: int = 3, thumb_w: int = 560) -> list[Path]:
    from PIL import Image, ImageDraw
    shots = plan()
    areas = {s["id"]: s["area"] for s in shots}
    order = {s["id"]: i for i, s in enumerate(shots)}  # plan order: meadow..volcano, hub, menus as listed
    made = []
    for size_dir in sorted(p for p in out_dir.iterdir() if p.is_dir()):
        groups: dict[str, list[Path]] = {}
        for png in sorted(size_dir.glob("*.png"), key=lambda p: (order.get(p.stem, len(order)), p.stem)):
            groups.setdefault(areas.get(png.stem, "other"), []).append(png)
        for area, files in groups.items():
            thumbs = []
            for f in files:
                im = Image.open(f).convert("RGB")
                h = round(im.height * thumb_w / im.width)
                thumbs.append(im.resize((thumb_w, h)))
            th = max(t.height for t in thumbs)
            rows = math.ceil(len(thumbs) / cols)
            title_h, pad = 40, 8
            board = Image.new("RGB", (cols * (thumb_w + pad) + pad, title_h + rows * (th + pad) + pad), (14, 14, 18))
            draw = ImageDraw.Draw(board)
            draw.text((pad, 10), f"Be Dino! context shots - {area} - {size_dir.name} ({len(files)})", fill=(255, 230, 120), font=_font(20))
            for i, t in enumerate(thumbs):
                board.paste(t, (pad + (i % cols) * (thumb_w + pad), title_h + (i // cols) * (th + pad)))
            dst = out_dir / f"sheet-{area}-{size_dir.name}.png"
            board.save(dst)
            made.append(dst)
    return made


def selftest() -> int:
    import tempfile
    from PIL import Image
    shots = plan()
    ids = [s["id"] for s in shots]
    problems = []
    if len(ids) != len(set(ids)):
        problems.append("duplicate shot ids")
    for biome in BIOMES:
        for spot, _, _ in SPOTS:
            if f"biome-{biome}-{spot}" not in ids:
                problems.append(f"missing biome-{biome}-{spot}")
    if sum(1 for s in shots if s["area"] == "mutations") != len(MUTATIONS) + len(WILD_MUTATIONS):
        problems.append("mutation shots missing")
    # facing check: outward yaw for 0 deg (+X) must look along +X
    yaw = math.radians(outward_yaw(0))
    if abs(-math.sin(yaw) - 1) > 1e-6 or abs(-math.cos(yaw)) > 1e-6:
        problems.append("outward_yaw does not face outward")
    with tempfile.TemporaryDirectory() as tmp:
        t = Path(tmp)
        src = t / "cap.png"
        Image.new("RGB", (64, 36), (90, 160, 90)).save(src)
        save(src, t / "pack", "biome-meadow-open", "desktop1280", "selftest")
        save(src, t / "pack", "menu-index", "phone667")
        made = sheet(t / "pack")
        if len(made) != 2:
            problems.append(f"expected 2 sheets, got {len(made)}")
    for p in problems:
        print("FAIL:", p)
    print(f"context_shots selftest: {len(shots)} shots planned, {len(problems)} problem(s)")
    return 1 if problems else 0


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd")
    sub.add_parser("plan")
    sp = sub.add_parser("save")
    sp.add_argument("src")
    sp.add_argument("out_dir")
    sp.add_argument("shot_id")
    sp.add_argument("size", choices=sorted(SIZES))
    sp.add_argument("--note", default="")
    sh = sub.add_parser("sheet")
    sh.add_argument("out_dir")
    ap.add_argument("--selftest", action="store_true")
    args = ap.parse_args(argv)
    if args.selftest:
        return selftest()
    if args.cmd == "plan":
        print(json.dumps(plan(), indent=1))
        return 0
    if args.cmd == "save":
        ids = {s["id"] for s in plan()}
        if args.shot_id not in ids:
            print(f"unknown shot id {args.shot_id}; see `plan`", file=sys.stderr)
            return 1
        print(save(Path(args.src), Path(args.out_dir), args.shot_id, args.size, args.note))
        return 0
    if args.cmd == "sheet":
        for p in sheet(Path(args.out_dir)):
            print(p)
        return 0
    ap.print_help()
    return 1


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    raise SystemExit(main(sys.argv[1:]))
