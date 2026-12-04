--!nonstrict
-- BD-1378 (docs/259): builds and animates one dino's 3D anime shells (Shared/FxRecipes3D). Client only, local parts, nothing
-- replicates. One RenderStepped loop drives every live handle so spins stay smooth even when FxRig:update ticks at 30 Hz.
--   local h = Fx3D.attach(root, kind, item, {device, reduce, detail})   -- nil when this dino has no 3D look (or no meshes bound)
--   h:update(scale, moving)                                             -- dino size and whether it walks (trails drop shells)
--   h:destroy()
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local R3 = require(Shared.FxRecipes3D)
local Slots = require(Shared.AssetSlots)

local Fx3D = {}
Fx3D.__index = Fx3D

local FEET = -1.7 -- same anchor height as FxRig (studs below the root at scale 1)
local live = {}
local conn: RBXScriptConnection? = nil

local function c3(c) return Color3.fromRGB(c[1], c[2], c[3]) end

local function shell(meshId: string, layer)
    local p = Instance.new("Part")
    p.Name = "Fx3D_" .. layer.mesh
    p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
    p.Size = Vector3.new(0.2, 0.2, 0.2)
    p.Material = Enum.Material.Neon
    p.Color = c3(layer.color)
    p.Transparency = 1
    local m = Instance.new("SpecialMesh")
    m.MeshType = Enum.MeshType.FileMesh
    m.MeshId = meshId
    m.Scale = Vector3.zero
    m.Parent = p
    return p, m
end

local function step()
    local now = os.clock()
    for h in live do h:_frame(now) end
end

function Fx3D.attach(root: BasePart, kind: string, item, opts)
    local layers = R3.layers(kind, item, opts)
    if #layers == 0 then return nil end
    local folder = workspace:FindFirstChild("LocalDinoFX3D")
    if not folder then
        folder = Instance.new("Folder")
        folder.Name = "LocalDinoFX3D"
        folder.Parent = workspace
    end
    local self = setmetatable({root = root, scale = 1, moving = false, shells = {}, born = os.clock(), nextDrop = 0, alive = true}, Fx3D)
    for _, layer in layers do
        local id = Slots.mesh(R3.Slot[layer.mesh])
        if id then
            local p, m = shell(id, layer)
            p.Parent = folder
            table.insert(self.shells, {part = p, mesh = m, layer = layer, dropped = -100, at = CFrame.identity})
        end
    end
    if #self.shells == 0 then return nil end
    live[self] = true
    if not conn then conn = RunService.RenderStepped:Connect(step) end
    return self
end

function Fx3D:update(scale: number, moving: boolean)
    self.scale, self.moving = scale, moving
end

function Fx3D:_frame(now: number)
    local root = self.root
    if not root.Parent then self:destroy() return end
    local s = self.scale * R3.Size / R3.NATIVE
    local t = now - self.born
    local feet = root.CFrame * CFrame.new(0, FEET * self.scale, 0)
    local base = CFrame.new(feet.Position)
    local drop = false
    if self.moving and now >= self.nextDrop then
        local pool, gap = 0, nil
        for _, sh in self.shells do if sh.layer.trail then pool += 1 gap = sh.layer.trail.gap end end
        if pool > 0 then
            drop = true
            self.dropIndex = (self.dropIndex or 0) % pool + 1
            self.nextDrop = now + gap
        else
            self.nextDrop = math.huge
        end
    end
    for _, sh in self.shells do
        local layer = sh.layer
        if layer.trail then
            if drop and layer.trail.index == self.dropIndex then
                sh.dropped = now
                local tilt = math.rad(((now * 997) % 70) - 35)
                sh.at = feet * CFrame.new(0, layer.y * self.scale, 1.5 * self.scale) * CFrame.Angles(0, math.pi / 2, tilt)
            end
            local mul, alpha, yaw = R3.trailFrame(layer, now - sh.dropped)
            if mul then
                sh.part.CFrame = sh.at * CFrame.Angles(0, yaw, 0)
                sh.mesh.Scale = Vector3.new(mul[1] * s, mul[2] * s, mul[3] * s)
                sh.part.Transparency = alpha
            else
                sh.part.Transparency = 1
            end
        else
            local mul, alpha, yaw = R3.frame(layer, t)
            local fadeIn = math.clamp(t / 0.35, 0, 1)
            sh.part.CFrame = base * CFrame.new(0, layer.y * self.scale, 0) * CFrame.Angles(0, yaw, 0)
            sh.mesh.Scale = Vector3.new(mul[1] * s, mul[2] * s, mul[3] * s)
            sh.part.Transparency = 1 - (1 - alpha) * fadeIn
        end
    end
end

function Fx3D:destroy()
    if not self.alive then return end
    self.alive = false
    live[self] = nil
    for _, sh in self.shells do sh.part:Destroy() end
    self.shells = {}
    if next(live) == nil and conn then conn:Disconnect() conn = nil end
end

return Fx3D
