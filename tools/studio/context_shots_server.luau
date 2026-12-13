--!nocheck
-- QA context shots (docs/160 s6): SERVER half. Paste once per play session into execute_luau (Server).
-- It only moves the test player's own dino and sets QA look attributes in a throw-away Studio play session of a
-- playtest build: nothing here ships, nothing is saved. Then call the helpers from later execute_luau calls:
--   _G.ctx.place(x, z, yawDeg)        -- stand the player's dino on the ground at (x, z), facing yawDeg (0 = -Z)
--   _G.ctx.hold(x, z, yawDeg, s)      -- place it and KEEP it there for s seconds (use this one for shots)
--   _G.ctx.biome(id)                  -- jump the island to the calm middle of biome id (Studio-only test offset)
--   _G.ctx.mutation(id, s)            -- hold event mutation id ("" = none) on the player's dino for s seconds
--                                        (player attribute EquippedEventMutation -> ProgressionService -> EventMutationId).
--                                        LIMIT: on a live dino only the ring shows; the body tint is baked at model build
--                                        (BD-1510 asks Game Loop for a proper Studio-only hook).
--   _G.ctx.nearestWild(mutated)      -- {x, z, species, mutation} of the nearest wild dino (mutated = only mutated ones)
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local ctx = {}

local function player() return Players:GetPlayers()[1] end

local function groundY(x, z)
    local params = RaycastParams.new()
    local skip = {}
    for _, p in Players:GetPlayers() do if p.Character then table.insert(skip, p.Character) end end
    local wild = workspace:FindFirstChild("BeDinoWild")
    if wild then table.insert(skip, wild) end
    params.FilterDescendantsInstances = skip
    params.FilterType = Enum.RaycastFilterType.Exclude
    local hit = workspace:Raycast(Vector3.new(x, 600, z), Vector3.new(0, -1200, 0), params)
    return if hit then hit.Position.Y else 10
end

function ctx.place(x, z, yaw)
    local c = player().Character
    if not c then return "no character" end
    local y = groundY(x, z)
    local root = c:FindFirstChild("HumanoidRootPart")
    local h = c:FindFirstChildOfClass("Humanoid")
    local lift = (h and h.HipHeight or 2) + (if root then root.Size.Y / 2 else 1) + 0.5
    local cf = CFrame.new(x, y + lift, z) * CFrame.Angles(0, math.rad(yaw or 0), 0)
    c:PivotTo(cf)
    if root then root.AssemblyLinearVelocity = Vector3.zero end
    return string.format("%.1f,%.1f,%.1f", x, y, z)
end

-- A single PivotTo is undone within a frame (the player's dino snaps back to where the game last put it, even with the
-- server as network owner). hold() places the dino and re-pivots it every Heartbeat for `seconds` (default 10) while
-- the shots are taken; a new hold() replaces the old one.
function ctx.hold(x, z, yaw, seconds)
    if ctx.holdConn then ctx.holdConn:Disconnect() ctx.holdConn = nil end
    ctx.place(x, z, yaw)
    local c = player().Character
    if not c then return "no character" end
    local cf = c:GetPivot()
    local t0 = os.clock()
    ctx.holdConn = game:GetService("RunService").Heartbeat:Connect(function()
        if os.clock() - t0 > (seconds or 10) or not c.Parent then
            if ctx.holdConn then ctx.holdConn:Disconnect() ctx.holdConn = nil end
            return
        end
        c:PivotTo(cf)
    end)
    task.wait(1)
    return tostring(c:GetPivot().Position)
end

-- Jump the biome loop to the calm middle of `id` with the Studio-only workspace.BiomeTestOffset (BiomeRotation.clock ignores it live).
function ctx.biome(id)
    local Rot = require(RS.Shared.BiomeRotation)
    local index = table.find(Rot.Order, id)
    if not index then return "unknown biome " .. tostring(id) end
    local n, len = #Rot.Order, Rot.Seconds
    local now = workspace:GetServerTimeNow()
    local cycle = math.floor(now / len)
    local target = (cycle - (cycle % n) + (index - 1)) * len + len / 2
    if target < now - len then target += n * len end
    workspace:SetAttribute("BiomeTestOffset", target - now)
    local t0 = os.clock()
    while workspace:GetAttribute("CurrentBiome") ~= id and os.clock() - t0 < 10 do task.wait(.25) end
    task.wait(3) -- the client kit swap and terrain colours
    return tostring(workspace:GetAttribute("CurrentBiome")) .. " " .. tostring(workspace:GetAttribute("BiomePhase"))
end

-- The profile publish (ProfileRepository) rewrites EquippedEventMutation from the equipped copy, so a plain set is lost
-- within seconds: keep re-setting it for `seconds` (default 20) while the shots are taken. id "" or nil stops.
function ctx.mutation(id, seconds)
    ctx.mutToken = (ctx.mutToken or 0) + 1
    local token = ctx.mutToken
    local p = player()
    p:SetAttribute("EquippedEventMutation", id or "")
    if id and id ~= "" then
        task.spawn(function()
            local t0 = os.clock()
            while ctx.mutToken == token and os.clock() - t0 < (seconds or 20) do
                if p:GetAttribute("EquippedEventMutation") ~= id then p:SetAttribute("EquippedEventMutation", id) end
                task.wait(0.1)
            end
        end)
    end
    task.wait(2.5)
    return tostring(p.Character and p.Character:GetAttribute("EventMutationId"))
end

-- Wild mutations cannot be forced from here: execute_luau's require returns its OWN copy of WildCatchRules, so patching
-- rollTraits never reaches WildCatchService (tried 2026-12-13). Shoot wild mutations that spawn naturally (nearestWild(true))
-- until the Studio-only hook from BD-1510 exists.

function ctx.nearestWild(mutated)
    local c = player().Character
    local me = c and c:GetPivot().Position or Vector3.zero
    local best, bestD = nil, math.huge
    local folder = workspace:FindFirstChild("BeDinoWild")
    for _, w in (if folder then folder:GetChildren() else {}) do
        if not mutated or w:GetAttribute("WildMutation") then
            local d = (w:GetPivot().Position - me).Magnitude
            if d < bestD then best, bestD = w, d end
        end
    end
    if not best then return nil end
    local p = best:GetPivot().Position
    return {x = p.X, z = p.Z, species = best:GetAttribute("WildSpecies"), mutation = best:GetAttribute("WildMutation") or ""}
end

_G.ctx = ctx
return "ctx server ready"
