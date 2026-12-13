#!/usr/bin/env python3
"""BD-1287 (docs/246 slice 1, owner 2026-11-21/22): the shop menu kit (client KitWindow, KitCard, KitButton, KitStrip, KitRail; numbers in
Shared/SaeFrameRules, art in Shared/ShopKit2) and the Crystal Shop landing built on it behind Config.MenusSaeFrameEnabled, to look like the
owner's APPROVED Aura Shop window.

Runs the REAL SaeFrameRules.luau and ShopKit2.luau in the pinned Luau runtime and checks, at 1280x720: the window keeps the approved shape
(w / h = 1.40), centred, from 16 % to 88 % of the screen; the header about 18.4 % of the window with the X (90 % of it, 48+ px) inside;
three cards taking about 72 % of the window, the name about 10.5 % of the card, the picture up to 55 % of the card, the strip and the
button; the tabs right of the window as icon + word, the selected one bigger. At every size: no text under 19 px, tap targets >= 44 px
(the X 48), everything inside the window / screen. featured(): buy / locked / soon / open, kid words on the buttons. ShopKit2: every
inside, slice and stud crop measured against the real PNGs, the header pieces cover the strip at its height scale with the stripes from
38 %. Source guards: the flag ships false, is pinned off in the default profile, ON in the playtest profile, the rehearsal list and the
playtest manifest; ShopTiles hands the landing over only with the flag on; Bootstrap only passes its close; the landing passes only data;
the kit uses uploaded pictures only (no colour fills, no ids in code) and each kit 2 piece falls back to the Toybox piece; no Robux path.
BD-1296 (docs/246 slice 2): the Potion Shop (client/PotionSaeShop) and the Dino Index Dinos page (client/DinoIndexKit) on the same kit,
numbers in Shared/SaeMenuRules (run here at 720 p against the docs/246 targets and at every size against the floors), the same flag:
ShopScreens and DinoIndexScreens hand over only with the flag on (flag off = the old pages: the hand-over line does nothing), kid words
(no "%", no multiplier), kit pictures only, no remote and no Robux path in the screens; MUTANTS put each defect back and the checks must
fail (--no-mutants skips them).
BD-1455 (Studio QA 2026-12-11): canvases under the 58 px top bar (667 x 317, 844 x 332, 848 x 365): the Crystal Shop rail and the Potion Shop rail
stay on screen with no tab over the next one (the icon may shrink to MinRailIcon, the tap slot stays 44+); FRAME_MUTANTS for SaeFrameRules.
BD-1457 (lead 2026-12-11, ONE shop look): Auras / Trails / Eggs are the kit window with the whole rail (SaeFrameRules.category / pageButton,
ShopSaeLanding.category), behind the same flag; SHOP_PAGE_MUTANTS.
Usage: python tools/verify_sae_frame.py --runner luau.exe"""
from pathlib import Path
import argparse
import json
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


LUAU = r'''
local fails = {}
local function check(ok, what) if not ok then table.insert(fails, what) end end
local function near(v, lo, hi) return v >= lo and v <= hi end

-- the 720 p targets (the approved Aura Shop, a 1544x720 phone shot)
local L = R.layout(1280, 720, 3)
local w = L.window
check(near(w.w / w.h, 1.38, 1.42) and near(w.h / 720, .715, .725), "window w / h 1.40 (approved) x 72 % H at 720 p")
check(math.abs((w.x + w.w / 2) - 640) <= 1, "window centred")
check(near(w.y / 720, .155, .165) and near((w.y + w.h) / 720, .875, .885), "window from 16 % to 88 % H")
check(near(L.headerH / w.h, .175, .19) and L.close >= 48 and L.close <= L.headerH and near(L.close / L.headerH, .85, .95), "header 18.4 % of the window, the X 90 % of it")
check(near(L.cards[1].h / w.h, .68, .75), "cards about 72 % of the window height (approved 72.5 %)")
check(near(L.cardTitle / L.cards[1].h, .09, .12) and L.cardTitle >= 23, "name about 10.5 % of the card")
check(near(L.button / L.cards[1].h, .11, .135) and L.buttonText >= 24, "button about 12.3 % of the card, price 24+ px")
check(L.line and near(L.art / L.cards[1].h, .43, .55), "the strip shows and the picture is 43-55 % of the card at 720 p")
check(L.cards[1].y >= L.headerInset + L.headerH, "cards under the header")
check(R.Blur >= 12 and R.Blur <= 16 and R.Cover >= .92 and R.Cover <= .95 and R.OutlinePx == 3, "blur 12-16 px, 5-8 % overlay")
local plain, rich = R.auraLine(1.15)
check(plain == "x1.15 Growth" and string.find(rich, "x1.15</font> Growth", 1, true) ~= nil and R.auraLine(1.7) == "x1.7 Growth", "the approved aura strip words")
check(L.rarityText >= 19 and L.rarityText <= 22, "the rarity word under the name, 19-22 px")
check(L.rail.x > w.x + w.w and L.rail.selectedIcon > L.rail.icon and L.rail.labelSize >= 19, "tabs right of the window, the selected one bigger")
check(R.Title == "Crystal Shop" and R.HeaderColour == "green", "the green Crystal Shop header")
check(#R.RailTabs == 5 and R.RailTabs[1] == "featured" and R.RailTabs[5] == "potions", "tabs: Featured, Auras, Trails, Eggs, Potions")
check(R.grouped(1250) == "1,250" and R.grouped(0) == "0" and R.grouped(1234567) == "1,234,567", "whole numbers with commas")
check(R.fitSize("Meadow Glow", 400, 26) == 26 and R.fitSize("Meadow Glow", 100, 26) == 19, "names shrink to fit, never under 19 px")
for tab, line in R.Lines do check(not string.find(line, "%d"), "kid line without numbers: " .. tab) end
check(R.Lines.auras ~= nil and R.Lines.trails ~= nil and R.Lines.eggs ~= nil, "a strip line for every card")

-- the Studio canvas: 1274x423 under a 58 px top bar: from 16 % to 88 % of the 481 px SCREEN, the approved shape
local T = R.layout(1274, 423, 3, 58)
check(math.abs(T.window.y + 58 - 0.16 * 481) <= 1 and math.abs(T.window.y + T.window.h + 58 - 0.88 * 481) <= 2, "Studio canvas: 16 % to 88 % of the screen (top bar included)")
check(near(T.window.w / T.window.h, 1.38, 1.42), "Studio canvas: the approved window shape")
check(T.art >= .38 * T.cards[1].h and T.line, "Studio canvas: the strip shows, the picture is at least 38 % of the card")

-- featured: every card is an item card (picture + name); only "buy" has a price
local auras = {{id = "meadow", name = "Meadow Glow", rarity = "Common", price = 60}, {id = "tidal", name = "Tidal Halo", rarity = "Rare", price = 470}}
local trails = {{id = "white", name = "Normal White", rarity = "Common", price = 0, level = 1}, {id = "fern", name = "Fern Drift", rarity = "Common", price = 100, level = 3}, {id = "tidal", name = "Tidal Wake", rarity = "Uncommon", price = 280, level = 6}}
local f = R.featured({auras = auras, ownedAuras = {}, trails = trails, ownedTrails = {white = true}, level = 1, eggPrice = 150, eggBlocked = false})
check(f[1].tab == "auras" and f[1].state == "buy" and f[1].item.id == "meadow" and f[1].price == 60, "featured aura: the cheapest one not owned")
check(R.cardSlot(f[1]) == "toybox_card_common" and R.cardRarity(f[1]) == "Common" and R.cardTitle(f[1], "Auras") == "Meadow", "a Common aura on the grey card, titled like the approved card")
check(f[2].tab == "trails" and f[2].state == "locked" and f[2].item.id == "fern" and f[2].price == nil and R.buttonWord(f[2]) == "Level 3", "no trail to buy at level 1: the next one, Level 3, no price")
check(f[3].tab == "eggs" and f[3].state == "buy" and f[3].price == 150 and R.cardSlot(f[3]) == "toybox_card_legendary" and R.cardRarity(f[3]) == "Legendary" and R.cardTitle(f[3], "Eggs") == "Random Egg", "the egg with its price on the gold card")
f = R.featured({auras = auras, ownedAuras = {meadow = true}, trails = trails, ownedTrails = {white = true}, level = 6, eggPrice = 150, eggBlocked = true})
check(f[1].item.id == "tidal" and R.cardSlot(f[1]) == "toybox_card_rare" and R.cardRarity(f[1]) == "Rare" and f[2].item.id == "fern" and f[2].state == "buy" and R.cardTitle(f[2], "Trails") == "Fern", "skips owned items; a Rare aura on the cyan card")
check(f[3].state == "soon" and f[3].item.name == "Random Egg" and f[3].price == nil and R.buttonWord(f[3]) == "Coming soon", "egg the shop cannot sell: Coming soon, no price")
f = R.featured({auras = auras, ownedAuras = {meadow = true, tidal = true}})
check(f[1].state == "open" and f[1].item == nil and R.buttonWord(f[1]) == "OPEN" and f[3].state == "open", "all owned / no data: the category card")

-- ShopKit2: slots, card pictures, header pieces
check(K.cardSlot("Rare") == "shopkit2_card_rare" and K.cardSlot("Legendary") == "shopkit2_card_legendary" and K.cardSlot(nil) == "shopkit2_card_common" and K.cardSlot("Odd") == "shopkit2_card_common", "kit 2 card per rarity")
check(K.headerSlot("purple") == "shopkit2_header_purple" and K.headerSlot("amber") == "shopkit2_header_green" and K.buttonSlot(true) == "shopkit2_button_grey", "kit 2 header and button slots")
check(K.artSlot("auras", {id = "meadow"}) == "shopkit2_card_art_aura_meadow" and K.artSlot("trails", {id = "fern", name = "Fern Drift"}) == "shopkit2_card_art_trail_fern_drift" and K.artSlot("eggs", {}) == nil, "kit 2 card pictures by aura id / trail name")
check(K.image({shopkit2_close = "rbxassetid://123456"}, "shopkit2_close") == "rbxassetid://123456" and K.image({shopkit2_close = ""}, "shopkit2_close") == nil and K.image({toybox_close = "rbxassetid://123456"}, "toybox_close") == nil, "kit 2 ids: bound or nil, never another kit")
for _, size in {{700, 95}, {440, 64}, {260, 52}, {1000, 120}} do
    local pw, ph = size[1], size[2]
    local pieces = K.headerPieces(pw, ph)
    local x = 0
    for _, p in pieces do check(p.x == x and p.w > 0, pw .. ": header pieces side by side") x = p.x + p.w end
    check(x == pw, pw .. ": header pieces cover the strip")
    local k = ph / K.Header.h
    for _, p in pieces do if not p.tile then check(math.abs(p.w - p.cropW * k) <= 1.5, pw .. ": caps and stripes at the height scale (no stretch)") end end
end
local stripe = K.headerPieces(700, 95)[3]
check(stripe.cropX == K.Header.stripes.x and math.abs(stripe.x + (K.Header.stripes.first - K.Header.stripes.x) * 95 / 85 - 0.38 * 700) <= 2, "the first shine stripe at 38 % of the header")

-- every size: text floor, tap targets, inside the window / screen
for _, size in {{1280, 720, 0}, {1920, 1080, 0}, {1366, 768, 36}, {1024, 768, 36}, {1274, 423, 58}, {844, 390, 0}, {812, 375, 0}, {667, 375, 0}, {932, 430, 0}, {1180, 820, 36}, {740, 360, 0}, {667, 317, 58}, {844, 332, 58}, {848, 365, 58}} do
    local sw, sh = size[1], size[2]
    local tag = sw .. "x" .. sh
    local l = R.layout(sw, sh, 3, size[3])
    local win = l.window
    for _, t in {l.titleSize, l.cardTitle, l.buttonText, l.rail.labelSize, l.rarityText} do check(t >= 19, tag .. ": text >= 19 px") end
    if l.line then check(l.lineText >= 19, tag .. ": card line >= 19 px") end
    check(l.close >= 48 and l.close <= l.headerH, tag .. ": X >= 48 px inside the header")
    -- BD-1455: on a canvas too short for five 44 px icons + words the icons give up height (>= MinRailIcon), the tap slot stays 44+
    check(l.button >= 44 and l.rail.icon >= (if l.rail.squeezed then R.MinRailIcon else 44), tag .. ": buttons and tab icons >= 44 px")
    if sw == 1280 and sh == 720 then check(not l.rail.squeezed and l.rail.icon >= 44, "1280x720: the approved rail, never squeezed") end
    for i, s in l.rail.slots do
        check(s.h >= 44, tag .. ": tab tap slot >= 44 px")
        local nxt = l.rail.slots[i + 1]
        if nxt then check(s.y + s.h <= nxt.y, tag .. ": tab " .. i .. " ends above the next one") end
    end
    check(win.x >= 0 and win.y >= 0 and win.x + win.w <= sw and win.y + win.h <= sh, tag .. ": window on screen")
    for _, c in l.cards do
        check(c.x >= l.frameInset and c.y >= l.headerInset + l.headerH and c.x + c.w <= win.w - l.frameInset and c.y + c.h <= win.h - l.frameInset, tag .. ": card inside the frame")
        check(c.w >= 120, tag .. ": card wide enough for its button")
        local need = l.artTop + l.art + l.innerGap + l.button + l.edge + (if l.line then l.lineH + l.innerGap else 0)
        check(need <= c.h + 1, tag .. ": card parts fit the card")
    end
    check(l.art >= 40, tag .. ": picture at least 40 px")
    check(R.textWidth(R.Title, l.titleSize) + 16 <= win.w - l.close - 30, tag .. ": the title clear of the X")
    for _, s in l.rail.slots do
        check(s.x >= win.x + win.w and s.x + s.w <= sw, tag .. ": tabs right of the window, on screen")
        check(s.y >= 0 and s.y + s.h <= sh, tag .. ": tab on screen vertically")
    end
end
-- BD-1457 (lead: ONE shop look): the Auras / Trails / Eggs pages in the kit window, three cards a page, the page arrow in the header
do
    local trails = {{id = "white", price = 0, level = 1}, {id = "fern", price = 100, level = 3}, {id = "tidal", price = 280, level = 6},
        {id = "ember", price = 390, level = 10}, {id = "violet", price = 780, level = 15}, {id = "electric", price = 1100, level = 21}, {id = "frost", price = 2200, level = 28}}
    local d = {items = trails, owned = {white = true, fern = true}, equipped = "fern", level = 6}
    local e, p, n = R.category("trails", d, 1)
    check(#e == 3 and p == 1 and n == 3, "seven trails: three a page, three pages")
    check(e[1].state == "owned" and e[2].state == "equipped" and e[3].state == "buy" and e[3].price == 280, "owned = Wear, worn = Wearing, the rest buy at its price")
    check(R.buttonWord(e[1]) == "Wear" and R.buttonWord(e[2]) == "Wearing", "kid words on owned and worn cards")
    e = R.category("trails", d, 2)
    check(e[1].item.id == "ember" and e[1].state == "locked" and R.buttonWord(e[1]) == "Level 10" and e[1].price == nil, "a trail above the level: grey Level N, no price")
    e, p = R.category("trails", d, 9)
    check(p == 3 and #e == 1 and e[1].item.id == "frost", "a page past the end is the last page")
    e = R.category("auras", {items = {{id = "a", price = 60, level = 99}}, owned = {}, level = 1}, 1)
    check(e[1].state == "buy" and e[1].price == 60, "auras never lock by level")
    e = R.category("trails", {items = {{id = "white", price = 0, level = 1}}, owned = {}, level = 1}, 1)
    check(e[1].state == "buy" and e[1].price == nil and R.buttonWord(e[1]) == "Free", "a free trail says Free, never a 0 price")
    for _, size in {{1280, 720, 0}, {1274, 423, 58}, {848, 423, 58}, {667, 375, 58}, {844, 390, 58}, {740, 360, 0}, {1920, 1080, 0}} do
        local l = R.layout(size[1], size[2], 3, size[3])
        local g = R.pageButton(l)
        local tag = size[1] .. "x" .. size[2]
        local closeX = l.window.w - l.headerInset - math.floor((l.headerH - l.close) / 2) - l.close
        local titleEnd = l.headerInset + math.floor(l.headerH * 0.2) + R.textWidth(R.Title, l.titleSize)
        check(g.w >= 44 and g.h >= 44 and g.y >= l.headerInset and g.y + g.h <= l.headerInset + l.headerH, tag .. ": page arrow 44+ px inside the header")
        check(g.x + g.w <= closeX and g.x >= titleEnd, tag .. ": page arrow between the title and the X")
    end
end
if #fails > 0 then error("sae frame FAILED:\n" .. table.concat(fails, "\n")) end
print("sae frame passed")
'''


def measure():
    """ShopKit2 rects against the real PNGs: the inside starts where the coloured face starts, the slice keeps the whole outline in the caps,
    the stud crop lies inside the coloured face."""
    import re
    from PIL import Image
    import numpy as np
    kit = read('src/shared/ShopKit2.luau')
    files = {'card': 'card-common', 'button': 'button-green', 'effect': 'effect-strip'}
    rows = re.findall(r'add\("shopkit2_([a-z_]+?)_?"(?: \.\. \w+)?, (\d+), (\d+), \{(\d+), (\d+), (\d+), (\d+)\}, \{l = (\d+), t = (\d+), r = (\d+), b = (\d+)\}, '
                      r'\{x = (\d+), y = (\d+), w = (\d+), h = (\d+)\}', kit)
    assert len(rows) == 3, 'ShopKit2: three studded kinds (card, button, effect strip)'
    for row in rows:
        kind = row[0].split('_')[0]
        w, h, s0, s1, s2, s3, il, it, ir, ib, cx, cy, cw, ch = map(int, row[1:])
        a = np.array(Image.open(ROOT / 'resources/ui/v2/shopkit2' / (files[kind] + '.png')).convert('RGBA')).astype(float)
        H, Wd = a.shape[:2]
        assert abs(Wd - w) <= 1 and abs(H - h) <= 1, f'{kind}: picture size {Wd}x{H} vs {w}x{h}'
        lum = a[:, :, :3].mean(2)
        face = np.median(lum[H // 4:3 * H // 4, Wd // 4:3 * Wd // 4])
        row_mid, col_mid = lum[H // 2], lum[:, Wd // 2]
        def first(v):
            return next(i for i, x in enumerate(v) if x > face * 0.75)
        L, T = first(row_mid), first(col_mid)
        R, B = Wd - 1 - first(row_mid[::-1]), H - 1 - first(col_mid[::-1])
        assert abs(il - L) <= 2 and abs(it - T) <= 2 and abs(ir - (Wd - 1 - R)) <= 3 and abs(ib - (H - 1 - B)) <= 3, \
            f'{kind}: inside {il},{it},{ir},{ib} vs the picture {L},{T},{Wd - 1 - R},{H - 1 - B}'
        assert s0 > il and s1 > it and w - s2 > ir and h - s3 > ib, f'{kind}: the slice caps hold the whole outline'
        assert cx >= il and cy >= it and cx + cw <= Wd - ir and cy + ch <= H - ib, f'{kind}: the stud crop inside the coloured face'
        crop = a[cy:cy + ch, cx:cx + cw]
        assert crop[:, :, 3].min() > 200, f'{kind}: the stud crop is opaque'
    hdr = np.array(Image.open(ROOT / 'resources/ui/v2/shopkit2/header-green.png').convert('RGBA'))
    assert hdr.shape[1] == 313 and hdr.shape[0] == 85 and 'K.Header = {w = 313, h = 85, leftCap = 42, tile = {x = 42, w = 25}, stripes = {x = 67, w = 225, first = 87}, rightCap = {x = 292, w = 21}}' in kit, \
        'header pieces match the 313x85 strip'
    assert hdr[5:80, 42:67, 3].min() > 200, 'the header stud column is opaque top to bottom (the outline runs on)'


def scan():
    sys.path.insert(0, str(ROOT / 'tools'))
    import release_profiles as profiles
    cfg = read('src/shared/Config.luau')
    assert '    MenusSaeFrameEnabled = false,\n' in cfg, 'the flag ships false'
    assert 'MenusSaeFrameEnabled = true' in profiles.apply_profile(cfg, 'playtest')[0], 'ON in the playtest profile'
    assert 'MenusSaeFrameEnabled' in [k for k, _ in profiles.REHEARSAL_ON], 'in the rehearsal list'
    assert profiles.verify_source(cfg, 'default').errors == [], 'default profile pins it off'
    assert '"MenusSaeFrameEnabled"' in read('tools/release_playtest.py'), 'the playtest manifest records it'
    tiles = read('src/client/ShopTiles.luau')
    assert tiles.count('.MenusSaeFrameEnabled == true') == 1, 'ShopTiles reads the flag once'
    assert '    if SaeFrame and require(script.Parent.ShopSaeLanding).build(body, spec) then return end\n' in tiles, \
        'ShopTiles hands the landing to ShopSaeLanding only with the flag on'
    screens = read('src/client/ShopScreens.luau')
    assert 'close=closeModal,' in screens and 'press("potions") then return end open("potions")' in screens and 'closeModal = d.close' in screens, \
        'ShopScreens passes Bootstrap close and the HUD POTIONS path to the landing'
    assert 'progress={auras=ProgressionConfig.Auras,ownedAuras=p.auras,trails=ProgressionConfig.Trails,ownedTrails=p.trails,' in screens, \
        'ShopScreens hands the featured cards the shop data the pages use'
    boot = read('src/client/Bootstrap.client.luau')
    assert 'Sae' not in boot and 'Kit' + 'Window' not in boot and 'ShopScreens.attach({body=body,heading=heading,header=header,label=label,box=box,button=button,art=art,open=open,close=close,' in boot, \
        'Bootstrap only passes its close'
    landing = read('src/client/ShopSaeLanding.luau')
    assert 'KitWindow.open(body, {' in landing and 'Instance.new' not in landing, 'the landing passes only data to the kit window'
    assert 'Kit2.artSlot(tab, item)' in landing and 'Kit2.ArtCrop' in landing and 'Art.eggProductId(Slots.Images)' in landing, \
        'featured pictures: the kit 2 card picture (aura, trail), else the uploaded item picture; the egg art'
    kit = {n: read(f'src/client/{n}.luau') for n in ('KitArt', 'KitWindow', 'KitCard', 'KitButton', 'KitStrip', 'KitRail')}
    for n, text in kit.items():
        assert 'rbxassetid' not in text and 'BackgroundColor3' not in text, f'{n}: kit pictures only, no colour fills, no ids in code'
    assert 'Kit2.headerSlot(colour)' in kit['KitWindow'] and 'Kit2.CloseSlot' in kit['KitWindow'] and '"toybox_close"' in kit['KitWindow'] \
        and '"toybox_header_"' in kit['KitWindow'] and '"toybox_panel_frame"' in kit['KitWindow'] and '"toybox_studs_tile"' in kit['KitWindow'], \
        'KitWindow: kit 2 header and X, Toybox fallback; the kit frame and studded body'
    assert 'Kit2.cardSlot(spec.rarity)' in kit['KitCard'] and 'toyboxFace(' in kit['KitCard'] and 'Rules.CardStudCrop' in kit['KitCard'], 'KitCard: kit 2 card, Toybox fallback'
    assert 'Kit2.buttonSlot(spec.grey)' in kit['KitButton'] and '"toybox_button_grey"' in kit['KitButton'] and '"toybox_button_green"' in kit['KitButton'], 'KitButton: kit 2, Toybox fallback'
    assert 'Kit2.StripSlot' in kit['KitStrip'] and '"toybox_button_dark"' in kit['KitStrip'], 'KitStrip: kit 2, Toybox fallback'
    assert 'function A.tiled(' in kit['KitArt'] and 'Enum.ScaleType.Slice' in kit['KitArt'], 'studded pieces: sliced outline, tiled studs'
    assert 'UIIconAssets).amber' in landing, 'the orange crystal on the price buttons'
    win = kit['KitWindow']
    assert 'Kit.ready(Slots.Images, "panel")' in win, 'never half a window: the old landing while the kit frame is not bound'
    for text in (landing,) + tuple(kit.values()):
        assert 'Marketplace' not in text and 'PromptProductPurchase' not in text and 'transact' not in text, 'no Robux path in the kit'
    assert 'panel.Visible = true' in win and 'mark.Destroying' in win, 'the panel comes back when the window is left'
    assert 'local function veil(' in win and 'unveil()' in win and 'mark:Destroy()' in win, 'the HUD is hidden while the window is open and comes back on close'
    assert 'blur.Size = Rules.Blur' in win and 'blur.Size > 0' in win, 'the world behind the window is blurred harder (14 px), only while the menus blur is up'
    assert 'MenusSaeFrameEnabled' not in read('src/client/ModalCompact.luau'), 'the shared window code is unchanged'
    assert not (ROOT / 'src/client/ShopKitCard.luau').exists(), 'one card: KitCard (ShopKitCard is gone)'
    # BD-1457 (lead: ONE shop look): Auras / Trails / Eggs are the kit window with the rail, behind the same flag; the taps are the old pages'
    assert 'if Config.MenusSaeFrameEnabled==true and (cosmeticTab=="auras" or cosmeticTab=="trails" or cosmeticTab=="eggs") then' in screens, \
        'ShopScreens hands Auras / Trails / Eggs to the kit page only with the flag on'
    assert 'require(script.Parent.ShopSaeLanding).category(body,{tab=cosmeticTab,' in screens, 'ShopScreens draws the category in the kit window'
    for needle in ('chosenAura=item.id open("auraConfirm")', 'open("eggPurchase") return', 'if entry.state=="soon" then return end',
                   'if tab=="featured" then ShopTiles.enter(shopTabs) else cosmeticTab=tab end'):
        assert needle in screens, 'ShopScreens category taps: ' + needle
    assert 'tabs = Rules.RailTabs, words = Rules.RailWords, selected = tab, icon = tabIcon,' in landing, 'the category page keeps the whole rail, its tab selected'
    assert landing.count('KitWindow.open(body, {') == 2, 'the category page is the same kit window'


# ---- BD-1296 slice 2 ------------------------------------------------------------------------------------------------------------------
SLICE2 = {'rules': 'src/shared/SaeMenuRules.luau', 'potion': 'src/client/PotionSaeShop.luau', 'index': 'src/client/DinoIndexKit.luau',
          'shops': 'src/client/ShopScreens.luau', 'screens': 'src/client/DinoIndexScreens.luau', 'window': 'src/client/KitWindow.luau',
          'kit2': 'src/shared/ShopKit2.luau', 'tabs': 'src/client/IndexTabs.luau', 'boot': 'src/client/Bootstrap.client.luau',
          'rail': 'src/client/KitRail.luau', 'timer': 'src/shared/TimerWords.luau', 'preview': 'src/shared/DinosaurPreview.luau',
          'zones': 'src/client/DinoIndexZones.luau', 'izones': 'src/shared/IndexZones.luau'}

LUAU2 = r'''
local fails = {}
local function check(ok, what) if not ok then table.insert(fails, what) end end
local function near(v, lo, hi) return v >= lo and v <= hi end
-- 720 p: the docs/246 targets
local w -- BD-1298: the Potion Shop has its own checks (LUAU_POTION, the element spec of the proposed picture)
local I = M.indexLayout(1280, 720, 0)
w = I.window
check(near(w.w / 1280, .49, .51) and near(w.h / 720, .62, .64), "Dino Index window 50 x 63 %")
check(#I.cards == 8 and I.cards[5].y > I.cards[1].y and I.cards[4].x > I.cards[3].x and I.cards[5].x == I.cards[1].x, "four columns x two rows")
for _, c in I.cards do check(near(c.h / 720, .14, .16), "index cards 14-16 % H") end
check(near(I.cardRender / 720, .09, .11), "the dino render 9-11 % H")
check(near(I.panel.w / w.w, .26, .30), "the selected-dino panel about 28 % of the window width")
check(near(I.bar.h, 24, 28), "the progress bar 24-28 px at 720 p (lead polish 2026-11-23; docs/246 said 5 % H)")
check(M.LookWord == "View" and M.NotFoundWord == "Not found yet!" and M.NoneWord == "No potions yet!" and string.find(M.MoreWord, "Next", 1, true) ~= nil, "polish words: View, Not found yet!, No potions yet!, Next")
check(M.CardZoom >= .25 and M.PanelZoom >= .25 and M.SilhouetteZoom >= .2, "the dino previews fill their cards (zoomed preview boxes)")
check(I.panelParts.badge >= 19 + 6 and I.panelParts.renderTop >= I.panelParts.edge + I.panelParts.nameText + I.panelParts.badge, "the rarity badge under the name, above the dino")
check(near(I.bar.minFill, 10, 12), "a found dino shows at least 10-12 px of fill at 720 p (lead polish round 2)")
check(M.PanelZoom >= .4 and M.SilhouetteZoom >= .28, "lead polish round 2: the panel dino and the silhouettes bigger")
check(near(I.headerH / 720, .095, .105) and near(I.titleSize, 36, 40), "Index header 9.5-10 % H, title 36-40 px")
check(M.IndexTitle == "Dino Index" and M.IndexColour == "cyan" and M.IndexRail[1] == "dinos" and M.IndexRail[2] == "patterns" and M.IndexRail[3] == "colours", "one cyan title; Dinos / Patterns / Colours on the rail")
for _, L in {I} do
    local r = L.rail
    check(near((r.x - L.window.x - L.window.w) / 1280, .009, .016) and near(r.icon / 720, .07, .08) and near(r.gap / 720, .008, .012), "rail 1-1.5 % W right of the window, icons 7-8 % H, 1 % apart")
end
-- kid words
check(M.lasts(300) == "Lasts 5 min" and M.lasts(420) == "Lasts 7 min" and M.lasts(45) == "Lasts 45 s", "Lasts 7 min")
for kind, word in M.KindWords do check(not string.find(word, "[%d%%]"), "kid line without numbers: " .. kind) end
check(M.kindWord("growth") == "Grow faster!" and M.count(3) == "x3", "Grow faster!, x3")
local f, l, n = M.page(6, 2, 3)
check(f == 4 and l == 6 and n == 2, "page 2 of six offers = 4..6")
f, l, n = M.page(6, 9, 3)
check(f == 4 and n == 2, "a page past the end is the last page")
-- every size: floors, inside the window and the screen
for _, size in {{1280, 720, 0}, {1920, 1080, 0}, {1366, 768, 36}, {1024, 768, 36}, {1274, 423, 58}, {844, 390, 0}, {812, 375, 0}, {667, 375, 0}, {932, 430, 0}, {1180, 820, 36}, {740, 360, 0}, {667, 317, 58}, {844, 332, 58}, {848, 365, 58}} do
    local sw, sh, inset = size[1], size[2], size[3]
    local tag = sw .. "x" .. sh
    for _, L in {M.indexLayout(sw, sh, inset)} do
        local win = L.window
        check(win.x >= 0 and win.y >= 0 and win.x + win.w <= sw and win.y + win.h <= sh, tag .. ": window on screen")
        check(L.close >= 48 and L.close <= L.headerH and L.titleSize >= 19, tag .. ": X >= 48 px inside the header")
        check(L.rail.icon >= 44 and L.rail.labelSize >= 19, tag .. ": rail icons >= 44 px, words >= 19 px")
        for _, s in L.rail.slots do check(s.x >= win.x + win.w and s.x + s.w <= sw and s.y >= 0 and s.y + s.h <= sh, tag .. ": rail right of the window, on screen") end
        for _, c in L.cards do
            check(c.x >= 4 and c.y >= L.headerInset + L.headerH and c.x + c.w <= win.w - 4 and c.y + c.h <= win.h - 4, tag .. ": card inside the window")
            check(c.w >= 44 and c.h >= 44, tag .. ": card is a tap target")
        end
    end
    local i = M.indexLayout(sw, sh, inset)
    local pp = i.panelParts
    check(i.panel.x >= i.cards[4].x + i.cards[4].w and i.panel.x + i.panel.w <= i.window.w - 4 and i.panel.y + i.panel.h <= i.window.h - 4, tag .. ": panel right of the grid, inside")
    check(i.bar.y >= i.cards[8].y + i.cards[8].h and i.bar.x + i.bar.w <= i.prev.x and i.prev.x + i.prev.w <= i.next.x, tag .. ": bar under the grid, left of the page buttons")
    check(i.prev.h >= 44 and i.prev.w >= 44 and i.bar.text >= 19 and i.countText >= 19, tag .. ": page buttons 44+, bar and count text 19+")
    check(i.cardRender >= 40 and i.cardRender + i.countText <= i.cards[1].h, tag .. ": render 40+ px and its count fit the card")
    check(pp.nameText >= 19 and pp.wordText >= 19 and pp.button >= 44 and pp.buttonText >= 19, tag .. ": panel text 19+, button 44+")
    check(pp.renderTop + 40 + pp.gap + pp.line + pp.gap + pp.button + pp.edge <= i.panel.h, tag .. ": panel parts fit (render 40+ px)")
end
-- BD-1299 (Config.IndexZonesEnabled): the zones Index measured from the owner's proposed picture
local Zl = M.indexZonesLayout(1280, 720, 0, 3)
check(near(Zl.window.h / 720, .62, .64) and near(Zl.window.w / Zl.window.h, 1.85, 1.95), "zones Index window 63 % H, about 1.9 x as wide as high")
check(near(Zl.titleSize / math.floor(720 * 0.053 + 0.5), 1.15, 1.21), "zones Index title 15-20 % bigger")
check(near(Zl.zonePanel.w / Zl.window.w, .15, .19) and near(Zl.panel.w / Zl.window.w, .21, .25), "zone panel about 17 %, right column about 23 % of the window")
for _, size in {{1280, 720, 0}, {1920, 1080, 0}, {1366, 768, 36}, {1024, 768, 36}, {1274, 423, 58}, {844, 390, 0}, {812, 375, 0}, {667, 375, 0}, {932, 430, 0}, {1180, 820, 36}, {740, 360, 0}, {667, 317, 58}, {844, 332, 58}, {848, 365, 58}} do
    local sw, sh, inset = size[1], size[2], size[3]
    local tag = "zones " .. sw .. "x" .. sh
    local L = M.indexZonesLayout(sw, sh, inset, 3)
    local win = L.window
    check(win.x >= 0 and win.y >= 0 and win.x + win.w <= sw and win.y + win.h <= sh, tag .. ": window on screen")
    check(L.close >= 48 and L.close <= L.headerH and L.titleSize >= 19, tag .. ": X >= 48 px inside the header")
    local function inside(r, what) check(r.x >= 4 and r.y >= L.headerInset + L.headerH and r.x + r.w <= win.w - 4 and r.y + r.h <= win.h - 4, tag .. ": " .. what .. " inside the window") end
    for _, c in L.cards do inside(c, "card") check(c.w >= 44 and c.h >= 44, tag .. ": card is a tap target") end
    inside(L.zonePanel, "zone panel") inside(L.bar, "zone bar") inside(L.footer, "footer") inside(L.panel, "selected panel") inside(L.rewards, "rewards box")
    check(L.cards[1].x >= L.zonePanel.x + L.zonePanel.w and L.panel.x >= L.cards[4].x + L.cards[4].w, tag .. ": zone panel | grid | right column")
    check(L.bar.y >= L.cards[8].y + L.cards[8].h and L.footer.y >= L.bar.y + L.bar.h and L.rewards.y >= L.panel.y + L.panel.h, tag .. ": bar under the grid, footer under the bar, rewards under the panel")
    for _, z in L.zones do check(z.x >= win.x + win.w and z.x + z.w <= sw and z.y >= 0 and z.y + z.h <= sh and z.h >= 44, tag .. ": zone button outside the window on the right, 44+ px, on screen") end
    for _, s in L.icons do check(s.x >= L.zones[1].x + L.zones[1].w and s.x + s.w <= sw and s.y + s.h <= sh, tag .. ": icon right of the zone buttons, on screen") end
    check(L.icon >= 44 and L.zoneText >= 19 and L.cardName >= 19 and L.bar.text >= 19 and L.footer.text >= 19, tag .. ": icons 44+, words 19+")
    -- BD-1459: every rail icon has its word at every size (19 px, 14 px on a narrow phone) and the column is wide enough for "Patterns"
    check(L.iconText >= (if sw < 760 then M.SmallText else 19), tag .. ": rail icon words at every size (19 px, 14 px on a narrow phone)")
    for _, s in L.icons do check(s.w >= M.textWidth("Patterns", L.iconText) and s.h >= L.icon + L.iconText, tag .. ": the icon column holds its longest word under the icon") end
    for _, z in L.zones do check(M.textWidth(M.ZoneLongest, L.zoneText) <= z.w - 12, tag .. ": the zone button holds the longest zone name at full size") end
    check(L.panel.nameText >= 19 and L.panel.wordText >= 19 and L.panel.button >= 44 and L.panel.render >= 40, tag .. ": panel words 19+, View 44+, picture 40+")
    check(L.rewards.text >= 19 and L.rewards.button >= 44 and L.rewards.buttonText >= 19, tag .. ": rewards words 19+, CLAIM 44+")
    check(L.panel.edge + L.panel.render + L.panel.nameText + 2 * L.panel.wordText + 4 <= L.panel.h, tag .. ": panel parts fit")
    check(L.rewards.pad + (if L.rewards.oneLine then L.rewards.row else L.rewards.text + 2 + L.rewards.row) + 4 + L.rewards.button <= L.rewards.h, tag .. ": rewards parts fit")
    -- BD-1459: a card name shrinks (short name first) to 14 px at the least; only below that it is cut, and it is never drawn wider than the card
    for _, pair in {{"Dimorphodon", "Dimorpho"}, {"Pachycephalosaurus", "Pachy"}, {"Triceratops", "Trike"}, {"Compy", nil}, {"???", nil}} do
        local width = L.cards[1].w - 10
        local text, size, cut = M.cardNameFit(pair[1], pair[2], width, L.cardName)
        check(size >= M.SmallText and size <= L.cardName, tag .. ": card name " .. pair[1] .. " between 14 px and its size")
        check(cut == (M.textWidth(text, size) > width) and (cut == false or size == M.SmallText), tag .. ": card name " .. pair[1] .. " cut only at 14 px")
        if M.textWidth(pair[1], 19) <= width then check(text == pair[1] and size >= 19, tag .. ": a name that fits at 19 px stays whole") end
    end
end
do -- BD-1459: the card-name rule on its own
    local t, s, c = M.cardNameFit("Dimorphodon", "Dimorpho", 200, 22)
    check(t == "Dimorphodon" and s == 22 and c == false, "a roomy card shows the full name at full size")
    t, s, c = M.cardNameFit("Dimorphodon", "Dimorpho", 100, 22)
    check(t == "Dimorpho" and s >= 19 and s <= 22 and c == false, "too long at 19 px: the short name")
    t, s, c = M.cardNameFit("Dimorphodon", "Dimorpho", 70, 22)
    check(t == "Dimorpho" and s >= 14 and s < 19 and c == false and M.textWidth(t, s) <= 70, "the short name shrinks down to 14 px")
    t, s, c = M.cardNameFit("Dimorphodon", "Dimorpho", 35, 22)
    check(t == "Dimorpho" and s == 14 and c == true, "too wide at 14 px: cut (never under 14)")
end
if #fails > 0 then error("sae menus FAILED:\n" .. table.concat(fails, "\n")) end
print("sae menus passed")
'''

# BD-1298: the Potion Shop is built from the element spec of the owner's proposed picture (docs/menu-specs/potion-shop/spec.json,
# tools/menu_spec_check.py compares a Studio capture element by element). Here, offline: SaeMenuRules.PotionSpec carries the SAME boxes
# as spec.json (read below), potionLayout at 720 p puts every element in its box (1.5 %), and at every size the floors hold (19 px text,
# 44 px buttons, 48 px X) with everything inside the window and the screen.
POTION_SPEC = json.loads(read('docs/menu-specs/potion-shop/spec.json'))


def potion_spec_lua():
    e = POTION_SPEC['elements']
    def box(k):
        return '{' + ', '.join(repr(float(v)) for v in e[k]['box']) + '}'
    parts = ', '.join(f'{k} = {box("card*." + k)}' for k in ('name', 'rarity', 'badge', 'art', 'strip', 'price'))
    rail = ', '.join(f'{k} = {box("rail." + k)}' for k in ('featured', 'potions', 'trails', 'auras', 'eggs'))
    return ('local SPEC = {header = %s, title = %s, timer = %s, close = %s, card1 = %s, card2 = %s, card3 = %s, parts = {%s}, rail = {%s}, tol = %s}\n'
            % (box('header'), box('title'), box('timer'), box('close'), box('card1'), box('card2'), box('card3'), parts, rail, POTION_SPEC.get('tolerance_pct', 1.5)))


LUAU_POTION = r'''
local fails = {}
local function check(ok, what) if not ok then table.insert(fails, what) end end
local function near(v, lo, hi) return v >= lo and v <= hi end
local function same(a, b, what) -- two {x, y, w, h} in %, within the spec tolerance
    for i = 1, 4 do if math.abs(a[i] - b[i]) > 0.05 then check(false, what .. ": SaeMenuRules.PotionSpec differs from spec.json") return end end
end
-- SaeMenuRules.PotionSpec = spec.json
local S = M.PotionSpec
same(S.header, SPEC.header, "header") same(S.title, SPEC.title, "title") same(S.timer, SPEC.timer, "timer") same(S.close, SPEC.close, "close")
for i = 1, 3 do same({S.cards.x[i], S.cards.y, S.cards.w[i], S.cards.h}, SPEC["card" .. i], "card" .. i) end
for k, b in SPEC.parts do same(S.card[k], b, "card*." .. k) end
for i, tab in M.PotionRail do local b = SPEC.rail[tab] check(b ~= nil and math.abs(S.rail.x - b[1]) < .05 and math.abs(S.rail.y + (i - 1) * S.rail.pitch - b[2]) < .05 and math.abs(S.rail.w - b[3]) < .05 and math.abs(S.rail.h - b[4]) < .05, "rail." .. tab .. " = spec.json") end
-- 720 p: every element in its spec box (% of the window, card parts % of the card)
local P = M.potionLayout(1280, 720, 0)
local w = P.window
local function pct(r, fw, fh) return {r.x / fw * 100, r.y / fh * 100, r.w / fw * 100, r.h / fh * 100} end
local function inBox(r, b, fw, fh, what)
    local g = pct(r, fw, fh)
    for i = 1, 4 do if math.abs(g[i] - b[i]) > SPEC.tol then check(false, string.format("%s: %s %.1f %% (spec %.1f)", what, ({"x", "y", "w", "h"})[i], g[i], b[i])) end end
end
check(near(w.w / w.h, 1.38, 1.43) and near(w.h / 720, .70, .73), "Potion Shop window 1.40 : 1, 71.7 % H (the picture)")
check(math.abs(w.x + w.w / 2 - 640) <= 1, "Potion Shop centred")
inBox({x = P.headerInset, y = P.headerInset, w = w.w - 2 * P.headerInset, h = P.headerH}, SPEC.header, w.w, w.h, "header")
inBox(P.title, SPEC.title, w.w, w.h, "title")
inBox(P.timer, SPEC.timer, w.w, w.h, "timer")
local closeX = w.w - P.headerInset - math.floor((P.headerH - P.close) / 2) - P.close
inBox({x = closeX, y = P.headerInset + math.floor((P.headerH - P.close) / 2), w = P.close, h = P.close}, SPEC.close, w.w, w.h, "close")
for i = 1, 3 do inBox(P.cards[i], SPEC["card" .. i], w.w, w.h, "card" .. i) end
local c = P.cards[1]
for k, b in SPEC.parts do inBox(P.parts[k], b, c.w, c.h, "card*." .. k) end
for _, tab in M.PotionRail do local s = P.rail[tab] inBox({x = s.x, y = s.y, w = s.w, h = s.h}, SPEC.rail[tab], w.w, w.h, "rail." .. tab) end
-- the owner's words (kid words, no multipliers; a count is fine)
check(M.PotionTitle == "Potions" and M.YoursTitle == "My Potions" and M.DrinkWord == "Drink!", "title Potions; the owned page My Potions with Drink!")
check(M.PotionRail[1] == "featured" and M.PotionRail[2] == "potions" and M.PotionRail[3] == "trails" and M.PotionRail[4] == "auras" and M.PotionRail[5] == "eggs", "rail Featured, Potions, Trails, Auras, Eggs (the picture)")
check(M.kindWord("growth") == "Grow faster!" and M.kindWord("speed") == "Run faster!" and M.kindWord("growth", "Legendary") == "Grow super fast!", "Grow faster! / Run faster! / Grow super fast!")
for kind, word in M.SuperWords do check(not string.find(word, "[%d%%]"), "super kid line without numbers: " .. kind) end
-- BD-1509: two potions of one kind never share a line (Swift Common vs Trail Uncommon both said "Run faster!")
for _, kind in {"speed", "growth", "loot"} do
    local seen = {}
    for _, rarity in {"Common", "Uncommon", "Rare", "Epic", "Legendary"} do
        local word = M.kindWord(kind, rarity)
        check(not seen[word], "one line per strength: " .. kind .. " " .. rarity .. " repeats " .. word)
        check(not string.find(word, "[%d%%]"), "tier kid line without numbers: " .. kind .. " " .. rarity)
        seen[word] = true
    end
end
check(M.kindWord("speed", "Common") == "Run faster!" and M.kindWord("speed", "Uncommon") == "Run even faster!", "Swift: Run faster! / Trail: Run even faster!")
check(M.count(3) == "x3" and M.shortName("Swift Sip") == "Swift" and M.shortName("Titan") == "Titan" and M.lasts(300) == "Lasts 5 min", "x3, short names, Lasts 5 min")
check(M.TimerColour[1] >= 240 and M.TimerColour[2] >= 200 and M.TimerColour[3] < 120, "the timer yellow (the picture)")
-- every size: floors, everything fits, inside the window and the screen
for _, size in {{1280, 720, 0}, {1920, 1080, 0}, {1366, 768, 36}, {1024, 768, 36}, {1274, 423, 58}, {844, 390, 0}, {812, 375, 0}, {667, 375, 0}, {932, 430, 0}, {1180, 820, 36}, {740, 360, 0}, {667, 317, 58}, {844, 332, 58}, {848, 365, 58}} do
    local sw, sh, inset = size[1], size[2], size[3]
    local tag = sw .. "x" .. sh
    local p = M.potionLayout(sw, sh, inset)
    local win, k, q = p.window, p.cards[1], p.parts
    check(win.x >= 0 and win.y >= 0 and win.x + win.w <= sw and win.y + win.h <= sh, tag .. ": window on screen")
    check(k.w >= 120, tag .. ": potion card wide enough for its button")
    check(q.art.h >= 60 and q.art.y >= q.rarity.y + q.rarity.h - 2 and q.art.y + q.art.h <= q.strip.y, tag .. ": the bottle 60+ px between the rarity word and the strip")
    check(q.strip.y + q.strip.h <= q.price.y and q.price.y + q.price.h <= k.h, tag .. ": strip over the button, button inside the card")
    for _, t in {p.titleSize, p.timer.size, q.name.size, q.rarity.size, q.badge.size, q.strip.size, q.price.size} do check(t >= 19, tag .. ": potion text >= 19 px") end
    check(q.price.h >= 44 and p.page.w >= 44 and p.page.h >= 44 and p.close >= 48 and p.close <= p.headerH, tag .. ": buy button, page arrow 44+ px, X 48+ inside the header")
    local cx = win.w - p.headerInset - math.floor((p.headerH - p.close) / 2) - p.close
    for _, pair in {{p.page, p.timer, M.PotionTitle}, {p.pageMine, p.timerMine, M.YoursTitle}} do
        local g, t, word = pair[1], pair[2], pair[3]
        check(g.x >= p.title.x + M.textWidth(word, p.titleSize) and g.y >= p.headerInset and g.y + g.h <= p.headerInset + p.headerH, tag .. ": the page arrow after the title, in the header")
        local half = #M.TimerSample * 0.5 * t.size / 2
        check(t.x + t.w / 2 - half >= g.x + g.w and t.x + t.w / 2 + half <= cx, tag .. ": the timer words between the arrow and the X")
    end
    for i, tab in M.PotionRail do
        local s = p.rail[tab]
        -- BD-1455: a short canvas may shrink the icon (>= MinRailIcon); the tap slot stays 44+ and never runs into the next tab
        check(s.x >= win.w and win.x + s.x + s.w <= sw and win.y + s.y >= 0 and win.y + s.y + s.h <= sh and s.icon >= M.MinRailIcon and s.label >= 19 and s.h >= 44, tag .. ": rail." .. tab .. " right of the window, on screen, tap slot 44+")
        check(s.icon + s.label + 2 <= s.h, tag .. ": rail." .. tab .. " icon and word inside its slot")
        local nxt = M.PotionRail[i + 1]
        if nxt then check(s.y + s.h <= p.rail[nxt].y, tag .. ": rail." .. tab .. " ends above rail." .. nxt .. " (the icon sat on the word above)") end
        if sh >= 600 then check(s.icon >= 44, tag .. ": rail." .. tab .. " icon 44+ on a tall screen") end
    end
end
if #fails > 0 then error("potion shop FAILED:\n" .. table.concat(fails, "\n")) end
print("potion shop passed")
'''


def scan2(src):
    """Source guards of slice 2. src: {key: text} (a mutant changes one of them). Returns the failures."""
    errors = []

    def need(ok, what):
        if not ok:
            errors.append(what)
    shops, screens, potion, index = src['shops'], src['screens'], src['potion'], src['index']
    need(shops.count('MenusSaeFrameEnabled==') == 2 and 'if Config.MenusSaeFrameEnabled==true and require(script.Parent.PotionSaeShop).build(body,{' in shops,  # BD-1457: + the category pages
         'ShopScreens hands the Potion Shop to PotionSaeShop only with the flag on')
    need(screens.count('MenusSaeFrameEnabled==') == 1 and 'if Config.MenusSaeFrameEnabled==true and require(script.Parent.DinoIndexKit).build(body,{' in screens,
         'DinoIndexScreens hands the Dinos page to DinoIndexKit only with the flag on')
    need('DinoIndexKit).build(' in screens and screens.index('DinoIndexKit).build(') < screens.index('IndexTabs).mount(open)'),
         'the kit Index is tried before the old tab bar mounts')
    kit_part = shops.split('PotionSaeShop).build(')[1].split('then return end')[0] if 'PotionSaeShop).build(' in shops else ''
    need('onBuy=function(item) potionChoice.id=item.id open("potionConfirm") end' in kit_part, 'a buy tap opens the purchase confirm (the server decides)')
    need('if buff and buff.expiresAt>workspace:GetServerTimeNow() then open("potionReplace") else transact("usePotion",item.id,false) end' in kit_part,
         'a use tap goes through the old use path (the replace confirm)')
    need('openDetail=function() open("detail") end' in screens and 'close=closeModal}) then return end' in screens and 'closeModal = d.close' in screens,
         'the Index opens the old dino page and closes with Bootstrap close')
    need(',open=open,close=close,notify=notify,' in src['boot'], 'Bootstrap passes its close to the Index screens')
    need('KitWindow.open(body, spec)' in potion and 'KitWindow.open(body, spec)' in index, 'both screens are the kit window')
    need('Menu.potionLayout(w, h, inset)' in potion and 'Menu.indexLayout(w, h, inset, words)' in index, 'both screens take their rects from SaeMenuRules')
    need('ProgressionRules.shopOffers(d.window)' in potion and 'ProgressionRules.shopRemaining(p, d.window, item.id)' in potion, 'the offers and stock come from the shared shop rules')
    need('Kit.potionIconSlot(Slots.Images :: any, item.id, item.kind)' in potion, 'the bound potion pictures')
    need('Menu.lasts(item.duration)' in potion and 'Menu.kindWord(item.kind, item.rarity)' in potion and 'multiplier' not in potion, 'kid words: what it does and how long, never the multiplier')
    need('if ProgressionRules.shopWindow(now) ~= d.window then d.restocked() return end' in potion and 'TimerWords.restockIn(' in potion, 'New in 3 min counts down; a new window redraws')
    # BD-1298: the proposed picture
    need('count = if left > 0 then Menu.count(left) else nil' in potion and potion.count('name = Menu.shortName(item.name)') == 2 and 'Lasts_' not in potion, 'the card: short name, the x3 count, no Lasts line (the picture)')
    need('live.restock = Art.words(window, "Restock", restockWords(d.window), t.x, t.y, t.w, t.h, t.size, 36, Color3.fromRGB(c[1], c[2], c[3]))' in potion,
         'the restock timer in the header, yellow-white')
    need('word = Menu.DrinkWord, grey = false, onPick = function() d.onUse(item) end' in potion and 'state.page = if state.page < pages then state.page + 1 else 1' in potion
         and 'local pages = shopPages + ownPages' in potion, 'drinking stays reachable: the page arrow reaches My Potions with Drink! buttons')
    need('for _, tab in Menu.PotionRail do' in potion and 'tabs = {tab}, words = Menu.PotionRailWords, selected = "potions", icon = railIcon,' in potion
         and 'local RailArt = {trails = "potion_rail_trails", auras = "potion_rail_auras"}' in potion, 'the rail in the picture order with its purple Trails / Auras icons, Potions selected')
    need('mark(holder, id)' in potion, 'SpecId cardN marked (tools/menu_spec_check.py)')
    for sid in ('"window"', '"header"', '"close"', '"title"', '"timer"', 'id .. ".name"', 'id .. ".rarity"', 'id .. ".badge"', 'id .. ".art"', 'id .. ".strip"', 'id .. ".price"', '"rail." .. tab'):
        need(sid + ')' in potion, f'SpecId {sid} marked (tools/menu_spec_check.py)')
    need('Kit2.headerPieces(w, h, stripeAt)' in src['window'] and 'header2(header, spec.colour, headerW, lay.headerH, lay.stripeAt)' in src['window'], 'KitWindow: a screen may place the header stripes')
    need('IndexTabs.lastTab() ~= "dinos" then return false end' in index and 'IndexTabs.choose(tab) d.open("collection")' in index, 'Patterns / Colours keep their own pages (the rail picks the tab)')
    need('d.hero(card, id, rx, ry, render, render, d.bestMutation(id))' in index and 'Preview.add(card, id, "silhouette", CHARCOAL)' in index and 'Color3.fromRGB(32, 33, 39)' in index, 'found dinos are the game preview in colour, the others a silhouette')
    need('if found then rarityWord(d.speciesIndex(id)) else "Common"' in index, 'found dinos on their rarity card, not found on the grey card')
    need('TimerWords.found(unlocked, total)' in index and 'i <= #Config.SpeciesOrder and info(id, false)' in index, 'the bar counts the normal dinos only (secrets apart)')
    need('Config.PatternColourIndexEnabled == true then table.insert(out, tab)' in index, 'Patterns / Colours on the rail only while their pages exist')
    for name in ('potion', 'index'):
        text = src[name]
        need('rbxassetid' not in text and 'BackgroundColor3' not in text and 'Marketplace' not in text and 'PromptProductPurchase' not in text,
             f'{name}: kit pictures only, no colour fills, no ids, no Robux path')
        need('FireServer' not in text and 'InvokeServer' not in text, f'{name}: no remote (the screen modules only call back)')
    need('if not table.find(Kit2.HeaderColours, colour) then return false end' in src['window'] and 'headerCard(header, spec.colour, headerW, lay.headerH)' in src['window'],
         'KitWindow: a colour with no kit 2 strip is the kit 2 card piece, never the green strip')
    need('if spec.content then spec.content(window, lay, holder) end' in src['window'] and 'spec.refresh = redraw' in src['window'], 'KitWindow draws a screen part and redraws in place')
    need('Art.studded(holder, "KitTabTile_" .. tab, Kit2.buttonSlot(false),' in src['rail'] and '        if selected then\n            -- BD-1296' in src['rail'], 'KitRail: the active tab sits on the lime kit tile (every kit screen)')
    need('function W.potionsIn(secondsLeft: number): string' in src['timer'] and 'return "New in " .. UIFormat.duration(secondsLeft)' in src['timer'], 'New potions in 2 min is its own function; the Toybox page keeps restockIn')
    need('if shade and gold=="silhouette" then viewport:SetAttribute("SilhouetteShade",shade) end' in src['preview'], 'the charcoal silhouette is opt-in (the old Index keeps black)')
    need('local fill = if total > 0 then math.floor(B.w * unlocked / total + 0.5) else 0' in index and 'if unlocked > 0 then fill = math.max(fill, B.minFill) end' in index
         and 'piece.ImageColor3 = TRACK' in index, 'the progress fill is exact with a visible minimum, on a darker track')
    need('K.HeaderCards = {cyan = "rare"}' in src['kit2'], 'the cyan header is the kit 2 Rare card piece')
    need('function Tabs.choose(tab: string) lastTab = Index.validTab(tab) end' in src['tabs'], 'IndexTabs.choose keeps the tab valid')
    need('M.PotionSpec = {' in src['rules'] and 'window = {h = 0.717, aspect = 724 / 516, top = 0.161},' in src['rules'] and 'M.Index = {w = 0.50, h = 0.63,' in src['rules'], 'window sizes: the Potion Shop as the proposed picture (BD-1298), the Index docs/246')
    # BD-1459 (Studio QA 2026-12-11 at 667 x 375): zone Index card names fit or are cut inside the card; every rail icon has its word
    zones = src['zones']
    need('Menu.cardNameFit(fullName, if found then Zones.CardNames[id] else nil, w - 10, lay.cardName)' in zones, 'zone Index cards size their names with SaeMenuRules.cardNameFit')
    need('label.TextTruncate = Enum.TextTruncate.AtEnd' in zones and 'c:FindFirstChild("NameDrop")' in zones, 'a card name (and its drop) is cut with "..." inside the card, never past its edge')
    need('lay.iconText > 0' not in zones and 'Art.words(holder, "ZoneIconWord_" .. tab, Menu.ZoneRailWords[tab],' in zones, 'every rail icon of the zone Index has its word at every size')
    longest = re.search(r'M\.ZoneLongest = "([^"]+)"', src['rules'])
    names = re.findall(r'name = "([A-Za-z ]+)"', src['izones'])
    need(longest is not None and names and all(len(n) <= len(longest.group(1)) for n in names), 'SaeMenuRules.ZoneLongest is the longest IndexZones name')
    return errors


MUTANTS = {
    'the Potion Shop hand-over ignores the flag': ('shops', 'if Config.MenusSaeFrameEnabled==true and require(script.Parent.PotionSaeShop)', 'if require(script.Parent.PotionSaeShop)'),
    'the Index hand-over ignores the flag': ('screens', 'if Config.MenusSaeFrameEnabled==true and require(script.Parent.DinoIndexKit)', 'if require(script.Parent.DinoIndexKit)'),
    'a buy tap buys at once': ('shops', 'onBuy=function(item) potionChoice.id=item.id open("potionConfirm") end', 'onBuy=function(item) transact("buyPotion",item.id,false) end'),
    'the card shows the multiplier': ('potion', 'Menu.kindWord(item.kind, item.rarity)', 'tostring(item.multiplier)'),
    'the full catalog name': ('potion', 'key = item.id, rarity = item.rarity, name = Menu.shortName(item.name),', 'key = item.id, rarity = item.rarity, name = item.name,'),
    'the timer leaves the header': ('potion', 'live.restock = Art.words(window, "Restock", restockWords(d.window), t.x, t.y,', 'live.restock = Art.words(window, "Restock", restockWords(d.window), 8, w.h - 30,'),
    'no way to drink': ('potion', 'local pages = shopPages + ownPages', 'local pages = shopPages'),
    'the rail back in the old order': ('potion', 'for _, tab in Menu.PotionRail do', 'for _, tab in FrameRules.RailTabs do'),
    'the cards lose their SpecId': ('potion', 'mark(holder, id)', 'mark(holder, "card")'),
    'the old rail icons': ('potion', 'selected = "potions", icon = railIcon,', 'selected = "potions", icon = Landing.tabIcon,'),
    'the timer never restocks': ('potion', 'if ProgressionRules.shopWindow(now) ~= d.window then d.restocked() return end', 'if false then return end'),
    'the kit Index hides the Patterns page': ('index', 'IndexTabs.lastTab() ~= "dinos" then return false end', 'false then return false end'),
    'not found dinos in colour': ('index', 'if found then rarityWord(d.speciesIndex(id)) else "Common"', 'rarityWord(d.speciesIndex(id))'),
    'the cyan Index header turns green': ('window', 'if not table.find(Kit2.HeaderColours, colour) then return false end', ''),
    'a colour fill in the potion screen': ('potion', 'local M = {}', 'local M = {}\nlocal _x = Instance.new("Frame") _x.BackgroundColor3 = Color3.new(1, 0, 0)'),
    'the active rail tab loses its tile': ('rail', '        if selected then\n            -- BD-1296', '        if false then\n            -- BD-1296'),
    'the progress fill rounds up to a square': ('index', 'local fill = if total > 0 then math.floor(B.w * unlocked / total + 0.5) else 0', 'local fill = math.max(B.h, math.floor(B.w * unlocked / total + 0.5))'),
    'one found dino shows no fill': ('index', 'if unlocked > 0 then fill = math.max(fill, B.minFill) end', ''),
    'the Index window at shop size': ('rules', 'M.Index = {w = 0.50, h = 0.63,', 'M.Index = {w = 0.58, h = 0.67,'),
    'BD-1459: a zone card name runs past the card': ('zones', 'label.TextTruncate = Enum.TextTruncate.AtEnd', 'label.TextTruncate = Enum.TextTruncate.None'),
    'BD-1459: the old card-name rule (19 px or clip)': ('zones', 'Menu.cardNameFit(fullName, if found then Zones.CardNames[id] else nil, w - 10, lay.cardName)', 'fullName, FrameRules.fitSize(fullName, w - 10, lay.cardName)'),
    'BD-1459: the rail words only on a wide screen': ('zones', 'Art.words(holder, "ZoneIconWord_" .. tab,', 'if lay.iconText > 0 then end Art.words(holder, "ZoneIconWord_" .. tab,'),
}
LUAU_MUTANTS = {
    'the potion window back at 1.85 : 1': ('window = {h = 0.717, aspect = 724 / 516,', 'window = {h = 0.717, aspect = 1.85,'),
    'the bottle box drifts from the spec': ('art = {24.0, 27.0, 52.0, 38.0}', 'art = {24.0, 27.0, 52.0, 28.0}'),
    'the count in the middle': ('badge = {84.0, 21.0, 13.0, 5.4}', 'badge = {44.0, 21.0, 13.0, 5.4}'),
    'the buy button under 44 px': ('    price.h = math.max(M.MinTap, price.h)\n', ''),
    'the timer back at the left': ('timer = {55.6, 9.2, 20.7, 4.9}', 'timer = {25.6, 9.2, 20.7, 4.9}'),
    'the rail off a narrow screen': ('    if winW > maxW then winW = maxW', '    if false then winW = maxW'),
    'the page arrow over the timer': ('local left, right = page.x + page.w + 6, closeX - 6', 'local left, right = page.x - 60, closeX - 6'),
    'the long name': ('function M.shortName(name: string): string return string.match(name, "^(%S+)") or name end', 'function M.shortName(name: string): string return name end'),
    'Legendary growth with a number': ('growth = "Grow super fast!"', 'growth = "x2 Growth"'),
    'kid line with a number': ('growth = "Grow faster!"', 'growth = "+40% growth"'),
    'BD-1509: Trail says Run faster! again': ('speed = "Run even faster!"', 'speed = "Run faster!"'),
    'BD-1509: tier words ignored': ('    if tier and tier[kind] then return tier[kind] end\n', ''),
    'the Index panel at 40 %': ('panel = 0.28,', 'panel = 0.40,'),
    'the rail inside the window': ('local x = win.x + win.w + math.max(6, round(w * 0.0125))', 'local x = win.x + win.w - 40'),
    'text under 19 px on a phone': ('local function text(capPct: number, fh: number): number return math.max(M.MinText,', 'local function text(capPct: number, fh: number): number return math.max(12,'),
    'the zone buttons inside the window': ('local railX = win.x + winW + railGap', 'local railX = win.x + winW - 60'),
    'the zones title not bigger': ('local titleSize = math.clamp(round(h * 0.063), 30, 46)', 'local titleSize = math.clamp(round(h * 0.053), 26, 40)'),
    'the potion rail keeps the picture pitch (icons over the words)': ('local railPitch = math.max(round(S.rail.pitch / 100 * winH), railSlotH + 2)', 'local railPitch = round(S.rail.pitch / 100 * winH)'),
    'the potion rail runs off a short screen': ('    if (railCount - 1) * railPitch + railSlotH > railRoom then\n', '    if false then\n'),
    'the potion rail icon fills the slot': ('math.min(math.max(M.MinTap, first.h - railLabel - 2), railSlotH - railLabel - 2))', 'math.max(M.MinTap, first.h - railLabel - 2))'),
    'the CLAIM button under 44 px':('local rButton = math.max(M.MinTap, round(h * 0.062))', 'local rButton = round(h * 0.05)'),
    'BD-1459: no rail words on a phone': ('local iconText = if narrow then M.SmallText else M.MinText', 'local iconText = if narrow then 0 else M.MinText'),
    'BD-1459: card names under 14 px': ('    size = fit(text, M.SmallText)\n', '    size = fit(text, 10)\n'),
    'BD-1459: the full name squeezed before the short name': ('local size = fit(full, M.MinText)', 'local size = fit(full, M.SmallText)'),
    'BD-1459: wide zone buttons on a phone (cards under 44 px)': ('local zoneW = if narrow then math.max(88,', 'local zoneW = if false then math.max(88,'),
}


FRAME_MUTANTS = {  # BD-1455, applied to src/shared/SaeFrameRules.luau
    'the shop rail never squeezes (Potions off the bottom)': ('    local squeezed = railH > guiH - 8\n', '    local squeezed = false\n'),
    'the squeezed rail keeps its 44 px icons': ('        icon = math.max(R.MinRailIcon, slotH - labelSize - 2)\n', ''),
}


SHOP_PAGE_MUTANTS = {  # BD-1457, applied to src/shared/SaeFrameRules.luau; the slice 1 Luau checks must fail
    'a trail above the level can be bought': ('            elseif tab == "trails" and (item.level or 1) > (d.level or 1) then "locked" else "buy"', '            else "buy"'),
    'four cards a page': ('R.PerPage = 3', 'R.PerPage = 4'),
    'the worn card says Wear': ('    if entry.state == "equipped" then return "Wearing" end\n', ''),
    'a free trail shows a 0 price': ('price = if state == "buy" and type(item.price) == "number" and item.price > 0 then item.price else nil', 'price = if state == "buy" then item.price else nil'),
    'the page arrow on the X': ('    return {x = closeX - 8 - R.MinTap,', '    return {x = closeX - 8,'),
}


def shop_page_mutants(runner):
    frame = read('src/shared/SaeFrameRules.luau')
    kit2 = '(function()\n' + read('src/shared/ShopKit2.luau').replace('export type', 'type') + '\nend)()\n'
    survived = []
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / 'sae_frame_mutant.luau'
        for name, (old, new) in SHOP_PAGE_MUTANTS.items():
            assert old in frame, f'shop page mutant {name!r}: the text is not in SaeFrameRules'
            bad = '(function()\n' + frame.replace(old, new, 1).replace('export type', 'type') + '\nend)()\n'
            path.write_text('local R=' + bad + 'local K=' + kit2 + LUAU, encoding='utf-8')
            r = subprocess.run([runner, str(path)], capture_output=True, text=True, encoding='utf-8')
            if r.returncode == 0 and 'sae frame passed' in r.stdout:
                survived.append(name)
    if survived:
        print('sae frame: SHOP PAGE MUTANTS SURVIVED:\n' + '\n'.join(survived))
        return False
    print(f'sae frame: {len(SHOP_PAGE_MUTANTS)} shop page mutants caught')
    return True


def run_luau2(runner, rules_text):
    out = ''
    with tempfile.TemporaryDirectory() as tmp:
        for name, body, word in (('sae_menus', LUAU2, 'sae menus passed'), ('potion_shop', potion_spec_lua() + LUAU_POTION, 'potion shop passed')):  # BD-1298
            path = Path(tmp) / (name + '.luau')
            path.write_text('local M=(function()\n' + rules_text.replace('export type', 'type') + '\nend)()\n' + body, encoding='utf-8')
            result = subprocess.run([runner, str(path)], capture_output=True, text=True, encoding='utf-8')
            out += result.stdout + result.stderr
            if result.returncode != 0 or word not in result.stdout:
                return False, out
    return True, out


def slice2(runner, mutants=True):
    src = {k: read(v) for k, v in SLICE2.items()}
    errors = scan2(src)
    ok, out = run_luau2(runner, src['rules'])
    if not ok:
        errors.append('SaeMenuRules: ' + out.strip())
    if errors:
        print('sae menus FAILED:\n' + '\n'.join(errors))
        return False
    print('sae menus passed (source + numbers)')
    if not mutants:
        return True
    survived = []
    for name, (key, old, new) in MUTANTS.items():
        assert old in src[key], f'mutant {name!r}: the text is not in {SLICE2[key]}'
        bad = dict(src)
        bad[key] = src[key].replace(old, new, 1)
        if not scan2(bad) and run_luau2(runner, bad['rules'])[0]:
            survived.append(name)
    for name, (old, new) in LUAU_MUTANTS.items():
        assert old in src['rules'], f'mutant {name!r}: the text is not in SaeMenuRules'
        if run_luau2(runner, src['rules'].replace(old, new, 1))[0]:
            survived.append(name)
    if survived:
        print('sae menus: MUTANTS SURVIVED (the checks did not catch them):\n' + '\n'.join(survived))
        return False
    print(f'sae menus: {len(MUTANTS) + len(LUAU_MUTANTS)} mutants caught')
    return True


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--runner', required=True)
    parser.add_argument('--no-mutants', action='store_true')
    args = parser.parse_args()
    scan()
    measure()
    if not args.no_mutants and not shop_page_mutants(args.runner):  # BD-1457
        sys.exit(1)
    if not slice2(args.runner, not args.no_mutants):
        sys.exit(1)
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / 'sae_frame.luau'
        def module(rel):
            return '(function()\n' + read(rel).replace('export type', 'type') + '\nend)()\n'
        path.write_text('local R=' + module('src/shared/SaeFrameRules.luau') + 'local K=' + module('src/shared/ShopKit2.luau') + LUAU, encoding='utf-8')
        result = subprocess.run([args.runner, str(path)], capture_output=True, text=True, encoding='utf-8')
        print(result.stdout, end='')
        if result.returncode or 'passed' not in result.stdout:
            print(result.stderr)
            sys.exit(1)
        # BD-1455: the Crystal Shop rail on a short canvas (Studio 667 x 375 under the top bar: Potions ran off the bottom)
        if not args.no_mutants:
            frame = read('src/shared/SaeFrameRules.luau')
            survived = []
            for name, (old, new) in FRAME_MUTANTS.items():
                assert old in frame, f'frame mutant {name!r}: the text is not in SaeFrameRules'
                bad = '(function()\n' + frame.replace(old, new, 1).replace('export type', 'type') + '\nend)()\n'
                path.write_text('local R=' + bad + 'local K=' + module('src/shared/ShopKit2.luau') + LUAU, encoding='utf-8')
                r = subprocess.run([args.runner, str(path)], capture_output=True, text=True, encoding='utf-8')
                if r.returncode == 0 and 'passed' in r.stdout:
                    survived.append(name)
            if survived:
                print('sae frame: MUTANTS SURVIVED:\n' + '\n'.join(survived))
                sys.exit(1)
            print(f'sae frame: {len(FRAME_MUTANTS)} rail mutants caught')
