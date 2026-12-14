--!strict
-- BD-1531 (Config.ShopV2Enabled): the parts of the shop v2 window that are not bundles: the section titles, the featured Random Egg card and
-- the crystal / growth pack tiles. Built from the shop menu kit only (KitArt pictures, KitButton, the kit 2 studded card): no colour fill, no
-- outline or gradient of its own. Every picture is AssetSlots.image(name); an unbound slot draws nothing (the plain kit card stays).
-- Geometry: Shared/ShopV2Rules.plan. PAID RULE: a Robux price, a gift button or "Try it!" only calls onSoon; nothing here can buy anything
-- (no MarketplaceService, no remote). The egg button calls onEgg, which goes on to the game's own crystal purchase screen.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Slots = require(Shared.AssetSlots)
local Kit2 = require(Shared.ShopKit2)
local ShopArt = require(Shared.ShopArt)
local Frame = require(Shared.SaeFrameRules)
local V2 = require(Shared.ShopV2Rules)
local Art = require(script.Parent.KitArt)
local KitButton = require(script.Parent.KitButton)

local P = {}
local Z = 36

local function rgb(t: {number}): Color3 return Color3.fromRGB(t[1], t[2], t[3]) end
P.rgb = rgb

-- A kit card face in a rarity colour at rect r, and (when its slot is bound) a background picture inside its outline.
function P.face(parent: Instance, name: string, r: V2.Rect, rarity: string, bgSlot: string?): Frame
    local holder = Art.box(parent, name, r.x, r.y, r.w, r.h, Z)
    local slot = Kit2.cardSlot(rarity)
    local d = Kit2.Studded[slot]
    local studK = r.w / d.w
    if not Art.studded(holder, "Face", slot, 0, 0, r.w, r.h, Z, studK * 0.7, studK) then
        Art.kit(holder, "Face", Frame.RarityCard[rarity] or Frame.RarityCard.Common, 0, 0, r.w, r.h, Z)
    end
    local bg = if bgSlot then Slots.image(bgSlot) else nil
    if bg then
        local edge = math.max(4, math.floor(r.w * 0.02))
        local clip = Art.box(holder, "Background", edge, edge, r.w - 2 * edge, r.h - 2 * edge, Z + 1)
        clip.ClipsDescendants = true
        Art.picture(clip, "Burst", bg, 0, 0, r.w - 2 * edge, r.h - 2 * edge, Z + 1).ScaleType = Enum.ScaleType.Crop
    end
    return holder
end

function P.title(parent: Instance, section: string, r: V2.Rect)
    local words = Art.words(parent, "Title_" .. section, V2.SectionWords[section], r.x, r.y, r.w, r.h, 30, Z + 1, rgb(V2.SectionColours[section]))
    words.TextXAlignment = Enum.TextXAlignment.Center
end

-- The grey gift button (the gift picture when bound, else the word) and the green Robux price button: both only say Soon.
function P.gift(parent: Instance, r: V2.Rect, z: number, onSoon: () -> ())
    local id = Slots.image(V2.GiftSlot)
    KitButton.draw(parent, "Gift", r.x, r.y, r.w, r.h, z, {word = if id then " " else V2.GiftWord, grey = true, textSize = 22, onPress = onSoon})
    if id then
        local icon = math.floor(math.min(r.w, r.h) * 0.62)
        Art.picture(parent, "GiftIcon", id, r.x + (r.w - icon) // 2, r.y + (r.h - icon) // 2 - math.floor(r.h * 0.06), icon, icon, z + 2)
    end
end
function P.price(parent: Instance, r: V2.Rect, z: number, robux: number, onSoon: () -> ())
    KitButton.draw(parent, "Price", r.x, r.y, r.w, r.h, z, {word = V2.priceText(robux, r.w), textSize = 26, onPress = onSoon})
end

-- The featured Random Egg: a kit card the whole width, the egg picture at the left, the name, the kid line, the crystal price button (or the
-- grey "Coming soon" while the paid-random gate is closed, as on the Eggs page). d = {eggPrice, eggBlocked, onEgg}.
function P.egg(parent: Instance, plan: any, d: any)
    local f = plan.featured
    P.face(parent, "FeaturedEgg", f.card, "Legendary", nil)
    local card = Art.box(parent, "FeaturedEggParts", f.card.x, f.card.y, f.card.w, f.card.h, Z + 1)
    local picture = ShopArt.eggProductId(Slots.Images) or ShopArt.tileId(Slots.Images, "eggs")
    if picture then Art.picture(card, "Picture", picture, f.art.x, f.art.y, f.art.w, f.art.h, Z + 2) end
    local name = Art.words(card, "Name", V2.EggWord, f.name.x, f.name.y, f.name.w, f.name.h, V2.fit(V2.EggWord, f.name.w, 36, 24), Z + 2)
    name.TextXAlignment = Enum.TextXAlignment.Left
    local line = Art.words(card, "Line", V2.EggLine, f.line.x, f.line.y, f.line.w, f.line.h, 22, Z + 2)
    line.TextXAlignment = Enum.TextXAlignment.Left
    local b = f.button
    if d.eggBlocked then
        KitButton.draw(card, "Button", b.x, b.y, b.w, b.h, Z + 2, {word = "Coming soon", grey = true, textSize = 26, onPress = d.onEgg})
    else
        KitButton.draw(card, "Button", b.x, b.y, b.w, b.h, Z + 2, {price = d.eggPrice, gem = ShopArt.validId(require(Shared.UIIconAssets).amber), textSize = 28, onPress = d.onEgg})
    end
end

-- One pack tile (crystals or growth): its kit card with the section's background, the name on top, the big picture, the gift and Robux buttons.
function P.pack(parent: Instance, key: string, p: any, pack: any, nameText: string, rarity: string, bgSlot: string, onSoon: () -> ())
    P.face(parent, "Pack_" .. key, p.card, rarity, bgSlot)
    local tile = Art.box(parent, "PackParts_" .. key, p.card.x, p.card.y, p.card.w, p.card.h, Z + 2)
    Art.words(tile, "Name", nameText, p.name.x, p.name.y, p.name.w, p.name.h, V2.fit(nameText, p.name.w - 4, 28, 19), Z + 3)
    local id = Slots.image(pack.slot)
    if id and p.art.h > 0 then
        local side = math.min(p.art.w, p.art.h)
        Art.picture(tile, "Picture", id, p.art.x + (p.art.w - side) // 2, p.art.y + (p.art.h - side) // 2, side, side, Z + 3)
    end
    P.gift(tile, p.gift, Z + 3, onSoon)
    P.price(tile, p.price, Z + 3, pack.robux, onSoon)
end

return P
