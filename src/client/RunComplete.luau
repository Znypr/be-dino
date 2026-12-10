--!strict
-- BD-448: Run Complete body (was inline in Bootstrap). Reserved trophy slot so nothing jumps while the image loads;
-- one row per fact with an icon (eggs, crystals, nests); no duplicate egg line; Growth hidden at 0 (docs/72, docs/114).
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Copy = require(Shared.FtueCopy)
local Config = require(Shared.Config) :: any
local Rules = require(Shared.PlayAgain) -- BD-1199

local RunComplete = {}

local ICON = {eggs = "egg", crystals = "amber", nests = "egg_nest", nestCrystals = "amber", growth = "leaf"}

-- d: {body, C, label, box, art, button, num, oops, hasEggs, back, openEggs}
function RunComplete.build(d: any)
    if Config.ScreensCohesionEnabled == true then -- BD-1214 (docs/240 step 3): the same facts and buttons on the style rules
        d.mode = require(script.Parent.StarterRunClient).resultsMode(d.hasEggs)
        d.streak = (Config.PlayAgainEnabled == true and Rules.text(d.num("LastRunStreak"))) or nil -- the soft streak line, only with PlayAgainEnabled
        d.eggsWaiting = d.num("ActiveChestCount") + d.num("QueuedEggsWaiting") -- eggs to open, the same sum the HUD reads
        d.str = d.str or require(script.Parent.PrivateState).str -- BD-1426: the kept wild dinos' names (LastRunWildNames)
        return require(script.Parent.ScreensCohesion).results(d)
    end
    local body, C, oops = d.body, d.C, d.oops
    local slot = d.box(body, 30, 46 + oops, 220, 220, C.panel, body.ZIndex + 1) -- reserved: sized before the trophy image loads
    d.art(slot, "trophy", 10, 10, 200)
    local rows = Copy.runCompleteRows({
        eggs = d.num("LastRunCatchScore"), crystals = d.num("LastRunCrystals"), nests = d.num("LastRunNestCount"),
        nestCrystals = d.num("LastRunNestCrystals"), growth = d.num("LastRunGrowthScore"), killEggs = d.num("LastRunKillEggs"),
        noCrystals = Config.CrystalPensEnabled == true, -- BD-1430: eggs and catches only
    } :: any)
    local color = {eggs = C.blue, crystals = C.gold, nests = C.accent, nestCrystals = C.gold, growth = C.accent, hunting = C.accent}
    local y = 20 + oops
    for _, row in rows do
        local kind = row[1]
        local primary = kind == "eggs" or kind == "crystals"
        local h = if primary then 64 else 44
        d.art(body, ICON[kind] or "leaf", 280, y + 4, h - 8)
        local text = d.label(body, row[2], 280 + h, y, 800 - 280 - h, h, if primary then 38 else 26, color[kind])
        text.TextXAlignment = Enum.TextXAlignment.Left
        y += h + 6
    end
    local level = d.label(body, "Level " .. d.num("AccountLevel"), 30, 282, 220, 36, 24, C.gold)
    level.TextXAlignment = Enum.TextXAlignment.Center
    -- BD-1199 (docs/239): the soft streak line under the level, only with Config.PlayAgainEnabled; the bonus is already inside the crystals row (the server paid it with the run)
    local streak = if Config.PlayAgainEnabled == true then Rules.text(d.num("LastRunStreak")) else nil
    if streak then d.label(body, streak, 30, 318, 220, 26, 20, C.accent).TextXAlignment = Enum.TextXAlignment.Center end
    -- BD-1163 (docs/225): on the starter run OPEN EGGS is the only big button ("openOnly"); "wait" = its eggs are still being saved
    local mode = require(script.Parent.StarterRunClient).resultsMode(d.hasEggs)
    if mode == "normal" then d.button(body, "Back home", if d.hasEggs then 30 else 212, 348, if d.hasEggs then 370 else 400, 48, C.accent, d.back) end
    if d.hasEggs then d.button(body, "OPEN EGGS", if mode == "normal" then 424 else 212, 348, if mode == "normal" then 370 else 400, 48, C.gold, d.openEggs) end
end

return RunComplete
