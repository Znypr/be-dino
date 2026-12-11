--!strict
-- BD-267: one pure rule for how a shop card looks and reads: Normal / Owned / Sold out (+ Locked).
-- Sold out and Owned are calm: grey or soft, no red, no countdown pressure (docs/72, docs/103).
-- The client component (src/client/ShopCard.luau) only applies what this returns. Tested by tools/verify_odds_copy.py.
local State = {}
State.Normal, State.Owned, State.SoldOut, State.Locked = "normal", "owned", "soldOut", "locked"

-- info: {owned: boolean?, left: number? (stock; nil = unlimited), levelNeeded: number?, level: number?}
function State.kind(info): string
    if info.owned == true then return State.Owned end
    if info.left ~= nil and info.left <= 0 then return State.SoldOut end
    if info.levelNeeded ~= nil and (info.level or 0) < info.levelNeeded then return State.Locked end
    return State.Normal
end

-- BD-1129: the sold-out caption is "Back later!" (the button already says SOLD OUT); "Sold out. Back later!" was cut after "Back" on a potion card at 516 px (docs/205 picture 437).
-- priceText: e.g. "30 Crystals". Returns look = {kind, dim, caption, buttonText, active, tone}
-- tone: "price" (gold) | "calm" (soft grey)
function State.look(info, priceText: string)
    local kind = State.kind(info)
    if kind == State.Owned then
        return {kind = kind, dim = false, caption = "Owned", buttonText = info.ownedButton or "OWNED", active = info.ownedActive == true, tone = "calm"}
    elseif kind == State.SoldOut then
        return {kind = kind, dim = true, caption = "Back later!", buttonText = "SOLD OUT", active = false, tone = "calm"}
    elseif kind == State.Locked then
        return {kind = kind, dim = true, caption = "Level " .. tostring(info.levelNeeded), buttonText = "LEVEL " .. tostring(info.levelNeeded), active = true, tone = "calm"}
    end
    local caption = priceText
    if info.left ~= nil then caption = priceText .. "  " .. tostring(info.left) .. " left" end
    return {kind = kind, dim = false, caption = caption, buttonText = info.buyButton or "BUY", active = true, tone = "price"}
end

-- BD-546: what the Crystals tab shows. While Config.CrystalPacksEnabled is not exactly true (the same test the server uses) the tab shows ONE
-- friendly "Coming soon" card and no R$ price button at all: a child must not see a price button they cannot use. The pack grid
-- (and every R$ button) exists only in the "packs" view.
State.PacksView, State.SoonView = "packs", "comingSoon"
State.SoonTitle, State.SoonLine = "Coming soon!", "Crystal packs are on the way."
-- BD-1479 (HudV3InventoryEnabled): the HUD crystals "+" lands on this page; while packs are off it says how to EARN crystals (never a price).
function State.earnCard(pensOn: boolean): (string, string)
    if pensOn then return "Earn crystals!", "Dinos in your pen earn crystals." end
    return "Earn crystals!", "Play runs to earn crystals."
end
function State.packsView(enabled: any): string
    return if enabled == true then State.PacksView else State.SoonView
end

-- BD-430: with packs on, a pack button always says something useful. A known price is shown ("R$ 99"); an unknown price says "Price soon"
-- instead of nothing. Only the "packs" view (packsView) draws these buttons.
function State.packButton(price: number?): string
    if type(price) == "number" and price > 0 then return "R$ " .. tostring(price) end
    return "Price soon"
end

return State
