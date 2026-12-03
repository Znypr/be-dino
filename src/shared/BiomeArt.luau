--!strict
-- BD-1347 (docs/253): ids of the Blender-made biome identity art. DATA ONLY: nothing requires this module yet.
-- The vent gameplay is BD-1344 (volcano steam vents), the oasis and mirage is BD-1346 (desert); they wire these in later.
-- Made by tools/blender_biome_art.py, contact sheet docs/evidence/2026-12-03-biome-art, uploaded 2026-12-03 with
-- tools/roblox_asset_upload.py (moderation Approved; docs/evidence/roblox-uploads.json, docs/77).
local BiomeArt = {}

-- steam_vent: a low basalt mound with a crater opening, about 6 x 6 studs and 3 high with its heaped lumps, 214 triangles, the
-- colour in an embedded palette texture (no vertex colours). No painted glow: the glow is a PointLight and particles (docs/250 s8).
-- Pivot is the mound's own origin (base level at 0): sink the part about 0.2 stud into the ground so no edge floats.
-- This is a MODEL asset id: insert it (InsertService:LoadAsset or Studio) and read the MeshPart's MeshId and TextureID once;
-- paste them into VentMeshId / VentTextureId below. Until then the vent has no mesh.
BiomeArt.VentModelAsset = 85299916084155
BiomeArt.VentMeshId = nil :: number?
BiomeArt.VentTextureId = nil :: number?
BiomeArt.VentTriangles = 214
BiomeArt.VentSizeStuds = {6.1, 2.9, 6.4} -- X, Y (up), Z

-- mirage_shimmer: 512 x 128 RGBA, soft pale-warm wavy light bands, fully transparent on all four edges, peak alpha about 0.3.
-- This is a DECAL asset id; the image id (for ParticleEmitter.Texture or a Beam) must be read in Studio by the lead later with
-- tools/studio/decal_to_image.luau, like BiomeSkies. Until MirageImageId is filled in, no mirage is drawn.
BiomeArt.MirageDecalAsset = 70385032589225
BiomeArt.MirageImageId = nil :: number?
BiomeArt.MirageSize = {512, 128}

function BiomeArt.ventReady(): boolean
    return BiomeArt.VentMeshId ~= nil
end

function BiomeArt.mirageTexture(): string?
    local id = BiomeArt.MirageImageId
    if id == nil then return nil end
    return "rbxassetid://" .. tostring(id)
end

return BiomeArt
