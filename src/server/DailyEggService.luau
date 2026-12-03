--!strict
-- BD-1173: the daily free egg, server side. Behind Config.DailyEggEnabled (default false, ON only in the playtest profile); with the flag off start()
-- returns at once: no DailyEggAction remote, no connection, no profile access.
-- ReplicatedStorage.BeDinoRemotes.DailyEggAction (RemoteFunction) is the only way in. request = {action = "info"} | {action = "claim"} and nothing else
-- (any other key, value or extra argument is "bad_request"). The client sends a word only: the day comes from the server clock, the egg and the
-- streak from Shared/DailyEggRules inside ProfileRepository.claimDailyEgg (additive field `dailyEgg`), exactly once per UTC day.
-- Answers {ok, status, ready?, streak, freezes?, usedFreeze?}; it never throws to the client.
-- Rate limited: one request per TryGap seconds and PerMinute requests per minute per player (kept by UserId, so a rejoin is no fresh window).
-- Free: never Robux, never a paid line; a streak is never repaired or protected for money (docs/221 row 14).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config) :: any

local Service = {}
Service.TryGap, Service.PerMinute = 1, 12
local repository: any = nil
local lastTry: {[any]: number} = {}
local windows: {[any]: {startedAt: number, count: number}} = {}

local function answer(ok: boolean, status: string): any
    return {ok = ok, status = status, streak = 0}
end

local function userKey(player: any): any
    local ok, id = pcall(function() return player.UserId end)
    return if ok and type(id) == "number" then id else player
end

local function allowed(player: any, now: number): boolean
    local key = userKey(player)
    if now - (lastTry[key] or -100) < Service.TryGap then return false end
    lastTry[key] = now
    local window = windows[key]
    if not window or now - window.startedAt >= 60 then
        for other, old in windows do
            if now - old.startedAt >= 120 then windows[other], lastTry[other] = nil, nil end
        end
        window = {startedAt = now, count = 0}
        windows[key] = window
    end
    window.count += 1
    return window.count <= Service.PerMinute
end

local function validate(request: any): boolean
    if typeof(request) ~= "table" then return false end
    for key in request do
        if key ~= "action" then return false end
    end
    return request.action == "info" or request.action == "claim"
end

-- Entry point for OnServerInvoke (and offline tests). Never throws to the client.
function Service.handle(player: any, request: any, ...): any
    if Config.DailyEggEnabled ~= true or repository == nil then return answer(false, "disabled") end
    if select("#", ...) ~= 0 or not validate(request) then return answer(false, "bad_request") end
    if not allowed(player, os.clock()) then return answer(false, "rate_limited") end
    if request.action == "info" then
        local info = repository.dailyEggInfo(player)
        if typeof(info) ~= "table" then return answer(false, "profile_not_loaded") end
        return {ok = true, status = "info", ready = info.ready == true, streak = info.streak, freezes = info.freezes}
    end
    local ok, status, info = repository.claimDailyEgg(player)
    local result = answer(ok == true, if typeof(status) == "string" then status else "save_failed")
    if ok == true and typeof(info) == "table" then
        result.streak, result.usedFreeze = info.streak, info.usedFreeze == true
    end
    return result
end

function Service.start(repo: any): any
    if Config.DailyEggEnabled ~= true then return nil end -- flag off: no remote, no connection, no profile access
    if repository ~= nil then return nil end
    repository = repo
    local folder = ReplicatedStorage:FindFirstChild("BeDinoRemotes")
    if folder == nil then
        folder = Instance.new("Folder")
        folder.Name = "BeDinoRemotes"
        folder.Parent = ReplicatedStorage
    end
    local remote = Instance.new("RemoteFunction")
    remote.Name = "DailyEggAction"
    remote.OnServerInvoke = function(player: any, ...: any)
        local ok, response = pcall(Service.handle, player, ...)
        return if ok then response else answer(false, "save_failed")
    end
    remote.Parent = folder
    return remote
end

return Service
