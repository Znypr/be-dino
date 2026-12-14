--!strict
-- BD-1535 (owner 2026-12-14, "REAL bonuses"; Config.AmplifiersEnabled, off by default): the server side of the amplifiers. Owned bundle parts
-- (ProfileAmplifiers, Shared/AmplifierRules: Effect +growth, Trail +speed, Footsteps +food, capped) become three multipliers that
-- ProgressionService multiplies into the numbers it already computes once a second (growth, speed, and the food / loot multiplier that
-- FoodCatchRules.award reads), AFTER the weather / potion / aura caps, so nothing here can be lifted past AmplifierRules.CapPercent.
--   * factors(repository, player): (growth, speed, food), exactly (1, 1, 1) with the flag off or while the profile is not loaded. Reads the
--     CACHED profile only (no store request); the client sends nothing and is never asked.
--   * publishes the whole percents to the OWNER only (PrivateState: AmpGrowthPct / AmpSpeedPct / AmpFoodPct) for client/AmplifierRows (display only).
--   * start(repository): STUDIO ONLY test setup: when a player's profile has loaded in an unpublished Studio session (the local in-memory
--     profile, the Studio test wallet), both packs are granted so the bonuses can be seen. A published game never grants anything: the packs
--     cannot be bought (the paid line is off) and no remote exists.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config) :: any
local PrivateState = require(script.Parent.PrivateState)

local AmplifierService = {}
AmplifierService.StudioPacks = {"fire", "electric"}
local granted: {[Player]: boolean} = setmetatable({}, {__mode = "k"}) :: any

local function rules(): any
    return require(ReplicatedStorage.Shared.AmplifierRules)
end

-- The three multipliers for a player; (1, 1, 1) while off. Never throws: a broken profile read is no bonus.
function AmplifierService.factors(repository: any, player: Player): (number, number, number)
    if Config.AmplifiersEnabled ~= true then return 1, 1, 1 end
    local ok, totals = pcall(repository.amplifierTotals, player)
    if not ok or type(totals) ~= "table" then
        AmplifierService.publish(player, nil)
        return 1, 1, 1
    end
    AmplifierService.publish(player, totals)
    local A = rules()
    return A.factor("growth", totals.growth), A.factor("speed", totals.speed), A.factor("food", totals.food)
end

-- The whole percents for the HUD rows (nil = all 0), to the OWNER only (the private state channel; a set with the same value sends nothing).
function AmplifierService.publish(player: Player, totals: any)
    local function percent(kind: string): number
        return if type(totals) == "table" and type(totals[kind]) == "number" then math.floor(totals[kind]) else 0
    end
    PrivateState.set(player, "AmpGrowthPct", percent("growth"))
    PrivateState.set(player, "AmpSpeedPct", percent("speed"))
    PrivateState.set(player, "AmpFoodPct", percent("food"))
end

function AmplifierService.start(repository: any)
    if Config.AmplifiersEnabled ~= true then return nil end
    local function ready(player: Player)
        if player:GetAttribute("ProfileState") ~= "Loaded" or granted[player] then return end
        granted[player] = true
        for _, id in AmplifierService.StudioPacks do
            local ok, status = pcall(repository.grantAmplifierPack, player, id)
            if not ok then warn("[Be Dino] amplifier test grant: " .. tostring(status)) end
        end
    end
    local function joined(player: Player)
        player:GetAttributeChangedSignal("ProfileState"):Connect(function() ready(player) end)
        ready(player)
    end
    Players.PlayerAdded:Connect(joined)
    for _, player in Players:GetPlayers() do task.spawn(joined, player) end
    return true
end

return AmplifierService
