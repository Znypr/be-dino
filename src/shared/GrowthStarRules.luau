--!strict
-- BD-1283 slice 1 (docs/245 #2 "growth, the core mechanic, barely shows"): pure rules for the bigger SIZE plate, ONLY while
-- Config.GrowthStarEnabled is on (client/PhoneHud draws it; flag off = this file is never read). No Roblox services, no Instances:
-- tools/verify_growth_star.py runs it offline next to PlayCuesRules, HudRules and PhoneHudLayout.
--   * ONE size ladder: the steps are PlayCuesRules.Milestones (the SIZE bar quarters BD-1231 already names: Bigger!, Big dino!, Huge!, Giant!),
--     read here, never copied. The plate shows the size word now on the left and the NEXT one on the right (the milestones' `plate` words);
--     the bar fills from one quarter to the next (HudRules.barFill, so it never disagrees with the body);
--   * crossing a step in a run = ONE call-out: "GROWN!" with the step's own milestone word under it, in capitals; with this flag the BD-1231
--     word banner (client/GrowthPop) stays quiet, so two systems never shout at once.
-- Nothing here changes growth, food or any reward.
local Cues = require(script.Parent.PlayCuesRules)
local Hud = require(script.Parent.HudRules)
local Rules = {}

Rules.StartWord = "SMALL" -- before the first quarter
Rules.TopWord = "MAX" -- right of the bar once the last step is reached
Rules.GrownWord = "GROWN!"
Rules.Sound = "level_up" -- an existing registered reward cue (Sfx.Sounds); no new sound
Rules.PulseFrom, Rules.PulsePeak = 0.6, 1.15 -- the call-out grows from 60 % past full size, then settles at 1
Rules.PulseSeconds = 0.5 -- docs/245: a 0.5 s scale pulse
Rules.HoldSeconds = 1.1 -- the call-out stays this long, then fades
Rules.FadeSeconds = 0.3
-- docs/245 #2 colours: fill, its top highlight, the border
Rules.Fill, Rules.Highlight, Rules.Border = "#7CFF36", "#D9FF9D", "#252119"

-- The steps: {word (plate), fill (HudRules.barFill where it starts), banner (the milestone word, nil for the start)}.
local steps: {{word: string, fill: number, banner: string?}} = {{word = Rules.StartWord, fill = 0, banner = nil}}
for _, m in Cues.Milestones do table.insert(steps, {word = m.plate, fill = m.fill, banner = m.word}) end
Rules.Steps = steps

-- Which step the dino is on (1..#Steps) for a growth score. Bad input = step 1.
function Rules.stepFor(growth: any): number
    local fill = Hud.barFill(if typeof(growth) == "number" and growth ~= math.huge then growth else 0)
    local at = 1
    for i, step in Rules.Steps do
        if fill + 1e-9 >= step.fill then at = i end
    end
    return at
end

-- The plate: the word now, the word next (TopWord at the last step) and the bar fill 0..1 from this step to the next.
function Rules.plate(growth: any): (string, string, number)
    local i = Rules.stepFor(growth)
    local now, nextStep = Rules.Steps[i], Rules.Steps[i + 1]
    if nextStep == nil then return now.word, Rules.TopWord, 1 end
    local fill = (Hud.barFill(if typeof(growth) == "number" then growth else 0) - now.fill) / (nextStep.fill - now.fill)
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

-- The word under GROWN! for a step: its milestone word in capitals, "" for the start step.
function Rules.calloutWord(step: number): string
    local s = Rules.Steps[step]
    return if s and s.banner then string.upper(s.banner) else ""
end

-- The call-out's pulse: {scale, seconds} keys for the client's tweens (PulseFrom -> PulsePeak in 60 % of the pulse -> 1 in the rest).
-- Reduce Motion: no keys (the call-out just shows at full size and fades).
function Rules.pulseKeys(motion: boolean): {{scale: number, seconds: number}}
    if not motion then return {} end
    return {{scale = Rules.PulsePeak, seconds = Rules.PulseSeconds * 0.6}, {scale = 1, seconds = Rules.PulseSeconds * 0.4}}
end

-- The longest plate word (so the client and the layout size both word boxes once and the plate never jumps).
function Rules.longestWord(): number
    local n = #Rules.TopWord
    for _, step in Rules.Steps do n = math.max(n, #step.word) end
    return n
end

return Rules
