--!strict
-- BD-1528 (OWNER 2026-12-14 "add the 5 new menus", menu 5 Sell Dinos): the SellDinos RemoteFunction in ReplicatedStorage.BeDinoRemotes.
-- Only while Config.SellDinosEnabled (Bootstrap requires this file only then; start() checks again): with the flag off there is no remote and
-- nothing here runs. SellDinos(ids: {string}) -> {ok, status, text?, total?, sold?}. The shape is checked here (an array of 1..MaxPerSale
-- strings, nothing else, no extra arguments) before any profile read; ownership, pens, the ridden dino, locks, the last dino and the crystals
-- are decided by Shared/SellRules + server/ProfileSell in ONE lease-checked transaction on the stored profile. The client never sends a price.
-- One request per second per player (like PenService buys), plus the repository's routine write budget.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config) :: any

local SellService = {}
SellService.MinSeconds = 1

local repository: any = nil
local last: {[any]: number} = {}
local clock = os.clock

local function fail(status: string, text: string?)
    return {ok = false, status = status, text = text}
end

-- Entry point for OnServerInvoke (and offline tests). Never throws to the client.
function SellService.handle(player: any, ids: any, ...)
    local Rules = require(ReplicatedStorage.Shared.SellRules)
    if Config.SellDinosEnabled ~= true or repository == nil then return fail("disabled", Rules.statusText("disabled")) end
    if select("#", ...) ~= 0 then return fail("bad_request", Rules.statusText("bad_request")) end
    local now = clock()
    local key = player
    local okId, userId = pcall(function() return player.UserId end)
    if okId and type(userId) == "number" then key = userId end
    if now < (last[key] or -math.huge) + SellService.MinSeconds then return fail("rate_limited", Rules.statusText("rate_limited")) end
    last[key] = now
    -- the shape first: nothing is read for a bad request (the repository checks it again against the stored profile)
    if type(ids) ~= "table" then return fail("bad_request", Rules.statusText("bad_request")) end
    local list: {string} = {}
    for k, id in ids do
        if type(k) ~= "number" or type(id) ~= "string" or #id < 1 or #id > Rules.MaxIdLength or #list >= Rules.MaxPerSale then
            return fail("bad_request", Rules.statusText("bad_request"))
        end
        table.insert(list, id)
    end
    if #list < 1 then return fail("bad_request", Rules.statusText("bad_request")) end
    local called, ok, status, total, sold = pcall(repository.sellDinos, player, list)
    if not called then
        warn("[Be Dino] SellDinos failed: " .. tostring(ok))
        return fail("save_failed", Rules.statusText("save_failed"))
    end
    if ok ~= true then return fail(status, Rules.statusText(status)) end
    return {ok = true, status = status, total = total, sold = sold, text = Rules.soldText(sold, total)}
end

-- Test hook: a deterministic clock for the one-per-second limit.
function SellService.setClock(fn: () -> number)
    clock = fn
    last = {}
end

-- Test hook: the repository without the remote (the offline check has no Instances).
function SellService.setRepository(profileRepository: any)
    repository = profileRepository
end

function SellService.start(profileRepository: any)
    if Config.SellDinosEnabled ~= true then return nil end
    repository = profileRepository
    local folder = ReplicatedStorage:FindFirstChild("BeDinoRemotes")
    if not folder then
        folder = Instance.new("Folder")
        folder.Name = "BeDinoRemotes"
        folder.Parent = ReplicatedStorage
    end
    local existing = (folder :: Instance):FindFirstChild("SellDinos")
    if existing and not existing:IsA("RemoteFunction") then existing:Destroy() existing = nil end
    local remote = (existing or Instance.new("RemoteFunction")) :: RemoteFunction
    remote.Name = "SellDinos"
    remote.Parent = folder
    remote.OnServerInvoke = function(player: Player, ids: any, ...)
        return SellService.handle(player, ids, ...)
    end
    return remote
end

return SellService
