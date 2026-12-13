--!strict
-- BD-1510: Studio-only QA mutation test hook (docs/270 s8). For the owner's context pictures QA forces, in a Studio Play session:
--   (1) a mutation look (and optionally Shiny / a Gold, Emerald or Diamond stage) on every player's live dino, with a full rebuild;
--   (2) the traits of the next wild spawns (WildCatchService reads wild() where it rolls them).
-- Gate: RunService:IsStudio() on the server AND Config.ArtTestHarnessEnabled (pinned off in every release profile). Outside that,
-- start() returns before connecting anything and look() / wild() always return nil, so every caller keeps today's look exactly.
-- Look only: this file never touches a profile, a DataStore or a player attribute; it sets character look attributes and
-- re-renders through Dinosaur.refreshForPlayer. Clearing the workspace attributes restores the real look.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Config = require(ReplicatedStorage.Shared.Config)
local Rules = require(script.Parent.MutationTestRules)

local Hook = {}
local active = false
local mutationIds: {string} = {}

local function get(name: string): any
    return workspace:GetAttribute(name)
end

-- The forced look of the player's dino, or nil (always nil unless Studio AND the switch).
function Hook.look(): {[string]: any}?
    if not active then return nil end
    return Rules.read(get, "look", mutationIds)
end

-- The forced traits of the next wild spawns, or nil (always nil unless Studio AND the switch).
function Hook.wild(): {[string]: any}?
    if not active then return nil end
    return Rules.read(get, "wild", mutationIds)
end

function Hook.start(dinosaur: any)
    if not Rules.allowed(RunService:IsStudio(), Config) then return end
    active = true
    for _, row in require(ReplicatedStorage.Shared.ProgressionConfig).EventMutations do table.insert(mutationIds, row.id) end
    warn("[Be Dino] BD-1510 mutation test hook is ON (Studio + " .. Rules.Switch .. "); look only, never saved")
    local lastKey = ""
    local function apply(player: Player)
        local character = player.Character
        if not character or character:GetAttribute("DinoAttached") ~= true then return end
        local look = Hook.look()
        -- the layer on top of the real look (read, never written: the player's equipped values); cleared = the real look at once
        local realMutation = player:GetAttribute("EquippedEventMutation")
        character:SetAttribute("EventMutationId", if look and look.mutationId then look.mutationId
            elseif typeof(realMutation) == "string" then realMutation else "")
        character:SetAttribute("ShinyDinosaur", (look ~= nil and look.shiny == true) or player:GetAttribute("EquippedShiny") == true)
        pcall(dinosaur.refreshForPlayer, character, player) -- the stage (MutationVisual) is layered inside refreshForPlayer
        -- the client drops its local mesh and rebuilds it in full (genes bake + stage + mutation bake), ResourceVisuals
        character:SetAttribute("BeDinoTestLookSeq", ((character:GetAttribute("BeDinoTestLookSeq") :: number?) or 0) + 1)
    end
    local function changed()
        local key = Rules.key(Hook.look())
        if key == lastKey then return end
        lastKey = key
        for _, player in Players:GetPlayers() do task.spawn(apply, player) end
    end
    for _, name in Rules.Attributes.look do workspace:GetAttributeChangedSignal(name):Connect(changed) end
    Players.PlayerAdded:Connect(function(player)
        player.CharacterAdded:Connect(function() task.delay(2, apply, player) end)
    end)
    for _, player in Players:GetPlayers() do
        player.CharacterAdded:Connect(function() task.delay(2, apply, player) end)
    end
end

return Hook
