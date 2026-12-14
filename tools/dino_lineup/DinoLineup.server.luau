--!strict
-- Dino line-up lab (owner 2026-12-14 "open a studio with the newest dinos in a row, with their full animation loops ... judge their rigging,
-- animation, assets"; then "isolated instance", "all dino models", "group them by type", "too spaced out", "labels on the floor").
-- Test Studio only, never Place1. Setup: tools/dino_lineup/README.md. SERVER Script in an isolated place (models stored in it, no game code).
-- Real rig/pose code: LowPolyDinos.clone, LowPolyPose, LowPolyGait, LowPolyClips, weld-C1 maths of client/LowPolyAnimator apply().
-- Loop: IDLE, WALK, RUN (in place), EAT, HAPPY, LOOK, JUMP (Water: SURGE). The floor label shows the step.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local LowPoly = require(Shared.LowPolyDinos)
local Assets = require(Shared.LowPolyDinoAssets)
local Pose = require(Shared.LowPolyPose)
local Gait = require(Shared.LowPolyGait)
local Clips = require(Shared.LowPolyClips)
-- owner 2026-12-14: compy v4 = best case (green LED). Lead's rank of the rest against it (model, rig, animation):
-- green = same rig quality (own neck / tail joints from the Blender origin, 6 joints, clean textured mesh);
-- yellow = clean newer model but no own joints (head / tail turn about guessed box corners);
-- red = old Roblox-generator mesh (faceted, generic proportions) and guessed joints.
local RANK = {
    compy = "green", ankylosaurus = "green", parasaurolophus = "green", microraptor = "green", budgiesaurus = "green",
    triceratops = "yellow", chickosaurus = "yellow", pigeon = "yellow", dodo = "yellow", duck = "yellow", penguin = "yellow",
    foxosaurus = "yellow", cockatoosaurus = "yellow", eaglesaurus = "yellow",
}
local LED = {green = Color3.fromRGB(40, 230, 70), yellow = Color3.fromRGB(255, 205, 40), red = Color3.fromRGB(235, 50, 40)}
local ORDER = {green = 1, yellow = 2, red = 3}
-- one grid (no grouping), sorted by rarity (owner 2026-12-14): Common ... Legendary, then the secret / bird species (no rarity in Config)
local all = {}
for sp in Assets do table.insert(all, sp) end
local RAR = (Config :: any).SpeciesRarities or {}
table.sort(all, function(a, b)
    local ra, rb = RAR[a] or 99, RAR[b] or 99
    if ra ~= rb then return ra < rb end
    return a < b
end)
local COLS = 8
local ROWS = {}
for n, sp in all do
    local r = (n - 1) // COLS + 1
    ROWS[r] = ROWS[r] or {}
    table.insert(ROWS[r], sp)
end
local ORIGIN = Vector3.new(0, 600, 0)
local GAP, ROW_GAP = 5, 24
local RIG = (Config :: any).DinoRigClipsEnabled == true
local LOOP = {
    {name = "IDLE", len = 4, speed = 0},
    {name = "WALK", len = 5, speed = 0.35},
    {name = "RUN", len = 4, speed = 1},
    {name = "EAT", clip = "eat"},
    {name = "HAPPY", clip = "happy"},
    {name = "LOOK", clip = "look"},
    {name = "JUMP", len = 2.2, jump = true},
}
for _, step in LOOP do if step.clip then step.len = Clips.length(step.clip) + 0.6 end end
local folder = ReplicatedStorage:WaitForChild(LowPoly.FolderName, 60)
if not folder then warn("[DinoLineup] no LowPolyDinoModels: is Config.LowPolyDinos on (playtest profile)?") return end
local stage = Instance.new("Folder")
stage.Name = "DinoLineup"
stage.Parent = workspace
-- labels lie flat on the floor in front of each dino (floating signs blocked the view)
local function sign(pad: BasePart, title: string): TextLabel
    local plate = Instance.new("Part")
    plate.Name, plate.Anchored, plate.CanCollide, plate.CanQuery = "Label", true, false, false
    plate.Size, plate.Material, plate.Color = Vector3.new(3.2, 0.1, math.max(pad.Size.X - 1, 7)), Enum.Material.SmoothPlastic, Color3.fromRGB(45, 52, 42)
    plate.CFrame = CFrame.new(pad.Position + Vector3.new(0, 0.25, -(pad.Size.Z / 2 + 1.9))) * CFrame.Angles(0, -math.pi / 2, 0)
    plate.Parent = pad.Parent
    local gui = Instance.new("SurfaceGui")
    gui.Face, gui.SizingMode, gui.PixelsPerStud, gui.LightInfluence = Enum.NormalId.Top, Enum.SurfaceGuiSizingMode.PixelsPerStud, 40, 0
    gui.Parent = plate
    local a = Instance.new("TextLabel")
    a.Size, a.BackgroundTransparency, a.Font, a.TextScaled, a.Text = UDim2.fromScale(1, 1), 1, Enum.Font.FredokaOne, true, title
    a.TextColor3, a.Rotation = Color3.new(1, 1, 1), 180
    a.Parent = gui
    local b = a:Clone()
    b.Position, b.Size, b.Text, b.TextColor3 = UDim2.fromScale(0, 0.58), UDim2.fromScale(1, 0.42), "", Color3.fromRGB(255, 220, 90)
    b.Parent = gui
    return b
end
local rigs = {}
for r, row in ROWS do
    local x = 0
    for _, species in row do
        local model = LowPoly.clone(species, nil)
        if not model then warn("[DinoLineup] no model for", species) continue end
        local _, size = model:GetBoundingBox()
        local root = Instance.new("Part")
        root.Name, root.Size, root.Transparency, root.Anchored, root.CanCollide = species .. "Root", Vector3.one, 1, true, false
        local at = ORIGIN + Vector3.new(x + size.X / 2, 0, (r - 1) * ROW_GAP)
        x += size.X + GAP
        root.CFrame = CFrame.new(at) * CFrame.Angles(0, math.rad(-90), 0)
        root.Parent = stage
        model:PivotTo(root.CFrame)
        local pivot, box = model:GetBoundingBox()
        model:PivotTo(model:GetPivot() + Vector3.new(0, at.Y - (pivot.Position.Y - box.Y / 2), 0))
        for _, part in model:GetDescendants() do
            if part:IsA("MeshPart") then
                part.Anchored = false
                local weld = Instance.new("Weld")
                weld.Name = "ResourceWeld"
                weld.C0 = root.CFrame:ToObjectSpace(part.CFrame)
                weld.Part0, weld.Part1, weld.Parent = root, part, part
            end
        end
        model.Parent = stage
        local pad = Instance.new("Part")
        pad.Name, pad.Anchored, pad.Size, pad.Material, pad.Color = species .. "Pad", true, Vector3.new(size.X + GAP - 0.5, 0.4, math.max(size.Z, 5) + 1), Enum.Material.SmoothPlastic, Color3.fromRGB(70, 82, 64)
        pad.CFrame = CFrame.new(at - Vector3.new(0, 0.2, 0))
        pad.Parent = stage
        local info = (Assets :: any)[species]
        local led = Instance.new("Part")
        led.Name, led.Shape, led.Anchored, led.CanCollide, led.Material = species .. "Led", Enum.PartType.Ball, true, false, Enum.Material.Neon
        led.Size, led.Color = Vector3.new(1.1, 1.1, 1.1), LED[RANK[species] or "red"]
        led.CFrame = CFrame.new(pad.Position + Vector3.new(pad.Size.X / 2 + 0.2, 0.75, -pad.Size.Z / 2 - 1.9))
        led.Parent = stage
        local glow = Instance.new("PointLight")
        glow.Color, glow.Range, glow.Brightness = led.Color, 5, 1.5
        glow.Parent = led
        local parts = {}
        for _, part in model:GetDescendants() do
            local weld = if part:IsA("MeshPart") then part:FindFirstChild("ResourceWeld") else nil
            if weld and weld:IsA("Weld") then
                table.insert(parts, {part = part, weld = weld, role = part:GetAttribute("LPRole") or "body", side = part:GetAttribute("LPSide") or 1,
                    lead = part:GetAttribute("LPLead") == true, joint = part:GetAttribute("LPJoint")})
            end
        end
        for _, item in parts do
            local follow = item.part:GetAttribute("LPFollow")
            if follow then for _, o in parts do if o ~= item and o.part.Name == follow then item.anchor = o break end end end
        end
        local label = sign(pad, species) -- owner 2026-12-14: name only
        table.insert(rigs, {root = root, rest = root.CFrame, parts = parts, class = info.class, height = math.max(size.Y, 1), phase = 0, speed = 0,
            follow = Gait.newFollow(), label = label, n = #parts})
    end
end
-- the same pivot rule as client/LowPolyAnimator pivotFor
local function pivotFor(role: string, size: Vector3, side: number, joint: Vector3?): Vector3
    if joint and (role == "head" or role == "tail" or role == "neck") then return joint * size end
    if role == "wing" or role == "flipper" then return Vector3.new(-side * size.X / 2, 0, 0) end
    if role == "head" then return Vector3.new(0, -size.Y / 2, size.Z / 2) end
    if role == "tail" then return Vector3.new(0, 0, -size.Z / 2) end
    if role == "arm" or role == "leg" then return Vector3.new(0, size.Y / 2, 0) end
    if role == "neck" then return Vector3.new(0, -size.Y / 2, size.Z / 2) end
    return Vector3.zero
end
local out, actOut, clipOut, ctx = Pose.new(), Pose.new(), Clips.new(), Pose.newCtx()
local total = 0
for _, s in LOOP do total += s.len end
local AIR = 0.45
local function stepAt(t: number): (any, number)
    local x = t % total
    for _, s in LOOP do
        if x < s.len then return s, x end
        x -= s.len
    end
    return LOOP[1], 0
end
local function apply(rig: any, step: any, st: number, now: number, dt: number)
    local target = step.speed or 0
    rig.speed += (target - rig.speed) * math.min(1, dt * 8)
    rig.phase = (rig.phase + dt * Pose.stepRate(rig.speed) * (if rig.speed > 0.01 then 1 else 0)) % (2 * math.pi * 8)
    local height, amp = rig.height, 1
    local rigOn = RIG and rig.class ~= "Water"
    local water = rig.class == "Water"
    local phase, k, vy, landSpeed, hops = nil, 0, 0, 0, {}
    local lift = 0
    if step.jump then
        if water then
            phase = "surge"
            ctx.phase, ctx.t, ctx.aggr, ctx.carry, ctx.flap, ctx.wing = "surge", st, 0, 0, 0, 1
            local dur = Pose.duration("surge", 0, "Water")
            ctx.p = if dur > 0 then math.clamp(st / dur, 0, 1) else 1
            ctx.direct = false
            k = Pose.actionWeight("surge", ctx.p)
        elseif st < AIR then
            phase = "air"
            ctx.phase, ctx.t, ctx.aggr, ctx.carry, ctx.flap, ctx.wing = "air", st, 0, 0, 0, 1
            ctx.p, ctx.direct = 0, true
            k = Pose.airWeight(st)
            local u = st / AIR
            lift = 4 * u * (1 - u) * height * 0.35
            vy = (1 - 2 * u) * height * 3
            hops.jump = 0
        else
            local lt = st - AIR
            phase = "land"
            local dur = Pose.duration("land", 0, rig.class)
            ctx.phase, ctx.t, ctx.aggr, ctx.carry = "land", lt, 0, 1
            ctx.flap = if rig.class == "Fly" then Pose.airFlap(AIR, 0) else 0
            ctx.wing = Pose.wingOpen("air", 1)
            ctx.p, ctx.direct = if dur > 0 then math.clamp(lt / dur, 0, 1) else 1, false
            k = if lt < dur then Pose.landWeight(ctx.p, Pose.airWeight(AIR)) else 0
            if lt >= dur then phase = nil end
            if not rig.landed then rig.landed = true landSpeed = height * 3 end
            hops.jump, hops.land = 0, AIR
        end
    else
        rig.landed = false
    end
    rig.root.CFrame = rig.rest + Vector3.new(0, lift, 0)
    if RIG then Gait.stepFollow(rig.follow, dt, 0, vy, landSpeed, amp) end
    local bob = (if rigOn then Gait.bob(now, rig.phase, rig.speed, amp) else Pose.bob(now, rig.phase, rig.speed, amp, rig.class)) * height
    local clip = step.clip
    local clipT = st
    if clip and clipT < Clips.length(clip) then bob += Clips.sample(clip, "root", 1, clipT, clipOut).bob * height else clip = nil end
    for _, item in rig.parts do
        local part = item.part :: MeshPart
        Pose.sample(item.role, item.side, item.lead, now, rig.phase, rig.speed, amp, out, rig.class)
        if rigOn and Gait.uses(item.role, rig.class) then Gait.sample(item.role, item.side, item.lead, now, rig.phase, rig.speed, amp, height, out, rig.class) end
        if phase then Pose.blend(out, Pose.sampleAction(item.role, item.side, item.lead, ctx, amp, actOut, rig.class), k) end
        if clip then
            Clips.sample(clip, item.role, item.side, clipT, clipOut)
            out.pitch += clipOut.pitch
            out.yaw += clipOut.yaw
            out.roll += clipOut.roll
            out.fwd += clipOut.fwd * height
        end
        if rigOn then
            for name, at in hops do
                local ht = st - at
                if ht >= 0 and ht < Clips.length(name) then
                    Clips.sample(name, item.role, item.side, ht, clipOut)
                    out.pitch += clipOut.pitch
                    out.yaw += clipOut.yaw
                    out.roll += clipOut.roll
                end
            end
        end
        if RIG then Gait.addFollow(rig.follow, item.role, amp, out) end
        local src = item.anchor or item
        local pivot = pivotFor(src.role, src.part.Size, src.side, src.joint)
        local raise = 0
        if item.role == "flipper" then
            local up = item.weld.C0.Rotation:Inverse() * Vector3.new(0, 1, 0)
            raise = Pose.restLift({part.Size.X, part.Size.Y, part.Size.Z}, {pivot.X, pivot.Y, pivot.Z}, out.pitch, out.yaw, out.roll, {up.X, up.Y, up.Z})
        end
        local shift = src.weld.C0.Rotation:Inverse() * Vector3.new(0, bob, -out.fwd)
        if raise > 0 then shift += item.weld.C0.Rotation:Inverse() * Vector3.new(0, raise, 0) end
        local anim = CFrame.new(shift) * CFrame.new(pivot) * CFrame.Angles(out.pitch, out.yaw, out.roll) * CFrame.new(-pivot)
            * CFrame.new(0, out.dy * height, out.dz * height)
        if src ~= item then
            local m = item.weld.C0:Inverse() * src.weld.C0
            anim = m * anim * m:Inverse()
        end
        item.weld.C1 = anim:Inverse()
    end
end
local start = os.clock()
RunService.Heartbeat:Connect(function(dt)
    local now = os.clock()
    local step, st = stepAt(now - start)
    for _, rig in rigs do apply(rig, step, st, now, dt) end
end)
workspace:SetAttribute("DinoLineupReady", #rigs)
print("[DinoLineup] " .. #rigs .. " dinos at", ORIGIN, "loop", total, "s; rig clips", RIG)
