--!strict
-- BD-1227 (docs/242 gap 17, flag Config.RareHatchNewsEnabled): the rare hatch news as ONE plain system line in the Roblox chat window, next to the banner
-- ("Mia hatched a Legendary T-Rex!"). Required by RareHatchClient only while the flag is on. The server decided and rate-limited it (RareHatch.offer /
-- flush: best egg of a burst, one per hatcher per 45 s, 4 per 10 s for the server); this file re-checks the payload (RareHatch.newsFromPayload: known
-- kind, real tier, clean species and display name) and posts nothing when a check fails or the new chat is not in use. No free text, nothing sent back.
local TextChatService = game:GetService("TextChatService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rare = require(Shared:WaitForChild("RareHatch"))
local RarityWord = require(Shared:WaitForChild("RarityWord"))
local Settings = require(Shared:WaitForChild("SettingsModel"))

local Chat = {}
Chat.Color = "#FFD86B" -- soft gold, the rare-find colour

-- BD-1533 (Settings v2, Chat group): is this the local player's own name on the line? (own lines are never hidden by "Others' catches")
local function isSelf(name: any): boolean
    if typeof(name) ~= "string" then return false end
    local me = game:GetService("Players").LocalPlayer
    return me ~= nil and (name == me.Name or name == me.DisplayName)
end

function Chat.post(data: any)
    local news = Rare.newsFromPayload(data, RarityWord.Names)
    if news == nil then return end
    if not Settings.chatShows(Settings.get(), "hatch", nil, isSelf(data.name)) then return end -- BD-1533: Chat group choices
    pcall(function()
        if TextChatService.ChatVersion ~= Enum.ChatVersion.TextChatService then return end
        local channels = TextChatService:FindFirstChild("TextChannels")
        local general = if channels then channels:FindFirstChild("RBXGeneral") else nil
        if general and general:IsA("TextChannel") then
            general:DisplaySystemMessage(string.format('<font color="%s">%s</font>', Chat.Color, news.line))
        end
    end)
end

-- BD-1421 (docs/261 s3.2, Config.WildRareSpawnsEnabled): a wild rare spawn line ("Legendary T-Rex has spawned!", "Mia caught the
-- Legendary T-Rex!", "The Legendary T-Rex ran away!"). The server decided and rate-limited it (RareHatchService.spawnNews); the words
-- are rebuilt here from the checked fields (WildRareRules.lineFromPayload), never taken from free text.
function Chat.postSpawn(data: any)
    local line = require(Shared:WaitForChild("WildRareRules")).lineFromPayload(data)
    if line == nil then return end
    if not Settings.chatShows(Settings.get(), data.kind, data.rarity, data.kind == "caught" and isSelf(data.name)) then return end -- BD-1533: Chat group choices
    local Rules = require(Shared:WaitForChild("WildRareRules"))
    -- owner 2026-12-13: rarity word in its rarity colour, not one flat gold line (WildRareRules.richLineFromPayload)
    local rich = Rules.richLineFromPayload(data) or string.format('<font color="%s">%s</font>', Chat.Color, line)
    pcall(function()
        if TextChatService.ChatVersion ~= Enum.ChatVersion.TextChatService then return end
        local channels = TextChatService:FindFirstChild("TextChannels")
        local general = if channels then channels:FindFirstChild("RBXGeneral") else nil
        if general and general:IsA("TextChannel") then
            general:DisplaySystemMessage(rich)
        end
    end)
end

-- BD-1533: a weather news line in the chat, only while "Weather news" is on. Nothing calls it yet (the weather announcement is a banner,
-- WeatherTitle); a later weather chat line is one call here and already respects the Chat group.
function Chat.postWeather(text: any)
    if typeof(text) ~= "string" or #text < 1 or #text > 80 then return end
    if not Settings.chatWeatherShows(Settings.get()) then return end
    pcall(function()
        if TextChatService.ChatVersion ~= Enum.ChatVersion.TextChatService then return end
        local channels = TextChatService:FindFirstChild("TextChannels")
        local general = if channels then channels:FindFirstChild("RBXGeneral") else nil
        if general and general:IsA("TextChannel") then
            general:DisplaySystemMessage(string.format('<font color="%s">%s</font>', Chat.Color, text))
        end
    end)
end

return Chat
