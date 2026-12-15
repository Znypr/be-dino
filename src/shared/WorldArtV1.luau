--!strict
-- BD-1512 World Art v1 (owner 2026-12-14 "Yes, start with meadow + tundra"): the first slice of the World Art Lab looks in the real game.
-- Eleven meshes cleaned in Blender from the owner's own generated lab models (tools/blender/build_world_art_v1.py: composed parts merged,
-- voxel remesh + collapse to the tri budget, colour baked into one 512 / 256 px texture, no vertex colours, origin at the base).
-- FBX files: assets/blender/world/fbx_v3/world_art_v1_<key>.fbx (owner upload, docs/120; ids pasted with `python tools/bind_assets.py`).
-- Pure data, no Instances. No code reads these ids yet: the meadow / tundra kit swap behind its own flag is step 2 of BD-1512 and keeps
-- today's VegetationV2 looks as the flag-off path. The five repaired meadow trees (oak, young, spread, twisted, blossom; 2026-12-15) are
-- placed by hand in the live place's Workspace.Meadow.Trees with these ids. tris = triangles in the FBX; size = studs {x, y, z} with y up, as exported.
local WorldArtV1 = {}

WorldArtV1.Assets = {
    wa1_meadow_oak = {assetId = "131517912717621", tris = 2722, size = {17.9, 17.3, 9.4}, lab = "Tree CA", what = "meadow oak, warm-bark trunk, five leafy clumps (repaired 2026-12-15)"},
    wa1_meadow_young = {assetId = "83879833880570", tris = 2190, size = {13.7, 15.3, 7.6}, lab = "Tree CB", what = "young meadow tree, slim forked trunk, leafy clumps (repaired 2026-12-15)"},
    wa1_meadow_spread = {assetId = "117574613721233", tris = 2524, size = {14.6, 14.7, 10.4}, lab = "Tree CC", what = "spreading meadow tree, low wide crown (repaired 2026-12-15)"},
    wa1_meadow_twisted = {assetId = "88607166802198", tris = 2700, size = {15.3, 17.7, 8.2}, lab = "Tree CD", what = "twisted meadow tree, bent trunk with root flare (repaired 2026-12-15)"},
    wa1_meadow_blossom = {assetId = "94470406584890", tris = 2766, size = {14.9, 17.4, 9.2}, lab = "Tree CE", what = "pink blossom tree, one trunk, three blossom clumps (repaired 2026-12-15)"},
    wa1_meadow_windswept = {assetId = "", tris = 2400, size = {14.5, 15.0, 13.1}, lab = "Tree V", what = "windswept meadow tree, leaning trunk, flat leaf pads"},
    wa1_meadow_bush_b = {assetId = "", tris = 1200, size = {7.0, 6.8, 6.9}, lab = "Bush B", what = "round leafy bush with a few red berries"},
    wa1_meadow_bush_e = {assetId = "", tris = 1200, size = {4.6, 4.9, 4.5}, lab = "Bush E", what = "tall bush of three round leaf mounds"},
    wa1_meadow_rock_j = {assetId = "", tris = 900, size = {8.6, 8.9, 7.3}, lab = "Rock J", what = "boulder cluster, one tall and two small stones, moss tops"},
    wa1_tundra_pine = {assetId = "", tris = 2000, size = {10.7, 17.9, 10.8}, lab = "Tree FD", what = "slim tundra spruce, irregular snowy tiers"},
    wa1_tundra_rock_o = {assetId = "", tris = 900, size = {7.9, 8.7, 9.0}, lab = "Rock O", what = "two granite boulders with snow caps"},
}

-- True for a key whose id is a real published id (empty = not uploaded yet: today's look keeps showing).
function WorldArtV1.ready(key: string): boolean
    local entry = WorldArtV1.Assets[key]
    if not entry then return false end
    local id = entry.assetId
    return #id >= 9 and #id <= 18 and string.match(id, "^[1-9]%d*$") == id
end

return WorldArtV1
