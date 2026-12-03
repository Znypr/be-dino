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

-- BD-1367: where the intro looks. volcano = its WorldV3 landmark site, aimed at part of the terrain top (one downward ray); the
-- others = the landmark meshes by name. A shot whose landmark is missing is left out (never a shot of empty ground).
local LandmarkMesh = {giant_tree = "landmark_v3_giant_tree", lagoon_arch = "landmark_v3_lagoon_arch"}
local function introAnchors(): any
    local anchors = {}
    local W = require(Shared:WaitForChild("WorldV3"))
    for _, id in R.Intro.order do
        if id == "volcano" then
            for _, site in W.Landmarks do
                if site.id == "volcano" then
                    local x, z = W.polar(site.angle, site.r)
                    local hit = workspace:Raycast(Vector3.new(x, 600, z), Vector3.new(0, -700, 0))
                    if hit and hit.Instance == workspace.Terrain then
                        table.insert(anchors, {x = x, y = hit.Position.Y * R.Intro.volcano.aim, z = z, size = R.Intro.volcano.size})
                    end
                end
            end
        else
            local mesh = workspace:FindFirstChild(LandmarkMesh[id], true)
            if mesh and mesh:IsA("BasePart") then
                local p, s = mesh.Position, mesh.Size
                table.insert(anchors, {x = p.X, y = p.Y, z = p.Z, size = math.max(s.X, s.Y, s.Z)})
            end
        end
    end
    return {anchors = anchors, center = {x = W.CenterX, z = W.CenterZ}}
end

-- The first run of a session: a starter (never settled a run) gets the intro. PrivateState can arrive a moment after join
-- (the loading screen still covers it), so wait for it briefly, never long.
local function arriveIsland()
    local intro = nil
    if runs == 1 and not Settings.calm() then
        local Private = require(script.Parent:WaitForChild("PrivateState"))
        local waited = 0
        while not Private.isReady() and waited < 1.5 do waited += task.wait(0.05) end
        if R.introWanted(Settings.calm(), runs, Private.num("StarterRun") == 1, workspace.StreamingEnabled) then intro = introAnchors() end
    end
    Kit.arrive("arriveIsland", R.swoopWanted(Settings.calm(), runs), intro)
end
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
            task.spawn(arriveIsland)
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
