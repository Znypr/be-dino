--!strict
-- BD-1512 World Art v1 (owner 2026-12-14 "Yes, start with meadow + tundra"): the first slice of the World Art Lab looks in the real game.
-- Eleven meshes cleaned in Blender from the owner's own generated lab models (tools/blender/build_world_art_v1.py: composed parts merged,
-- voxel remesh + collapse to the tri budget, colour baked into one 512 / 256 px texture, no vertex colours, origin at the base).
-- FBX files: assets/blender/world/fbx_v3/world_art_v1_<key>.fbx (owner upload, docs/120; ids pasted with `python tools/bind_assets.py`).
-- Pure data and rules, no Instances. With Config.WorldArtV1Enabled (on top of VegetationV2) swap() turns the VegetationV2 pick of a slot
-- into one of these keys in the meadow look (Arena, the map's own look) and in the tundra kit (client BiomeKits); every other biome and
-- the flag-off path keep the VegetationV2 pick exactly. tris = triangles in the FBX; size = studs {x, y, z} with y up, as uploaded.
local WorldArtV1 = {}

WorldArtV1.Assets = {
    wa1_meadow_oak = {assetId = "107723244616934", tris = 3000, size = {17.6, 17.3, 9.3}, lab = "Tree CA", what = "meadow oak, two warm-bark trunks, five leaf clumps"},
    wa1_meadow_young = {assetId = "112127929031958", tris = 2600, size = {13.6, 15.7, 7.7}, lab = "Tree CB", what = "young meadow tree, slim forked trunk, three clumps"},
    wa1_meadow_spread = {assetId = "112282653178451", tris = 2800, size = {14.5, 15.0, 10.3}, lab = "Tree CC", what = "spreading meadow tree, low wide crown"},
    wa1_meadow_twisted = {assetId = "133542821265320", tris = 3000, size = {15.0, 17.8, 8.0}, lab = "Tree CD", what = "twisted meadow tree, bent trunk with root flare"},
    wa1_meadow_blossom = {assetId = "112402376751865", tris = 2800, size = {14.9, 17.3, 9.2}, lab = "Tree CE", what = "pink blossom tree, three blossom clumps"},
    wa1_meadow_windswept = {assetId = "103407761648295", tris = 2400, size = {14.5, 15.0, 13.1}, lab = "Tree V", what = "windswept meadow tree, leaning trunk, flat leaf pads"},
    wa1_meadow_bush_b = {assetId = "93419406680188", tris = 1200, size = {7.0, 6.8, 6.9}, lab = "Bush B", what = "round leafy bush with a few red berries"},
    wa1_meadow_bush_e = {assetId = "125742176093857", tris = 1200, size = {4.6, 4.9, 4.5}, lab = "Bush E", what = "tall bush of three round leaf mounds"},
    wa1_meadow_rock_j = {assetId = "115325394996228", tris = 900, size = {8.6, 8.9, 7.3}, lab = "Rock J", what = "boulder cluster, one tall and two small stones, moss tops"},
    wa1_tundra_pine = {assetId = "73458424799953", tris = 2000, size = {10.7, 17.9, 10.8}, lab = "Tree FD", what = "slim tundra spruce, irregular snowy tiers"},
    wa1_tundra_rock_o = {assetId = "132676290888244", tris = 900, size = {7.9, 8.7, 9.0}, lab = "Rock O", what = "two granite boulders with snow caps"},
}

-- True for a key whose id is a real published id (empty = not uploaded yet: today's look keeps showing).
function WorldArtV1.ready(key: string): boolean
    local entry = WorldArtV1.Assets[key]
    if not entry or (WorldArtV1.Rejected and WorldArtV1.Rejected[key]) then return false end
    local id = entry.assetId
    return #id >= 9 and #id <= 18 and string.match(id, "^[1-9]%d*$") == id
end

-- Owner rejections: the id stays bound (its upload is real), but the model is never loaded or picked.
WorldArtV1.Rejected = table.freeze({
    wa1_meadow_bush_e = "owner 2026-12-14: 'this bush also looks bad remove it.'",
})

function WorldArtV1.isKey(key: string?): boolean
    return type(key) == "string" and WorldArtV1.Assets[key] ~= nil
end

-- On only with the whole VegetationV2 family on (the slots it re-skins) and its own flag.
function WorldArtV1.enabled(config: any): boolean
    return type(config) == "table" and config.WorldV3Enabled == true and config.ToonWorldEnabled == true
        and config.VegetationV2Enabled == true and config.WorldArtV1Enabled == true
end

-- Weighted picks {key, share, ...}; the last share is implied (as VegetationV2 KITS).
local function weighted(list: {any}, u: number): string
    local acc = 0
    for i = 1, #list - 1, 2 do
        acc += list[i + 1]
        if u < acc then return list[i] end
    end
    return list[#list]
end

-- Natural mix (owner rule: plant like nature, varied, no single repeated tree): small / medium canopy slots get the slimmer and mid trees,
-- the big canopy slots (today the twisty landmark tree) the broad ones; bushes and mossy boulders mix with the VegetationV2 pieces they
-- replace only in part, so the meadow keeps its berry domes and mossy rocks too. PROVISIONAL shares, judged on the before/after shots.
local TREES_SMALL = {"wa1_meadow_young", .3, "wa1_meadow_blossom", .25, "wa1_meadow_windswept", .2, "wa1_meadow_spread"}
local TREES_MID = {"wa1_meadow_oak", .3, "wa1_meadow_spread", .2, "wa1_meadow_twisted", .2, "wa1_meadow_blossom", .15, "wa1_meadow_young"}
local TREES_BIG = {"wa1_meadow_oak", .45, "wa1_meadow_twisted", .35, "wa1_meadow_spread"}
WorldArtV1.Mix = table.freeze({
    meadow = table.freeze({
        -- 2026-12-14: VegetationV2 gives small / medium canopy slots no key any more (flower, fruit, oak rejected): matched by kit id
        world_tree_canopy_s = TREES_SMALL, world_tree_canopy_m = TREES_MID, veg2_tree_twisty = TREES_BIG,
        veg2_bush_red = {"wa1_meadow_bush_b", .5, "keep"},
        veg2_bush_grape = {"wa1_meadow_bush_b", .45, "keep"},
        veg2_rock_mossy = {"wa1_meadow_rock_j", .45, "keep"},
        veg2_rock_spiral = {"wa1_meadow_rock_j", .5, "keep"},
    }),
    tundra = table.freeze({
        veg2_tundra_pine = {"wa1_tundra_pine"},
        veg2_tundra_boulder = {"wa1_tundra_rock_o", .6, "keep"},
    }),
})

-- The key a slot shows: `key` = the VegetationV2 pick for the slot, `look` = "meadow" (the map's own look, any World V3 zone) or the
-- rotation biome id, roll = the slot's KitRoll. A second value is derived from roll so the swap does not follow the VegetationV2 pick.
-- kitId (optional) = the slot's kit id, used when the VegetationV2 pick is nil (canopy slots).
-- Returns `key` unchanged for every other biome, key and "keep" pick, or when the replacement has no published id.
function WorldArtV1.swap(key: string?, look: string, roll: number, kitId: string?): string?
    local mix = WorldArtV1.Mix[look]
    local list = mix and ((key and mix[key]) or (kitId and mix[kitId]))
    if not list then return key end
    local u = (roll * 13.73 + .291) % 1
    local pick = weighted(list, u)
    if pick == "keep" or not WorldArtV1.ready(pick) then return key end
    return pick
end

return WorldArtV1
