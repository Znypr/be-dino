--!strict
-- BD-1528 (OWNER 2026-12-14 "add the 5 new menus", menu 5: Sell Dinos; Config.SellDinosEnabled, off by default): the PURE rules of selling
-- dinos for crystals. No Roblox APIs: plain numbers and tables, so tools/verify_sell_dinos.py runs this same file in the pinned Luau runner.
-- Used by server/ProfileSell (the one stored transaction: it builds `ctx` from the STORED profile and trusts nothing the client says) and by
-- client/SellWindow (price words, which card cannot be picked).
-- PROVISIONAL (the owner was not asked about the price): a dino sells for its pen income per minute x PriceFactor (Shared/PenRules).
local Pen = require(script.Parent.PenRules)

local R = {}

R.PriceFactor = 5 -- PROVISIONAL: crystals per crystal-a-minute of pen income
R.MaxPerSale = 40 -- one sale never holds more dinos than this (the server refuses a longer list)
R.MaxIdLength = 120 -- the same bound as the other dino remotes (FusionService, PenService)

-- Kid words (short). `text(status)` is what the window shows for a refusal.
R.Words = {
    Title = "Sell Dinos", Empty = "Tap dinos to sell", Clear = "Clear", Sell = "Sell", Sure = "Sure?", Button = "Sell",
    InPen = "In pen", Riding = "Riding", Locked = "Locked", Picked = "SELL",
}
R.Texts = {
    bad_request = "Pick fewer dinos.",
    duplicate = "Pick each dino once.",
    not_owned = "You do not have that dino.",
    in_pen = "A dino in your pen stays.",
    equipped = "You ride that dino!",
    locked = "That dino is locked.",
    last_dino = "Keep at least one dino!",
    rate_limited = "Wait a bit, then try again.",
    disabled = "Selling is not open yet.",
}

function R.statusText(status: any): string
    local text = if type(status) == "string" then R.Texts[status] else nil
    return text or "Could not sell. Try again."
end

-- "N picked" / the empty line, and the Sell button words (crystal total shown by the button's icon).
function R.pickedText(n: number): string
    if n <= 0 then return R.Words.Empty end
    return string.format("%d picked", n)
end
function R.soldText(n: number, total: number): string
    return string.format("Sold %d for %d crystals!", n, total)
end

-- The price of ONE dino: {rarity = rank, sizeTag?, big?, shiny?, mutationId?, stage?} (the PenRules.income table) x PriceFactor.
function R.price(dino: any): number
    return Pen.income(dino) * R.PriceFactor
end

-- Why a card cannot be picked, for the window ("In pen" / "Riding" / "Locked"), or nil. The server re-checks all of it.
function R.blocked(d: any, equippedId: any): string?
    if type(d) ~= "table" then return R.Words.Locked end
    if d.inPen == true then return R.Words.InPen end
    if equippedId ~= nil and d.instanceId == equippedId then return R.Words.Riding end
    if d.locked == true or d.favorited == true or (type(d.auraCount) == "number" and d.auraCount > 0) or (type(d.trailCount) == "number" and d.trailCount > 0) then
        return R.Words.Locked
    end
    return nil
end

local function finite(n: any): boolean
    return type(n) == "number" and n == n and n > -math.huge and n < math.huge
end

-- ids must be a plain array of 1..MaxPerSale strings of 1..MaxIdLength characters (no holes, no extra keys, no NaN).
local function shapeOk(ids: any): boolean
    if type(ids) ~= "table" then return false end
    local n = #ids
    if n < 1 or n > R.MaxPerSale then return false end
    local count = 0
    for key, id in ids do
        count += 1
        if type(key) ~= "number" or not finite(key) or key % 1 ~= 0 or type(id) ~= "string" or #id < 1 or #id > R.MaxIdLength then return false end
    end
    return count == n
end

-- The whole sale check. ctx comes from the STORED profile:
--   owned     {[id] = dino} every dino the player owns (the PenRules.income table plus nothing else is read)
--   penned    {[id] = true} dinos in (or picked for) the pens
--   marked    {[id] = true} locked / favourite / owns an aura or trail (a sale would lose a paid look)
--   equipped  {[id] = true} the exact dino that is ridden and may never go (e.g. the equipped caught copy)
--   keepOne   {{id, ...}} groups of which at least ONE must stay (every copy that is "the ridden dino": equip is by look, not by copy)
--   ownedCount  how many dinos the player owns in all
-- Returns ok, status, total (crystals) , sorted ids sold. status when not ok: bad_request, duplicate, not_owned, in_pen, locked, equipped,
-- last_dino. Nothing is changed here.
function R.check(ids: any, ctx: any): (boolean, string, number, {string})
    if type(ctx) ~= "table" or type(ctx.owned) ~= "table" or not finite(ctx.ownedCount) then return false, "bad_request", 0, {} end
    if not shapeOk(ids) then return false, "bad_request", 0, {} end
    local seen: {[string]: boolean} = {}
    for _, id in ids do
        if seen[id] then return false, "duplicate", 0, {} end
        seen[id] = true
    end
    local total = 0
    local list: {string} = {}
    for _, id in ids do
        local dino = ctx.owned[id]
        if type(dino) ~= "table" then return false, "not_owned", 0, {} end
        if type(ctx.penned) == "table" and ctx.penned[id] == true then return false, "in_pen", 0, {} end
        if type(ctx.equipped) == "table" and ctx.equipped[id] == true then return false, "equipped", 0, {} end
        if type(ctx.marked) == "table" and ctx.marked[id] == true then return false, "locked", 0, {} end
        local price = R.price(dino)
        if not finite(price) or price < 1 then return false, "bad_request", 0, {} end
        total += price
        table.insert(list, id)
    end
    for _, group in (if type(ctx.keepOne) == "table" then ctx.keepOne else {}) do
        local left = 0
        for _, id in group do if ctx.owned[id] ~= nil and not seen[id] then left += 1 end end
        if left < 1 and #group > 0 then return false, "equipped", 0, {} end
    end
    if ctx.ownedCount - #list < 1 then return false, "last_dino", 0, {} end
    if not finite(total) then return false, "bad_request", 0, {} end
    table.sort(list)
    return true, "ok", total, list
end

return R
