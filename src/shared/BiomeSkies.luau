--!strict
-- BD-1355 (docs/255 proposal 1; owner 2026-12-03: "each biome gets its own sky colour: volcano dusky purple-red, desert pale gold,
-- tundra icy pale blue, jungle teal, meadow stays blue; playtest only"). One skybox per biome, rendered in Blender
-- (tools/blender_biome_sky.py: soft vertical gradient + soft toon clouds, no sun disc; contact sheet docs/evidence/2026-12-03-biome-sky).
-- Pure data and math, no Instances: client/BiomeSky.luau (the one Sky in Lighting) and tools/verify_biome_sky.py read it.
-- Active only while BiomeRotation is on (WorldV3Enabled + BiomeRotationEnabled) AND Config.BiomeSkyEnabled; off = no Sky is created.
local BiomeRotation = require(script.Parent.BiomeRotation)

local BiomeSkies = {}

BiomeSkies.Faces = {"Bk", "Dn", "Ft", "Lf", "Rt", "Up"}

-- Upload ids (tools/roblox_asset_upload.py, 2026-12-03, all moderation Approved; docs/evidence/roblox-uploads.json, docs/77).
-- These are DECAL assets (docs/169): a Sky face needs the Decal's IMAGE id, below.
BiomeSkies.Decals = {
    meadow = {Bk = 105734972364798, Dn = 91321384122480, Ft = 126493040277968, Lf = 106849931999179, Rt = 77314654252742, Up = 83468558390521},
    jungle = {Bk = 122482999275416, Dn = 133605778420296, Ft = 93987610448756, Lf = 91356213002237, Rt = 89350074845282, Up = 79701368118985},
    desert = {Bk = 107536252269370, Dn = 102752978541522, Ft = 88413425598034, Lf = 96669308020684, Rt = 84902768654925, Up = 107491775717728},
    tundra = {Bk = 89676314493301, Dn = 127876269383452, Ft = 137582403497797, Lf = 114700803632683, Rt = 119521519228803, Up = 104438387683837},
    volcano = {Bk = 78557151778471, Dn = 104848669636337, Ft = 77165084865611, Lf = 122206842245404, Rt = 138540447730297, Up = 123485396891220},
}

-- IMAGE ids read from the Decals (paste tools/studio/biome_sky_image_ids.luau into a test Studio; it prints this table).
-- Read 2026-12-03 in the lead's test Studio. With any biome missing, ready() is false and the client creates no Sky (default sky stays).
BiomeSkies.Images = {
    meadow = {Bk = 132141792676148, Dn = 102671562711202, Ft = 108659649998294, Lf = 121701596338701, Rt = 94109245687954, Up = 105483808154535},
    jungle = {Bk = 99472803242956, Dn = 105751955894426, Ft = 119234002664361, Lf = 80905719837287, Rt = 114977496917032, Up = 91097931536959},
    desert = {Bk = 114638201245408, Dn = 96873941336545, Ft = 86311373858391, Lf = 105113721523973, Rt = 127560413835626, Up = 134088102587004},
    tundra = {Bk = 98417528717435, Dn = 83053896711638, Ft = 95558343271238, Lf = 98474900039652, Rt = 91487436824292, Up = 122089654031410},
    volcano = {Bk = 73741774295272, Dn = 134274993633313, Ft = 94136668741608, Lf = 111877826975380, Rt = 117330237651501, Up = 116656780945728},
} :: {[string]: {[string]: number}}

function BiomeSkies.enabled(config: any): boolean
    return BiomeRotation.enabled(config) and config.BiomeSkyEnabled == true
end

-- The six "rbxassetid://N" strings of one biome, or nil if its image ids are not all there.
function BiomeSkies.ids(biome: string): {[string]: string}?
    local set = BiomeSkies.Images[biome]
    if type(set) ~= "table" then return nil end
    local out = {}
    for _, face in BiomeSkies.Faces do
        local id = set[face]
        if type(id) ~= "number" or id < 1 or id % 1 ~= 0 then return nil end
        out[face] = "rbxassetid://" .. string.format("%d", id)
    end
    return out
end

-- Every biome in the loop has its six faces.
function BiomeSkies.ready(): boolean
    for _, biome in BiomeRotation.Order do
        if not BiomeSkies.ids(biome) then return false end
    end
    return true
end

-- shown = the biome whose faces are on the Sky now (nil before the first one). Returns the biome to put on at time t, or nil to keep.
-- The first call (joining) sets the current biome at once. After that the faces change when the biome id changes, which is the storm's
-- midpoint (BiomeRotation.state: the id flips at changeAt, StormHalf seconds into the storm), so the heaviest storm hides the swap.
-- A client that jumps in time (Studio BiomeTestOffset, a frozen window) catches up to the current biome on its next frame.
function BiomeSkies.swapTo(shown: string?, t: number): string?
    local id = BiomeRotation.state(t).id
    if shown == id then return nil end
    return id
end

return BiomeSkies
