--!strict
-- BD-1283 slice 1 (docs/245 #2 "growth, the core mechanic, barely shows"): pure rules for the bigger SIZE plate, ONLY while
-- Config.GrowthStarEnabled is on (client/PhoneHud draws it; flag off = this file is never read). No Roblox services, no Instances:
-- tools/verify_growth_star.py runs it offline next to HudRules and ScaleLadder.
--   * a size ladder of short kid words (docs/72): the plate shows the size you are now on the left and the NEXT one on the right
--     (SMALL -> LARGE), the bar fills from one step to the next;
--   * crossing a step in a run = one "GROWN!" call-out (scale pulse, the existing level_up cue).
-- The steps are dino SCALES (what the body really shows, HudRules.sizeFor): the first three come inside a normal run (about 50-65 growth,
-- HudRules.BarFullGrowth / ScaleLadder stage "run"), the later ones are the ScaleLadder stages run / mid / long / max. Nothing here
-- changes growth, food or any reward.
local Rules = {}

Rules.Steps = {
    {word = "TINY", scale = 1},
    {word = "SMALL", scale = 1.15},
    {word = "LARGE", scale = 1.3},
    {word = "HUGE", scale = 1.52, stage = "run"},
    {word = "GIANT", scale = 2, stage = "mid"},
    {word = "TITAN", scale = 3, stage = "long"},
    {word = "MEGA", scale = 4, stage = "max"},
}
Rules.TopWord = "MAX" -- right of the bar once the last step is reached
Rules.GrownWord = "GROWN!"
Rules.Sound = "level_up" -- an existing registered reward cue (Sfx.Sounds); no new sound
Rules.PulseFrom, Rules.PulsePeak = 0.6, 1.15 -- the call-out grows from 60 % past full size, then settles at 1
Rules.PulseSeconds = 0.5 -- docs/245: a 0.5 s scale pulse
Rules.HoldSeconds = 1.1 -- the call-out stays this long, then fades
Rules.FadeSeconds = 0.3
-- docs/245 #2 colours: fill, its top highlight, the border
Rules.Fill, Rules.Highlight, Rules.Border = "#7CFF36", "#D9FF9D", "#252119"

-- The body scale for a growth score: the same curve as HudRules.sizeFor / Dinosaur.scaleForScore (cap 4).
function Rules.scaleFor(growth: any): number
    local g = if typeof(growth) == "number" and growth == growth and growth ~= math.huge then math.max(0, growth) else 0
    return math.min(4, math.sqrt(1 + g / 50))
end

-- The growth score where a scale is reached (the inverse of scaleFor).
function Rules.growthFor(scale: number): number
    return 50 * (scale * scale - 1)
end

-- Which step the dino is on (1..#Steps) for a growth score. Bad input = step 1.
function Rules.stepFor(growth: any): number
    local s = Rules.scaleFor(growth)
    local at = 1
    for i, step in Rules.Steps do
        if s + 1e-9 >= step.scale then at = i end
    end
    return at
end

-- The plate: the word now, the word next (TopWord at the last step) and the bar fill 0..1 from this step to the next (by body scale).
function Rules.plate(growth: any): (string, string, number)
    local i = Rules.stepFor(growth)
    local now, nextStep = Rules.Steps[i], Rules.Steps[i + 1]
    if nextStep == nil then return now.word, Rules.TopWord, 1 end
    local fill = (Rules.scaleFor(growth) - now.scale) / (nextStep.scale - now.scale)
    return now.word, nextStep.word, math.clamp(fill, 0, 1)
end

-- Did the dino just grow into a new step? Only a rise inside a run counts: never on the first reading (join, respawn), never when a new
-- run resets growth, never outside a run. Several steps at once (a big bite) = ONE call-out. Returns the new step or nil.
function Rules.grown(previous: any, current: any, running: boolean): number?
    if not running or typeof(previous) ~= "number" or typeof(current) ~= "number" then return nil end
    local before, after = Rules.stepFor(previous), Rules.stepFor(current)
    if after > before then return after end
    return nil
end

-- The call-out's pulse: {scale, seconds} keys for the client's tweens (PulseFrom -> PulsePeak in 60 % of the pulse -> 1 in the rest).
-- Reduce Motion: no keys (the call-out just shows at full size and fades).
function Rules.pulseKeys(motion: boolean): {{scale: number, seconds: number}}
    if not motion then return {} end
    return {{scale = Rules.PulsePeak, seconds = Rules.PulseSeconds * 0.6}, {scale = 1, seconds = Rules.PulseSeconds * 0.4}}
end

-- The longest plate word (so the client sizes both word boxes once and the plate never jumps).
function Rules.longestWord(): number
    local n = #Rules.TopWord
    for _, step in Rules.Steps do n = math.max(n, #step.word) end
    return n
end

return Rules
