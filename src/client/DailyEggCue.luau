--!strict
-- BD-1173: the client half of the daily free egg. Behind Config.DailyEggEnabled (default false, on only in the playtest profile): with the flag off
-- attach returns at once, no thread, no remote call.
-- The SERVER decides everything (day from its clock, one claim per UTC day, the streak and the free freeze: Shared/DailyEggRules inside
-- ProfileRepository.claimDailyEgg). This file only asks DailyEggAction {action = "info"} and, when today's egg is waiting, shows ONE toast card
-- through the existing toast stack ("Your daily egg is here!" / "Tap to get it", the registered egg icon); a tap sends {action = "claim"} and shows
-- the answer ("You got a free egg!" / "Day 3 in a row!"). Offered at join (after the loading screen) and again after a run ends, at most
-- DailyEggRules.MaxOffers times per join; never during a run. No new art, one registered soft cue. Free: no Robux, nothing sold.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config) :: any
local Rules = require(Shared.DailyEggRules)
local Sfx = require(Shared.Sfx)
local Theme = require(Shared.UITheme)

local Cue = {}
local attached = false

local function runState(): any
    local character = Players.LocalPlayer.Character
    return if character then character:GetAttribute("RunState") else nil
end

local function remote(): RemoteFunction?
    local folder = ReplicatedStorage:FindFirstChild("BeDinoRemotes")
    local found = folder and folder:FindFirstChild("DailyEggAction")
    return if found and found:IsA("RemoteFunction") then found else nil
end

local function ask(action: string): any
    local r = remote()
    if not r then return nil end
    local ok, answer = pcall(function() return (r :: RemoteFunction):InvokeServer({action = action}) end)
    return if ok and typeof(answer) == "table" then answer else nil
end

-- notify = Bootstrap's toast function (attached from WelcomeBackCue.attach at join: Bootstrap.client is at its size ceiling).
function Cue.attach(notify: any)
    if Config.DailyEggEnabled ~= true or attached then return end
    attached = true
    local player = Players.LocalPlayer
    local busy, offers = false, 0
    local function claim()
        if busy then return end -- one claim in flight; a second tap of an old card is answered "already" by the server anyway
        busy = true
        local card = Rules.resultCard(ask("claim")) :: any
        busy = false
        notify(card.text, if card.kind == "good" then Theme.Colors.accent else Theme.Colors.blue, {kind = card.kind, key = card.key, icon = card.icon, body = card.body})
        if card.kind == "good" then Sfx.playCue(Rules.Sound) end
    end
    task.spawn(function()
        local started = os.clock()
        local due = true -- the join offer; set again when a run ends
        local wasInRun = false
        local retryAt = 0
        local offeredDay: number? = nil -- BD-1456: the UTC day of the last offer (server clock); offered again only on a new day
        -- a finite session watch: at most MaxOffers offers, and it stops by itself after six hours. A run end asks again, so a new UTC day
        -- that starts during a long session is offered too; a day already taken just answers ready = false and nothing shows.
        while offers < Rules.MaxOffers and os.clock() - started < 6 * 3600 do
            local state = runState()
            local inRun = state == "Active" or state == "Ending"
            if wasInRun and not inRun then due = true end
            wasInRun = inRun
            if due and Rules.offerNow({ready = true, offers = offers, worldReady = player:GetAttribute("WorldReady") == true,
                waited = os.clock() - started, runState = state, today = Rules.dayOf(workspace:GetServerTimeNow()), offeredDay = offeredDay}) and os.clock() >= retryAt then
                local info = ask("info")
                if not info or info.ok ~= true then
                    retryAt = os.clock() + 5 -- the save may still be loading (or the remote is not there yet): ask again a little later
                else
                    due = false
                    local card = Rules.offerCard(info.ready) :: any
                    if card then
                        offers += 1
                        offeredDay = Rules.dayOf(workspace:GetServerTimeNow())
                        notify(card.text, Theme.Colors.gold, {kind = card.kind, key = card.key, icon = card.icon, body = card.body, seconds = card.seconds, action = claim})
                    end
                end
            end
            task.wait(1)
        end
    end)
end

return Cue
