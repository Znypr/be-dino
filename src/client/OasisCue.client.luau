--!strict
-- BD-1346 part 1 (docs/253 s3): the "Cool!" cue of the desert oasis drink. ONLY while Config.BiomeOasisDrinkEnabled is on (flag off: this
-- script returns on its first lines and nothing changes). The server (OasisService) sets the character attribute OasisBoost while the +15 %
-- run speed runs; this script shows one toast through the existing stack (Toasts.notify) and plays the registered soft reward cue when it turns
-- on. The toast stack respects Reduce Motion by itself. No new art, no new sound, no icon. Client presentation only.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
if (Config :: any).BiomeOasisDrinkEnabled ~= true then return end

local Rules = require(Shared:WaitForChild("BiomeRules"))
local Theme = require(Shared:WaitForChild("UITheme"))
local Sfx = require(Shared:WaitForChild("Sfx"))
local Toasts = require(script.Parent:WaitForChild("Toasts"))

local player = Players.LocalPlayer
local SOUND = "level_up" -- the registered soft reward cue (EggReadyCue uses it too); no new sound

local function cue()
    Toasts.notify(Rules.OasisCue.title, Theme.Colors.blue, {kind = "good", key = "oasis_drink", body = Rules.OasisCue.body, seconds = 3})
    Sfx.playCue(SOUND)
end

local function watch(character: Model)
    local was = character:GetAttribute("OasisBoost") == true
    character:GetAttributeChangedSignal("OasisBoost"):Connect(function()
        local on = character:GetAttribute("OasisBoost") == true
        if on and not was then cue() end
        was = on
    end)
end

task.spawn(function()
    -- Bootstrap attaches the toast stack at start; a bounded wait in practice
    local gui = player:WaitForChild("PlayerGui"):WaitForChild("BeDinoUI")
    while not Toasts.layer and gui.Parent do task.wait(0.5) end
    if player.Character then watch(player.Character) end
    player.CharacterAdded:Connect(watch)
end)
