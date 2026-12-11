#!/usr/bin/env python3
"""BD-1371 organic map guard (owner 2026-12-03: "thinner paths, and center zone, more organic map").

Runs the REAL World V3 shape (src/shared/WorldV3.luau) and the REAL placement grammar of the playtest island in the pinned Luau runtime and checks,
offline:
  * thin trails: the half width of every trail (away from its plaza mouth and end clearing) and of the ring road stays inside
    WorldV3.PathHalfWidthRange (3.5-5 studs), the mean is at most 5 (was 7);
  * curving, but smooth: every trail swings 10-25 studs sideways somewhere, its offset is 0 at the plaza edge and at its end (it leaves the plaza and
    reaches its landmark straight), the heading never turns more than MAX_TURN degrees per 4-stud step (no kinks, no zig-zag: at most 2 bends of
    the sign of the curvature per 100 studs) and the tightest bend has a radius of at least MIN_RADIUS studs;
  * the ring road is not a perfect circle (radius range at least 16 studs) and stays within 22 studs of RingRadius, with the same smoothness rule;
  * connected: a flood fill over the path cells (WorldV3.path > .5, 2-stud grid) from the plaza reaches every trail end and the ring road, and
    every zone landmark has a trail that points at it (end bearing within 8 degrees, end within its old reach + 8 studs);
  * the plaza is small (26-32), the centre zone reaches 60-75, 25 studs round the spawn stay clear of beds and the centrepiece;
  * the centre beds sit inside the centre zone, clear of every trail corridor, the plaza hub stalls (PlazaHubLayout), the spawn herd (IslandLife)
    and the centrepiece, and every gap between two trail mouths holds at least one bed (a planted ring broken by the trail entrances);
  * one centrepiece: a WorldGeneratedMeshes.Landmarks entry on site "centre" that reuses an id already published for another key (no new upload);
  * walkable for the biggest dino: the prop-free corridor (BiomePlacement.TrailCorridor) is wider than the dino collider at the largest scale;
  * food lanes: every food trail target (WorldFill.trailTargets) stands on a path;
  * the placement (tools/world_colliders.dump, playtest, vegetation v2): the centre zone holds only centre-bed pieces, at least MIN_CENTRE of them
    (trees, shrubs and ground cover), none on the plaza or a trail corridor.
Not Studio evidence. Usage: python tools/verify_organic_paths.py --runner luau.exe
"""
from pathlib import Path
import argparse
import math
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(Path(__file__).resolve().parent))
import world_colliders  # noqa: E402

MAX_TURN, MIN_RADIUS = 9.0, 25.0
MIN_CENTRE = {'tree': 8, 'shrub': 20, 'groundcover': 60}


def module(path):
    return '(function()\n' + (ROOT / path).read_text(encoding='utf-8') + '\nend)()'


LUAU = r'''
local V3 = @WORLDV3@
local BP = @BIOME@
local Hub = @HUB@
local Life = @LIFE@
local Gen = @GEN@
local Ladder = @LADDER@
local Fill = @FILL@
local fails = {}
local function check(ok, msg) if not ok then table.insert(fails, msg) end end
local MAX_TURN, MIN_RADIUS = @MAX_TURN@, @MIN_RADIUS@
local lo, hi = V3.PathHalfWidthRange[1], V3.PathHalfWidthRange[2]
check(lo >= 3 and hi <= 5 and V3.PathHalfWidth <= 5, "thinner paths: half width range " .. lo .. "-" .. hi .. ", mean " .. V3.PathHalfWidth)
-- headings along a polyline: max turn per step, tightest radius, sign changes of the curvature per 100 studs
local function smooth(points, label, step)
    local maxTurn, minRadius, flips, last, length = 0, math.huge, 0, 0, 0
    for i = 2, #points - 1 do
        local a, b, c = points[i - 1], points[i], points[i + 1]
        local h1 = math.atan2(b[2] - a[2], b[1] - a[1])
        local h2 = math.atan2(c[2] - b[2], c[1] - b[1])
        local turn = (h2 - h1 + 3 * math.pi) % (2 * math.pi) - math.pi
        local seg = math.sqrt((c[1] - b[1]) ^ 2 + (c[2] - b[2]) ^ 2)
        length += seg
        maxTurn = math.max(maxTurn, math.abs(math.deg(turn)))
        if math.abs(turn) > 1e-4 then minRadius = math.min(minRadius, seg / math.abs(turn)) end
        local s = if turn > .002 then 1 elseif turn < -.002 then -1 else 0
        if s ~= 0 then
            if last ~= 0 and s ~= last then flips += 1 end
            last = s
        end
    end
    check(maxTurn <= MAX_TURN, label .. ": no kink (max turn " .. string.format("%.1f", maxTurn) .. " deg per " .. step .. " studs)")
    check(minRadius >= MIN_RADIUS, label .. ": tightest bend radius " .. string.format("%.1f", minRadius) .. " >= " .. MIN_RADIUS)
    check(flips <= 2 * length / 100 + 1, label .. ": bends, not a zig-zag (" .. flips .. " curvature flips over " .. math.floor(length) .. " studs)")
    return maxTurn, minRadius
end
-- 1. trails
for _, spoke in V3.Spokes do
    local label = "trail " .. spoke.angle
    local pts, swing, wmin, wmax = {}, 0, math.huge, -math.huge
    for along = V3.PlazaRadius, spoke.to, 4 do
        local x, z = V3.trailPoint(spoke, along, 0)
        table.insert(pts, {x, z})
        swing = math.max(swing, math.abs(V3.trailOffset(spoke, along)))
        if along >= V3.PlazaRadius + 14 and along <= spoke.to - 30 then
            local w = V3.trailHalfWidth(spoke, along)
            wmin, wmax = math.min(wmin, w), math.max(wmax, w)
        end
    end
    check(wmin >= lo - 1e-6 and wmax <= hi + 1e-6, label .. ": half width " .. string.format("%.2f-%.2f", wmin, wmax) .. " inside " .. lo .. "-" .. hi)
    check(swing >= 10 and swing <= 25, label .. ": swings " .. string.format("%.1f", swing) .. " studs sideways (10-25)")
    check(math.abs(V3.trailOffset(spoke, V3.PlazaRadius)) < 1e-6 and math.abs(V3.trailOffset(spoke, spoke.to)) < 1e-6, label .. ": straight out of the plaza and into its end")
    local turn, radius = smooth(pts, label, 4)
    print(string.format("%-10s swing %5.1f  width %.2f-%.2f  max turn %4.1f deg/4 studs  min radius %5.1f", label, swing, wmin, wmax, turn, radius))
end
-- 2. ring road
local rmin, rmax, ring, rw = math.huge, -math.huge, {}, {math.huge, -math.huge}
for i = 0, 360, 1 do
    local r = V3.ringRadius(i)
    rmin, rmax = math.min(rmin, r), math.max(rmax, r)
    table.insert(ring, {V3.polar(i, r)})
    local w = V3.ringHalfWidth(i)
    rw[1], rw[2] = math.min(rw[1], w), math.max(rw[2], w)
end
check(rmax - rmin >= 16, "ring road is not a perfect circle (radius range " .. string.format("%.1f", rmax - rmin) .. " >= 16)")
check(rmin >= V3.RingRadius - 22 and rmax <= V3.RingRadius + 22, "ring road within 22 studs of RingRadius")
check(rw[1] >= lo - 1e-6 and rw[2] <= hi + 1e-6, "ring road half width inside the range")
local rt, rr = smooth(ring, "ring road", "~3.6")
print(string.format("ring road radius %.1f-%.1f  width %.2f-%.2f  max turn %.1f  min radius %.1f", rmin, rmax, rw[1], rw[2], rt, rr))
-- 3. connectivity: flood fill over path cells from the plaza
local CELL, HALF = 2, 360
local n = math.floor(2 * HALF / CELL)
local open, seen = {}, {}
local function idx(ix, iz) return iz * n + ix end
for iz = 0, n - 1 do
    for ix = 0, n - 1 do
        local x, z = -HALF + (ix + .5) * CELL, -HALF + (iz + .5) * CELL + V3.CenterZ
        if V3.inPlaza(x, z) or V3.path(x, z) > .5 then open[idx(ix, iz)] = true end
    end
end
local function cellOf(x, z) return math.floor((x + HALF) / CELL), math.floor((z - V3.CenterZ + HALF) / CELL) end
local sx, sz = cellOf(V3.CenterX, V3.CenterZ)
local queue, head = {idx(sx, sz)}, 1
seen[idx(sx, sz)] = true
while head <= #queue do
    local k = queue[head]
    head += 1
    local ix, iz = k % n, k // n
    for _, d in {{1, 0}, {-1, 0}, {0, 1}, {0, -1}} do
        local jx, jz = ix + d[1], iz + d[2]
        if jx >= 0 and jx < n and jz >= 0 and jz < n then
            local j = idx(jx, jz)
            if open[j] and not seen[j] then seen[j] = true table.insert(queue, j) end
        end
    end
end
local function reached(x, z)
    local ix, iz = cellOf(x, z)
    for dx = -1, 1 do for dz = -1, 1 do if seen[idx(ix + dx, iz + dz)] then return true end end end
    return false
end
for _, spoke in V3.Spokes do
    local ex, ez = V3.trailPoint(spoke, spoke.to - 3, 0)
    check(reached(ex, ez), "trail " .. spoke.angle .. " end is connected to the plaza by path")
end
local ringHits = 0
for i = 0, 350, 10 do if reached(V3.polar(i, V3.ringRadius(i))) then ringHits += 1 end end
check(ringHits == 36, "the whole ring road is connected (" .. ringHits .. " / 36 samples)")
local OLD_REACH = {giant_tree = 32, waterfall = 63, lagoon_arch = 47, volcano = 135, fossil_statue = 30} -- landmark r - spoke end of the BD-1208 layout
for _, mark in V3.Landmarks do
    local lx, lz = V3.polar(mark.angle, mark.r)
    local best = math.huge
    for _, spoke in V3.Spokes do
        local ex, ez = V3.trailPoint(spoke, spoke.to, 0)
        local bearing = math.deg(math.atan2(ez - V3.CenterZ, ex - V3.CenterX))
        local da = math.abs((bearing - mark.angle + 540) % 360 - 180)
        if da <= 8 then best = math.min(best, math.sqrt((ex - lx) ^ 2 + (ez - lz) ^ 2)) end
    end
    check(best <= (OLD_REACH[mark.id] or 40) + 8, "landmark " .. mark.id .. " has a trail ending at it (" .. string.format("%.0f", best) .. " studs)")
end
print(string.format("flood fill: %d path cells reached from the plaza", #queue))
-- 4. plaza, centre zone, spawn clear
check(V3.PlazaRadius >= 26 and V3.PlazaRadius <= 32, "plaza radius " .. V3.PlazaRadius .. " in 26-32")
check(V3.CentreRadius >= 60 and V3.CentreRadius <= 75, "centre zone radius " .. V3.CentreRadius .. " in 60-75")
local cpx, cpz = V3.centrepiecePoint()
local cpr = V3.Centrepiece.radius
local function fromSpawn(x, z) return math.sqrt((x - V3.CenterX) ^ 2 + (z - V3.CenterZ) ^ 2) end
check(fromSpawn(cpx, cpz) - cpr >= 25, "centrepiece 25 studs clear of the spawn")
local function trailClear(x, z, r)
    local best = math.huge
    for _, spoke in V3.Spokes do
        local d, w = V3.trailDistance(spoke, x, z)
        if d < math.huge then best = math.min(best, d - w) end
    end
    return best - r
end
check(trailClear(cpx, cpz, cpr) >= 2, "centrepiece clear of the trails")
-- stall footprints (PlazaHubLayout): every prop and the sign as a disc of half its widest side
local stalls = {}
for _, st in Hub.Stalls do
    local list = {Hub.Sign}
    for _, p in st.props do table.insert(list, p) end
    for _, p in list do
        local x, z = Hub.place(st, p.at, V3.CenterX, V3.CenterZ)
        table.insert(stalls, {x, z, math.max(p.size[1], p.size[3]) * .5, st.station})
    end
    local px, pz = Hub.place(st, Hub.PromptAt, V3.CenterX, V3.CenterZ)
    table.insert(stalls, {px, pz, 3, st.station .. " prompt"})
end
for _, s in stalls do check(math.sqrt((s[1] - cpx) ^ 2 + (s[2] - cpz) ^ 2) >= s[3] + cpr + 2, "centrepiece clear of the stall " .. s[4]) end
local herd = Life.spawnSpots(V3)
local mouths = {}
for _, spoke in V3.Spokes do table.insert(mouths, spoke.angle % 360) end
table.sort(mouths)
local gapBeds = {}
for i, b in V3.CentreBeds do
    local x, z = V3.polar(b[1], b[2])
    local r = b[3]
    local label = "centre bed " .. i .. " (" .. b[1] .. ", " .. b[2] .. ")"
    check(fromSpawn(x, z) - r >= 25 and fromSpawn(x, z) - r >= V3.PlazaRadius + 2, label .. ": off the plaza, 25 studs clear of the spawn")
    check(fromSpawn(x, z) + r <= V3.CentreRadius + 4, label .. ": inside the centre zone")
    check(trailClear(x, z, r) >= BP.TrailCorridor - V3.PathHalfWidth - 3, label .. ": clear of the trail corridors")
    for _, s in stalls do check(math.sqrt((s[1] - x) ^ 2 + (s[2] - z) ^ 2) >= s[3] + r + 1, label .. ": clear of the stall " .. s[4]) end
    for _, h in herd do check(math.sqrt((h.x - x) ^ 2 + (h.z - z) ^ 2) >= r + 5, label .. ": clear of the spawn herd " .. h.species) end
    check(math.sqrt((cpx - x) ^ 2 + (cpz - z) ^ 2) >= r + cpr + 3, label .. ": clear of the centrepiece")
    local a = b[1] % 360
    for m = 1, #mouths do
        local from, to = mouths[m], mouths[m % #mouths + 1]
        local inside = if from < to then a > from and a < to else a > from or a < to
        if inside then gapBeds[m] = (gapBeds[m] or 0) + 1 end
    end
end
for m = 1, #mouths do check((gapBeds[m] or 0) >= 1, "a bed between the trail mouths " .. mouths[m] .. " and " .. mouths[m % #mouths + 1]) end
check(#V3.CentreBeds >= 10, "at least 10 centre beds")
-- 5. the centrepiece mesh: none since BD-1470 (owner 2026-12-11 removed the egg statue); if one comes back it must reuse a published id
local entry, known = nil, true
for key, e in Gen.Landmarks do if e.site == "centre" then entry = e check(key == V3.Centrepiece.key, "centrepiece key matches WorldV3.Centrepiece") end end
check((entry == nil) == (V3.Centrepiece.key == nil), "a centrepiece key only with a centrepiece landmark entry")
if entry then
    known = false
    check(Gen.validId(entry.assetId), "the centrepiece landmark entry has a published id")
    for _, group in {Gen.Assets, Gen.Food, Gen.Props} do
        for _, e in group or {} do if type(e) == "table" and e.assetId == entry.assetId then known = true end end
    end
end
check(known, "the centrepiece reuses an already published mesh (no new art)")
-- 6. the biggest dino fits the prop-free corridor
local D = Ladder.Dino
local widest = D.collider.width * D.maxScale * D.bigMultiplier
check(2 * BP.TrailCorridor >= widest + 4, "corridor " .. 2 * BP.TrailCorridor .. " studs wide fits the biggest dino collider " .. string.format("%.1f", widest))
-- 7. food lanes on the trails
local off = 0
local targets = Fill.trailTargets(V3)
for _, t in targets do if V3.path(t.x, t.z) <= .5 then off += 1 end end
check(off == 0 and #targets >= 60, "every food trail target is on a trail (" .. off .. " off of " .. #targets .. ")")
if #fails > 0 then for _, f in fails do print("FAIL: " .. f) end error("organic path checks failed") end
print("organic path rules ok")
'''


def run_luau(runner):
    src = LUAU
    for token, path in (('@WORLDV3@', 'src/shared/WorldV3.luau'), ('@BIOME@', 'src/shared/BiomePlacement.luau'), ('@HUB@', 'src/shared/PlazaHubLayout.luau'),
                        ('@LIFE@', 'src/shared/IslandLife.luau'), ('@GEN@', 'src/shared/WorldGeneratedMeshes.luau'), ('@LADDER@', 'src/shared/ScaleLadder.luau'),
                        ('@FILL@', 'src/shared/WorldFill.luau')):
        src = src.replace(token, module(path))
    src = src.replace('@MAX_TURN@', repr(MAX_TURN)).replace('@MIN_RADIUS@', repr(MIN_RADIUS))
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / 'organic_paths.luau'
        path.write_text(src, encoding='utf-8')
        res = subprocess.run([runner, str(path)], capture_output=True, text=True, encoding='utf-8')
    print(res.stdout.strip())
    if res.returncode:
        print(res.stderr[-2000:])
        return False
    return True


def check_placements(runner):
    props, _, _, _ = world_colliders.dump(runner, 'playtest', 'v3', toon=True, veg2=True)
    cx, cz, cr, _ = world_colliders.GEOMETRY['keepouts'][0]
    text = (ROOT / 'src' / 'shared' / 'WorldV3.luau').read_text(encoding='utf-8')
    plaza = float(text.split('WorldV3.PlazaRadius = ', 1)[1].split()[0])
    errors = []
    counts = {}
    for p in props:
        d = math.hypot(p['x'] - cx, p['z'] - cz)
        if p.get('centre'):
            counts[p['layer']] = counts.get(p['layer'], 0) + 1
            if d < plaza + 2:
                errors.append('centre piece %s on the plaza at (%.0f, %.0f)' % (p['id'], p['x'], p['z']))
            for w, x1, z1, x2, z2 in world_colliders.GEOMETRY['paths']:
                ex, ez = x2 - x1, z2 - z1
                ll = ex * ex + ez * ez
                t = 0.0 if ll <= 0 else max(0.0, min(1.0, ((p['x'] - x1) * ex + (p['z'] - z1) * ez) / ll))
                if math.hypot(p['x'] - x1 - ex * t, p['z'] - z1 - ez * t) < 1.5 + (6 if p['layer'] == 'tree' else 0):
                    errors.append('centre piece %s on a trail at (%.0f, %.0f)' % (p['id'], p['x'], p['z']))
                    break
        elif d < cr - 1e-6:
            errors.append('%s %s inside the centre zone at (%.0f, %.0f): only the centre beds plant it' % (p['layer'], p['id'], p['x'], p['z']))
    print('centre zone pieces: %s' % ', '.join('%s %d' % kv for kv in sorted(counts.items())))
    for layer, need in MIN_CENTRE.items():
        if counts.get(layer, 0) < need:
            errors.append('centre zone planted: %d %s pieces (need %d)' % (counts.get(layer, 0), layer, need))
    for e in errors[:20]:
        print('FAIL:', e)
    return not errors


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--runner', required=True)
    a = ap.parse_args()
    ok = run_luau(a.runner)
    ok = check_placements(a.runner) and ok
    if not ok:
        raise SystemExit('organic paths FAIL')
    print('organic paths ok')


if __name__ == '__main__':
    main()
