--!nonstrict
-- FX showcase (BD-1372, tools/fx_showcase/README.md): every aura, trail, event mutation and the lab footprints side by side on walking dinos, built with the
-- game's REAL effect code (client/FxRig + shared/FxRecipes). Studio test places only (never Place1). Press Play.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.ProgressionConfig)
local Look = require(Shared.MutationLook)

local player = Players.LocalPlayer
local Rig = require(player:WaitForChild("PlayerScripts"):WaitForChild("Client", 60):WaitForChild("FxRig", 60))
local character = player.Character or player.CharacterAdded:Wait()
-- Clean FX lab place (owner 2026-12-04: no game in the test place): the dino comes from ReplicatedStorage.LabDinos (a published
-- low-poly dino model loaded in Edit, see README). Old game-copy places fall back to the character's LocalMeshVisual.
local labDinos = game:GetService("ReplicatedStorage"):FindFirstChild("LabDinos")
local template = if labDinos then labDinos:FindFirstChildWhichIsA("Model") else character:WaitForChild("LocalMeshVisual", 60)
if not template then warn("FxShowcase: no dino template (ReplicatedStorage.LabDinos or LocalMeshVisual)") return end
task.wait(1)

local ORIGIN = Vector3.new(0, 600, 0)
local COL, ROW, LANE, SPEED = 18, 44, 22, 9
local FOOT_L, FOOT_R = "rbxassetid://95774401273236", "rbxassetid://136137589357951"
local SPARKS = "rbxassetid://128440678279546"

local stage = Instance.new("Folder")
stage.Name = "FxShowcase"
stage.Parent = workspace

local function part(size, cf, color, name)
    local p = Instance.new("Part")
    p.Name = name or "Part"
    p.Anchored, p.Size, p.CFrame, p.Color = true, size, cf, color
    p.Material, p.TopSurface, p.BottomSurface = Enum.Material.SmoothPlastic, Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
    p.Parent = stage
    return p
end

local function label(parent, text, sub, color)
    local gui = Instance.new("BillboardGui")
    gui.Size, gui.StudsOffsetWorldSpace, gui.AlwaysOnTop, gui.MaxDistance = UDim2.fromOffset(220, 56), Vector3.new(0, 7.5, 0), false, 160
    local t = Instance.new("TextLabel")
    t.Size, t.BackgroundTransparency, t.Font, t.TextScaled = UDim2.new(1, 0, 0.62, 0), 1, Enum.Font.FredokaOne, true
    t.Text, t.TextColor3, t.TextStrokeTransparency = text, Color3.new(1, 1, 1), 0
    t.Parent = gui
    local s = Instance.new("TextLabel")
    s.Size, s.Position, s.BackgroundTransparency, s.Font, s.TextScaled = UDim2.new(1, 0, 0.38, 0), UDim2.fromScale(0, 0.62), 1, Enum.Font.FredokaOne, true
    s.Text, s.TextColor3, s.TextStrokeTransparency = sub, color, 0
    s.Parent = gui
    gui.Parent = parent
end

local RARITY = {Common = Color3.fromRGB(190, 200, 215), Uncommon = Color3.fromRGB(110, 220, 120), Rare = Color3.fromRGB(90, 170, 255),
    Epic = Color3.fromRGB(190, 120, 255), Legendary = Color3.fromRGB(255, 200, 60), Mythic = Color3.fromRGB(255, 120, 200)}

local rowsZ = {0, ROW, 2 * ROW, 3 * ROW}
part(Vector3.new(14 * COL, 1, 4 * ROW + 20), CFrame.new(ORIGIN + Vector3.new(4.5 * COL, -0.5, 1.5 * ROW)), Color3.fromRGB(74, 118, 64), "Floor")

-- signboards on two posts, facing the viewer (-Z): one per lane (name + what it is) and one title per row
local function board(center: Vector3, w: number, h: number, lines)
    for _, dx in ipairs({-w / 2 + 0.4, w / 2 - 0.4}) do
        part(Vector3.new(0.4, center.Y - ORIGIN.Y, 0.4), CFrame.new(Vector3.new(center.X + dx, (center.Y + ORIGIN.Y) / 2 - h / 2, center.Z)), Color3.fromRGB(92, 64, 40), "Post")
    end
    local b = part(Vector3.new(w, h, 0.4), CFrame.lookAt(center, center + Vector3.new(0, 0, -1)), Color3.fromRGB(255, 247, 227), "Sign")
    local frame = part(Vector3.new(w + 0.4, h + 0.4, 0.3), b.CFrame * CFrame.new(0, 0, 0.1), Color3.fromRGB(40, 32, 24), "SignFrame")
    frame.Parent = b
    local gui = Instance.new("SurfaceGui")
    gui.Face, gui.SizingMode, gui.PixelsPerStud, gui.LightInfluence = Enum.NormalId.Front, Enum.SurfaceGuiSizingMode.PixelsPerStud, 40, 0
    gui.Parent = b
    local list = Instance.new("UIListLayout")
    list.VerticalAlignment, list.HorizontalAlignment, list.Padding = Enum.VerticalAlignment.Center, Enum.HorizontalAlignment.Center, UDim.new(0, 4)
    list.Parent = gui
    for _, l in ipairs(lines) do
        local t = Instance.new("TextLabel")
        t.Size, t.BackgroundTransparency, t.Font, t.TextScaled = UDim2.new(0.94, 0, l.h, 0), 1, Enum.Font.FredokaOne, true
        t.Text, t.TextColor3 = l.text, l.color
        local s = Instance.new("UIStroke") s.Color, s.Thickness = Color3.fromRGB(40, 32, 24), l.stroke or 0 s.Parent = t
        t.Parent = gui
    end
end
local function laneSign(x: number, z: number, name: string, sub: string, subColor: Color3)
    board(Vector3.new(x, ORIGIN.Y + 4.2, z), 9, 2.8, {
        {text = name, color = Color3.fromRGB(58, 47, 30), h = 0.5},
        {text = sub, color = subColor, h = 0.36, stroke = 2},
    })
end
local function rowTitle(z: number, title: string, note: string)
    board(Vector3.new(ORIGIN.X - COL, ORIGIN.Y + 6, z), 14, 5, {
        {text = title, color = Color3.fromRGB(58, 47, 30), h = 0.5},
        {text = note, color = Color3.fromRGB(106, 90, 62), h = 0.3},
    })
end
rowTitle(rowsZ[1], "AURAS", "glow around the dino, grows with rarity")
rowTitle(rowsZ[2], "TRAILS", "ribbon behind a running dino")
rowTitle(rowsZ[3], "EVENT MUTATIONS", "won in weather events")
rowTitle(rowsZ[4], "FOOTPRINTS + COMBOS", "prints are a lab prototype")

local walkers = {}
-- the clone keeps the character's old WorldPivot (far from the body): give it a pivot at the feet, facing like the dino
local hrp0 = if labDinos then nil else character:WaitForChild("HumanoidRootPart")
local bbCf0, box = template:GetBoundingBox()
local feet = bbCf0.Position - Vector3.new(0, box.Y / 2, 0)
local head, tail
for _, p in ipairs(template:GetDescendants()) do
    if p:IsA("BasePart") then
        if p.Name:lower():find("head") then head = p.Position elseif p.Name:lower():find("tail") then tail = p.Position end
    end
end
local fallbackFwd = if hrp0 then hrp0.CFrame.LookVector else bbCf0.LookVector
local fwd = if head and tail then Vector3.new(head.X - tail.X, 0, head.Z - tail.Z) else fallbackFwd
if fwd.Magnitude < 0.01 then fwd = fallbackFwd end
local PIVOT = CFrame.lookAt(feet, feet + fwd.Unit) -- the pivot's front = the dino's head
local ROOT_LIFT = if hrp0 then hrp0.Position.Y - feet.Y else box.Y * 0.45 -- FxRig expects the root at hip height, like a real character
local function dino(x, z, name, sub, subColor)
    local root = part(Vector3.new(2, 2, 2), CFrame.new(), Color3.new(), "Root")
    root.Transparency, root.CanCollide, root.CanQuery, root.CanTouch = 1, false, false, false
    local v = template:Clone()
    for _, d in ipairs(v:GetDescendants()) do
        if d:IsA("LuaSourceContainer") then d:Destroy()
        elseif d:IsA("BasePart") then d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch = true, false, false, false end
    end
    v.WorldPivot = PIVOT
    v.Name = "ShowDino"
    v.Parent = stage
    laneSign(ORIGIN.X + x, ORIGIN.Z + z + LANE / 2 + 5, name, sub, subColor)
    local w = {root = root, visual = v, x = ORIGIN.X + x, z0 = ORIGIN.Z + z, t = (x * 0.37) % 1, rigs = {}, prints = nil, travelled = 0, side = 1}
    table.insert(walkers, w)
    return w
end

local function attach(w, kind, item)
    if item then table.insert(w.rigs, Rig.attach(w.root, kind, item, {detail = "full", device = "desktop", reduce = false})) end
end

local function footprints(w)
    local pool = {}
    for i = 1, 10 do
        local p = part(Vector3.new(3.1, 0.1, 3.1), CFrame.new(0, -1000, 0), Color3.new(), "Print")
        p.Transparency, p.CanCollide, p.CanQuery, p.CanTouch = 1, false, false, false
        local d = Instance.new("Decal")
        d.Face, d.Texture = Enum.NormalId.Top, if i % 2 == 0 then FOOT_L else FOOT_R
        d.Parent = p
        local a = Instance.new("Attachment")
        a.Position = Vector3.new(0, 0.2, 0)
        a.Parent = p
        local e = Instance.new("ParticleEmitter")
        e.Texture, e.FlipbookLayout, e.FlipbookMode, e.Rate = SPARKS, Enum.ParticleFlipbookLayout.Grid4x4, Enum.ParticleFlipbookMode.Random, 0
        e.LightEmission, e.Lifetime, e.Speed, e.SpreadAngle = 0.5, NumberRange.new(0.7, 1.3), NumberRange.new(1.5, 3), Vector2.new(40, 40)
        e.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(0.3, 0.7), NumberSequenceKeypoint.new(1, 0)})
        e.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0.2), NumberSequenceKeypoint.new(1, 1)})
        e.Acceleration, e.Color = Vector3.new(0, 3, 0), ColorSequence.new(Color3.fromRGB(255, 190, 90))
        e.Parent = a
        pool[i] = {part = p, decal = d, emitter = e, born = -100}
    end
    w.prints = {pool = pool, next = 1}
end

local function stamp(w, cf, now)
    local s = w.prints.pool[w.prints.next]
    w.prints.next = w.prints.next % #w.prints.pool + 1
    w.side = -w.side
    local half = box.X * 0.5 * 0.9
    s.part.CFrame = cf * CFrame.new(w.side * half * 0.5, 0, 0) + Vector3.new(0, 0.07 - cf.Position.Y + ORIGIN.Y, 0)
    s.decal.Texture = if w.side > 0 then FOOT_R else FOOT_L
    s.born = now
    s.emitter:Emit(5)
end

local function cool(s, now)
    local k = (now - s.born) / 1.8
    if k >= 1 then s.decal.Transparency = 1 return end
    local white, orange, red = Color3.new(1, 1, 1), Color3.fromRGB(255, 170, 90), Color3.fromRGB(110, 45, 35)
    s.decal.Color3 = if k < 0.35 then white:Lerp(orange, k / 0.35) else orange:Lerp(red, (k - 0.35) / 0.65)
    local q = math.clamp((k - 0.45) / 0.55, 0, 1)
    s.decal.Transparency = if k < 0.45 then 0 else q * q * (3 - 2 * q)
end

for i, a in ipairs(Config.Auras) do
    local w = dino((i - 1) * COL, rowsZ[1], a.name, "Aura - " .. a.rarity, RARITY[a.rarity] or Color3.new(1, 1, 1))
    attach(w, "aura", a)
end
for i, t in ipairs(Config.Trails) do
    local w = dino((i - 1) * COL, rowsZ[2], t.name, "Trail - " .. t.rarity, RARITY[t.rarity] or Color3.new(1, 1, 1))
    attach(w, "trail", t)
end
local mutationIds = {"dewdrop", "charged", "frost", "seismic", "ember", "aurora"}
local col = 0
for _, id in ipairs(mutationIds) do
    local item = Look.get(id)
    if item then
        local w = dino(col * COL, rowsZ[3], id:sub(1, 1):upper() .. id:sub(2), "Event mutation", Color3.fromRGB(255, 220, 160))
        attach(w, "mutation", item)
        col += 1
    end
end
local f = dino(0, rowsZ[4], "Fire footprints", "Prototype (lab), not in game", Color3.fromRGB(255, 160, 90))
footprints(f)
local royal, astra, ember
for _, a in ipairs(Config.Auras) do if a.id == "royal" then royal = a end end
for _, t in ipairs(Config.Trails) do if t.id == "astra" then astra = t elseif t.id == "ember" then ember = t end end
local c1 = dino(COL, rowsZ[4], "Royal Nova + Astra", "Combo: best aura + trail", RARITY.Legendary)
attach(c1, "aura", royal) attach(c1, "trail", astra)
local c2 = dino(2 * COL, rowsZ[4], "Ember trail + prints", "Combo: fire set", Color3.fromRGB(255, 160, 90))
attach(c2, "trail", ember) footprints(c2)
local c3 = dino(3 * COL, rowsZ[4], "Royal + Ember mutation", "Combo: aura + mutation", RARITY.Legendary)
attach(c3, "aura", royal) attach(c3, "mutation", Look.get("ember"))

-- Row 5 (BD-1372): the Creator Store Fire Particle VFX Pack (docs/144 pack 1) next to our effects without and with its recipe.
local Z5 = rowsZ[4] + ROW
local floor = stage:FindFirstChild("Floor")
if floor then
    local minZ = floor.Position.Z - floor.Size.Z / 2
    floor.Size = Vector3.new(floor.Size.X, floor.Size.Y, (ORIGIN.Z + Z5 + LANE / 2 + 14) - minZ)
    floor.Position = Vector3.new(floor.Position.X, floor.Position.Y, minZ + floor.Size.Z / 2)
end
rowTitle(Z5, "PACK RECIPE", "left: the pack we found; then ours now / ours with its recipe")
local function attachP(w, kind, item, pack)
    if item then table.insert(w.rigs, Rig.attach(w.root, kind, item, {detail = "full", device = "desktop", reduce = false, packLook = pack})) end
end
local P = game:GetService("ReplicatedStorage"):FindFirstChild("Pack1Ref") -- lab only, see README step 3
local p0 = dino(0, Z5, "Fire Particle pack", "The pack (reference only)", Color3.fromRGB(255, 150, 60))
if P then
    local body = Instance.new("Attachment") body.Position = Vector3.new(0, -1, 0) body.Parent = p0.root
    local feetA = Instance.new("Attachment") feetA.Position = Vector3.new(0, -1.55, 0) feetA.Parent = p0.root
    for _, e in ipairs(P:GetChildren()) do
        local c = e:Clone()
        local keys = {}
        for k, kp in ipairs(c.Size.Keypoints) do keys[k] = NumberSequenceKeypoint.new(kp.Time, kp.Value * 0.55) end
        c.Size = NumberSequence.new(keys)
        c.Parent = if c.Name == "FlameSwirl" or c.Name == "FlameSlice" then feetA else body
    end
end
local pairsList = {
    {"Royal Nova", "aura", royal, "Aura - Legendary"},
    {"Ember", "mutation", Look.get("ember"), "Event mutation"},
    {"Ember Trail", "trail", ember, "Trail"},
}
for k, row in ipairs(pairsList) do
    local a = dino((2 * k - 1) * COL, Z5, row[1] .. ": now", row[4], Color3.fromRGB(120, 120, 120))
    attachP(a, row[2], row[3], false)
    local b = dino((2 * k) * COL, Z5, row[1] .. ": pack recipe", row[4], Color3.fromRGB(255, 130, 40))
    attachP(b, row[2], row[3], true)
end

-- Row 6 (BD-1378): 3D anime shells (Blender meshes that spin, flicker, swell and fade) next to the same effect without them.
local Z6 = Z5 + ROW
if floor then
    local minZ = floor.Position.Z - floor.Size.Z / 2
    floor.Size = Vector3.new(floor.Size.X, floor.Size.Y, (ORIGIN.Z + Z6 + LANE / 2 + 14) - minZ)
    floor.Position = Vector3.new(floor.Position.X, floor.Position.Y, minZ + floor.Size.Z / 2)
end
rowTitle(Z6, "3D ANIME", "pairs: our effect now / the same effect with 3D Blender shells (flag Fx3DEnabled)")
local tidalAura, electric
for _, a in ipairs(Config.Auras) do if a.id == "tidal" then tidalAura = a end end
for _, t in ipairs(Config.Trails) do if t.id == "electric" then electric = t end end
local list3d = {
    {"Royal Nova", "aura", royal, "Aura - Legendary"},
    {"Tidal Halo", "aura", tidalAura, "Aura - Rare"},
    {"Ember", "mutation", Look.get("ember"), "Event mutation"},
    {"Electric Arc", "trail", electric, "Trail - Rare"},
}
for k, row in ipairs(list3d) do
    local a = dino((2 * k - 2) * COL, Z6, row[1] .. ": now", row[4], Color3.fromRGB(120, 120, 120))
    if row[3] then table.insert(a.rigs, Rig.attach(a.root, row[2], row[3], {detail = "full", device = "desktop", reduce = false, fx3d = false})) end
    local b = dino((2 * k - 1) * COL, Z6, row[1] .. ": 3D", row[4], Color3.fromRGB(255, 200, 60))
    if row[3] then table.insert(b.rigs, Rig.attach(b.root, row[2], row[3], {detail = "full", device = "desktop", reduce = false, fx3d = true})) end
end

local hrp = character:FindFirstChild("HumanoidRootPart")
if hrp then hrp.CFrame = CFrame.lookAt(ORIGIN + Vector3.new(4.5 * COL, 4, -26), ORIGIN + Vector3.new(4.5 * COL, 4, ROW)) end

local footOffset = 0 -- the pivot sits at the feet
RunService.RenderStepped:Connect(function(dt)
    local now = os.clock()
    for _, w in ipairs(walkers) do
        local before = w.t
        w.t = (w.t + dt * SPEED / (2 * LANE)) % 1
        local u = w.t * 2
        local forward = u < 1
        local along = if forward then u else 2 - u
        local turning = math.min(along, 1 - along) < 0.04
        local z = w.z0 - LANE / 2 + along * LANE
        local pos = Vector3.new(w.x, ORIGIN.Y + footOffset + math.abs(math.sin(now * 9)) * 0.15, z)
        local dir = if forward then Vector3.new(0, 0, 1) else Vector3.new(0, 0, -1)
        local cf = CFrame.lookAt(pos, pos + dir)
        w.visual:PivotTo(cf)
        w.root.CFrame = cf + Vector3.new(0, ROOT_LIFT, 0)
        for _, rig in ipairs(w.rigs) do rig:update(1, now, not turning) end
        if w.prints then
            local step = math.abs(w.t - before)
            if step < 0.5 then w.travelled += step * 2 * LANE end
            if w.travelled >= 3.4 then w.travelled = 0 stamp(w, cf, now) end
            for _, s in ipairs(w.prints.pool) do cool(s, now) end
        end
    end
end)
print(string.format("FxShowcase: %d dinos, rows auras / trails / mutations / footprints + combos, pack recipe", #walkers))
