--!strict
-- BD-1534 (owner 2026-12-14, shop test v2): the pure rules behind the Quests window and its HUD button (client/QuestsWindow, client/QuestsButton,
-- Config.QuestsV2Enabled) and the kit window FIT BAND (client/KitWindow, Config.CardsV2Enabled). No requires, no Instances, no services, no clock:
-- the screens pass the SERVER view (ObjectiveAction {action = "view"}, the same data the old Tasks panel reads) and get back what to draw.
-- Quests are the game's REAL objectives (Shared/ObjectiveConfig through the server view): this module only picks and words them; every number
-- it shows is a field of the view and no reward is ever invented (the "finish all" row is progress only; there is no bonus in the data).
-- Exercised by tools/verify_quests_v2.py.
local M = {}

M.Max = 5 -- the HUD bar reads n/5 (Ride a Dino's "0/5")
M.Title = "Quests"
M.BonusWords = "Finish all"
M.AllDone = "All done!"
M.Empty = "New quests soon!"

local function whole(n: any): number
    return math.max(0, math.floor(tonumber(n) or 0))
end

export type Row = {id: string, name: string, group: string, progress: number, goal: number, fraction: number,
    crystals: number, xp: number, claimed: boolean, claimable: boolean, state: string}

local function describe(raw: any, group: string): Row
    local goal = math.max(1, whole(raw.goal))
    local progress = math.min(whole(raw.progress), goal)
    local reward = if type(raw.reward) == "table" then raw.reward else {}
    local claimed = raw.claimed == true
    local claimable = not claimed and (raw.done == true or progress >= goal)
    return {id = tostring(raw.id), name = tostring(raw.name or ""), group = group, progress = if claimed then goal else progress, goal = goal,
        fraction = if claimed then 1 else progress / goal, crystals = whole(reward.crystals), xp = whole(reward.xp),
        claimed = claimed, claimable = claimable, state = if claimed then "done" elseif claimable then "claim" else "open"}
end

-- The quests of a server view, at most M.Max: the tutorial task while there is one (it teaches the game), then the daily goals, the short
-- ones and the carried ones. Claimed rows STAY (a "Done!" row, counted in the bar) until the server drops them. Bad input = no rows.
function M.rows(view: any): {Row}
    local out: {Row} = {}
    if type(view) ~= "table" then return out end
    local seen: {[string]: boolean} = {}
    local function add(raw: any, group: string)
        if #out >= M.Max or type(raw) ~= "table" or type(raw.id) ~= "string" or seen[raw.id] then return end
        seen[raw.id] = true
        table.insert(out, describe(raw, group))
    end
    if type(view.tutorial) == "table" then add(view.tutorial, "tutorial") end
    for _, group in {"daily", "short", "carry"} do
        local list = (view :: any)[group]
        if type(list) == "table" then
            for _, raw in list do add(raw, group) end
        end
    end
    return out
end

-- The bar's total: M.Max until the server has answered (an empty list reads 0/5), else the rows there are.
function M.total(rows: {Row}): number
    return if #rows == 0 then M.Max else #rows
end

-- The HUD button: "done/total" for the bar, the fraction, and the red "!" (only while something can be claimed: UI one job).
function M.summary(rows: {Row}): {done: number, total: number, fraction: number, claimable: number, badge: boolean, words: string}
    local done, claimable = 0, 0
    for _, r in rows do
        if r.claimed or r.claimable then done += 1 end
        if r.claimable then claimable += 1 end
    end
    local total = M.total(rows)
    return {done = done, total = total, fraction = math.clamp(done / total, 0, 1), claimable = claimable, badge = claimable > 0,
        words = tostring(done) .. "/" .. tostring(total)}
end

-- The "finish all" row: progress of the CLAIMED rows against all of them. No reward (the data has none).
function M.bonus(rows: {Row}): {have: number, goal: number, fraction: number, complete: boolean, words: string, count: string}
    local have = 0
    for _, r in rows do if r.claimed then have += 1 end end
    local goal = M.total(rows)
    local complete = #rows > 0 and have >= #rows
    return {have = have, goal = goal, fraction = math.clamp(have / goal, 0, 1), complete = complete,
        words = if complete then M.AllDone else (M.BonusWords .. " " .. tostring(goal)), count = tostring(have) .. "/" .. tostring(goal)}
end

-- "n/goal" on a row's bar.
function M.count(row: Row): string
    return tostring(row.progress) .. "/" .. tostring(row.goal)
end

-- The row's button word and look: "Claim!" green, "Done!" grey (paid), grey "Claim!" while the goal is open.
function M.button(row: Row, busy: boolean): {word: string, ready: boolean}
    if row.claimed then return {word = "Done!", ready = false} end
    if row.claimable and busy then return {word = "...", ready = false} end
    return {word = "Claim!", ready = row.claimable}
end

-- "+25" (crystals); the xp is kept out of the row (the rows have room for one reward chip).
function M.reward(row: Row): string
    return "+" .. tostring(row.crystals)
end

-- Which clock the header shows: the soonest reset of the groups with a row here (the tutorial has none). nil = none to show.
function M.resetSeconds(view: any, rows: {Row}): number?
    if type(view) ~= "table" then return nil end
    local best: number? = nil
    for _, r in rows do
        local key = if r.group == "daily" then "dailyResetsIn" elseif r.group == "short" or r.group == "carry" then "shortResetsIn" else nil
        local v = if key then tonumber((view :: any)[key]) else nil
        if v ~= nil and (best == nil or v < best) then best = v end
    end
    return best
end

-- docs/72: short words, no "5m 0s". seconds already counted down by the caller.
function M.resetWords(seconds: any): string
    local s = tonumber(seconds)
    if s == nil or s ~= s then return "" end
    if s <= 60 then return "New soon" end
    local minutes = math.ceil(s / 60)
    if minutes < 60 then return "New in " .. tostring(minutes) .. " min" end
    return "New in " .. tostring(math.ceil(s / 3600)) .. " h"
end

-- ---------------------------------------------------------------- window fit band (Config.CardsV2Enabled)
-- OWNER 2026-12-14 "the cards look bad": a kit window runs past the hotbar's top. Rule: every kit window sits in the band between the top bar and
-- the hotbar with a 10 px gap, never taller than the band. A window that SCROLLS keeps its natural width and only gets shorter (a height cap on
-- an aspect-locked window once shrank the shop's width too and cut its mini cards); the others are laid out again in the band.
M.Fit = {TopBar = 60, Gap = 10, MinBand = 200}

-- guiH: the ScreenGui's height; inset: the top bar above the ScreenGui when it does not ignore the inset; hotbarTop: the top of the hotbar in
-- ScreenGui px (nil = no hotbar on screen). Returns the band {y, h} in ScreenGui px.
function M.fitBand(guiH: number, inset: number, hotbarTop: number?): {y: number, h: number}
    local top = math.max(0, M.Fit.TopBar - math.max(0, inset))
    local bottom = (if hotbarTop ~= nil then math.min(hotbarTop, guiH) else guiH) - M.Fit.Gap
    return {y = top, h = math.max(M.Fit.MinBand, bottom - top)}
end

-- The top of the hotbar from its slots' rects (ScreenGui px); nil when there are none.
function M.hotbarTop(slots: {{y: number, h: number}}): number?
    local top: number? = nil
    for _, s in slots do
        if s.h > 0 and (top == nil or s.y < top) then top = s.y end
    end
    return top
end

-- What to do with a window at win ({x, y, w, h} in ScreenGui px): "keep" (it is in the band already: nothing changes), "shorten" (a scrolling
-- window: same width, height capped to the band, centred in it) or "relayout" (draw it again for the band's height). y / h = the new top and
-- height for "shorten".
function M.fitPlan(win: {x: number, y: number, w: number, h: number}, band: {y: number, h: number}, scrolls: boolean): {mode: string, y: number, h: number}
    if win.y >= band.y and win.y + win.h <= band.y + band.h then return {mode = "keep", y = win.y, h = win.h} end
    if scrolls then
        local h = math.min(win.h, band.h)
        return {mode = "shorten", y = band.y + math.floor((band.h - h) / 2), h = h}
    end
    return {mode = "relayout", y = band.y, h = band.h}
end

return M
