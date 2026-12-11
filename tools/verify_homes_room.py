"""BD-1437 (docs/266 s4; OWNER 2026-12-10 "pens should not be on main island", "Yes, room A"): offline check of the homes room behind the
cave hub. Runs the real CaveHubLayout, CaveTerrainRules, CaveLightingRules and PenRules in the pinned Luau runner, once with the room forced
ON (CaveHubLayout.HomesRoom = true, what Config.CrystalPensEnabled gives in game) and once OFF.

    python tools/verify_homes_room.py --runner <luau>

ON:
  * every pen (fence box, sign poles, collect pad) stands on open cave floor with a margin, on the flat floor (no hills), off the island;
  * the pens, the pads and the walkway are inside the cave look (CaveLightingRules.insideAt), so no island fog or weather reaches them;
  * the room is its own room: solid rock between the hub's back wall and the room everywhere except the one tunnel;
  * the tunnel is walkable end to end (open cave >= 4 studs around every sample) and inside the cave look;
  * the ceiling clears the pen signs; the terrain region reaches past the room's back wall plus its rock; the shell is air in the pens;
  * the room's lights fit the (grown) light cap with the gate arch lantern;
OFF: the cave field, the lights, the light cap and the terrain region are exactly the slice-1 numbers (nothing of the room exists).
Static: PenService builds the pens from the Blender kit (PenKitArt), IslandTerrain asks WorldSea.homeBox() (and never names the cave).
"""
from pathlib import Path
import argparse, subprocess, sys, tempfile

ROOT = Path(__file__).resolve().parents[1]

LUAU = r'''
local C, T, R, P = CaveHubLayout, Terrain, Rules, PenRules
local FY, CZ = C.FloorY, C.CenterZ
local L = C.get()
local function world(spot, lx, lz)
  local c, s = math.cos(spot.yaw), math.sin(spot.yaw)
  -- CFrame.Angles(0, yaw, 0) * (lx, 0, lz): x' = lx cos + lz sin, z' = -lx sin + lz cos
  return spot.x + lx * c + lz * s, CZ + spot.dz - lx * s + lz * c
end
local checked = 0
local function onFloor(x, z, margin, what)
  local sd = C.caveSd(x, z)
  assert(sd >= margin, string.format("%s: open cave floor with %d studs margin at (%.1f, %.1f): sd %.2f", what, margin, x, z, sd))
  assert(math.abs(C.floorHeight(x, z) - FY) < 1e-6, string.format("%s: flat floor at (%.1f, %.1f): %.3f", what, x, z, C.floorHeight(x, z)))
  assert(R.insideAt(x, FY + 3, z, false), string.format("%s: inside the cave look at (%.1f, %.1f)", what, x, z))
  checked += 1
end
local Pen = P.Pen
for i, spot in P.PlotSpots do
  local hx, hz = Pen.halfX + 0.5, Pen.halfZ + 0.5
  for _, c in {{-hx, -hz}, {hx, -hz}, {-hx, hz}, {hx, hz}, {0, 0}, {0, -hz}, {0, hz}, {-hx, 0}, {hx, 0}} do
    local x, z = world(spot, c[1], c[2]); onFloor(x, z, 4, "pen " .. i)
  end
  for _, sx in {-10, 10} do -- the sign poles behind the pen
    local x, z = world(spot, sx, Pen.signZ); onFloor(x, z, 3, "pen " .. i .. " sign")
    assert(C.ceilingY(x, z) - FY >= Pen.signPostHeight + 4, "pen " .. i .. ": the ceiling clears the sign: " .. (C.ceilingY(x, z) - FY))
  end
  local x, z = world(spot, P.HomeMarkOffset[1], P.HomeMarkOffset[2]); onFloor(x, z, 5, "pen " .. i .. " home mark")
  local reach = math.max(P.PlotHalf.x, -P.PlotHalf.zMin, P.PlotHalf.zMax)
  assert(P.offIsland(spot.x, CZ + spot.dz, reach, reach), "pen " .. i .. " never on the island")
  for j, other in P.PlotSpots do
    if j > i then assert(math.abs(spot.x - other.x) >= 2 * Pen.halfX + 6 or math.abs(spot.dz - other.dz) >= 2 * Pen.halfZ + 18, "pens " .. i .. " and " .. j .. " keep a walkway apart") end
  end
end
-- the walkway between the rows
for x = -90, 90, 10 do onFloor(x, CZ + 194, 3, "walkway") end
-- the tunnel: open and inside the cave look along every leg
local H = C.Homes
for i = 1, #H.tunnel - 1 do
  local a, b = H.tunnel[i], H.tunnel[i + 1]
  for k = 0, 20 do
    local u = k / 20
    local x, z = a[1] + (b[1] - a[1]) * u, CZ + a[2] + (b[2] - a[2]) * u
    assert(C.caveSd(x, z) >= 4, string.format("tunnel leg %d open at (%.1f, %.1f): %.2f", i, x, z, C.caveSd(x, z)))
    assert(R.insideAt(x, FY + 3, z, false), string.format("tunnel leg %d inside the cave look at (%.1f, %.1f)", i, x, z))
    assert(C.ceilingY(x, z) - FY >= 14, "tunnel headroom")
  end
end
-- its own room: rock between the hub's back wall and the room, away from the tunnel
for x = -80, 50, 10 do
  assert(C.caveSd(x, CZ + 124) < 0, string.format("rock between the hub and the room at (%d, %d): %.2f", x, CZ + 124, C.caveSd(x, CZ + 124)))
end
-- the arch stands in the tunnel near the hub end
assert(C.caveSd(H.arch.x, CZ + H.arch.dz) >= 8, "the PENS arch stands in open cave (16 wide)")
-- terrain: the region reaches past the room's back wall and rock; the pens are air, the roof is rock
local back = 0
for _, r in H.rooms do back = math.max(back, r[3] + r[5]) end
assert(T.ZMax >= CZ + back + C.RockThickness + C.WallNoise, "terrain region covers the room's back rock: " .. T.ZMax)
for _, spot in P.PlotSpots do
  local x, z = world(spot, 0, 0)
  local col = T.column(x, z)
  local _, airOcc = T.cellAt(col, FY + 6)
  assert(airOcc == 0, "the shell is air over a pen")
  local m, roofOcc = T.cellAt(col, FY + 46)
  assert(roofOcc > 0, "rock roof over a pen (" .. m .. ")")
end
-- lights: the room's fills fit the grown cap with the gate arch lantern
local homes = 0
for _, l in L.lights do if l.owner == "homes" then homes += 1 end end
local arch = 0
for _, l in L.lights do if l.owner == "homes_arch" then arch += 1 end end
assert(homes == #H.lamps and arch == 1 and C.MaxLights == 30 + #H.lamps + 1, "room fills, the arch lamp and the cap")
assert(#L.lights + 1 <= C.MaxLights, "lights + the arch lantern fit the cap: " .. (#L.lights + 1) .. " of " .. C.MaxLights)
local D = R.get()
assert(#D.lights == #L.lights, "every layout light has a spec")
for _, l in D.lights do if l.owner == "homes" then assert(R.insideAt(l.x, FY + 3, l.z, false), "room light inside") end end
-- look pass (lead gate on #770): 3 skylights open to the sky with light shafts; plain cave ground (no Grass / LeafyGrass, whose colour
-- follows the island biome and read as lava pools) on the room floor, the tunnel and their walls; the brighter room look covers the pens
local sky = 0
for _, h in L.holes do
  if string.sub(h.station, 1, 9) == "homes_sky" then
    sky += 1
    local col = T.column(h.x, h.z + CZ)
    local _, occ = T.cellAt(col, T.ceilingAt(h.x, h.z + CZ) + 8)
    assert(occ == 0, "skylight " .. sky .. " open through the roof")
  end
end
assert(sky == #H.skylights and #D.shafts == #L.holes and D.fxParts <= R.FxPartBudget, "3 skylights with shafts in the FX budget")
local grassy = 0
for x = -110, 110, 4 do for dz = 96, 252, 4 do
  if C.homesAreaAt(x, CZ + dz, 6) then
    local col = T.column(x, CZ + dz)
    for y = FY - 2, FY + 30, 2 do
      local m, occ = T.cellAt(col, y)
      if occ > 0 and (m == "Grass" or m == "LeafyGrass" or m == "CrackedLava") then grassy += 1 end
    end
  end
end end
assert(grassy == 0, "no moss or lava material in the homes room or tunnel: " .. grassy)
for _, spot in P.PlotSpots do local x, z = world(spot, 0, 0); assert(R.homesAt(x, z), "pens in the brighter homes look") end
-- wall dressing (lead 2026-12-11, mock A): present, inside the room, never in a pen, on a sign or on the walkway
local dressN = 0
for _, pr in L.props do
  if pr.owner == "homes_dress" then
    dressN += 1
    assert(C.homesAreaAt(pr.x, CZ + pr.z, 0), "dressing inside the room: " .. pr.key)
    if not pr.hang then
      local r = math.max(pr.w, pr.d) / 2
      for i, spot in P.PlotSpots do
        local lx = (pr.x - spot.x) * math.cos(spot.yaw) - (pr.z - spot.dz) * math.sin(spot.yaw)
        local lz = (pr.x - spot.x) * math.sin(spot.yaw) + (pr.z - spot.dz) * math.cos(spot.yaw)
        assert(math.abs(lx) > Pen.halfX + r or math.abs(lz) > Pen.halfZ + 3 + r, "dressing clear of pen " .. i .. ": " .. pr.key)
      end
      assert(math.abs(pr.z - 194) > 6 + r or math.abs(pr.x) > 60, "dressing off the walkway: " .. pr.key)
    end
  end
end
assert(dressN >= 35, "the room is dressed: " .. dressN)
assert(not R.homesAt(0, CZ + 40), "the hub keeps its own look")
print(string.format("dressing %d props", dressN))
print(string.format("homes room ON ok: %d floor points, %d pens, tunnel %d legs, lights %d/%d, terrain z to %d", checked, #P.PlotSpots, #H.tunnel - 1, #L.lights, C.MaxLights, T.ZMax))
'''

OFF = r'''
local C, T = CaveHubLayout, Terrain
local L = C.get()
assert(C.homesOn() == false, "off")
assert(C.MaxLights == 30 and T.ZMax == 708, "cap and region unchanged")
for _, l in L.lights do assert(l.owner ~= "homes" and l.owner ~= "homes_arch", "no room light") end
for _, pr in L.props do assert(pr.owner ~= "homes_dress", "no room dressing") end
assert(#L.holes == 4 and not C.homesAreaAt(0, C.CenterZ + 190, 0), "no skylights, no homes area")
for _, p in L.paths do assert(not string.find(p.id, "homes"), "no homes path") end
assert(C.caveSd(0, C.CenterZ + 190) < 0 and C.caveSd(27, C.CenterZ + 168) < 0, "no room in the rock")
print("homes room OFF ok: " .. #L.lights .. " lights, " .. #L.paths .. " paths, region z to " .. T.ZMax)
'''


def module(name, parent):
    return 'local script={Parent={' + parent + '}}\n' + (ROOT / name).read_text()


def harness(force, body):
    return ('local require=function(x) return x end\n'
            + 'local CaveHubLayout=(function()\n' + module('src/shared/CaveHubLayout.luau', '') + '\nend)()\n'
            + ('CaveHubLayout.HomesRoom = true\n' if force else '')
            + 'local Terrain=(function()\n' + module('src/shared/CaveTerrainRules.luau', 'CaveHubLayout=CaveHubLayout') + '\nend)()\n'
            + 'local Rules=(function()\n' + module('src/shared/CaveLightingRules.luau', 'CaveHubLayout=CaveHubLayout') + '\nend)()\n'
            + 'local PenRules=(function()\n' + (ROOT / 'src/shared/PenRules.luau').read_text() + '\nend)()\n'
            + body)


def run(runner, source):
    with tempfile.TemporaryDirectory() as temp:
        path = Path(temp) / 'verify_homes_room.luau'
        path.write_text(source)
        out = subprocess.run([runner, str(path)], capture_output=True, text=True)
        if out.returncode:
            raise SystemExit('FAIL\n' + out.stdout[-3000:] + out.stderr[-3000:])
        return out.stdout.strip()


def static_checks():
    pens = (ROOT / 'src/server/PenService.luau').read_text()
    assert 'require(ReplicatedStorage.Shared.PenKitArt)' in pens and 'kitPart("rails"' in pens and 'kitPart("post"' in pens, 'pens are built from the Blender kit'
    assert 'world_boulder_mossy_s' not in pens and 'cave_moss_patch' not in pens, 'the slice-1 boulder pens are gone'
    assert '"PENS"' in pens and pens.count('kitPart("arch"') == 1, 'one PENS sign (the arch board), no floating label'
    island = (ROOT / 'src/server/IslandTerrain.luau').read_text()
    assert 'Sea.homeBox()' in island and 'Cave' not in island, 'IslandTerrain asks WorldSea.homeBox() and never names the cave'
    layout = (ROOT / 'src/shared/CaveHubLayout.luau').read_text()
    assert layout.count('CaveHubLayout.homesOn()') >= 4, 'the room is only added through homesOn()'
    assert 'cfg.CrystalPensEnabled == true and cfg.CaveHub == true' in layout, 'the room follows CrystalPensEnabled (and CaveHub)'


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('--runner', required=True)
    a = ap.parse_args()
    static_checks()
    print(run(a.runner, harness(True, LUAU)))
    print(run(a.runner, harness(False, OFF)))
    print('verify_homes_room OK')


if __name__ == '__main__':
    main()
