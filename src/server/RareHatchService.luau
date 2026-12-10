--!strict
-- BD-428: server side of the rare-hatch celebration (rules in src/shared/RareHatch.luau). ProfileRepository.publishHatch hands
-- every SETTLED hatch outcome to RareHatchService.record; nothing here reads client input. The hatcher gets a "me" message
-- (celebration), everyone else gets at most one "all" announcement per hatcher window (best egg only), rate limited.
-- Remote: ReplicatedStorage.BeDinoRemotes.RareHatch (server -> client only; the server ignores anything a client sends).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Config = require(ReplicatedStorage.Shared.Config)
local Rare = require(ReplicatedStorage.Shared.RareHatch)
local CooldownMemory = require(script.Parent.CooldownMemory)

local Service = {}
local state = Rare.newState()
local remote: RemoteEvent? = nil
-- BD-439: the 45 s announcement cooldown is UserId-keyed memory, so leaving and rejoining does not reset it (Rare.forget only drops the open window).
local announced = CooldownMemory.new(math.max(120, Rare.Cooldown * 2))
local ANNOUNCE_KEY = "announce"

local function getRemote(): RemoteEvent
    if remote then return remote end
    local folder = ReplicatedStorage:FindFirstChild("BeDinoRemotes") :: Folder?
    if not folder then
        folder = Instance.new("Folder")
        folder.Name = "BeDinoRemotes"
        folder.Parent = ReplicatedStorage
    end
    local found = (folder :: Folder):FindFirstChild("RareHatch")
    if found and found:IsA("RemoteEvent") then remote = found return found end
    local event = Instance.new("RemoteEvent")
    event.Name = "RareHatch"
    event.Parent = folder
    remote = event
    return event
end

function Service.start()
    getRemote()
    Players.PlayerRemoving:Connect(function(player: Player) Rare.forget(state, player.UserId) end)
end

-- committedOutcome comes from the profile transaction (speciesId, shiny, eventMutationId, failed, eggId).
function Service.record(player: Player, outcome: any)
    local ok, err = pcall(function()
        local species = outcome.speciesId
        -- BD-606 (SS9): a hatched secret species (the settled outcome says so) gets the calm "secret" announcement, only while the flag is on.
        -- SecretSpeciesConfig is required only then, so with the flag off this function is exactly what it was.
        local secret: any = if Config.SecretSpeciesEnabled == true and outcome.secret == true then require(ReplicatedStorage.Shared.SecretSpeciesConfig) else nil
        local secretId = if secret ~= nil and secret.isSecret(species) then species else nil
        local info: any = Rare.classify(outcome, Config.SpeciesRarities[species], secretId ~= nil)
        -- BD-1227: with Config.RareHatchNewsEnabled an Epic species also makes news for the others (no own celebration: newsOnly)
        local news = Config.RareHatchNewsEnabled == true
        local newsOnly = false
        if not info and news then
            info = Rare.epicNews(outcome, Config.SpeciesRarities[species])
            newsOnly = info ~= nil
        end
        if not info then return end
        local speciesName = Config.SpeciesDisplayNames[species] or (if secretId then secret.name(secretId) else species)
        local event = getRemote()
        local eggId = tostring(outcome.eggId or "")
        if eggId == "" or state.seen[eggId] then return end -- one celebration and one announcement per egg
        if not newsOnly then
            event:FireClient(player, {k = "me", kind = info.kind, text = Rare.ownText(info, speciesName), rarity = Config.SpeciesRarities[species] or (if secretId then secret.displayTier(secretId) else 1),
                mutation = info.mutation, mutationId = if info.mutation then tostring(outcome.eventMutationId) else nil}) -- BD-433: lets the client light the own dino's rim
        end
        local text = if newsOnly then (Rare.newsLine(player.DisplayName, info, "Epic", speciesName) or "") else Rare.text(player.DisplayName, info, speciesName)
        info.tier, info.speciesName = Config.SpeciesRarities[species], if info.secret then nil else speciesName -- BD-1121: for the two-line look (sent only with Config.RareFindBannerEnabled); a secret's name never goes out (BD-606 SS9)
        local flushAt = nil
        if os.clock() - announced.last(player.UserId, ANNOUNCE_KEY) >= Rare.Cooldown then
            flushAt = Rare.offer(state, player.UserId, eggId, info, text, os.clock())
        else
            state.seen[eggId] = true -- quiet: still one celebration per egg
        end
        if flushAt then
            local userId = player.UserId
            task.delay(flushAt - os.clock(), function()
                local out = Rare.flush(state, userId, os.clock())
                if not out then return end
                announced.mark(userId, ANNOUNCE_KEY, os.clock())
                for _, other in Players:GetPlayers() do
                    if other ~= player then
                        if news then -- BD-1227: the two-line look with the hatcher's display name (cut and cleaned here, checked again on the client)
                            event:FireClient(other, {k = "all", kind = out.info.kind, text = out.text, tier = out.info.tier, species = out.info.speciesName, shiny = out.info.shiny, mutation = out.info.mutation,
                                name = Rare.cleanName(player.DisplayName)})
                        elseif Config.RareFindBannerEnabled == true then -- BD-1121: the same announcement plus what the two-line look needs (no player name in it)
                            event:FireClient(other, {k = "all", kind = out.info.kind, text = out.text, tier = out.info.tier, species = out.info.speciesName, shiny = out.info.shiny, mutation = out.info.mutation})
                        else
                            event:FireClient(other, {k = "all", kind = out.info.kind, text = out.text})
                        end
                    end
                end
            end)
        end
    end)
    if not ok then warn("[Be Dino] rare hatch announce failed: " .. tostring(err)) end
end

-- BD-1421 (docs/261 s3.2, Config.WildRareSpawnsEnabled): a wild rare spawn, its catch or its run-away goes to EVERY player as one
-- {k = "spawn"} message (the client posts one TextChatService system line, HatchNewsChat.postSpawn). The words are built from checked
-- fields on both ends (WildRareRules.lineFromPayload); the server-wide cap is the one the hatch news uses (RareHatch.takeGlobal).
-- Called only by WildCatchService; flag off = never called.
function Service.spawnNews(data: any): boolean
    if (Config :: any).WildRareSpawnsEnabled ~= true or type(data) ~= "table" then return false end
    local ok, sent = pcall(function()
        local line = require(ReplicatedStorage.Shared.WildRareRules).lineFromPayload(data)
        if line == nil or not Rare.takeGlobal(state, os.clock()) then return false end
        local event = getRemote()
        for _, other in Players:GetPlayers() do -- everyone, the catcher too (one line each, after the shared cap above)
            event:FireClient(other, {k = "spawn", kind = data.kind, rarity = data.rarity, species = data.species, colour = data.colour,
                name = data.name, text = line})
        end
        return true
    end)
    if not ok then warn("[Be Dino] wild rare news failed: " .. tostring(sent)) return false end
    return sent == true
end

return Service
