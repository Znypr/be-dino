--!strict
-- BD-044 reward math. Pure functions: no DataStore access, no wall clock.
-- Every earned run catch is exactly one run egg; crystals and bonus nests are separate.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local ProgressionConfig = require(ReplicatedStorage.Shared.ProgressionConfig)

local RewardMath = {}

-- Sanitizes an untrusted catch count: NaN/non-number/negative -> 0, fractions floor,
-- anything above the per-run cap (including +inf) clamps to RunEggMaxPerRun.
function RewardMath.runEggCount(catchScore: any): number
    if typeof(catchScore) ~= "number" or catchScore ~= catchScore or catchScore <= 0 then return 0 end
    if catchScore >= Config.RunEggMaxPerRun then return Config.RunEggMaxPerRun end
    return math.floor(catchScore)
end

-- PROVISIONAL deterministic run crystals (see ProgressionConfig.RunCrystal*).
function RewardMath.runCrystals(eggCount: number): number
    local n = RewardMath.runEggCount(eggCount)
    local tier = ProgressionConfig.RunCrystalTierEggs
    local crystals = (ProgressionConfig.RunCrystalPerEggHundredths * math.min(n, tier)
        + ProgressionConfig.RunCrystalPerExtraEggHundredths * math.max(0, n - tier)) // 100
    return math.min(ProgressionConfig.RunCrystalCap, crystals)
end

-- PROVISIONAL nest count for a QUALIFIED run (see RewardMath.nestQualifies): one nest, plus one
-- per NestEggsPerExtraNest catches beyond NestMinCatches, capped per run. 0 when not qualified.
function RewardMath.nestCount(eggCount: number, runSeconds: any?): number
    local n = RewardMath.runEggCount(eggCount)
    if not RewardMath.nestQualifies(n, runSeconds) then return 0 end
    return 1 + (n - Config.NestMinCatches) // Config.NestEggsPerExtraNest
end

-- Hidden gate: server-measured run length AND validated server catch score.
function RewardMath.nestQualifies(eggCount: number, runSeconds: any?): boolean
    if typeof(runSeconds) ~= "number" or runSeconds ~= runSeconds then return false end
    return runSeconds >= Config.NestMinRunSeconds and RewardMath.runEggCount(eggCount) >= Config.NestMinCatches
end

-- BD-479 (owner BD-235, 2026-10-16): a bonus nest carries the weather that was active when it was FOUND during the run,
-- not the weather at settlement. The run keeps a ledger (one entry per nest ordinal, "clear" or a weather id) that the server
-- fills the moment each nest qualifies; settlement carries it and stamps every nest with its own entry.
local function knownWeather(id: any): boolean
    if typeof(id) ~= "string" or id == "clear" then return false end
    for _, weather in ProgressionConfig.Weather do if weather.id == id then return true end end
    return false
end

-- Appends the weather active now for every nest that has qualified since the ledger was last filled (a nest qualifies only
-- when a catch or the minimum run time is reached, so calling this after each catch and at the minimum-time mark misses none).
-- An unknown or forged id is stored as "clear". Returns the same ledger.
function RewardMath.recordNestWeather(ledger: {string}, eggCount: any, runSeconds: any?, weatherId: any): {string}
    local id = if knownWeather(weatherId) then weatherId else "clear"
    for ordinal = #ledger + 1, RewardMath.nestCount(RewardMath.runEggCount(eggCount), runSeconds) do ledger[ordinal] = id end
    return ledger
end

-- The weather id to store on nest number `ordinal` (1-based), or nil for none. `weather` is either a per-nest ledger
-- ({"rain", "clear", ...}) or, for legacy callers, one string that applies to every nest of the run (the old settlement-time
-- behaviour). Only a known, non-clear weather is returned; a missing, forged or "clear" entry stores nothing.
function RewardMath.nestWeatherId(weather: any, ordinal: number): string?
    local id = if typeof(weather) == "table" then weather[ordinal] else weather
    if knownWeather(id) then return id :: string end
    return nil
end

-- Deterministic nest size NestMinSize..NestMaxSize from the nest id (committed at drop).
function RewardMath.nestSize(nestId: string): number
    local h = 5381
    for i = 1, #nestId do h = (h * 33 + string.byte(nestId, i)) % 2147483629 end
    h = bit32.bxor(h, bit32.rshift(h, 7), bit32.rshift(h, 15)) -- spread low bits (djb2 alone is skewed mod small n)
    return Config.NestMinSize + h % (Config.NestMaxSize - Config.NestMinSize + 1)
end

function RewardMath.computeRunReward(catchScore: any, runSeconds: any?)
    local eggCount = RewardMath.runEggCount(catchScore)
    return {
        rewardConfigVersion = Config.RunRewardConfigVersion,
        catchScore = eggCount,
        eggCount = eggCount,
        crystals = RewardMath.runCrystals(eggCount),
        nestCount = RewardMath.nestCount(eggCount, runSeconds),
        accountXP = eggCount * 10 // 3, -- BD-418: 12 eggs per 500 food, so ~3.33 XP per egg keeps XP per run unchanged (500 food = 40 XP)
    }
end

-- Deterministic, bounded egg identifiers: retries and reconnects cannot mint new IDs.
function RewardMath.runEggId(runId: string, ordinal: number): string
    return "run:" .. runId .. ":" .. tostring(ordinal)
end
function RewardMath.nestId(runId: string, ordinal: number): string
    return "nest:" .. runId .. ":" .. tostring(ordinal)
end

local function weightedChoice(rows, rng: Random)
    local total = 0
    for _, row in rows do total += row.weight end
    local roll = rng:NextNumber(0, total)
    local cumulative = 0
    for _, row in rows do
        cumulative += row.weight
        if roll <= cumulative then return row end
    end
    return rows[#rows]
end

-- Run-size species boost per rarity tier (BD-044): a batch of N eggs scales tier t by
-- 1 + s * (SpeciesRunBoost[t] - 1), s = clamp((N - free) / (max - free), 0, 1) (BD-1032): a run of up to EggRarityBoostFreeEggs
-- (a normal 15-egg run) and a single shop egg get base odds; the boost is full at EggRarityBoostMaxEggs.
function RewardMath.speciesWeights(eggCount: number?)
    local maxEggs = Config.EggRarityBoostMaxEggs
    local free = Config.EggRarityBoostFreeEggs or 1
    local s = math.clamp(((eggCount or 1) - free) / math.max(1, maxEggs - free), 0, 1)
    local rows = {}
    for _, row in Config.ChestSpeciesWeights do
        local gain = Config.SpeciesRunBoost[Config.SpeciesRarities[row.speciesId]] or 1
        table.insert(rows, {speciesId = row.speciesId, weight = row.weight * (1 + s * (gain - 1))})
    end
    return rows
end

-- BD-1316 (docs/250 S3): the featured dinos of the biome the island is in get about x2 weight (Shared/BiomeFeatured), server only, while
-- Config.BiomeFeaturedEnabled is on AND the biome rules are live. Returns `rows` itself (same table, nothing read, nothing changed) with the flag
-- off, so a flag-off build rolls exactly as before. `biome` is for tests; the game reads the workspace attribute CurrentBiome (set by BiomeService).
-- Nobody drops to 0 and the number of random draws is the same, so every dino stays hatchable and only the odds move.
function RewardMath.featuredWeights(rows: {any}, biome: string?): {any}
    if (Config :: any).BiomeFeaturedEnabled ~= true then return rows end
    local Featured = require(ReplicatedStorage.Shared.BiomeFeatured)
    if not Featured.enabled(Config) then return rows end
    local current = biome
    if current == nil then
        local ok, value = pcall(function() return workspace:GetAttribute("CurrentBiome") end)
        current = if ok and type(value) == "string" then value else nil
    end
    if current == nil then return rows end
    return Featured.apply(rows, current)
end

-- Species roll for one egg. Quantity is now always one dinosaur.
-- `origin` (BD-604, docs/149) names where the egg comes from: "run" (earned in a run) or "nest" (a free bonus nest) are the ONLY origins that
-- may carry a secret species, and only while Config.SecretSpeciesEnabled is true. Every other caller (the crystal shop, legacy chests) passes
-- nothing. With the flag off or no origin this function is exactly what it was: the same random draws in the same order, the same fields, and
-- SecretSpeciesConfig is never required.
function RewardMath.computeChestReward(rng: Random?, eggCount: number?, origin: string?)
    local random = rng or Random.new()
    local rows = RewardMath.featuredWeights(RewardMath.speciesWeights(eggCount))
    local speciesRow = weightedChoice(rows, random)
    local quantityRow = weightedChoice(Config.ChestQuantityWeights, random)
    local reward = {
        rewardConfigVersion = Config.RunRewardConfigVersion,
        speciesId = speciesRow.speciesId,
        mutationId = "base",
        count = quantityRow.count,
    }
    if origin ~= nil and Config.SecretSpeciesEnabled == true then
        -- Lazy require: the module is loaded only when the flag is on. The secret roll comes AFTER the normal draws, so the normal species,
        -- quantity and the random state they consumed are identical either way. The normal species stays in reward.speciesId; a secret is
        -- the additive reward.secretSpeciesId (an older reader still sees a valid egg).
        local Secret = require(ReplicatedStorage.Shared.SecretSpeciesConfig)
        Secret.attach(reward, random, origin)
    end
    return reward
end

return RewardMath
