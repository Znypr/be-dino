--!strict
-- BD-1515 (docs/271 s1-s2): the UI kit v2 skin manifest. Art fills it after the owner uploads the kit sprite sheets (1-2 sheets of
-- 1024 x 1024, every piece painted 256 px on its long side, no text on any piece).
--   sheets: name = {id = "rbxassetid://...", w, h}; id "" = not uploaded yet.
--   pieces: "Piece" or "Piece_variant" = {sheet = name, rect = {x, y, w, h}, center = {x, y, w, h}}
--     rect: the piece on its sheet (ImageRectOffset / ImageRectSize); center: the stretching middle of the 9-slice, in the piece's own
--     pixels (Roblox reads SliceCenter in ImageRect space: Studio test 2026-12-14, docs/271 s6).
-- Until a piece's sheet has an id, Shared/UiSkin builds today's UiKit surface for it, so this file changes nothing in game while empty.
return {
    version = 1,
    paintedSide = 256,
    sheets = {
        kit1 = {id = "", w = 1024, h = 1024},
        kit2 = {id = "", w = 1024, h = 1024},
    },
    pieces = {} :: {[string]: {sheet: string, rect: {number}, center: {number}}},
}
