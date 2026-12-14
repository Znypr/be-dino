--!strict
-- BD-1531 (Config.ShopV2Enabled): one bundle card of the shop v2 window (Fire Pack, Electric Pack): the kit card with the bundle's background,
-- the hero picture, the name and line, five part tiles that FIT (Effect, Trail, Footsteps, Finisher, Teleport; the three with a perk show it
-- in green under the picture), then "Try it!", the gift button and the Robux price. Data and geometry: Shared/ShopV2Rules. PAID RULE: the
-- three buttons only call onSoon ("Soon!"); there is no preview path for a bundle yet, so "Try it!" says Soon too. Nothing can be bought.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Slots = require(Shared.AssetSlots)
local Kit2 = require(Shared.ShopKit2)
local V2 = require(Shared.ShopV2Rules)
local Art = require(script.Parent.KitArt)
local KitButton = require(script.Parent.KitButton)
local Packs = require(script.Parent.ShopV2Packs)

local B = {}
local Z = 36

-- One part tile: the dark kit strip, the name on top, the picture, the perk (big number over its word) at the bottom.
local function partTile(parent: Instance, r: V2.Rect, bundle: any, part: any)
    local holder = Art.box(parent, "Part_" .. part.id, r.x, r.y, r.w, r.h, Z + 2)
    local k = r.h / Kit2.Studded[Kit2.StripSlot].h
    Art.studded(holder, "Face", Kit2.StripSlot, 0, 0, r.w, r.h, Z + 2, k * 0.5, k)
    local id = Slots.image(V2.partSlot(bundle, part.id))
    if id then Art.picture(holder, "Picture", id, 2, 16, r.w - 4, r.h - 18, Z + 3) end
    Art.words(holder, "Name", part.word, 2, 0, r.w - 4, 18, V2.fit(part.word, r.w - 4, 16), Z + 4)
    local big, small = V2.perkLines(part)
    if big and small then
        Art.words(holder, "PerkNumber", big, 2, r.h - 36, r.w - 4, 18, V2.fit(big, r.w - 4, 18), Z + 4, Packs.rgb(V2.PerkColour))
        Art.words(holder, "PerkWord", small, 2, r.h - 19, r.w - 4, 17, V2.fit(small, r.w - 4, 16), Z + 4, Packs.rgb(V2.PerkColour))
    end
end

-- parent: the scroll canvas; p = ShopV2Rules.plan(...).bundles[i]; bundle = ShopV2Rules.Bundles[i].
function B.draw(parent: Instance, p: any, bundle: any, onSoon: () -> ())
    Packs.face(parent, "Bundle_" .. bundle.id, p.card, bundle.card, bundle.bg)
    local card = Art.box(parent, "BundleParts_" .. bundle.id, p.card.x, p.card.y, p.card.w, p.card.h, Z + 2)
    local hero = Slots.image(V2.heroSlot(bundle))
    if hero then Art.picture(card, "Hero", hero, p.hero.x, p.hero.y, p.hero.w, p.hero.h, Z + 3) end
    local name = Art.words(card, "Name", bundle.name, p.name.x, p.name.y, p.name.w, p.name.h, V2.fit(bundle.name, p.name.w, 40, 24), Z + 3)
    name.TextXAlignment = Enum.TextXAlignment.Left
    local line = Art.words(card, "Line", bundle.line, p.line.x, p.line.y, p.line.w, p.line.h, V2.fit(bundle.line, p.line.w, 24, 19), Z + 3)
    line.TextXAlignment = Enum.TextXAlignment.Left
    for i, part in bundle.parts do
        if p.tiles[i] then partTile(card, p.tiles[i], bundle, part) end
    end
    KitButton.draw(card, "Try", p.try.x, p.try.y, p.try.w, p.try.h, Z + 3, {word = V2.TryWord, grey = true, textSize = 26, onPress = onSoon})
    Packs.gift(card, p.gift, Z + 3, onSoon)
    Packs.price(card, p.price, Z + 3, bundle.robux, onSoon)
end

return B
