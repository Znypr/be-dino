-- BD-1355: print BiomeSkies.Images (the IMAGE ids of the 30 uploaded sky Decals) for src/shared/BiomeSkies.luau.
-- Paste into a TEST Studio with the built playtest place open (execute_luau, Edit datamodel; never Place1). Same route as
-- tools/studio/decal_to_image.luau (InsertService:LoadAsset works for Decals the signed-in account owns). Replace the line
-- `BiomeSkies.Images = {} :: ...` with the printed block, then run python tools/verify_biome_sky.py.
local InsertService = game:GetService("InsertService")
local Skies = require(game:GetService("ReplicatedStorage").Shared.BiomeSkies)
local order = {"meadow", "jungle", "desert", "tundra", "volcano"}
local lines = {"BiomeSkies.Images = {"}
local failed = {}
for _, biome in order do
    local parts = {}
    for _, face in Skies.Faces do
        local decalId = Skies.Decals[biome][face]
        local ok, model = pcall(function() return InsertService:LoadAsset(decalId) end)
        local image = nil
        if ok then
            local decal = model:FindFirstChildWhichIsA("Decal", true)
            if decal then image = string.match(decal.Texture, "(%d+)%s*$") end
            model:Destroy()
        end
        if not image then table.insert(failed, biome .. " " .. face .. " (" .. tostring(decalId) .. ")") image = "0" end
        table.insert(parts, face .. " = " .. image)
    end
    table.insert(lines, "    " .. biome .. " = {" .. table.concat(parts, ", ") .. "},")
end
table.insert(lines, "} :: {[string]: {[string]: number}}")
if #failed > 0 then table.insert(lines, "-- FAILED: " .. table.concat(failed, "; ")) end
return table.concat(lines, "\n")
