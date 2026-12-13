--!strict
-- BD-1527 (owner 2026-12-14, "add the 5 new menus to the game"): the rows, tiles, words and layout of the My Effects window
-- (Config.KitMenusV2Enabled, off by default). Pure: no Instances, nothing stored or sent. The window is client/EffectsWindow.
-- The game has two effect kinds you can switch: AURA (ProgressionConfig.Auras, +% Growth) and TRAIL (ProgressionConfig.Trails, +% Speed).
-- The mock's Footsteps / Finisher / Teleport rows do not exist in the game, so they are not here. Equipping goes through the SAME shop
-- actions the shop pages send (equipAura / equipTrail through ProgressionAction); with Config.PerDinoCosmeticsEnabled the server binds the
-- choice to the dino you play, with the same request. A tile you do not own is locked: dark veil and the yellow word "Shop", a tap opens the shop page.
local R = {}

R.Title = "My Effects"
R.OffWord = "Off"
R.OnWord = "ON"
R.ShopWord = "Shop"
R.RarityOrder = {"Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic"}

-- The only actions this window may send (the existing ones; no new remote, no new rule).
R.Actions = {equipAura = true, equipTrail = true}

-- One row per kind: its title, the shop action that equips it, the shop page a locked tile opens, the ProgressionConfig list.
R.Kinds = {
    {kind = "aura", title = "Aura", action = "equipAura", shopTab = "auras", list = "Auras", iconPrefix = "aura_"},
    {kind = "trail", title = "Trail", action = "equipTrail", shopTab = "trails", list = "Trails", iconPrefix = "trail_"},
}

function R.enabled(config: any): boolean
    return typeof(config) == "table" and config.KitMenusV2Enabled == true
end

function R.rank(rarity: any): number
    return table.find(R.RarityOrder, rarity) or 1
end

local function percent(multiplier: any): number
    return if typeof(multiplier) == "number" then math.floor((multiplier - 1) * 100 + 0.5) else 0
end

-- "+15% Growth" (aura) / "+2% Speed" (trail); "" when it adds nothing (the white starter trail).
function R.perk(kind: string, item: any): string
    local p = percent(if kind == "aura" then item.growth else item.speed)
    if p <= 0 then return "" end
    return string.format("+%d%% %s", p, if kind == "aura" then "Growth" else "Speed")
end

-- The tiles of one row: Off first, then every item of the game in its own order.
-- state: "on" (this one is chosen), "owned", "locked" (not owned: veil + "Shop"). owned = {[id] = true}, equippedId = "" for none.
function R.tiles(spec: any, items: {any}, owned: any, equippedId: any): {any}
    local chosen = if typeof(equippedId) == "string" then equippedId else ""
    local owns = if typeof(owned) == "table" then owned else {}
    local out = {{id = "", off = true, name = R.OffWord, perk = "", rank = 0, state = if chosen == "" then "on" else "owned", icon = nil}}
    for _, item in items do
        local own = owns[item.id] == true
        local state = if not own then "locked" elseif chosen == item.id then "on" else "owned"
        table.insert(out, {id = item.id, off = false, name = item.name, perk = R.perk(spec.kind, item), rank = R.rank(item.rarity), state = state,
            icon = spec.iconPrefix .. item.id})
    end
    return out
end

-- What a tap does: {open = "shop", tab} for a locked tile, {action, id} to equip (Off sends the empty id, as the shop does), nil for the
-- tile that is already chosen (nothing changes).
function R.tap(spec: any, tile: any): any?
    if tile.state == "locked" then return {open = "shop", tab = spec.shopTab} end
    if tile.state == "on" then return nil end
    return {action = spec.action, id = tile.id}
end

-- One size for every tile name of a row (an even look): the longest word must fit the tile in two lines.
function R.nameSize(tiles: {any}, tileW: number): number
    local longest = 1
    for _, t in tiles do
        for word in string.gmatch(t.name, "%S+") do longest = math.max(longest, #word) end
    end
    return math.clamp(math.floor((tileW - 8) / (longest * 0.62)), 10, 17)
end

function R.canvasWidth(count: number, tile: any): number
    return count * tile.w + math.max(0, count - 1) * tile.gap
end

-- The window layout for a screen of this size (pixels). Two rows; the tiles scroll sideways.
function R.layout(sw: number, sh: number, rows: number): any
    local pw = math.clamp(math.floor(sw - 24), 260, 640)
    local ph = math.clamp(math.floor(sh - 24), 240, 400)
    local pad = 12
    local headerH = math.clamp(math.floor(ph * 0.14), 38, 54)
    local labelH = 24
    local rowH = math.floor((ph - headerH - pad * (rows + 1)) / rows)
    local tileH = rowH - labelH - 4
    local tileW = math.clamp(math.floor(tileH * 0.95), 64, 112)
    local out = {
        panel = {x = math.floor((sw - pw) / 2), y = math.floor((sh - ph) / 2), w = pw, h = ph},
        headerH = headerH, pad = pad, rows = {}, tile = {w = tileW, h = tileH, gap = 8},
        text = {title = math.clamp(math.floor(headerH * 0.5), 18, 26), row = math.clamp(math.floor(labelH * 0.8), 14, 18), perk = math.clamp(math.floor(tileH * 0.13), 10, 14)},
    }
    for i = 1, rows do
        local y = headerH + pad + (i - 1) * (rowH + pad)
        table.insert(out.rows, {label = {x = pad, y = y, w = pw - 2 * pad, h = labelH}, strip = {x = pad, y = y + labelH + 4, w = pw - 2 * pad, h = tileH}})
    end
    return out
end

return R
