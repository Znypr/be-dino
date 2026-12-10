--!strict
-- First-time-player copy (docs/112 audit, BD-370). Plain words for 7 to 10 year olds (docs/72): no "catches",
-- "banked" or "bank". Pure strings, no Instances. Checked by tools/verify_ftue_copy.py.
local Copy = {}

Copy.tutorialSteps = {
    { "1", "EAT & GROW", "Walk into food to eat it. Eat lots to find eggs!" },
    { "2", "JUMP & LEAP", "Space to jump, E to leap. Buttons on phone." },
    { "3", "SAVE & HATCH", "Tap HOME to save your eggs. Then open them!" },
}

Copy.homeConfirmLine = "Your run ends and eggs are saved."

local function plural(n: number, one: string, many: string): string
    return if n == 1 then "1 " .. one else string.format("%d %s", n, many)
end

-- "You found 1 egg  •  Growth 65" (was "Banking 1 catches  •  65 growth")
function Copy.homeConfirmTotals(eggs: number, growth: number): string
    return string.format("You found %s  •  Growth %d", plural(eggs, "egg", "eggs"), math.floor(growth))
end

Copy.runCompleteEggsLabel = "Eggs found"
Copy.runCompleteDinosLabel = "Dinos caught" -- BD-1426: the catch loop's Run Complete row (only with Config.WildCatchEnabled)
Copy.newDinosHomeLine = "Your new dinos are at HOME!" -- BD-1426: replaces "Eat more food to find eggs!" when dinos were kept and no egg waits

-- BD-448: Run Complete rows from LastRun* state, one fact per row, no duplicates. Pure: {{kind, text}}.
-- kinds: eggs, hunting (only when > 0), crystals, nests, nestCrystals, growth (growth is hidden at 0).
function Copy.runCompleteRows(s: {eggs: number?, crystals: number?, nests: number?, nestCrystals: number?, growth: number?, killEggs: number?}): {{string}}
    local rows = {{"eggs", string.format("%s  %d", Copy.runCompleteEggsLabel, s.eggs or 0)}}
    if (s :: any).noCrystals ~= true then table.insert(rows, {"crystals", string.format("+%d Crystals", s.crystals or 0)}) end -- BD-1430: pens earn crystals, runs don't
    local kills = s.killEggs or 0
    if kills > 0 then table.insert(rows, {"hunting", string.format("Hunting bonus: +%s", plural(kills, "egg", "eggs"))}) end
    local nests = s.nests or 0
    if nests > 0 then table.insert(rows, {"nests", string.format("+%s", plural(nests, "nest", "nests"))}) end
    if (s.nestCrystals or 0) > 0 then table.insert(rows, {"nestCrystals", string.format("Extra nests: +%d Crystals", s.nestCrystals)}) end
    if math.floor(s.growth or 0) > 0 then table.insert(rows, {"growth", string.format("Growth  %d", math.floor(s.growth))}) end
    return rows
end

-- Sanctuary card (smoke test 2026-10-16: it still said "clusters" and "Bank catches")
Copy.sanctuaryTip1 = "Eat food to grow. Jump hills and avoid bigger dinos!"
Copy.sanctuaryTip2 = "Tap HOME to save your eggs, then open them."

-- BD-1163 (docs/225) starter run: the first run of a brand-new player. Short, obvious words (docs/72); the number comes from the rule, never typed by hand.
function Copy.starterCardTitle(eggs: number): string
    return string.format("%s found!", plural(math.max(1, math.floor(eggs)), "egg", "eggs"))
end
-- BD-1384 (owner playtest 2026-12-10: "idk what home is"): the card names the same place as the HUD Home tile and the Welcome card: HOME.
Copy.starterCardButton = "Go HOME!"
Copy.starterCardLine = "Tap HOME to open them!"
Copy.starterCardHeading = "Great job!"
Copy.starterRunAgain = "Run again to find new dinos!"
Copy.starterTrailHint = "Follow the shiny food!" -- BD-1175: one toast when the starter's own food trail appears (docs/225 section 7)

-- BD-1214 (docs/240 step 3, style tile v3 board 9): the Welcome steps on the style rules: three cards, a real picture each (AssetSlots /
-- UIIconAssets slot), a two-word title and one short line (kid copy, little reading). {title, line, picture slot}.
Copy.welcomeSteps = {
    { "Eat and grow", "Walk into food to eat it.", "golden_drumstick_icon" },
    { "Find eggs", "Eat lots to find eggs!", "egg_green_spotted" },
    { "Hatch them", "Tap HOME, then open your eggs.", "egg_nest" },
}
-- BD-1214 (style tile v2 board 6): Run complete as label / value rows ({label, value}), the same facts and rules as runCompleteRows.
function Copy.runCompleteFacts(s: {eggs: number?, crystals: number?, nests: number?, nestCrystals: number?, growth: number?, killEggs: number?}): {{string}}
    local rows = {{Copy.runCompleteEggsLabel, tostring(math.floor(s.eggs or 0))}}
    if (s :: any).noCrystals ~= true then table.insert(rows, {"Crystals", string.format("+%d", math.floor(s.crystals or 0))}) end -- BD-1430: pens earn crystals, runs don't
    local kills = s.killEggs or 0
    if kills > 0 then table.insert(rows, {"Hunting bonus", "+" .. plural(kills, "egg", "eggs")}) end
    if (s.nests or 0) > 0 then table.insert(rows, {"Nests", string.format("+%d", s.nests :: number)}) end
    if (s.nestCrystals or 0) > 0 then table.insert(rows, {"Extra nests", string.format("+%d Crystals", s.nestCrystals :: number)}) end
    if math.floor(s.growth or 0) > 0 then table.insert(rows, {"Growth", tostring(math.floor(s.growth :: number))}) end
    return rows
end
Copy.homeTip = "Eat food to grow big!" -- BD-1214: Home's one line when no egg waits
Copy.runCheer = "Great run!" -- BD-1214: Run complete, under the trophy
Copy.runCheerDefeat = "Good try!"
-- The line under the egg pictures: how many eggs wait to be opened (0 = the no-eggs line).
function Copy.eggsReadyLine(n: number): string
    if n <= 0 then return "Eat more food to find eggs!" end
    return plural(math.floor(n), "egg is", "eggs are") .. " ready to hatch!"
end

return Copy
