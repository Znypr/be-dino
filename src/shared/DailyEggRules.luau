--!strict
-- BD-1173 (docs/221 row 14, docs/research/2026-11-10-yt-and-game-design-research.md W2/B10/B16/B20; absorbs BD-1197): the gentle daily free egg.
-- Once per UTC day (server clock, os.time) a player may claim ONE free egg: the same common egg the Crystal Shop sells (one-egg species odds, clear
-- weather), so no new item. A daily streak counts the days in a row with a claim; ONE free streak freeze is used by itself when exactly one day was
-- missed, so a child is not punished for one day off. Two or more missed days start again at day 1 (with a fresh freeze). A used freeze refills after
-- FreezeRefillDays more claim days. Streak repair is NEVER sold (docs/221 row 14 standing rule): there is no Robux, no paid line, no item here.
-- Pure rules, no Roblox services: the server applies them inside its profile transaction (ProfileDailyEgg), the client only shows the words
-- (DailyEggCue); tools/verify_daily_egg.py drives day boundaries, missed day + freeze, two missed days, the clock going backwards and a double claim.
-- Stored (additive, created by the first claim only): profile.dailyEgg = {day = whole UTC days since 1970, streak, freezes, refill}.
local R = {}

R.DaySeconds = 86400 -- one UTC day: a day starts at 00:00 UTC for every player (one rule, no time zones to trust from a client)
R.FreezeMax = 1 -- free streak freezes a player can hold
R.FreezeRefillDays = 7 -- PROVISIONAL (docs/221 names no number): a used freeze comes back after this many more claim days
R.MaxStreak = 9999 -- structural ceiling of the stored streak
R.MaxDay = 200000 -- structural ceiling of a stored day number (the year 2517); larger = not our shape, never touched
R.MaxOffers = 3 -- the client offers the egg at most this many times per join (at join and after a run), never nags
R.WorldWaitSeconds = 20 -- the first offer waits for the world (the loading screen) or this long
R.Seconds = 10 -- the offer card stays a little longer than a normal card so a child can read and tap it
R.Sound = "level_up" -- the registered soft reward cue (docs/71); no new sound

-- Kid words (docs/72: short, obvious, one number at most).
R.Words = table.freeze({
    offer = "Your daily egg is here!",
    offerBody = "Tap to get it",
    got = "You got a free egg!",
    first = "Come back tomorrow!",
    inRow = "Day %d in a row!",
    saved = "Streak saved! Day %d",
    already = "You got today's egg!",
    alreadyBody = "Come back tomorrow!",
    full = "Your egg spots are full!",
    fullBody = "Open an egg first",
    busy = "Try again soon!",
})

-- Whole UTC days since 1970 for a unix time, or nil when the time is not usable.
function R.dayOf(now: any): number?
    if type(now) ~= "number" or now ~= now or now < 0 or now >= R.MaxDay * R.DaySeconds then return nil end
    return math.floor(now / R.DaySeconds)
end

local function whole(v: any, lo: number, hi: number, default: number): number
    if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then return default end
    return math.clamp(math.floor(v), lo, hi)
end

-- The stored value -> a clean state, or nil when the value is not ours to touch (a newer build's shape): the caller then refuses and leaves it alone.
-- nil (never claimed) reads as a fresh state with a full freeze.
function R.read(stored: any): any?
    if stored == nil then return {day = nil, streak = 0, freezes = R.FreezeMax, refill = 0} end
    if type(stored) ~= "table" then return nil end
    local day = stored.day
    if day ~= nil and (type(day) ~= "number" or day ~= day or day < 0 or day % 1 ~= 0 or day >= R.MaxDay) then return nil end
    return {day = day, streak = whole(stored.streak, 0, R.MaxStreak, 0), freezes = whole(stored.freezes, 0, R.FreezeMax, 0),
        refill = whole(stored.refill, 0, R.FreezeRefillDays, 0)}
end

-- One claim at server time `now`. Returns status, next state, info.
--   "claim"          the egg may be given: store `next` with the egg in the same write; info = {streak, usedFreeze, reset, first}
--   "already"        today's egg was claimed (a double claim, a second server, a retry): nothing changes
--   "later"          the clock is behind the last claim day (clock went backwards): nothing changes, nothing is given
--   "bad_time"       the server time is not usable: nothing changes
--   "invalid_state"  the stored value is not ours: nothing changes
function R.step(stored: any, now: any): (string, any?, any?)
    local today = R.dayOf(now)
    if today == nil then return "bad_time", nil, nil end
    local s = R.read(stored)
    if s == nil then return "invalid_state", nil, nil end
    local info = {streak = 0, usedFreeze = false, reset = false, first = false}
    local n = {day = today, streak = s.streak, freezes = s.freezes, refill = s.refill}
    if s.day == nil then
        n.streak, n.freezes, n.refill, info.first = 1, R.FreezeMax, 0, true
    else
        local gap = today - s.day
        if gap == 0 then return "already", nil, nil end
        if gap < 0 then return "later", nil, nil end
        if gap == 1 then
            n.streak = s.streak + 1
        elseif gap == 2 and s.freezes >= 1 then
            -- exactly one day missed: the free freeze is used by itself and the streak goes on
            n.streak, n.freezes, n.refill, info.usedFreeze = s.streak + 1, s.freezes - 1, 0, true
        else
            -- two or more days missed (or one with no freeze left): start again at day 1, gently, with a fresh freeze
            n.streak, n.freezes, n.refill, info.reset = 1, R.FreezeMax, 0, true
        end
        if not info.usedFreeze and n.freezes < R.FreezeMax then
            n.refill += 1
            if n.refill >= R.FreezeRefillDays then n.freezes, n.refill = n.freezes + 1, 0 end
        end
    end
    n.streak = math.min(n.streak, R.MaxStreak)
    info.streak = n.streak
    return "claim", n, info
end

-- What the player sees before claiming: {ready, streak (the stored one), freezes}. Never changes anything.
function R.preview(stored: any, now: any): any
    local status = R.step(stored, now)
    local s = R.read(stored)
    return {ready = status == "claim", streak = if s then s.streak else 0, freezes = if s then s.freezes else 0}
end

-- The offer card (the client's toast), or nil when there is nothing to offer.
function R.offerCard(ready: any): any?
    if ready ~= true then return nil end
    return {text = R.Words.offer, body = R.Words.offerBody, kind = "major", key = "daily_egg", icon = "egg", seconds = R.Seconds}
end

-- The card after a claim answer {ok, status, streak, usedFreeze}.
function R.resultCard(answer: any): any
    local a = if type(answer) == "table" then answer else {}
    if a.ok == true and a.status == "applied" then
        local streak = if type(a.streak) == "number" and a.streak == a.streak then math.clamp(math.floor(a.streak), 1, R.MaxStreak) else 1
        local body = if a.usedFreeze == true then string.format(R.Words.saved, streak)
            elseif streak >= 2 then string.format(R.Words.inRow, streak)
            else R.Words.first
        return {text = R.Words.got, body = body, kind = "good", key = "daily_egg_got", icon = "egg", claimed = true}
    end
    if a.status == "already" or a.status == "later" then
        return {text = R.Words.already, body = R.Words.alreadyBody, kind = "info", key = "daily_egg_got", icon = "egg", claimed = true}
    end
    if a.status == "full" then
        return {text = R.Words.full, body = R.Words.fullBody, kind = "info", key = "daily_egg_full", icon = "egg", claimed = false}
    end
    return {text = R.Words.busy, kind = "info", key = "daily_egg_busy", claimed = false}
end

-- The client rule: offer the egg now? s = {ready, offers, worldReady, waited, runState}. At most MaxOffers per join, never in a run,
-- the first one waits for the world (or WorldWaitSeconds). BD-1456: s.today / s.offeredDay (UTC days, dayOf): once the egg was offered
-- today it is not offered again until the day changes (every run end used to re-offer it and the toast stacked "x3").
function R.offerNow(s: any): boolean
    if s.ready ~= true then return false end
    if typeof(s.offers) ~= "number" or s.offers >= R.MaxOffers then return false end
    if s.offeredDay ~= nil and s.offeredDay == s.today then return false end
    if s.runState == "Active" or s.runState == "Ending" then return false end
    return s.worldReady == true or (typeof(s.waited) == "number" and s.waited >= R.WorldWaitSeconds)
end

return R
