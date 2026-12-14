--!strict
-- Settings v2 model (BD-263..266, docs/103). Pure data rules plus a tiny in-memory current value with change listeners.
-- Saved PER PLAYER as the additive profile field `settings` (no schema bump, like revealSkip): old profiles have no field
-- and read as defaults; any bad value falls back to its default. Instances are never touched here: SettingsSync.client
-- applies changes (Theme.MotionEnabled, AudioMixer) and sends them to the server.
local Model = {}

export type Settings = {
    master: number, sfx: number, ambience: number, -- 0..1 in tenths (AudioMixer scale)
    music: number, -- BD-1391: the music beds (AudioPolish), 0..1 in tenths; stored only once changed from the default (additive, like indexSeen)
    effects: string, weather: string, -- "full" | "lite" | "off"
    calm: boolean, -- Calm motion = Reduce Motion
    jumpSize: string, -- "small" | "normal" | "big" (no consumer yet: stored for the phone jump button)
    teleportShops: boolean, -- BD-288 (docs/104 s7.6): true (default) = rail buttons teleport to the shop; false = just open the menu (moss-trail guide: BD-289)
    indexSeen: number, -- BD-1065: how many patterns + colours were found when the player last looked at the Patterns / Colours tab (0 = never; the dot on the Dinos button compares)
    -- BD-1533 (Settings v2, Chat group): what the chat window announces. Defaults = today's behaviour (every announced rarity, weather and catches on).
    chatRareMin: string, -- the lowest rare-spawn rarity that gets a chat line: "legendary" (all) | "mythic" | "secret" | "off"
    chatWeather: boolean, -- weather news lines (HatchNewsChat.postWeather)
    chatCatches: boolean, -- other players' catch / hatch lines
}

Model.Tabs = table.freeze({"sound", "look", "controls", "help"})
Model.TabLabels = table.freeze({sound = "SOUND", look = "LOOK", controls = "CONTROLS", help = "HELP"})
-- BD-1533 (Config.SettingsV2Enabled): the category rail. The four old tabs become groups (Look = the old Look tab), plus Chat and More
-- (Codes, Tell us!, drawn only while HUD v3 moves them into Settings). Tabs above stay for the flag-off menu.
Model.Groups = table.freeze({"sound", "look", "controls", "chat", "help", "more"})
Model.GroupLabels = table.freeze({sound = "SOUND", look = "LOOK", controls = "CONTROLS", chat = "CHAT", help = "HELP", more = "MORE"})
Model.Levels =table.freeze({"full", "lite", "off"})
Model.JumpSizes = table.freeze({"small", "normal", "big"})
Model.ChatRareMins = table.freeze({"legendary", "mythic", "secret", "off"})
Model.ChatRareLabels = table.freeze({legendary = "Legendary", mythic = "Mythic", secret = "Secret", off = "Off"})
-- BD-1533: the announced rarities in order (WildRareRules.Announced); a chat line shows when its rarity ranks at or above the minimum.
Model.ChatRank = table.freeze({legendary = 1, mythic = 2, secret = 3})
-- OWNER 2026-12-14: the Secret word is black letters with a white outline everywhere, never pink (same as WildRareRules.ChatColours).
Model.SecretWord = table.freeze({text = "#000000", outline = "#FFFFFF"})
Model.Defaults = table.freeze({master = 0.8, sfx = 0.7, ambience = 0.6, music = 0.7, effects = "full", weather = "full", calm = false, jumpSize = "normal", teleportShops = true, indexSeen = 0,
    chatRareMin = "legendary", chatWeather = true, chatCatches = true})
-- Particle share per level (consumers multiply their emitter rate by this).
Model.LevelFactor = table.freeze({full = 1, lite = 0.5, off = 0})

local function oneOf(list: {string}, value: any, fallback: string): string
    if typeof(value) == "string" and table.find(list, value) then return value end
    return fallback
end
-- 0..1 snapped to tenths; non-numbers and NaN give the fallback.
local function volume(value: any, fallback: number): number
    if typeof(value) ~= "number" or value ~= value then return fallback end
    return math.clamp(math.floor(math.clamp(value, 0, 1) * 10 + 0.5) / 10, 0, 1)
end

Model.IndexSeenMax = 1000
-- BD-1065: a whole number 0..IndexSeenMax; anything else is 0 ("never looked").
local function seenCount(value: any): number
    if typeof(value) ~= "number" or value ~= value or value < 1 then return 0 end
    return math.min(Model.IndexSeenMax, math.floor(value))
end

-- Any value (nil, junk, old profile without the field) to a complete valid settings table.
function Model.normalize(raw: any): Settings
    local d = Model.Defaults
    local t: any = if typeof(raw) == "table" then raw else {}
    local sound: any = if typeof(t.sound) == "table" then t.sound else {}
    local chat: any = if typeof(t.chat) == "table" then t.chat else {}
    return {
        master = volume(sound.master, d.master), sfx = volume(sound.sfx, d.sfx), ambience = volume(sound.ambience, d.ambience),
        music = volume(sound.music, d.music),
        effects = oneOf(Model.Levels, t.effects, d.effects),
        weather = oneOf(Model.Levels, t.weather, d.weather),
        calm = t.calm == true,
        jumpSize = oneOf(Model.JumpSizes, t.jumpSize, d.jumpSize),
        teleportShops = t.teleportShops ~= false, -- default ON; only an explicit false turns it off
        indexSeen = seenCount(t.indexSeen),
        chatRareMin = oneOf(Model.ChatRareMins, chat.rareMin, d.chatRareMin),
        chatWeather = chat.weather ~= false, -- default ON; only an explicit false turns it off
        chatCatches = chat.catches ~= false,
    }
end

-- The plain primitive table written to profile.settings (and what the client sends).
function Model.toStore(s: Settings): {[string]: any}
    local out: {[string]: any} = {
        v = 1,
        sound = {master = s.master, sfx = s.sfx, ambience = s.ambience},
        effects = s.effects, weather = s.weather, calm = s.calm, jumpSize = s.jumpSize, teleportShops = s.teleportShops,
    }
    -- BD-1065: ADDITIVE and lazy. Written only once the player has looked at the Patterns / Colours tabs (a build with the Index flag off never sets
    -- it), so a stored profile that never had it keeps exactly its old shape. Same `v`: old builds ignore the key, it is cosmetic.
    if s.indexSeen > 0 then out.indexSeen = s.indexSeen end
    if s.music ~= Model.Defaults.music then out.sound.music = s.music end -- BD-1391: additive and lazy, same rule as indexSeen
    -- BD-1533: ADDITIVE and lazy, like indexSeen: the `chat` table exists only while one of its values differs from the default.
    local chat: {[string]: any} = {}
    if s.chatRareMin ~= Model.Defaults.chatRareMin then chat.rareMin = s.chatRareMin end
    if s.chatWeather ~= Model.Defaults.chatWeather then chat.weather = s.chatWeather end
    if s.chatCatches ~= Model.Defaults.chatCatches then chat.catches = s.chatCatches end
    if next(chat) ~= nil then out.chat = chat end
    return out
end
function Model.fromStore(raw: any): Settings
    return Model.normalize(raw)
end

function Model.equal(a: Settings, b: Settings): boolean
    return a.master == b.master and a.sfx == b.sfx and a.ambience == b.ambience and a.music == b.music and a.effects == b.effects
        and a.weather == b.weather and a.calm == b.calm and a.jumpSize == b.jumpSize and a.teleportShops == b.teleportShops and a.indexSeen == b.indexSeen
        and a.chatRareMin == b.chatRareMin and a.chatWeather == b.chatWeather and a.chatCatches == b.chatCatches
end

-- BD-1533 (Chat group): does this chat line show for these settings? kind = "spawn" | "gone" | "caught" (wild rare lines, rarity = the
-- announced rarity) or "hatch" (another player's rare hatch news, no rarity). Rarity Off hides all of them. Spawn and run-away lines follow
-- the rarity minimum; a catch or hatch line also needs "Others' catches" on, unless it is the player's own (isSelf).
function Model.chatShows(s: Settings, kind: string, rarity: any, isSelf: boolean?): boolean
    local min = Model.ChatRank[s.chatRareMin]
    if min == nil then return false end -- "off"
    if kind ~= "hatch" then
        local rank = if typeof(rarity) == "string" then Model.ChatRank[rarity] else nil
        if rank == nil or rank < min then return false end
    end
    if (kind == "caught" or kind == "hatch") and not s.chatCatches and isSelf ~= true then return false end
    return true
end
function Model.chatWeatherShows(s: Settings): boolean return s.chatWeather end

-- Fast mode is derived: on exactly when both Effects and Weather are Lite.
function Model.isFast(s: Settings): boolean
    return s.effects == "lite" and s.weather == "lite"
end

function Model.factor(level: any): number
    return Model.LevelFactor[if typeof(level) == "string" then level else "full"] or 1
end

-- In-memory current value, readable from any client module (pure getters; no Roblox services).
local current: Settings = Model.normalize(nil)
local listeners: {(Settings) -> ()} = {}
function Model.get(): Settings return current end
function Model.effects(): string return current.effects end
function Model.weather(): string return current.weather end
function Model.calm(): boolean return current.calm end
function Model.jumpSize(): string return current.jumpSize end
function Model.teleportShops(): boolean return current.teleportShops end
function Model.indexSeen(): number return current.indexSeen end
function Model.onChange(fn: (Settings) -> ()) table.insert(listeners, fn) end

-- Replace the current value (e.g. loaded from the server). Returns true when anything changed.
function Model.load(raw: any): boolean
    local n = Model.normalize(raw)
    if Model.equal(n, current) then return false end
    current = n
    for _, fn in listeners do pcall(fn, current) end
    return true
end
-- Change one option by key; bad values are ignored. "fast" is the Fast mode switch (Lite/Lite on, Full/Full off).
function Model.set(key: string, value: any): Settings
    local n: any = table.clone(current)
    if key == "fast" then
        n.effects = if value == true then "lite" else "full"
        n.weather = n.effects
    elseif key == "master" or key == "sfx" or key == "ambience" or key == "music" then n[key] = volume(value, n[key])
    elseif key == "effects" or key == "weather" then n[key] = oneOf(Model.Levels, value, n[key])
    elseif key == "calm" then n.calm = value == true
    elseif key == "jumpSize" then n.jumpSize = oneOf(Model.JumpSizes, value, n.jumpSize)
    elseif key == "teleportShops" then n.teleportShops = value == true
    elseif key == "indexSeen" then n.indexSeen = seenCount(value)
    elseif key == "chatRareMin" then n.chatRareMin = oneOf(Model.ChatRareMins, value, n.chatRareMin)
    elseif key == "chatWeather" then n.chatWeather = value == true
    elseif key == "chatCatches" then n.chatCatches = value == true end
    Model.load(Model.toStore(n))
    return current
end
function Model.reset() Model.load(nil) end

return Model
