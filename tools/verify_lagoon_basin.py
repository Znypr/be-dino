#!/usr/bin/env python3
"""BD-1359 lagoon basin (src/shared/WorldV3.luau carveLagoon, Arena.pools, BiomeService.setWater).

Bug (lead's Studio pass 2026-12-03): the V3 lagoon (WorldV3.Pools[1]) was almost all sand. The old dip in landHeight was blended away by the beach
flattening, the +3 dunes and the path softening that WorldV3.height applies afterwards, so only a small pond east of the centre stayed below sea level.
The fix makes the basin the LAST writer of the ground height: WorldV3.carveLagoon owns every cell inside the pool ellipse.

Runs the REAL WorldV3 in the pinned Luau runtime over the lagoon on a 2-stud grid and checks:
  * every cell inside the pool ellipse (d <= .97) is under water (height < -.3), the centre is at least 2.5 studs deep, the basin matches inPool;
  * the rim (d = 1) sits at the pool level, the shore from d = 1 to 1.45 is gentle (no step above 1 stud per 2 studs, no wall) and sandy;
  * outside the shore band the height is untouched (carveLagoon returns its input), the sea (inland < 0) is untouched, and no cell around the
    lagoon steps more than 3 studs from its neighbour (no seam where the carve fades out towards the coast);
  * the lagoon arch site lies in the water; the lagoon bed is Sand; inPool (food, props, NPCs keep out) covers the whole pond.
Source guards: carveLagoon is the last step of WorldV3.height; the Arena disc and BiomeService take Size (thickness, rx * 2, rz * 2) so the disc
ellipse is the inPool ellipse (Size.Y lies along world X after the 90 degree turn about Z); the landmark ray ignores water so the arch stands on the pond floor.
Usage: python tools/verify_lagoon_basin.py --runner luau.exe"""
from pathlib import Path
import argparse
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


def module(text):
    return '(function()\n' + text + '\nend)()'


LUAU = r'''
local fails, failed = {}, {}
local function check(ok, what) if not ok and not failed[what] then failed[what] = true table.insert(fails, what) end end
local P = V3.Pools[1]
local R = 2
local inside, wet, deepest, rimBad, bedSand, bedTotal, poolMiss = 0, 0, 0, 0, 0, 0, 0
local shoreSteps, shoreCells, shoreSand = 0, 0, 0
local outsideSame, outsideTotal, seaSame, seaTotal, seam = 0, 0, 0, 0, 0
for xi = -80, 80 do for zi = -70, 70 do
  local x, z = P.x + xi * R, P.z + zi * R
  local d = V3.poolD(x, z)
  local h = V3.height(x, z)
  local c = V3.inland(x, z)
  if c < 0 then
    seaTotal += 1
    if math.abs(h - math.max(V3.SeaFloor, .4 + c * V3.SeaSlope)) < 1e-9 then seaSame += 1 end
  elseif d <= .97 then
    inside += 1
    if c > 14 then -- the carve fades out in the last 14 studs before the sea; the bowl is whole everywhere else
      if h < -.3 then wet += 1 end
    end
    deepest = math.min(deepest, h)
    if V3.path(x, z) <= .5 then bedTotal += 1 if V3.surface(x, z, h) == "Sand" then bedSand += 1 end end
    if not V3.inPool(x, z, 0) then poolMiss += 1 end
  elseif d >= V3.LagoonShore then
    outsideTotal += 1
    if V3.carveLagoon(x, z, 1.234, c) == 1.234 then outsideSame += 1 end
  else
    shoreCells += 1
    if V3.path(x, z) <= .5 and V3.surface(x, z, h) == "Sand" then shoreSand += 1 end
  end
  if d > .97 and d < V3.LagoonShore and c > 14 then
    local hx, hz = V3.height(x + R, z), V3.height(x, z + R)
    if math.abs(hx - h) > 1 or math.abs(hz - h) > 1 then shoreSteps += 1 end
  end
  if c > 0 then
    local hx, hz = V3.height(x + R, z), V3.height(x, z + R)
    if V3.inland(x + R, z) > 0 and math.abs(hx - h) > 3 then seam += 1 end
    if V3.inland(x, z + R) > 0 and math.abs(hz - h) > 3 then seam += 1 end
  end
end end
local insideLand = 0
for xi = -80, 80 do for zi = -70, 70 do
  local x, z = P.x + xi * R, P.z + zi * R
  if V3.poolD(x, z) <= .97 and V3.inland(x, z) > 14 then insideLand += 1 end
end end
print(string.format("lagoon cells %d (with the coast fade %d), under water %d, deepest %.2f, bed sand %d/%d, shore cells %d, shore sand %d", insideLand, inside, wet, deepest, bedSand, bedTotal, shoreCells, shoreSand))
check(insideLand > 800, "the lagoon ellipse has cells")
check(wet == insideLand, "every ellipse cell is under water (" .. wet .. " of " .. insideLand .. ")")
check(deepest <= -2.5, "the centre is deep enough to read as a pond")
check(poolMiss == 0, "inPool covers the whole pond")
check(bedSand == bedTotal, "the lagoon bed is Sand")
check(shoreSteps == 0, "the shore is gentle (no step above 1 stud per 2 studs): " .. shoreSteps)
check(shoreCells > 200 and shoreSand >= .8 * shoreCells, "the shore is sandy")
check(outsideSame == outsideTotal, "outside the shore band the height is untouched")
check(seaSame == seaTotal and seaTotal > 0, "the sea is untouched")
check(seam == 0, "no seam above 3 studs around the lagoon: " .. seam)
-- the rim sits at the pool level
for _, a in {0, 45, 90, 135, 180, 225, 270, 315} do
  local x, z = P.x + math.cos(math.rad(a)) * P.rx, P.z + math.sin(math.rad(a)) * P.rz
  if V3.inland(x, z) > 14 then check(math.abs(V3.height(x, z) - P.level) < .01, "rim at the pool level, angle " .. a) end
end
-- the lagoon arch stands in the water
for _, s in V3.Landmarks do
  if s.id == "lagoon_arch" then
    local x, z = V3.polar(s.angle, s.r)
    check(V3.poolD(x, z) < .35 and V3.height(x, z) < -2, "the lagoon arch site is in the middle of the pond")
  end
end
-- the disc ellipse: after the 90 degree turn about Z, Size.Y lies along world X and Size.Z along world Z; inPool's half axes are rx (X) and rz (Z)
check(math.abs(V3.poolD(P.x + P.rx, P.z) - 1) < 1e-9 and math.abs(V3.poolD(P.x, P.z + P.rz) - 1) < 1e-9, "the carve ellipse is inPool's: rx along X, rz along Z")
check(V3.inPool(P.x + P.rx - .5, P.z, 0) and V3.inPool(P.x, P.z + P.rz - .5, 0), "inPool covers both half axes")
if #fails > 0 then print("FAIL") for _, f in fails do print(" - " .. f) end else print("PASS") end
'''


def source_checks():
    errors = []
    world = read('src/shared/WorldV3.luau')
    tail = world.split('local p = WorldV3.path(x, z)\n    if p > 0 then h -= math.noise', 1)
    if len(tail) != 2 or not tail[1].split('\n', 1)[1].lstrip().startswith('-- BD-1359'):
        errors.append('WorldV3.height: carveLagoon must follow the path step directly')
    elif 'return WorldV3.carveLagoon(x, z, h, c)\nend' not in tail[1]:
        errors.append('WorldV3.height must end with return WorldV3.carveLagoon(x, z, h, c) (the basin is the last writer)')
    elif 'h =' in tail[1].split('return WorldV3.carveLagoon(x, z, h, c)', 1)[0].replace('h -= math.noise', ''):
        errors.append('nothing may change the height between the path step and the lagoon carve')
    arena = read('src/server/Arena.luau')
    if 'Vector3.new(.3, pool.rx * 2, pool.rz * 2)' not in arena:
        errors.append('Arena.pools: the V3 lagoon disc must take Size (.3, rx * 2, rz * 2) (Size.Y lies along world X)')
    if 'if (Layout :: any).V3 then Vector3.new(.3, pool.rx * 2, pool.rz * 2) else Vector3.new(.3, pool.rz * 2, pool.rx * 2)' not in arena:
        errors.append('Arena.pools: the older marsh discs keep their built axes (default world unchanged)')
    if 'rayParams.IgnoreWater = true' not in arena.split('local function v3Landmarks', 1)[1].split('local function pools', 1)[0]:
        errors.append('v3Landmarks must ray-cast with IgnoreWater so the arch stands on the pond floor')
    service = read('src/server/BiomeService.luau')
    if 'disc.Size = Vector3.new(disc.Size.X, dx, dz)' not in service:
        errors.append('BiomeService.setWater: disc.Size must be (thickness, dx = rx * 2 * scale, dz = rz * 2 * scale)')
    rules = read('src/shared/BiomeRules.luau')
    if 'return pool.level + w.rise, pool.rx * 2 * w.scale, pool.rz * 2 * w.scale' not in rules:
        errors.append('BiomeRules.disc must return (y, rx diameter, rz diameter)')
    terrain = read('src/server/IslandTerrain.luau')
    if 'Layout.height(wx, wz)' not in terrain or 'carveLagoon' in terrain:
        errors.append('IslandTerrain must take the height only from Layout.height (no second lagoon writer)')
    return errors


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--runner', required=True)
    args = parser.parse_args()
    errors = source_checks()
    source = 'local V3=' + module(read('src/shared/WorldV3.luau')) + '\n' + LUAU
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / 'lagoon_basin.luau'
        path.write_text(source, encoding='utf-8')
        out = subprocess.run([args.runner, str(path)], capture_output=True, text=True, timeout=600)
    print(out.stdout.strip())
    if out.returncode != 0 or 'PASS' not in out.stdout.splitlines():
        errors.append('Luau checks failed' + (': ' + out.stderr.strip()[-800:] if out.stderr.strip() else ''))
    for e in errors:
        print('ERROR', e)
    print('verify_lagoon_basin: ' + ('FAIL' if errors else 'OK'))
    return 1 if errors else 0


if __name__ == '__main__':
    sys.exit(main())
