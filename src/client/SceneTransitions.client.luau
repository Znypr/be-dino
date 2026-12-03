--!strict
-- BD-1364 (docs/257 slice 1): starts the scene transition kit and plays the island arrival. ONLY while
-- Config.SceneTransitionsEnabled is on (flag off: this script returns on its first lines and nothing changes).
-- When the character's RunState goes Sanctuary -> Active (a run starts, from the Island Gate or the EXPLORE button), the
-- screen opens with an iris on the island; on the FIRST run of the session the camera also swoops down to the dino under
-- letterbox bars (any tap skips it). The closing half happens at the Island Gate (HubGateClient -> SceneKit.gate).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
if (Config :: any).SceneTransitionsEnabled ~= true then return end

local R = require(Shared:WaitForChild("TransitionRules"))
local Settings = require(Shared:WaitForChild("SettingsModel"))
local Kit = require(script.Parent:WaitForChild("SceneKit"))

local player = Players.LocalPlayer
local runs = 0
local goingHome = false -- BD-1377: a run was settled; the next character that spawns at home opens the fade

local function arriveHome(character: Model)
    if not goingHome then return end
    goingHome = false
    character:WaitForChild("HumanoidRootPart", 5)
    task.wait() -- one frame so the follow camera is on the new dino before the fade opens
    Kit.arrive("arriveHome", false)
end

local watched: {[Model]: boolean} = setmetatable({}, {__mode = "k"}) :: any
local function watch(character: Model)
    if watched[character] then return end -- the first character can arrive both here and through CharacterAdded
    watched[character] = true
    local last = character:GetAttribute("RunState")
    character:GetAttributeChangedSignal("RunState"):Connect(function()
        local now = character:GetAttribute("RunState")
        if R.isRunStart(last, now) then
            runs += 1
            Kit.arrive("arriveIsland", R.swoopWanted(Settings.calm(), runs))
        elseif R.isRunSettled(last, now) then
            goingHome = true
            local recipe = R.recipe("arriveHome", Settings.calm())
            task.delay(R.homeCloseDelay((Config :: any).RespawnDelaySeconds, recipe), function()
                if goingHome and player.Character == character then Kit.close("arriveHome", R.Home.timeout) end
            end)
        end
        last = now
    end)
    if character ~= nil and goingHome then task.spawn(arriveHome, character) end
end

Kit.start()
if player.Character then watch(player.Character) end
player.CharacterAdded:Connect(watch)
