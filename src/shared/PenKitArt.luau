--!strict
-- BD-1438 (docs/266 s4): ids and sizes of the Blender-made crystal pen kit. DATA ONLY: nothing requires this module yet; the homes
-- room (BD-1437) and slice 1b (BD-1442) build the pens from it. Made by tools/blender_pen_kit.py (headless Blender, CPU), uploaded
-- 2026-12-10 with tools/roblox_asset_upload.py (moderation Approved; docs/evidence/roblox-uploads.json, docs/77).
-- OWNER 2026-12-10 "pens should look like in comparable games like steal an egg", "Yes, room A" + lead notes: warm wood brown fence
-- (not bright orange), lighter wood sign board with big text, one PENS sign at the tunnel. The palette was picked in Studio under the
-- cave look (CaveLightingRules.Look), which turns saturated browns orange: evidence docs/evidence/2026-12-10-pen-kit.
-- All five meshes share one 80 x 8 palette atlas texture (no vertex colours). Each MeshPart's pivot is its bounding-box centre:
--   post   0.9 x 3.8 x 0.9 studs        -> centre y = floor + 1.9
--   rails  6.08 x 2.13 x 0.46 (x 0..6 = one post centre to the next, plus 0.08 overlap) -> centre y = floor + 2.14; scale X for
--          shorter spans; a span without rails is the gate gap
--   board  12 x 4.5 x 0.4, both faces flat: the game draws the name / "+N / min" / away line as a SurfaceGui on each face
--   spost  1.02 x 12 x 1.02 sign pole (scale Y for taller signs) -> centre y = floor + height / 2
--   arch   21.2 x 16.17 x 1.67: two log posts 16 studs apart inside, a crossbeam at 15.3; hang a board (about 9 x 3.4) under it
local PenKitArt = {}

PenKitArt.TextureId = 136708814461311

PenKitArt.Pieces = {
    post = {model = 75238401338681, mesh = 101119937860290, size = {0.9, 3.8, 0.9}, centreY = 1.9},
    rails = {model = 105645775258709, mesh = 81748336319278, size = {6.08, 2.13, 0.46}, centreY = 2.14, span = 6},
    board = {model = 107442508838214, mesh = 76069084607685, size = {12, 4.5, 0.4}},
    signPost = {model = 77710610618519, mesh = 110512451189310, size = {1.02, 12, 1.02}},
    arch = {model = 97899879982431, mesh = 118330975376197, size = {21.2, 16.17, 1.67}, centreY = 8.08, innerGap = 16},
}

function PenKitArt.meshId(key: string): string?
    local p = (PenKitArt.Pieces :: any)[key]
    if p == nil then return nil end
    return "rbxassetid://" .. tostring(p.mesh)
end

function PenKitArt.textureId(): string
    return "rbxassetid://" .. tostring(PenKitArt.TextureId)
end

return PenKitArt
