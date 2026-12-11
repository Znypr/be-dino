--!strict
-- BD-1430 (docs/266 slice 1): the home plots of the crystal pens in the cave hub. Only while Config.CrystalPensEnabled AND Config.CaveHub are on
-- (start() returns at once otherwise: nothing is created, no profile is read). The numbers are Shared/PenRules; the stored transactions are
-- server/ProfilePens (exactly-once by the server clock). This module only SHOWS and ASKS:
--   * one plot per player in join order at PenRules.PlotSpots (2 x 2 pens and one collect pad), the owner's name sign and "+N / min";
--   * each pen shows its dino (low-poly look, anchored, cosmetic) and a growing amber heap (food_amber_a meshes, 0-6 pieces by PenRules.heapStep);
--   * walking onto the collect pad asks ProfilePens.collectPens; the heap pieces lift and vanish, a soft chime plays at the pad, and the
--     crystal counter rises (the JuicePass fly-to-counter shows it on the client);
--   * every RefreshSeconds a plot whose stored pens are not the best dinos any more asks refreshPens (auto-fill, docs/266 s4).
-- BD-1437: the pens stand in the homes room behind the hub (CaveHubLayout.Homes, OWNER "Yes, room A"): one 44 x 32 pen per player with the
-- Blender kit fence (BD-1438, Shared/PenKitArt), a grass floor, the kit sign board behind the pen ("<name>'s pen", "+N / min", away line) and
-- the PENS arch at the tunnel. The pad and the heaps are the slice 1 economy until BD-1442. Players without a free pen keep earning (the stored
-- clock) and collect on the shared pad by the Heart.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Config = require(ReplicatedStorage.Shared.Config) :: any

local PenService = {}
PenService.RefreshSeconds = 20
PenService.HeapSeconds = 1
PenService.PadGap = 8 -- seconds between two collects of one player (Studio 2026-12-10: Touched repeats while standing on the pad)
PenService.GrassColor = Color3.fromRGB(66, 154, 98) -- pen floor: a true green in the cave light (lead 2026-12-11: 112,158,82 read yellow-lime under the warm grade; picked by eye in Studio)
PenService.SignScale = 2 -- the pen sign board, x the kit board (lead: name about 2x at the frame-01 distance; gate on #770: must read from the walkway's end)
PenService.SignTurn = 35 -- degrees the pen sign turns toward the walkway's tunnel end
PenService.GrassEdgeColor = Color3.fromRGB(48, 112, 74) -- the darker, wider rim under the pen grass, so it reads as a grass patch, not a plate
PenService.DinoSize = 9 -- studs, longest side of a pen dino (real sizes by size word are BD-1443)

function PenService.start(repository: any)
    if Config.CrystalPensEnabled ~= true or Config.CaveHub ~= true then return nil end
    local R = require(ReplicatedStorage.Shared.PenRules)
    local Layout = require(ReplicatedStorage.Shared.CaveHubLayout)
    local Resources = require(ReplicatedStorage.Shared.ResourceModels)
    local LowPoly = require(ReplicatedStorage.Shared.LowPolyDinos)
    local TextStyle = require(ReplicatedStorage.Shared.TextStyle)
    local Sfx = require(ReplicatedStorage.Shared.Sfx)
    local Mixer = require(ReplicatedStorage.Shared.AudioMixer)

    local folder = Instance.new("Folder")
    folder.Name = "BeDinoPens"
    folder.Parent = workspace

    local terrainParams = RaycastParams.new()
    terrainParams.FilterType = Enum.RaycastFilterType.Include
    terrainParams.FilterDescendantsInstances = {workspace.Terrain}
    local function floorAt(x: number, z: number): number
        local hit = workspace:Raycast(Vector3.new(x, Layout.FloorY + 30, z), Vector3.new(0, -60, 0), terrainParams)
        if hit and math.abs(hit.Position.Y - Layout.FloorY) < 8 then return hit.Position.Y end
        return Layout.floorHeight(x, z)
    end

    local function label(parent: Instance, name: string, text: string, size: UDim2, offset: number, distance: number, textSize: number): TextLabel
        local board = Instance.new("BillboardGui")
        board.Name, board.Size, board.StudsOffset, board.MaxDistance, board.AlwaysOnTop = name, size, Vector3.new(0, offset, 0), distance, false
        board.Parent = parent
        local t = Instance.new("TextLabel")
        t.Size, t.BackgroundTransparency, t.Text, t.TextColor3, t.TextSize, t.Font = UDim2.fromScale(1, 1), 1, text, Color3.new(1, 1, 1), textSize, Enum.Font.FredokaOne
        t.TextScaled = false
        t.Parent = board
        pcall(TextStyle.apply, t)
        return t
    end

    local function anchorPart(parent: Instance, name: string, cf: CFrame, size: Vector3): Part
        local p = Instance.new("Part")
        p.Name, p.Size, p.CFrame, p.Transparency = name, size, cf, 1
        p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = true, false, false, false, false
        p.Parent = parent
        return p
    end

    local function clonePiece(id: string, scale: number, cf: CFrame, parent: Instance): Model?
        local ok, model = pcall(Resources.clone, id)
        if not ok or not model then return nil end
        (model :: Model):ScaleTo(scale);
        (model :: Model):PivotTo(cf)
        for _, part in (model :: Model):GetDescendants() do
            if part:IsA("BasePart") then part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false end
        end
        (model :: Model).Parent = parent
        return model
    end

    local function dinoModel(speciesId: string, cf: CFrame, parent: Instance): Model?
        local ok, model = pcall(function(): Model?
            local clone = if LowPoly.has(speciesId) then LowPoly.clone(speciesId, nil) else nil
            if not clone then clone = Resources.clone(speciesId) end
            return clone
        end)
        if not ok or not model then return nil end
        local m = model :: Model
        local _, size = m:GetBoundingBox()
        local longest = math.max(size.X, size.Y, size.Z, 0.1)
        m:ScaleTo(math.clamp(PenService.DinoSize / longest, 0.05, 6))
        local _, sized = m:GetBoundingBox()
        m:PivotTo(cf * CFrame.new(0, sized.Y / 2, 0))
        local pivot, box = m:GetBoundingBox()
        m:PivotTo(m:GetPivot() + Vector3.new(0, cf.Position.Y - (pivot.Position.Y - box.Y / 2), 0))
        for _, part in m:GetDescendants() do
            if part:IsA("BasePart") then part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false end
        end
        m.Name = "PenDino"
        m.Parent = parent
        return m
    end

    -- BD-1438/1437: the Blender pen kit (Shared/PenKitArt), loaded once by model id (the owner's own uploads). A piece that fails to load is
    -- simply left out (the pen still works); nothing here is code-drawn art.
    local Kit = require(ReplicatedStorage.Shared.PenKitArt)
    local InsertService = game:GetService("InsertService")
    local kit: {[string]: MeshPart} = {}
    for key, piece in Kit.Pieces do
        local ok, asset = pcall(InsertService.LoadAsset, InsertService, piece.model)
        if ok and asset then
            local mesh = asset:FindFirstChildWhichIsA("MeshPart", true)
            if mesh then
                mesh.Parent = nil
                mesh.Anchored, mesh.CanTouch, mesh.CanQuery, mesh.CastShadow = true, false, false, true
                kit[key] = mesh
            end
            asset:Destroy()
        else
            warn("[Be Dino] pen kit piece " .. key .. " not loaded: " .. tostring(asset))
        end
    end
    local function kitPart(key: string, cf: CFrame, size: Vector3?, collide: boolean, parent: Instance): MeshPart?
        local template = kit[key]
        if not template then return nil end
        local part = template:Clone()
        if size then part.Size = size end
        part.CFrame, part.CanCollide = cf, collide
        part.Name = "PenKit_" .. key
        part.Parent = parent
        return part
    end
    -- Sign text on the kit board (both faces): the name big, "+N / min" big and green, the away line small (lead 2026-12-10: readable at the
    -- reference frame-01 distance).
    local SignText = {name = Color3.new(1, 1, 1), rate = Color3.fromRGB(116, 236, 84), away = Color3.fromRGB(255, 246, 226), stroke = Color3.fromRGB(58, 34, 18)}
    local function signLabel(parent: Instance, text: string, y: number, h: number, color: Color3, stroke: number): TextLabel
        local t = Instance.new("TextLabel")
        t.BackgroundTransparency, t.Size, t.Position = 1, UDim2.fromScale(0.9, h), UDim2.fromScale(0.05, y)
        t.Font, t.TextScaled, t.Text, t.TextColor3 = Enum.Font.FredokaOne, true, text, color
        local s = Instance.new("UIStroke")
        s.Thickness, s.Color = stroke, SignText.stroke
        s.Parent = t
        t.Parent = parent
        return t
    end

    type Pen = {cf: CFrame, holder: Folder, heap: Folder, step: number, id: string?, rateText: TextLabel}
    type Plot = {index: number, model: Model, pad: BasePart, pens: {Pen}, signName: {TextLabel}, signRate: {TextLabel}, owner: Player?, chime: Sound?, base: CFrame}
    local plots: {Plot} = {}
    local byPlayer: {[Player]: Plot} = {}
    local sharedPad: BasePart? = nil
    local lastCollect: {[Player]: number} = {}

    local function heapShow(pen: Pen, crystals: number)
        local step = R.heapStep(crystals)
        if step == pen.step then return end
        pen.step = step
        pen.heap:ClearAllChildren()
        local pieces = ({0, 1, 3, 6})[step + 1]
        for i = 1, pieces do
            local a = (i - 1) * 2.4
            local r = if i == 1 then 0 else 0.9
            local cf = pen.cf * CFrame.new(1.9 + math.cos(a) * r, (if i > 3 then 0.5 else 0), 1.9 + math.sin(a) * r) * CFrame.Angles(0, a, 0)
            clonePiece("food_amber_a", 1.2 + step * 0.25, cf, pen.heap)
        end
    end

    local function buildPlot(index: number, spot: any): Plot
        local model = Instance.new("Model")
        model.Name = "HomePlot" .. index
        model:SetAttribute("PlotIndex", index)
        local cx, cz = spot.x, Layout.CenterZ + spot.dz
        local base = CFrame.new(cx, floorAt(cx, cz), cz) * CFrame.Angles(0, spot.yaw, 0)
        local P = R.Pen
        -- the grass floor of the pen (lead 2026-12-10: bright soft grass, not neon; the cave grade warms it). A plain engine-material slab, not
        -- terrain: terrain Grass is recoloured per island biome (BiomeService), the pen floor must not change with the weather.
        local grass = Instance.new("Part")
        grass.Name, grass.Size = "PenGrass", Vector3.new(P.halfX * 2, 0.4, P.halfZ * 2)
        grass.CFrame = base * CFrame.new(0, 0.12, 0)
        grass.Material, grass.Color = Enum.Material.Grass, PenService.GrassColor
        grass.Anchored, grass.CanCollide, grass.CanTouch, grass.CanQuery, grass.CastShadow = true, false, false, false, false
        grass.Parent = model
        local rim = Instance.new("Part") -- BD-1437 look pass: a darker grass rim 0.8 studs wider all round, just under the grass
        rim.Name, rim.Size = "PenGrassEdge", Vector3.new(P.halfX * 2 + 1.6, 0.3, P.halfZ * 2 + 1.6)
        rim.CFrame = base * CFrame.new(0, 0.02, 0)
        rim.Material, rim.Color = Enum.Material.LeafyGrass, PenService.GrassEdgeColor
        rim.Anchored, rim.CanCollide, rim.CanTouch, rim.CanQuery, rim.CastShadow = true, false, false, false, false
        rim.Parent = model
        -- the fence: a post at every node, two rails between posts; the gate is a P.gate wide gap in the middle of the local -Z side
        local fence = Instance.new("Folder")
        fence.Name = "Fence"
        fence.Parent = model
        local hx, hz, g = P.halfX, P.halfZ, P.gate / 2
        local sides = {{-hx, -hz, -g, -hz}, {g, -hz, hx, -hz}, {hx, -hz, hx, hz}, {hx, hz, -hx, hz}, {-hx, hz, -hx, -hz}}
        local railSize = kit.rails and kit.rails.Size or Vector3.new(6.08, 2.13, 0.46)
        for _, s in sides do
            local ax, az, bx, bz = s[1], s[2], s[3], s[4]
            local len = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
            local n = math.max(1, math.ceil(len / P.postEvery))
            local dir = Vector3.new(bx - ax, 0, bz - az).Unit
            for k = 0, n do
                local at = base * CFrame.new(ax + (bx - ax) * k / n, 0, az + (bz - az) * k / n)
                kitPart("post", at * CFrame.new(0, Kit.Pieces.post.centreY, 0), nil, true, fence)
                if k < n then
                    local span = len / n
                    local mid = at * CFrame.new(dir * span / 2 + Vector3.new(0, Kit.Pieces.rails.centreY, 0))
                    local look = CFrame.lookAt(mid.Position, mid.Position + base:VectorToWorldSpace(dir)) * CFrame.Angles(0, math.rad(90), 0)
                    kitPart("rails", look, Vector3.new(railSize.X * span / Kit.Pieces.rails.span, railSize.Y, railSize.Z), true, fence)
                end
            end
        end
        -- the sign behind the pen, facing the walkway across it: two poles and the kit board, 1.6x the kit size (lead: text readable at the
        -- reference frame-01 distance), the text on both faces
        local boardSize = (kit.board and kit.board.Size or Vector3.new(12, 4.5, 0.4)) * Vector3.new(PenService.SignScale, PenService.SignScale, 1)
        -- gate on #770: turned SignTurn toward +X (the tunnel end of the walkway) so the text reads from the walkway's end, not edge-on
        local turn = math.rad(PenService.SignTurn) * (if base.LookVector.Z < 0 then -1 else 1)
        local signCf = base * CFrame.new(0, 0, P.signZ) * CFrame.Angles(0, turn, 0)
        for _, sx in {-1, 1} do
            local poleX = sx * (boardSize.X / 2 - 0.9)
            kitPart("signPost", signCf * CFrame.new(poleX, P.signPostHeight / 2, 0), Vector3.new(1.02, P.signPostHeight, 1.02), true, model)
        end
        local board = kitPart("board", signCf * CFrame.new(0, P.signPostHeight - boardSize.Y / 2 + 0.4, -0.25), boardSize, false, model) -- the board top sits on the pole tops
        local signName, signRate = {}, {}
        if board then
            for _, face in {Enum.NormalId.Front, Enum.NormalId.Back} do
                local gui = Instance.new("SurfaceGui")
                -- gate on #770: text fills the board and ignores the cave light (LightInfluence 0) so it reads from the walkway's end
                gui.Face, gui.SizingMode, gui.PixelsPerStud, gui.LightInfluence = face, Enum.SurfaceGuiSizingMode.PixelsPerStud, 11, 0 -- low on purpose: TextScaled caps at 100 px, so 11 px/stud lets the name fill the board
                gui.Parent = board
                table.insert(signName, signLabel(gui, "Free pen", 0.04, 0.5, SignText.name, 3))
                table.insert(signRate, signLabel(gui, "", 0.55, 0.33, SignText.rate, 2))
                signLabel(gui, "Earns while you're away (up to 4 h)", 0.89, 0.09, SignText.away, 1)
            end
        end
        local pens: {Pen} = {}
        for i, o in R.PenOffsets do
            local px, pz = (base * CFrame.new(o[1], 0, o[2])).Position.X, (base * CFrame.new(o[1], 0, o[2])).Position.Z
            local cf = CFrame.new(px, floorAt(px, pz), pz) * CFrame.Angles(0, spot.yaw, 0)
            local holder = Instance.new("Folder")
            holder.Name = "Pen" .. i
            holder.Parent = model
            local heap = Instance.new("Folder")
            heap.Name = "Heap"
            heap.Parent = holder
            local tag = anchorPart(holder, "PenSign", cf * CFrame.new(0, 7.5, 0), Vector3.one)
            local rateText = label(tag, "Rate", "", UDim2.fromOffset(120, 30), 0, 60, 20)
            table.insert(pens, {cf = cf, holder = holder, heap = heap, step = -1, id = nil, rateText = rateText})
        end
        local padPos = (base * CFrame.new(R.PadOffset[1], 0, R.PadOffset[2])).Position
        local pad = Instance.new("Part")
        pad.Name = "CollectPad"
        pad.Shape = Enum.PartType.Cylinder
        pad.Size = Vector3.new(1.4, 6, 6) -- thick enough that its low edge still meets a gentle slope
        local padY = floorAt(padPos.X, padPos.Z) -- on the HIGHEST floor point under the disc: never half-sunk into a slope (Studio 2026-12-10)
        for _, o in {{2.6, 0}, {-2.6, 0}, {0, 2.6}, {0, -2.6}} do padY = math.max(padY, floorAt(padPos.X + o[1], padPos.Z + o[2])) end
        pad.CFrame = CFrame.new(padPos.X, padY + 0.1, padPos.Z) * CFrame.Angles(0, 0, math.pi / 2)
        pad.Material, pad.Color = Enum.Material.Slate, Color3.fromRGB(214, 168, 76)
        pad.Anchored, pad.CanCollide, pad.CanTouch, pad.CanQuery = true, false, true, false
        pad:SetAttribute("IsCollectPad", true)
        pad.Parent = model
        local light = Instance.new("PointLight")
        light.Color, light.Range, light.Brightness = Color3.fromRGB(255, 196, 92), 10, 1.2
        light.Parent = pad
        label(pad, "Collect", "Collect", UDim2.fromOffset(120, 32), 2.5, 50, 22)
        local chime = Instance.new("Sound")
        chime.Name, chime.SoundId, chime.Volume, chime.RollOffMaxDistance = "Chime", Sfx.Sounds.pickup_hi.id, 0.45, 60
        Mixer.attach(chime, "sfx")
        chime.Parent = pad
        model.Parent = folder
        return {index = index, model = model, pad = pad, pens = pens, signName = signName, signRate = signRate, owner = nil, chime = chime, base = base}
    end

    -- BD-1437: the PENS arch at the hub end of the homes tunnel (kit arch + a kit board reading PENS), facing the hub. One sign, no floating label.
    pcall(function()
        local H = Layout.Homes
        local t = H.tunnel
        local x, z = H.arch.x, Layout.CenterZ + H.arch.dz
        local dir = Vector3.new(t[2][1] - t[1][1], 0, t[2][2] - t[1][2]).Unit
        local at = CFrame.lookAt(Vector3.new(x, floorAt(x, z), z), Vector3.new(x, floorAt(x, z), z) + dir)
        local arch = Instance.new("Model")
        arch.Name = "PensArch"
        kitPart("arch", at * CFrame.new(0, Kit.Pieces.arch.centreY, 0), nil, true, arch)
        local board = kitPart("board", at * CFrame.new(0, 12.3, 0), Vector3.new(9, 3.375, 0.3), false, arch)
        if board then
            for _, face in {Enum.NormalId.Front, Enum.NormalId.Back} do
                local gui = Instance.new("SurfaceGui")
                gui.Face, gui.SizingMode, gui.PixelsPerStud, gui.LightInfluence = face, Enum.SurfaceGuiSizingMode.PixelsPerStud, 30, 0.25
                gui.Parent = board
                signLabel(gui, "PENS", 0.12, 0.76, SignText.name, 5)
            end
        end
        arch.Parent = folder
    end)

    for i, spot in R.PlotSpots do
        local reach = math.max(R.PlotHalf.x, -R.PlotHalf.zMin, R.PlotHalf.zMax) -- any yaw
        if not R.offIsland(spot.x, Layout.CenterZ + spot.dz, reach, reach) then
            warn("[Be Dino] pen plot " .. i .. " skipped: pens never sit on the island (owner 2026-12-10)")
            continue
        end
        local ok, plot = pcall(buildPlot, i, spot)
        if ok then table.insert(plots, plot) else warn("[Be Dino] pen plot " .. i .. " not built: " .. tostring(plot)) end
    end

    -- Lead 2026-12-10: hide ONLY non-collider cave dressing that stands inside a plot (plot-local box PenRules.PlotHalf), once the cave props are
    -- placed. Each plot lists what it hid (attribute HiddenDressing) so the PR and the Studio check can name it. Colliders and stations are never touched.
    task.spawn(function()
        local props: Instance? = nil
        for _ = 1, 240 do
            local hub = workspace:FindFirstChild("BeDinoArena")
            local sanctuary = hub and hub:FindFirstChild("Sanctuary")
            props = sanctuary and sanctuary:FindFirstChild("CaveProps")
            if props and props:GetAttribute("Done") == true then break end
            task.wait(0.5)
        end
        if not props then return end
        for i, plot in plots do
            local spot = R.PlotSpots[plot.index]
            local base = CFrame.new(spot.x, Layout.FloorY, Layout.CenterZ + spot.dz) * CFrame.Angles(0, spot.yaw, 0)
            local hidden = {}
            for _, mesh in props:GetChildren() do
                if mesh:IsA("BasePart") and not mesh.CanCollide and mesh.Transparency < 1 and mesh.Position.Y - mesh.Size.Y / 2 < Layout.FloorY + 6 then -- floor dressing only (ceiling stalactites stay)
                    local at = base:PointToObjectSpace(mesh.Position)
                    if R.insidePlot(at.X, at.Z) then
                        mesh.Transparency = 1
                        mesh:SetAttribute("HiddenByPenPlot", plot.index)
                        table.insert(hidden, mesh.Name)
                    end
                end
            end
            table.sort(hidden)
            plot.model:SetAttribute("HiddenDressing", table.concat(hidden, ","))
        end
    end)

    local function showPlot(plot: Plot)
        local player = plot.owner
        if not player then
            for _, t in plot.signName do t.Text = "Free pen" end -- gate on #770: an empty pen still reads as a pen, never a blank board
            for _, t in plot.signRate do t.Text = "" end
            for _, pen in plot.pens do
                for _, child in pen.holder:GetChildren() do if child.Name == "PenDino" then child:Destroy() end end
                pen.id, pen.rateText.Text = nil, ""
                heapShow(pen, 0)
            end
            return
        end
        local view = repository.penView(player)
        if not view then return end
        for _, t in plot.signName do t.Text = player.DisplayName .. "'s pen" end
        for _, t in plot.signRate do t.Text = R.rateText(view.rate) end
        for i, pen in plot.pens do
            local dino = view.dinos[i]
            local id = if dino then dino.id else nil
            if pen.id ~= id then
                for _, child in pen.holder:GetChildren() do if child.Name == "PenDino" then child:Destroy() end end
                pen.id = id
                if dino then dinoModel(dino.speciesId, pen.cf * CFrame.new(-1, 0, -1) * CFrame.Angles(0, math.rad(200), 0), pen.holder) end
            end
            pen.rateText.Text = if dino then R.rateText(view.incomes[i]) else ""
            heapShow(pen, view.perPen[i] or 0)
        end
    end

    local function claimPlot(player: Player)
        if byPlayer[player] then return end
        for _, plot in plots do
            if plot.owner == nil then
                plot.owner = player
                plot.model:SetAttribute("OwnerUserId", player.UserId) -- the client points "Your home!" at its own pad
                byPlayer[player] = plot
                showPlot(plot)
                return
            end
        end
    end

    local function lift(plot: Plot?)
        if not plot then return end
        for _, pen in plot.pens do
            for _, piece in pen.heap:GetChildren() do
                if piece:IsA("Model") then
                    local holder = Instance.new("CFrameValue")
                    holder.Value = piece:GetPivot()
                    holder.Changed:Connect(function(v) if piece.Parent then piece:PivotTo(v) end end)
                    local tween = TweenService:Create(holder, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Value = piece:GetPivot() + Vector3.new(0, 7, 0)})
                    tween.Completed:Once(function() piece:Destroy() holder:Destroy() end)
                    tween:Play()
                end
            end
            pen.step = -1
        end
    end

    local function collect(player: Player, pad: BasePart)
        local now = os.clock()
        if now - (lastCollect[player] or -math.huge) < PenService.PadGap then return end
        lastCollect[player] = now
        local plot = byPlayer[player]
        if plot and plot.pad ~= pad then return end -- your own pad (the shared pad is for players without a plot)
        if not plot and pad ~= sharedPad then return end
        local view = repository.penView(player) -- cached: an empty heap asks nothing (standing on the pad never spams the store)
        if not view or view.heap <= 0 then return end
        local ok, status, credit = repository.collectPens(player)
        if ok and credit > 0 then
            lift(plot)
            local chime = pad:FindFirstChild("Chime")
            if chime and chime:IsA("Sound") then chime:Play() end
            player:SetAttribute("LastPenCollect", credit)
        end
        if not ok then warn("[Be Dino] pen collect: " .. tostring(status)) end
        if plot then task.delay(0.5, function() if plot.owner == player then showPlot(plot) end end) end
    end

    local function hookPad(pad: BasePart)
        pad.Touched:Connect(function(hit: BasePart)
            local character = hit:FindFirstAncestorOfClass("Model")
            local player = if character then Players:GetPlayerFromCharacter(character) else nil
            if player then task.spawn(collect, player, pad) end
        end)
    end
    for _, plot in plots do hookPad(plot.pad) end
    do -- the shared pad by the Heart: players without a free plot collect here
        local spot = R.SharedPad
        local x, z = spot.x, Layout.CenterZ + spot.dz
        local pad = Instance.new("Part")
        pad.Name = "SharedCollectPad"
        pad.Shape = Enum.PartType.Cylinder
        pad.Size = Vector3.new(0.6, 5, 5)
        pad.CFrame = CFrame.new(x, floorAt(x, z) + 0.15, z) * CFrame.Angles(0, 0, math.pi / 2)
        pad.Material, pad.Color = Enum.Material.Slate, Color3.fromRGB(214, 168, 76)
        pad.Anchored, pad.CanCollide, pad.CanTouch, pad.CanQuery = true, false, true, false
        local chime = Instance.new("Sound")
        chime.Name, chime.SoundId, chime.Volume, chime.RollOffMaxDistance = "Chime", Sfx.Sounds.pickup_hi.id, 0.45, 60
        Mixer.attach(chime, "sfx")
        chime.Parent = pad
        label(pad, "Collect", "Collect", UDim2.fromOffset(120, 32), 2.5, 50, 22)
        pad.Parent = folder
        sharedPad = pad
        hookPad(pad)
    end

    local function joined(player: Player)
        local function ready()
            if player:GetAttribute("ProfileState") ~= "Loaded" or byPlayer[player] then return end
            pcall(repository.refreshPens, player)
            claimPlot(player)
        end
        player:GetAttributeChangedSignal("ProfileState"):Connect(ready)
        ready()
    end
    Players.PlayerAdded:Connect(joined)
    for _, player in Players:GetPlayers() do task.spawn(joined, player) end
    Players.PlayerRemoving:Connect(function(player: Player)
        lastCollect[player] = nil
        local plot = byPlayer[player]
        byPlayer[player] = nil
        if plot then
            plot.owner = nil
            plot.model:SetAttribute("OwnerUserId", nil)
            showPlot(plot)
            for _, waiting in Players:GetPlayers() do -- a player without a plot moves into the free one
                if not byPlayer[waiting] and waiting:GetAttribute("ProfileState") == "Loaded" then claimPlot(waiting) break end
            end
        end
    end)

    task.spawn(function()
        local sinceRefresh = 0
        while folder.Parent do
            task.wait(PenService.HeapSeconds)
            sinceRefresh += PenService.HeapSeconds
            local refresh = sinceRefresh >= PenService.RefreshSeconds
            if refresh then sinceRefresh = 0 end
            for _, plot in plots do
                local owner = plot.owner
                if owner and owner.Parent then
                    if refresh and repository.pensStale(owner) then pcall(repository.refreshPens, owner) end
                    pcall(showPlot, plot)
                end
            end
        end
    end)
    return folder
end

return PenService
