#!/usr/bin/env python3
"""BD-1239 vegetation v2 (Config.VegetationV2Enabled, src/shared/VegetationV2.luau), owner 2026-11-16 "vegetation looks cheap", concept sheet
approved ("Yes, build all", docs/evidence/2026-11-16-vegetation-v2).

Runs the REAL VegetationV2 and the World V3 / toon placement in the pinned Luau runtime and checks:
  * all 18 sheet objects have a real published id (digits, no duplicates), each listed in docs/77 and in generated-vegetation.json, and a
    magenta reference picture exists for each in refs/;
  * enabled() needs WorldV3Enabled, ToonWorldEnabled AND VegetationV2Enabled;
  * every kit id the World V3 toon island places in the tree, shrub, rock and ground cover layers either maps to a v2 key or is a kind this
    family leaves alone (dead trees, bare rocks, mushrooms); the round bushes (the berry hosts of BD-1238) always show a berry bush, the
    kit grass tufts never stay (they show grass clumps or ferns), and every v2 key is used somewhere;
  * fit(): a bush is as wide as the kit bush's mean width (the food host ring), a rock stays inside its kit box (colliders), ground cover
    keeps the kit height;
  * thin() keeps only ground cover thinned (every other layer and its order untouched) at about CoverKeep, and the island has fewer parts.
Source guards: the flag ships false, is pinned off in the default profile, ON in the playtest profile and in the rehearsal list; Arena
uses the v2 visual only through veg2Prop and thins only with the flag; the loader fetches the family only with the flag; Bootstrap.client
is untouched; the plaza sign word is sized in studs (BD-1239 NESTS / POTIONS overlap).
Usage: python tools/verify_vegetation_v2.py --runner luau.exe"""
from pathlib import Path
import argparse
import json
import math
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import world_colliders  # noqa: E402
EVIDENCE = ROOT / 'docs/evidence/2026-11-16-vegetation-v2'
TREES = ROOT / 'docs/evidence/2026-11-23-tree-variety'  # BD-1311: tree variants (generated-trees.json, refs/)
JUNGLE = ROOT / 'docs/evidence/2026-11-23-jungle-kit'  # BD-1315: jungle kit (generated-jungle.json, refs/)
KITS = ROOT / 'docs/evidence/2026-11-23-biome-kits'  # BD-1315: desert, tundra, volcano kits (generated-biome-kits.json, refs/)


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


def module(text):
    return '(function()\n' + text + '\nend)()'


LUAU = r'''
local fails = {}
local function check(ok, what) if not ok then table.insert(fails, what) end end
check(Veg.enabled({WorldV3Enabled = true, ToonWorldEnabled = true, VegetationV2Enabled = true}), "enabled with all three flags")
check(not Veg.enabled({WorldV3Enabled = true, ToonWorldEnabled = true}) and not Veg.enabled({WorldV3Enabled = true, VegetationV2Enabled = true})
    and not Veg.enabled({ToonWorldEnabled = true, VegetationV2Enabled = true}) and not Veg.enabled(nil), "off otherwise")
local n = 0
for key in Veg.Assets do n += 1 check(Veg.ready(key), "published id for " .. key) end
check(n == expected, "published family size (" .. n .. " of " .. expected .. ")")
-- the island as the playtest builds it (World V3 + toon swap; tools/world_colliders.dump), placement only: `placed` is injected
check(#placed > 1000, "island has placements (" .. #placed .. ")")
local used, leftAlone = {}, {}
local kitTufts = 0
for i, p in placed do
    if p.layer ~= "landmark" and p.layer ~= "log" then
        local roll = (i * 0.618) % 1
        local key = Veg.visualFor(p.id, p.biome or "meadow", roll)
        if key then
            check(Veg.Assets[key] ~= nil, "visual key exists: " .. key)
            used[key] = true
            if p.id == "world_bush_a" or p.id == "world_bush_b" then check(string.sub(key, 1, 10) == "veg2_bush_", "a round bush shows a berry bush") end
        else
            local data = Kit[p.id]
            -- BD-1512 (2026-12-14): the v2 flower / fruit / oak trees are rejected; small and medium canopy slots get the World Art v1 trees
            -- (WorldArtV1.swap by kit id), else the older generated tree.
            local worldArt = p.id == "world_tree_canopy_s" or p.id == "world_tree_canopy_m"
            local ok = worldArt or string.find(p.id, "dead") or string.find(p.id, "bare") or p.id == "world_mushrooms_a" or (data and data.family == "dead")
            if not ok then leftAlone[p.id] = true end
            if p.id == "world_grass_a" or p.id == "world_grass_b" then kitTufts += 1 end
        end
    end
end
for id in leftAlone do check(false, "kit id with no v2 visual: " .. id) end
check(kitTufts == 0, "no flat kit grass tufts left (" .. kitTufts .. ")")
for _, roll in {0, .2, .4, .6, .8, .99} do
    for _, biome in {"meadow", "fern", "conifer", "marsh", "badlands", "volcanic"} do
        for _, id in {"world_tree_canopy_s", "world_tree_canopy_m", "world_tree_canopy_l", "world_tree_conifer_s", "world_tree_conifer_m", "world_tree_cycad_m",
            "world_bush_a", "world_bush_b", "world_fern_a", "world_fern_b", "world_flowers_a", "world_grass_a", "world_grass_b", "world_boulder_mossy_s", "world_boulder_mossy_m"} do
            local key = Veg.visualFor(id, biome, roll)
            if key then used[key] = true end
        end
    end
end
-- BD-1315 biome kits (kitVisual): meadow keeps today's map, a log keeps its look, every jungle answer is a real key, the jungle covers
-- every tree, bush, fern, flower, grass and boulder slot the island places (no burnt or kit look left standing in the jungle).
local junglePlain = {}
for i, p in placed do
    local roll = (i * 0.618) % 1
    -- BD-1383: the meadow is today's map EXCEPT the zone-locked pieces (burnt tree, lava boulder, log), which show a meadow piece instead
    local mk = Veg.kitVisual("meadow", p.id, roll, p.layer, p.biome)
    if mk then check(Veg.Assets[mk] ~= nil and string.sub(mk, 1, 11) ~= "veg2_volcan", "meadow swap is a real, non-volcano key: " .. mk) end
    if mk == nil then check(p.layer ~= "log" and not string.find(p.id, "dead") and not (string.find(p.id, "bare") and p.biome == "volcanic"), "meadow keeps no zone-locked piece: " .. p.id .. " in " .. tostring(p.biome)) end
    check(Veg.kitVisual("swamp", p.id, roll, p.layer) == nil, "a kit not built yet keeps today's map: " .. p.id)
    for _, biome in {"desert", "tundra", "volcano"} do
        local k = Veg.kitVisual(biome, p.id, roll, p.layer)
        if p.layer == "log" then
            if biome == "volcano" then check(k == nil, "a log keeps its burnt look only in the volcano")
            else check(k ~= nil and Veg.Assets[k] ~= nil, "a log shows the " .. biome .. " tree lying down") if k then used[k] = true end end
        elseif p.layer ~= "landmark" and not (biome == "volcano" and p.id == "world_rocks_spires") then
            check(k ~= nil and Veg.Assets[k] ~= nil, biome .. " kit covers slot " .. p.id .. " with a real key")
            if k then used[k] = true end
        end
    end
    local key = Veg.kitVisual("jungle", p.id, roll, p.layer)
    if p.layer == "log" then check(key ~= nil and Veg.Assets[key] ~= nil, "a log shows the jungle tree lying down") end
    if key then check(Veg.Assets[key] ~= nil, "jungle key exists: " .. key) used[key] = true
    elseif p.layer ~= "log" and p.layer ~= "landmark" and string.sub(p.id, 1, 12) ~= "world_rocks_" then junglePlain[p.id] = true end
end
for _, roll in {0, .3, .62, .9, .99} do
    for _, id in {"world_tree_canopy_l", "world_tree_dead_m", "world_bush_a", "world_bush_b", "world_mushrooms_a", "world_fern_a", "world_flowers_a", "world_grass_b", "world_boulder_bare_s", "world_rocks_spires", "world_rocks_ledge", "world_horsetail_a", "world_fern_b"} do
        for _, biome in {"jungle", "desert", "tundra", "volcano"} do
            local key = Veg.kitVisual(biome, id, roll)
            if key then used[key] = true end
        end
    end
end
for id in junglePlain do check(false, "jungle slot keeps a non-jungle look: " .. id) end
-- BD-1383 guard (lead finding 2026-12-04: burnt stumps with lava cracks in the sunny meadow): what a slot SHOWS in each biome = the kit visual, else its own
-- zone look (visualFor, then the generated mesh). A burnt tree, lava or crystal boulder shows only in the volcano, and a desert / tundra / volcano / jungle
-- kit piece only in its own biome, for every placed slot, in every biome, over several rolls. Hidden slots show nothing and cannot break the rule.
local VOLCANO_ONLY = {tree_burnt = true, rock_lava = true, rock_crystal = true}
local FAMILY = {desert = true, tundra = true, volcano = true, jungle = true}
local shownBurnt = 0
for i, p in placed do
    if p.layer ~= "landmark" then
        for _, roll in {(i * 0.618) % 1, .05, .5, .95} do
            for _, biome in {"meadow", "jungle", "desert", "tundra", "volcano"} do
                if not Veg.kitHidden(biome, p.id, roll, p.layer) then
                    local zone = p.biome or "meadow"
                    local key = Veg.kitVisual(biome, p.id, roll, p.layer, p.biome) or Veg.visualFor(p.id, zone, roll) or Gen.visualFor(p.id, zone, roll)
                    if key then
                        if VOLCANO_ONLY[key] then
                            if biome == "volcano" then shownBurnt += 1 else check(false, "a burnt / lava piece (" .. key .. " on " .. p.id .. ", zone " .. zone .. ") shows in the " .. biome) end
                        end
                        local fam = string.match(key, "^veg2_(%a+)_")
                        if fam and FAMILY[fam] then check(fam == biome, "a " .. fam .. " piece (" .. key .. ") shows in the " .. biome) end
                    end
                end
            end
        end
    end
end
check(shownBurnt > 0, "the volcano still shows its burnt logs")
-- natural density: collider-free slots and (BD-1321 slice 2) standing trees may be hidden; a hidden tree's trunk collider is switched off by
-- BiomeService with the same kitHidden answer. Giants, logs and rocks never hide; the jungle hides nothing; desert and volcano are open.
for biome, density in Veg.KitDensity do
    local seen, hidden, trees, treesHidden = 0, 0, 0, 0
    for i, p in placed do
        local roll = (i * 0.618) % 1
        if Veg.kitHidden(biome, p.id, roll, p.layer) then
            check(Kit[p.id] and (#Kit[p.id].colliders == 0 or p.layer == "tree"), "only collider-free slots or standing trees are hidden: " .. p.id .. " " .. p.layer)
            if p.layer == "tree" then treesHidden += 1 else hidden += 1 end
        end
        if p.layer == "shrub" or p.layer == "groundcover" then seen += 1 end
        if p.layer == "tree" then trees += 1 end
    end
    if biome == "jungle" then check(hidden == 0 and treesHidden == 0, "the jungle stays dense") end
    if biome == "desert" or biome == "volcano" then
        check(hidden > seen * .3, biome .. " is sparse (" .. hidden .. " of " .. seen .. " small slots hidden)")
        check(treesHidden > trees * .5, biome .. " has open ground (" .. treesHidden .. " of " .. trees .. " trees hidden)")
    end
end
check(not Veg.kitHidden("meadow", "world_bush_a", .9) and not Veg.kitHidden("meadow", "world_tree_canopy_m", .99), "meadow never hides")
check(not Veg.kitHidden("volcano", "world_tree_canopy_l", .99, "colossal") and not Veg.kitHidden("volcano", "world_tree_dead_m", .99, "log")
    and not Veg.kitHidden("desert", "world_boulder_bare_m", .99), "giants, logs and rocks never hide")
-- BD-1390 zero leftovers: every WorldFill ground-detail piece is answered in every rotating biome (kit key, false = hidden, or "own" =
-- reviewed to suit it), a kit answer is a real key of that biome's family (or a shared veg2 piece), and the meadow keeps today's look.
local FILL_KEYS = {"fill_edge_stones", "fill_flower_patch", "fill_log", "fill_pebbles"} -- = the fill_ keys of WorldFill.Assets (checked in Python)
for _, biome in {"jungle", "desert", "tundra", "volcano"} do
    local kit = Veg.FillKit[biome]
    check(kit ~= nil, "FillKit answers the " .. biome)
    for _, key in FILL_KEYS do
        local v = kit and kit[key]
        check(v ~= nil, biome .. " answers the fill piece " .. key)
        if type(v) == "string" and v ~= "own" then
            check(Veg.Assets[v] ~= nil, "fill " .. key .. " in the " .. biome .. " is a real key: " .. v)
            local fam = string.match(v, "^veg2_(%a+)_")
            if fam and FAMILY[fam] then check(fam == biome, "a " .. fam .. " piece (" .. v .. ") as fill in the " .. biome) end
            check(Veg.fillVisual(biome, key) == v, "fillVisual returns the kit key")
            used[v] = true
        elseif v == "own" then
            check(Veg.fillVisual(biome, key) == nil, "own = the piece keeps its look")
        end
    end
end
check(Veg.fillVisual("meadow", "fill_edge_stones") == nil and Veg.fillVisual("swamp", "fill_log") == nil, "meadow and unknown biomes keep the fill look")
-- BD-1390 (owner rule 2026-11-23: no stone rings or ground discs at plant bases): a sink sets a plate base into the ground; the volcano
-- kit shows no stepped stone platform and the crystals grow out of the ground
for key, a in Veg.Assets do
    if a.sink ~= nil then check(type(a.sink) == "number" and a.sink > 0 and a.sink < .6, "sink is a share of the height under .6: " .. key) end
end
check(Veg.Assets.veg2_volcano_ledge == nil and Veg.Assets.veg2_desert_ledge == nil, "the volcano platform and the desert slab are retired")
check((Veg.Assets.veg2_volcano_crystals.sink or 0) >= .35, "the crystal cluster's basalt plate is set into the ground")
for _, biome in {"desert", "tundra", "volcano"} do
    check(Veg.FillKit[biome].fill_edge_stones ~= "own" and Veg.FillKit[biome].fill_flower_patch ~= "own" and Veg.FillKit[biome].fill_log ~= "own",
        "the mossy stones, daisy patches and mossy logs never stay in the " .. biome)
end
-- BD-1321 slice 3 part 1: fruit under a hidden tree. Hosts = the placed fruit trees (the food_hosts.py families), shown or hidden per biome with the
-- same kitHidden answer the client uses; a fruit ringed under a hidden tree with no shown tree in reach is an orphan and gets the biome look.
check(Veg.isFruitHost("world_tree_canopy_m") and Veg.isFruitHost("world_tree_conifer_l") and Veg.isFruitHost("world_tree_cycad_s")
    and not Veg.isFruitHost("world_tree_dead_m") and not Veg.isFruitHost("world_bush_a"), "fruit hosts are the canopy, conifer and cycad trees")
for _, biome in {"desert", "tundra", "volcano"} do
    local c = Veg.FruitLook[biome]
    check(c ~= nil and #c == 3 and c[1] >= 0 and c[1] <= 255 and c[2] >= 0 and c[2] <= 255 and c[3] >= 0 and c[3] <= 255, "a fruit look for " .. biome)
end
check(Veg.FruitLook.meadow == nil and Veg.FruitLook.jungle == nil, "meadow and jungle keep the fruit as it is")
do
    local lonely = {{x = 0, z = 0, reach = 10, shown = false}}
    check(Veg.fruitOrphaned("desert", 4, 3, lonely), "fruit under a hidden tree is an orphan")
    check(not Veg.fruitOrphaned("desert", 40, 0, lonely), "fruit far from every tree is not touched")
    check(not Veg.fruitOrphaned("meadow", 4, 3, lonely) and not Veg.fruitOrphaned("jungle", 4, 3, lonely), "no look, no orphan")
    local pair = {{x = 0, z = 0, reach = 10, shown = false}, {x = 8, z = 0, reach = 10, shown = true}}
    check(not Veg.fruitOrphaned("desert", 4, 0, pair), "a shown tree in reach keeps the fruit as it is")
end
local orphans, fruitTrees = {}, {}
for _, biome in {"desert", "tundra", "volcano", "jungle", "meadow"} do orphans[biome] = 0 end
for i, p in placed do
    if (p.layer == "tree" or p.layer == "colossal") and Veg.isFruitHost(p.id) then
        table.insert(fruitTrees, {p = p, roll = (i * 0.618) % 1})
    end
end
check(#fruitTrees > 20, "the island has fruit trees (" .. #fruitTrees .. ")")
for biome in orphans do
    local hosts = {}
    for _, t in fruitTrees do
        table.insert(hosts, {x = t.p.x, z = t.p.z, reach = Veg.fruitReach(Kit[t.p.id].extent, t.p.scale), shown = not Veg.kitHidden(biome, t.p.id, t.roll, t.p.layer)})
    end
    -- the fruit ring of every host tree (food_hosts.py: rings at .38 and .62 of the crown radius)
    for _, h in hosts do
        for k = 0, 3 do
            local a, r = k * math.pi / 2, h.reach * .5
            if Veg.fruitOrphaned(biome, h.x + math.cos(a) * r, h.z + math.sin(a) * r, hosts) then orphans[biome] += 1 end
        end
    end
end
check(orphans.meadow == 0 and orphans.jungle == 0, "no fruit is touched in the meadow or the jungle")
check(orphans.desert > 0 and orphans.volcano > 0, "desert and volcano have orphan fruit to re-skin (" .. orphans.desert .. ", " .. orphans.volcano .. ")")
check(orphans.desert < #fruitTrees * 4, "some desert fruit still hangs under shown trees")
print(string.format("orphan fruit sample per biome: desert %d, tundra %d, volcano %d of %d", orphans.desert, orphans.tundra, orphans.volcano, #fruitTrees * 4))
-- part 2: the giant-tree landmark has a kit tree for every non-meadow biome, a real published key, and the meadow keeps the generated mesh
for _, biome in {"jungle", "desert", "tundra", "volcano"} do
    local key = Veg.LandmarkKit[biome]
    check(key ~= nil and Veg.Assets[key] ~= nil and Veg.ready(key), "a landmark kit tree for " .. biome)
    local isTree = false
    for _, roll in {0, .3, .62, .9, .99} do
        if Veg.kitVisual(biome, "world_tree_canopy_l", roll, "tree") == key then isTree = true end
    end
    check(isTree, "the landmark kit piece is one of the biome's own trees: " .. tostring(key))
end
check(Veg.LandmarkKit.meadow == nil, "the meadow keeps the generated giant tree")
for key in Veg.Assets do check(used[key], "v2 key is used: " .. key) end
-- BD-1239 follow-up: berry bushes no taller than the bush rule allows (kit height x scale), lower domes
for _, p in placed do
    if p.layer == "shrub" and (p.id == "world_bush_a" or p.id == "world_bush_b") then
        check(Kit[p.id].extent[2] * p.scale <= Veg.BushRule.maxHeight + 1e-3, "bush taller than the v2 rule: " .. p.id)
    end
end
for key, f in Veg.Squash do check(Veg.Assets[key] ~= nil and f > .5 and f <= 1, "squash factor for " .. key) end
-- fit
local bush = Kit.world_bush_a.extent
local s = Veg.fit("shrub", bush, {4, 4, 4})
check(math.abs(4 * s - (bush[1] + bush[3]) / 2) < 1e-6, "a bush is as wide as the kit bush mean width")
local rock = Kit.world_boulder_mossy_m.extent
local r = Veg.fit("rock", rock, {3.7, 4, 2.9})
check(3.7 * r <= rock[1] + 1e-6 and 4 * r <= rock[2] + 1e-6 and 2.9 * r <= rock[3] + 1e-6, "a rock stays inside its kit box")
local g = Kit.world_grass_a.extent
check(math.abs(2.2 * Veg.fit("groundcover", g, {1.9, 2.2, 1.7}) - g[2]) < 1e-6, "ground cover keeps the kit height")
-- thin
local thin = Veg.thin(placed)
local before, after, other1, other2 = 0, 0, {}, {}
for _, p in placed do if p.layer == "groundcover" then before += 1 else table.insert(other1, p) end end
for _, p in thin do if p.layer == "groundcover" then after += 1 else table.insert(other2, p) end end
check(#other1 == #other2, "other layers keep their count")
for i, p in other1 do check(other2[i] == p, "other layers keep their order") end
local share = after / math.max(before, 1)
check(math.abs(share - Veg.CoverKeep) < .06, string.format("ground cover kept near CoverKeep (%.3f)", share))
check(#thin < #placed, "fewer placements")
if #fails > 0 then for _, f in fails do print("FAIL: " .. f) end error("vegetation v2 checks failed") end
print(string.format("Vegetation v2 checks passed (%d placements, ground cover %d -> %d)", #placed, before, after))
'''


PR619_KEEP = .55  # the ground cover share PR #619 shipped (no bush rule): the part count may not grow past it


def keep_cover(x, z, keep):
    """VegetationV2.keepCover in Python (same integer hash; floats are exact at these sizes)."""
    h = math.floor(x * 8) * 73856093 + math.floor(z * 8) * 19349663
    return (h % 1000003) / 1000003 < keep


def source_checks():
    errors = []
    config = read('src/shared/Config.luau')
    if '    VegetationV2Enabled = false,\n' not in config:
        errors.append('Config.VegetationV2Enabled must ship false')
    profiles = read('tools/release_profiles.py')
    if '_flag_off("VegetationV2Enabled"' not in profiles or 'Rule("VegetationV2Enabled", "set", True' not in profiles or '("VegetationV2Enabled", "BD-1239' not in profiles:
        errors.append('VegetationV2Enabled: off in default, on in playtest, in the rehearsal list')
    arena = read('src/server/Arena.luau')
    if 'local veg2On = Veg2.enabled(Config)' not in arena or 'if veg2On then placed = Veg2.thin(placed) end' not in arena:
        errors.append('Arena must gate the v2 visual and the thinning on Veg2.enabled(Config)')
    loader = read('src/server/ImportedResources.luau')
    if 'if Veg2.enabled(require(ReplicatedStorage.Shared.Config)) then for key,asset in Veg2.Assets do if Veg2.ready(key)' not in loader:
        errors.append('the loader must fetch the v2 family only with the flag on')
    # BD-1315: the client biome-kit swap (BiomeKits.client) is gated on both features, re-skins only through kitVisual / kitHidden, hides
    # the original with LocalTransparencyModifier (never deletes or moves a server object), skips logs, batches its frames, and Arena stamps
    # the slot attributes it reads only with vegetation v2 on.
    kits = read('src/client/BiomeKits.client.luau')
    # BD-1390: the FILL_KEYS list in the Luau check is every fill_ key WorldFill places, and the client swaps them through fillVisual
    fill_src = read('src/shared/WorldFill.luau')
    fill_keys = sorted(set(re.findall(r'^\s+(fill_[a-z_]+) = \{assetId', fill_src, re.M)))
    if fill_keys != sorted(['fill_edge_stones', 'fill_flower_patch', 'fill_log', 'fill_pebbles']):
        errors.append('WorldFill fill_ keys changed (%s): answer them in VegetationV2.FillKit and the FILL_KEYS check' % ', '.join(fill_keys))
    for needle in ('local want = Veg.fillVisual(biome, slot.key)', 'if want == false then setOriginal(model, false) return end', 'applyFill(slot, biome)',
                   'if trackFill(item) then return end', 'mesh.CFrame = model:GetPivot() * CFrame.new(0, mesh.Size.Y * (.5 - sink), 0)', 'if originalHidden[model] and d:IsA("BasePart") and d.Name ~= MESH then d.LocalTransparencyModifier = 1 end',
                   'model:SetAttribute("BiomeOriginalHidden", not visible)'):
        if needle not in read('src/client/BiomeKits.client.luau'):
            errors.append('BiomeKits.client must swap the WorldFill pieces (BD-1390): ' + needle)
    for needle in ('if not Veg.enabled(Config) or not Rotation.enabled(Config) then return end', 'Veg.kitVisual(biome, slot.id, slot.roll, slot.layer, slot.zone)',
                   'Veg.kitHidden(biome, slot.id, slot.roll, slot.layer, slot.only)', 'LocalTransparencyModifier', 'Veg.kitVisual("meadow", item.Name, roll, layer, zoneName)', 'task.wait()',
                   'GetAttributeChangedSignal("CurrentBiome")', 'mesh.CanCollide, mesh.CanTouch, mesh.CanQuery'):
        if needle not in kits:
            errors.append('BiomeKits.client must contain: ' + needle)
    # BD-1321 slice 2: hidden trees never leave invisible walls - Arena tags only standing-tree colliders, BiomeService switches them by kitHidden
    if 'if veg2On and roll and layer == "tree" then collider:SetAttribute("KitSlot", id)' not in arena or 'ancientColliders(made), p.layer, p.jungle)' not in arena:
        errors.append('Arena must tag the standing-tree colliders (KitSlot / KitRoll) with vegetation v2 on')
    # BD-1321 slice 3: fruit under a hidden tree is re-skinned on the client only (colour; the server's food, positions and points are untouched),
    # and the giant-tree landmark swaps to the biome's kit tree through LandmarkKit, hiding the generated mesh locally and never touching its collider.
    for needle in ('Veg.fruitOrphaned(biome, item.Position.X, item.Position.Z, fruitHosts)', 'Veg.FruitLook[biome]', 'item:GetAttribute("Drumstick") ~= true',
                   'Veg.LandmarkKit[biome]', 'landmark_v3_giant_tree', 'base.LocalTransparencyModifier = 1', 'base.LocalTransparencyModifier = 0',
                   'food.ChildAdded:Connect', 'if token ~= paintToken then return end'):
        if needle not in kits:
            errors.append('BiomeKits.client must contain (BD-1321 slice 3): ' + needle)
    for forbidden in ('item.Position =', 'item.CFrame', 'item:Destroy()', 'item.Parent', 'item:SetAttribute', 'Points'):
        if forbidden in kits:
            errors.append('BiomeKits.client must not change the food itself (look only): ' + forbidden)
    service = read('src/server/BiomeService.luau')
    for needle in ('Veg.kitHidden(biome, slot, roll, nil, d:GetAttribute("KitJungle") == true)', 'd.CanCollide, d.CanQuery = not hidden, not hidden', 'local veg2 = Veg.enabled(Config)'):
        if needle not in service:
            errors.append('BiomeService must switch the tagged colliders: ' + needle)
    if ':Destroy()' in kits.replace('old:Destroy()', '') or '.Parent = nil' in kits:
        errors.append('BiomeKits.client may only remove its own kit mesh')
    if 'if made and veg2On then made:SetAttribute("KitScale", p.scale) made:SetAttribute("KitLayer", p.layer) made:SetAttribute("KitRoll"' not in arena:
        errors.append('Arena must stamp KitScale / KitLayer / KitRoll on placed props (vegetation v2 only)')
    # BD-1383: zone-locked pieces follow the biome - Arena stamps the zone (KitZone) on every slot and the log model like a slot (KitLayer "log"), only with veg2
    for needle in ('if made and veg2On and p.biome then made:SetAttribute("KitZone", p.biome) end', 'model:SetAttribute("KitLayer", "log")', 'if veg2On then\n                    model:SetAttribute("KitScale", p.scale)'):
        if needle not in arena:
            errors.append('Arena must stamp the zone and the log slot attributes (BD-1383): ' + needle)
    if 'Veg2' in read('src/client/Bootstrap.client.luau') or 'Vegetation' in read('src/client/Bootstrap.client.luau'):
        errors.append('Bootstrap.client must not change')
    plaza = read('src/server/PlazaHub.luau')
    if 'UDim2.fromScale(Layout.Sign.size[1]' not in plaza or 'UDim2.fromOffset(b.width' in plaza:
        errors.append('the plaza sign word must be sized in studs')
    registry = read('docs/77-asset-registry.md')
    veg = read('src/shared/VegetationV2.luau')
    items = re.findall(r'(veg2_\w+) = \{assetId = "(\d+)", tris = \d+, ref = "(\w+)"', veg)
    ids = [i for _, i, _ in items]
    if len(items) < 18 or len(set(ids)) != len(items):
        errors.append('distinct published ids expected (%d items, %d ids)' % (len(items), len(set(ids))))
    evidence = json.loads((EVIDENCE / 'generated-vegetation.json').read_text(encoding='utf-8'))['items']
    evidence.update(json.loads((TREES / 'generated-trees.json').read_text(encoding='utf-8'))['items'])
    evidence.update(json.loads((JUNGLE / 'generated-jungle.json').read_text(encoding='utf-8'))['items'])
    evidence.update(json.loads((KITS / 'generated-biome-kits.json').read_text(encoding='utf-8'))['items'])
    for key, aid, ref in items:
        if f'| world_gen_{key} |' not in registry or f'| {aid} |' not in registry:
            errors.append(f'docs/77 line missing for {key} ({aid})')
        if evidence.get(key, {}).get('asset') != int(aid):
            errors.append(f'generated-vegetation.json / generated-trees.json does not match {key}')
        if not any((d / 'refs' / f'ref-{ref}.png').is_file() for d in (EVIDENCE, TREES, JUNGLE, KITS)):
            errors.append(f'reference picture missing: refs/ref-{ref}.png')
    return errors


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--runner', required=True)
    args = ap.parse_args()
    problems = source_checks()
    for p in problems:
        print('FAIL:', p)
    props, _, ext, _ = world_colliders.dump(args.runner, 'playtest', world='v3', toon=True, veg2=True)
    base = world_colliders.dump(args.runner, 'playtest', world='v3', toon=True)[0]
    # BD-1321 cluster rule (docs/251 s1.2 "cluster, never scatter"): trees in groups, about as many trees as the scattered toon island,
    # giants as rare as before. Clark-Evans R ~ 1 is a random scatter (the 2026-12-03 baseline was 0.91), below 1 clustered.
    import placement_map
    m = placement_map.metrics(props, ext)
    trees_base = sum(1 for p in base if p['layer'] in placement_map.TREE_LAYERS)
    print('trees %d (scattered island %d), Clark-Evans R %.2f, grouped %.0f%%, groups %s, colossal %d, open %.0f%%' % (
        m['trees'], trees_base, m['clark_evans_R'], 100 * m['grouped_share'], m['group_sizes'], m['counts'].get('colossal', 0), 100 * m['open_share']))
    # BD-1373 (map fill, owner 2026-12-03 "not dense, not connected, hollow"): the island is filled to the docs/251 s3 meadow open share (40-58 % with the
    # buildable-land definition of tools/placement_map.py), so there are about 3x the trees of the scattered island, in bigger groves; R stays clearly below 1.
    for ok, what in ((m['clark_evans_R'] <= .92, 'trees must stand in groups (Clark-Evans R <= 0.92)'),
                     (m['grouped_share'] >= .75, 'at least 75% of the trees in a group'),
                     (.75 * trees_base <= m['trees'] <= 3.6 * trees_base, 'tree count within 75-360% of the scattered island'),
                     (m['counts'].get('colossal', 0) <= 13, 'colossal trees stay rare (cap 10 x playtest density)'),
                     (.40 <= m['open_share'] <= .58, 'meadow open ground share 40-58 percent (docs/251 s3)')):
        if not ok:
            problems.append('BD-1321: ' + what)
            print('FAIL:', problems[-1])
    bush = lambda P: sum(1 for p in P if p['layer'] == 'shrub' and not p.get('fill') and p['id'] in ('world_bush_a', 'world_bush_b'))  # noqa: E731  (BD-1373: the map fill's own bushes are not the layer rule's)
    print('round bushes: toon island %d, vegetation v2 %d; placements %d -> %d' % (bush(base), bush(props), len(base), len(props)))
    if not bush(props) < bush(base) * .9:
        problems.append('the v2 bush rule must thin the round bushes (%d of %d)' % (bush(props), bush(base)))
        print('FAIL:', problems[-1])
    keep = float(re.search(r'VegetationV2.CoverKeep = ([.\d]+)', read('src/shared/VegetationV2.luau')).group(1))
    kept = lambda P, k: sum(1 for p in P if p['layer'] != 'groundcover' or p.get('fill') or keep_cover(p['x'], p['z'], k))  # noqa: E731
    now, before = kept(props, keep), kept(base, PR619_KEEP)
    print('in game (ground cover thinned): %d placements, PR #619 rule %d' % (now, before))
    # BD-1373: the map fill adds about 920 pieces on purpose (docs/107 update 2026-12-03); BD-1371: the thinner trails and the planted
    # centre zone add about 80 more in game (2,954 vs 2,874). Anything beyond that is a regression.
    FILL_ALLOWANCE = 1150
    if now > before + FILL_ALLOWANCE:
        problems.append('the v2 island must not have more placements in game than the PR #619 rule plus the map fill (%d > %d + %d)' % (now, before, FILL_ALLOWANCE))
        print('FAIL:', problems[-1])
    rows = ',\n'.join('{layer="%s",id="%s",x=%.3f,z=%.3f,scale=%.4f,biome="%s"}' % (p['layer'], p['id'], p['x'], p['z'], p['scale'], p['zone']) for p in props)
    expected = len(re.findall(r'(veg2_\w+) = \{assetId = "(\d+)"', read('src/shared/VegetationV2.luau')))
    source = ('local expected = %d\n' % expected + 'local Kit=' + module(read('src/shared/WorldKitData.luau')) + '\nlocal Veg=' + module(read('src/shared/VegetationV2.luau')) +
              '\nlocal Gen=' + module(read('src/shared/WorldGeneratedMeshes.luau')) + '\nlocal placed = {\n' + rows + '\n}\n' + LUAU)
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / 'veg2.luau'
        path.write_text(source, encoding='utf-8')
        result = subprocess.run([args.runner, str(path)], capture_output=True, text=True, encoding='utf-8')
    print(result.stdout, end='')
    if result.returncode or 'Vegetation v2 checks passed' not in result.stdout or problems:
        print(result.stderr, file=sys.stderr)
        raise SystemExit(result.returncode or 1)


if __name__ == '__main__':
    main()
