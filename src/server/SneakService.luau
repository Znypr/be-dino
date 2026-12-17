--!strict
-- Owner 2026-12-17: run-only sneaking. No save, reward or detection change.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)

local Service = {}
local normalSpeeds: {[Humanoid]: number} = setmetatable({}, {__mode="k"}) :: any
local lastOn: {[Player]: number} = {}

function Service.applyWalkSpeed(character: Model, humanoid: Humanoid, normalSpeed: number)
    normalSpeeds[humanoid] = normalSpeed
    humanoid.WalkSpeed = normalSpeed * (if character:GetAttribute("RunState") == "Active"
        and character:GetAttribute("Sneaking") == true then Config.SneakSpeedMultiplier else 1)
end

local function setSneak(character: Model, humanoid: Humanoid, on: boolean)
    if (character:GetAttribute("Sneaking") == true) == on then return end
    local normalSpeed = normalSpeeds[humanoid] or humanoid.WalkSpeed
    character:SetAttribute("Sneaking", on)
    Service.applyWalkSpeed(character, humanoid, normalSpeed)
end

local function hookCharacter(character: Model)
    character:SetAttribute("Sneaking", false)
    local function reset()
        local h = character:FindFirstChildOfClass("Humanoid")
        if h then setSneak(character,h,false) else character:SetAttribute("Sneaking",false) end
    end
    character:GetAttributeChangedSignal("RunState"):Connect(function()
        if character:GetAttribute("RunState") ~= "Active" then reset() end
    end)
    local h = character:WaitForChild("Humanoid",10)
    if h and h:IsA("Humanoid") then h.Died:Connect(reset) end
end

function Service.start()
    if not Config.SneakEnabled then return end
    local remote = Instance.new("RemoteEvent")
    remote.Name = "SneakAction"
    remote.Parent = ReplicatedStorage:WaitForChild("BeDinoRemotes")
    local function hookPlayer(player: Player)
        player.CharacterAdded:Connect(hookCharacter)
        if player.Character then task.spawn(hookCharacter,player.Character) end
    end
    Players.PlayerAdded:Connect(hookPlayer)
    for _,player in Players:GetPlayers() do hookPlayer(player) end
    Players.PlayerRemoving:Connect(function(player) lastOn[player]=nil end)
    remote.OnServerEvent:Connect(function(player: Player, runId: any, on: any, ...)
        if select("#",...) ~= 0 or typeof(runId) ~= "string" or #runId > 100 or typeof(on) ~= "boolean" then return end
        local character = player.Character
        local h = if character then character:FindFirstChildOfClass("Humanoid") else nil
        if not character or not h or h.Health <= 0 or player:GetAttribute("ProfileState") ~= "Loaded"
            or character:GetAttribute("RunState") ~= "Active" or character:GetAttribute("RunId") ~= runId then return end
        if on then
            local now = os.clock()
            if now-(lastOn[player] or -math.huge)<0.18 then return end
            lastOn[player]=now
        end
        -- Always permit release, even if a rapid key-up follows the key-down.
        setSneak(character,h,on)
    end)
end
return Service
