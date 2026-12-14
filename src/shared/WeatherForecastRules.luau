--!strict
-- BD-1526 (owner 2026-12-14, "add the 5 new menus to the game"): the words, data and layout of the Weather window that opens from the HUD
-- weather timers (Config.KitMenusV2Enabled, off by default). Pure: no Instances, nothing stored or sent. The window is client/WeatherForecast.
-- Data comes from ProgressionConfig.Weather and .EventMutations (passed in, so the check can also feed it a fake list).
-- Kid words (docs/72): "+25% Growth", "Rain: 2 min", never "1.25x". The game knows only WHEN the next weather starts (workspace NextWeatherAt),
-- never WHICH one, so the window shows NOW and the time to the next one; nextRows(known) stays empty until the game knows the upcoming kinds
-- (never an invented schedule).
local UIFormat = require(script.Parent.UIFormat)

local R = {}

R.Title = "Weather"
R.NowTag = "NOW"
R.AllTitle = "All weather"
R.ClearName = "Clear sky"
R.MaxNext = 2
R.RarityOrder = {"Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic"}

-- The flag gate: with the flag off the HUD tile has no tap target and nothing here is built.
function R.enabled(config: any): boolean
    return typeof(config) == "table" and config.KitMenusV2Enabled == true
end

function R.rank(rarity: any): number
    return table.find(R.RarityOrder, rarity) or 1
end

local function percent(multiplier: number): number
    return math.floor((multiplier - 1) * 100 + 0.5)
end

-- "+25% Growth", "+15% Speed", "+10% Food": only what the event really adds (a multiplier of 1 or less says nothing).
function R.perks(event: any): {string}
    local out = {}
    for _, p in {{event.growth, "Growth"}, {event.speed, "Speed"}, {event.loot, "Food"}} do
        local m = p[1]
        if typeof(m) == "number" and percent(m) > 0 then table.insert(out, string.format("+%d%% %s", percent(m), p[2])) end
    end
    return out
end

-- "CHARGED dinos: 4%" from the event's mutation id + chance and the EventMutations names; nil when the event has none.
function R.mutationLine(event: any, mutations: {any}): string?
    if typeof(event.mutation) ~= "string" or typeof(event.chance) ~= "number" then return nil end
    local name = event.mutation
    for _, m in mutations do
        if m.id == event.mutation then name = m.name break end
    end
    return string.format("%s dinos: %d%%", string.upper(name), math.floor(event.chance * 100 + 0.5))
end

function R.find(weather: {any}, id: any): any?
    for _, e in weather do
        if e.id == id then return e end
    end
    return nil
end

-- The NOW card. id = workspace WeatherId ("clear" or an event id), secondsLeft = to the event end (or to the next weather when clear).
function R.now(id: any, name: any, secondsLeft: number, weather: {any}, mutations: {any}): any
    local event = R.find(weather, id)
    local time = UIFormat.duration(math.max(0, secondsLeft))
    if event == nil then
        return {clear = true, icon = "weather", name = R.ClearName, time = "Next weather: " .. time, perks = {}, mutation = nil}
    end
    local shown = if typeof(name) == "string" and name ~= "" then name else event.name
    return {clear = false, icon = event.icon or event.id, name = shown, time = time .. " left", perks = R.perks(event),
        mutation = R.mutationLine(event, mutations), rarity = event.rarity, rank = R.rank(event.rarity)}
end

-- The "Next 1 / Next 2" rows: only for kinds the game already knows (a list of event ids). The game knows none today: nil or {} gives {}.
function R.nextRows(known: {string}?, weather: {any}): {any}
    local out = {}
    if known == nil then return out end
    for i = 1, math.min(#known, R.MaxNext) do
        local event = R.find(weather, known[i])
        if event then table.insert(out, {label = "Next " .. i, icon = event.icon or event.id, name = event.name, rank = R.rank(event.rarity)}) end
    end
    return out
end

-- The "All weather" strip: every event in the game's own order (LayoutOrder = its place in ProgressionConfig.Weather).
function R.strip(weather: {any}): {any}
    local out = {}
    for i, e in weather do
        table.insert(out, {order = i, id = e.id, icon = e.icon or e.id, name = e.name, rarity = e.rarity, rank = R.rank(e.rarity)})
    end
    return out
end

-- One text size for every name in the strip (an even look): the longest name must fit the cell in two lines.
function R.stripSize(strip: {any}, cellW: number): number
    local longest = 1
    for _, s in strip do
        for word in string.gmatch(s.name, "%S+") do longest = math.max(longest, #word) end
    end
    return math.clamp(math.floor((cellW - 6) / (longest * 0.62)), 10, 18)
end

-- The window layout for a screen of this size (pixels, relative to the screen). Phone: narrower panel, the strip wraps to two rows.
function R.layout(sw: number, sh: number, count: number): any
    local pw = math.clamp(math.floor(sw - 24), 260, 600)
    local ph = math.clamp(math.floor(sh - 24), 240, 440)
    local pad = 12
    local headerH = math.clamp(math.floor(ph * 0.13), 38, 54)
    local innerW = pw - 2 * pad
    local cols = if innerW >= 430 then count else math.min(count, 4)
    local gap = 6
    local cellW = math.floor((innerW - (cols - 1) * gap) / cols)
    local rows = math.ceil(count / cols)
    local labelH = 22
    local cellH = math.clamp(math.floor(cellW * 1.15), 56, 84)
    local stripH = labelH + rows * cellH + (rows - 1) * gap
    local top = headerH + pad
    local nowH = math.max(90, ph - top - pad - stripH - pad)
    return {
        panel = {x = math.floor((sw - pw) / 2), y = math.floor((sh - ph) / 2), w = pw, h = ph},
        headerH = headerH, pad = pad, gap = gap, cols = cols, cellW = cellW, cellH = cellH,
        now = {x = pad, y = top, w = innerW, h = nowH},
        allLabel = {x = pad, y = top + nowH + pad, w = innerW, h = labelH},
        strip = {x = pad, y = top + nowH + pad + labelH, w = innerW, h = rows * cellH + (rows - 1) * gap},
        text = {title = math.clamp(math.floor(headerH * 0.5), 18, 26), body = math.clamp(math.floor(nowH * 0.14), 13, 20),
            big = math.clamp(math.floor(nowH * 0.22), 18, 30)},
    }
end

return R
