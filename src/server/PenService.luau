--!strict
-- BD-1430 (docs/266 slice 1): the home plots of the crystal pens in the cave hub. Only while Config.CrystalPensEnabled AND Config.CaveHub are on
-- (start() returns at once otherwise: nothing is created, no profile is read). The numbers are Shared/PenRules; the stored transactions are
-- server/ProfilePens (exactly-once by the server clock). This module only SHOWS and ASKS:
--   * one plot per player in join order at PenRules.PlotSpots, the owner's name sign and "+N / min";
--   * each pen spot shows its dino (low-poly look, anchored, cosmetic; PenDino carries its "Income" per minute);
--   * BD-1442 (OWNER 2026-12-10 "income comes in by itself", docs/266 s4): no pad, no heaps. Every CreditSeconds the server credits each loaded
--     player's pens by itself through ProfilePens.collectPens (exactly once by the stored clock; a minute of income = one store write), and
--     bumps the plot's "CreditTick" so client/PenIncomeFx pops a green "+N" over each dino (the crystal counter pops by itself, JuicePass).
--     On join the time away (up to 4 h) is credited at once and told by the private PenWelcomeCrystals ("Your dinos earned N crystals!");
--   * the sign's small line says "Earns while you're away (up to 4 h)" (docs/266 s6.1 B, LEAD 2026-12-11: no red "full" line; buying spots, slice 3,
--     brings a green "More room" line shown only when the next spot is affordable);
--   * the one-time starter gift (docs/266 s6.1 A) is told by the private PenStarterGift;
--   * every RefreshSeconds a plot whose stored pens are not the best dinos any more asks refreshPens (auto-fill, docs/266 s4).
-- BD-1437: the pens stand in the homes room behind the hub (CaveHubLayout.Homes, OWNER "Yes, room A"): one 44 x 32 pen per player with the
-- Blender kit fence (BD-1438, Shared/PenKitArt), a grass floor, the kit sign board behind the pen ("<name>'s pen", "+N / min", away line) and
-- the PENS arch at the tunnel. Players without a free pen keep earning (the stored clock) and are credited the same way.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config) :: any

local PenService = {}
PenService.RefreshSeconds = 20
PenService.TickSeconds = 1
PenService.CreditSeconds = 60 -- BD-1442: the pens pay by themselves once a minute (one store write per player per minute)
PenService.GrassColor = Color3.fromRGB(66, 154, 98) -- pen floor: a true green in the cave light (lead 2026-12-11: 112,158,82 read yellow-lime under the warm grade; picked by eye in Studio)
PenService.SignScale = 2 -- the pen sign board, x the kit board (lead: name about 2x at the frame-01 distance; gate on #770: must read from the walkway's end)
PenService.SignTurn = 35 -- degrees the pen sign turns toward the walkway's tunnel end
PenService.GrassEdgeColor = Color3.fromRGB(48, 112, 74) -- the darker, wider rim under the pen grass, so it reads as a grass patch, not a plate
PenService.DinoSize = 9 -- studs, longest side of a pen dino when its species has no ScaleLadder height (fallback only)
PenService.MaxDinoHeight = 14 -- BD-1443: a Jurassic king still fits the 32 deep pen and stays under the sign

function PenService.start(repository: any)
    if Config.CrystalPensEnabled ~= true or Config.CaveHub ~= true then return nil end
    local R = require(ReplicatedStorage.Shared.PenRules)
    local Layout = require(ReplicatedStorage.Shared.CaveHubLayout)
    local Resources = require(ReplicatedStorage.Shared.ResourceModels)
    local LowPoly = require(ReplicatedStorage.Shared.LowPolyDinos)
    local PrivateState = require(script.Parent.PrivateState)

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

    local function anchorPart(parent: Instance, name: string, cf: CFrame, size: Vector3): Part
        local p = Instance.new("Part")
        p.Name, p.Size, p.CFrame, p.Transparency = name, size, cf, 1
        p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = true, false, false, false, false
        p.Parent = parent
        return p
    end

    -- BD-1443 (docs/266 s4, lead 2026-12-10 "gliding reads as broken"): a pen dino is an invisible anchored root ("PenRoot") with the species'
    -- low-poly model welded to it (ResourceWeld, like the wild NPCs), so client/LowPolyAnimator walks and idles it and moves the root around the
    -- pen on each client (cosmetic, nothing replicates back). Real size: the species' ScaleLadder height x the size word (WildCatchRules).
    -- A species without a low-poly model stands still, anchored, at the fallback size.
    local Ladder = require(ReplicatedStorage.Shared.ScaleLadder)
    local Wild = require(ReplicatedStorage.Shared.WildCatchRules)
    local function dinoModel(dino: any, income: number, cf: CFrame, parent: Instance): Model?
        local speciesId = dino.speciesId
        local rigged = LowPoly.has(speciesId)
        local ok, model = pcall(function(): Model?
            local clone = if rigged then LowPoly.clone(speciesId, nil) else nil
            if not clone then rigged = false clone = Resources.clone(speciesId) end
            return clone
        end)
        if not ok or not model then return nil end
        local m = model :: Model
        local _, size = m:GetBoundingBox()
        local height = Ladder.dinoHeight(speciesId, 1) * (Wild.Multiplier[R.sizeWord(dino)] or 1)
        local scale = if height > 0 then math.min(height, PenService.MaxDinoHeight) / math.max(size.Y, 0.1)
            else PenService.DinoSize / math.max(size.X, size.Y, size.Z, 0.1)
        m:ScaleTo(math.clamp(scale, 0.05, 8))
        m:PivotTo(cf)
        local pivot, box = m:GetBoundingBox()
        m:PivotTo(m:GetPivot() + Vector3.new(0, cf.Position.Y - (pivot.Position.Y - box.Y / 2), 0)) -- feet on the pen floor
        local holder = Instance.new("Model")
        holder.Name = "PenDino"
        local root = Instance.new("Part")
        root.Name, root.Size, root.Transparency = "PenRoot", Vector3.new(1, 1, 1), 1
        root.CFrame = CFrame.new(cf.Position) * cf.Rotation
        root.Anchored, root.CanCollide, root.CanTouch, root.CanQuery, root.CastShadow = true, false, false, false, false
        root.Parent = holder
        holder.PrimaryPart = root
        m.Name = "PenVisual"
        for _, part in m:GetDescendants() do
            if part:IsA("BasePart") then
                part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
                if rigged and part:IsA("MeshPart") then
                    part.Anchored = false
                    local weld = Instance.new("Weld") -- a Weld (not a WeldConstraint): the client animator writes C1
                    weld.Name = "ResourceWeld"
                    weld.C0 = root.CFrame:ToObjectSpace(part.CFrame)
                    weld.Part0, weld.Part1, weld.Parent = root, part, part
                else
                    part.Anchored = true
                end
            end
        end
        m.Parent = holder
        local _, final = m:GetBoundingBox()
        -- what the client label and the roam read (docs/264 label: rarity word, name, "+N / min")
        holder:SetAttribute("PenRig", rigged)
        holder:SetAttribute("Species", speciesId)
        holder:SetAttribute("SpeciesName", (Config.SpeciesDisplayNames :: any)[speciesId] or speciesId)
        holder:SetAttribute("Rarity", dino.rarity)
        holder:SetAttribute("SizeWord", R.sizeWord(dino))
        holder:SetAttribute("Income", income)
        holder:SetAttribute("Height", final.Y)
        holder:SetAttribute("Radius", math.max(final.X, final.Z) / 2)
        holder.Parent = parent
        return holder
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

    type Pen = {cf: CFrame, holder: Folder, id: string?}
    type Plot = {index: number, model: Model, pens: {Pen}, signName: {TextLabel}, signRate: {TextLabel}, signAway: {TextLabel}, signNeed: {TextLabel},
        locks: {Frame}, owner: Player?, base: CFrame, buy: ProximityPrompt}
    local plots: {Plot} = {}
    local byPlayer: {[Player]: Plot} = {}
    local AwayText = "Earns while you're away (up to 4 h)"
    -- BD-1548 (OWNER 2026-12-14 via PO, Ride a Dino shot 14): the "More room" line shows if you can pay. buy = green (+ the "!" over the sign,
    -- client/PenLabels, owner only); locked = grey + a lock + "Need N more"; max = gold. Never red (docs/266 s6.1 B).
    local LineColor = {buy = SignText.rate, locked = Color3.fromRGB(176, 176, 186), max = Color3.fromRGB(255, 204, 64)}
    -- docs/266 s6.1 B (LEAD 2026-12-11): no red "Your pen is full!" (a scolding first message). `state` (slice 3, BD-1548) puts the "More room"
    -- line in the big slot (BD-1443 layout) under a smaller rate line; nil = the rate big and the away line small (a free pen).
    local function setAway(plot: Plot, state: string?, price: number?, need: number?)
        local big = state ~= nil
        local locked = state == "locked"
        for _, t in plot.signRate do
            t.Size, t.Position = UDim2.fromScale(0.9, if big then 0.22 else 0.33), UDim2.fromScale(0.05, if big then 0.46 else 0.55)
        end
        for _, t in plot.signAway do
            t.Text = if state == "max" then R.MaxRoomText elseif state and price then R.moreRoomText(price) else AwayText
            t.TextColor3 = if state then LineColor[state] or SignText.rate else SignText.away
            t.Size = UDim2.fromScale(if locked then 0.78 else 0.9, if big then 0.18 else 0.09)
            t.Position = UDim2.fromScale(if locked then 0.17 else 0.05, if big then 0.69 else 0.89)
            local stroke = t:FindFirstChildOfClass("UIStroke")
            if stroke then stroke.Thickness = if big then 2 else 1 end
        end
        for _, t in plot.signNeed do t.Text = if locked and need then R.needText(need) else "" end
        for _, l in plot.locks do l.Visible = locked end
        plot.model:SetAttribute("CanBuy", state == "buy") -- client/PenLabels shows the bobbing "!" to the owner
    end
    local function gifted(player: Player, gift: any) -- docs/266 s6.1 A: tell the one-time starter gift (the client shows it at the pens)
        if type(gift) == "number" and gift > 0 then PrivateState.set(player, "PenStarterGift", gift) end
    end
    local nextCredit: {[Player]: number} = {}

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
        local signName, signRate, signAway, signNeed, locks = {}, {}, {}, {}, {}
        if board then
            for _, face in {Enum.NormalId.Front, Enum.NormalId.Back} do
                local gui = Instance.new("SurfaceGui")
                -- gate on #770: text fills the board and ignores the cave light (LightInfluence 0) so it reads from the walkway's end
                gui.Face, gui.SizingMode, gui.PixelsPerStud, gui.LightInfluence = face, Enum.SurfaceGuiSizingMode.PixelsPerStud, 11, 0 -- low on purpose: TextScaled caps at 100 px, so 11 px/stud lets the name fill the board
                gui.Parent = board
                table.insert(signName, signLabel(gui, "Free pen", 0.04, 0.5, SignText.name, 3))
                table.insert(signRate, signLabel(gui, "", 0.55, 0.33, SignText.rate, 2))
                table.insert(signAway, signLabel(gui, AwayText, 0.89, 0.09, SignText.away, 1))
                table.insert(signNeed, signLabel(gui, "", 0.88, 0.1, Color3.fromRGB(226, 226, 232), 1)) -- BD-1548: "Need N more" under a locked line
                -- BD-1548: a small padlock left of a locked "More room" line (plain frames until the owner's sign art)
                local lock = Instance.new("Frame")
                lock.Name, lock.BackgroundTransparency, lock.Visible = "PenLock", 1, false
                lock.Size, lock.Position = UDim2.fromScale(0.07, 0.16), UDim2.fromScale(0.07, 0.7)
                local ratio = Instance.new("UIAspectRatioConstraint")
                ratio.AspectRatio = 0.8
                ratio.Parent = lock
                local shackle = Instance.new("Frame")
                shackle.BackgroundTransparency, shackle.Size, shackle.Position = 1, UDim2.fromScale(0.6, 0.55), UDim2.fromScale(0.2, 0)
                Instance.new("UICorner", shackle).CornerRadius = UDim.new(0.5, 0)
                local ring = Instance.new("UIStroke")
                ring.Thickness, ring.Color = 3, LineColor.locked
                ring.Parent = shackle
                shackle.Parent = lock
                local body = Instance.new("Frame")
                body.BackgroundColor3, body.BorderSizePixel, body.Size, body.Position = LineColor.locked, 0, UDim2.fromScale(1, 0.58), UDim2.fromScale(0, 0.42)
                Instance.new("UICorner", body).CornerRadius = UDim.new(0.2, 0)
                body.Parent = lock
                lock.Parent = gui
                table.insert(locks, lock)
            end
            -- BD-1548: the "you can buy" cue over the sign (Ride a Dino shot 14). Off here; client/PenLabels shows and bobs it for the owner only
            local cue = Instance.new("BillboardGui")
            cue.Name, cue.Enabled, cue.LightInfluence, cue.MaxDistance = "PenCanBuy", false, 0, 120
            cue.Size, cue.StudsOffsetWorldSpace = UDim2.fromScale(3, 3), Vector3.new(0, boardSize.Y / 2 + 2.6, 0)
            local dot = Instance.new("TextLabel")
            dot.Size, dot.BackgroundColor3, dot.Text, dot.Font, dot.TextScaled = UDim2.fromScale(1, 1), Color3.fromRGB(235, 45, 45), "!", Enum.Font.FredokaOne, true
            dot.TextColor3 = Color3.new(1, 1, 1)
            Instance.new("UICorner", dot).CornerRadius = UDim.new(0.5, 0)
            local rim = Instance.new("UIStroke")
            rim.Thickness, rim.Color, rim.ApplyStrokeMode = 3, Color3.new(1, 1, 1), Enum.ApplyStrokeMode.Border
            rim.Parent = dot
            dot.Parent = cue
            cue.Parent = board
        end
        local pens: {Pen} = {}
        for i, o in R.PenOffsets do
            local px, pz = (base * CFrame.new(o[1], 0, o[2])).Position.X, (base * CFrame.new(o[1], 0, o[2])).Position.Z
            local cf = CFrame.new(px, floorAt(px, pz), pz) * CFrame.Angles(0, spot.yaw, 0)
            local holder = Instance.new("Folder")
            holder.Name = "Pen" .. i
            holder.Parent = model
            table.insert(pens, {cf = cf, holder = holder, id = nil}) -- BD-1443: the label over each dino is the client's (PenLabels), it fades by distance
        end
        -- BD-1443: where the dinos may roam (client/LowPolyAnimator): the pen box, pen-local, 3 studs in from the fence
        model:SetAttribute("PenCenter", base)
        model:SetAttribute("PenHalf", Vector3.new(P.halfX - 3, 0, P.halfZ - 3))
        -- BD-1442: no collect pad. An invisible mark at the gate is what "Your home!" (client PointAtCue) points at.
        local markPos = (base * CFrame.new(R.HomeMarkOffset[1], 0, R.HomeMarkOffset[2])).Position
        local mark = anchorPart(model, "HomeMark", CFrame.new(markPos.X, floorAt(markPos.X, markPos.Z) + 0.5, markPos.Z), Vector3.new(2, 1, 2))
        -- slice 3 (docs/266 s6.1 B, OWNER 2026-12-10 native prompts): the default E card at the gate buys the next spot. Enabled only while the
        -- owner can afford it (the client hides other players' prompts, PenLabels); the server re-checks the owner and the stored crystals.
        local buy = Instance.new("ProximityPrompt")
        buy.Name, buy.ActionText, buy.ObjectText, buy.HoldDuration = "BuyPenSpot", "More room", "", 0.4
        buy.MaxActivationDistance, buy.RequiresLineOfSight, buy.Enabled, buy.Style = 12, false, false, Enum.ProximityPromptStyle.Default
        buy.Parent = mark
        model.Parent = folder
        return {index = index, model = model, pens = pens, signName = signName, signRate = signRate, signAway = signAway, signNeed = signNeed, locks = locks,
            owner = nil, base = base, buy = buy}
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
            setAway(plot, nil)
            plot.buy.Enabled = false
            for _, pen in plot.pens do
                for _, child in pen.holder:GetChildren() do if child.Name == "PenDino" then child:Destroy() end end
                pen.id = nil
            end
            return
        end
        local view = repository.penView(player)
        if not view then return end
        if Config.PenPanelEnabled == true then PrivateState.set(player, "PenSpots", view.spots) end -- BD-1535: how many pens the panel shows ("n/4 Active"); display only
        for _, t in plot.signName do t.Text = player.DisplayName .. "'s pen" end
        for _, t in plot.signRate do t.Text = R.rateText(view.rate) end
        -- slice 3 (docs/266 s6.1 B) + BD-1548: the "More room" line always shows its state (green / grey + lock + need / gold max); the
        -- prompt only while the next spot is affordable; never red
        setAway(plot, view.signState or (if view.canBuy then "buy" elseif view.nextPrice then "locked" else "max"), view.nextPrice, view.need)
        plot.buy.Enabled = view.canBuy == true
        plot.buy.ObjectText = if view.nextPrice then R.spotPriceText(view.nextPrice) else ""
        for i, pen in plot.pens do
            local dino = view.dinos[i]
            local id = if dino then dino.id else nil
            if pen.id ~= id then
                for _, child in pen.holder:GetChildren() do if child.Name == "PenDino" then child:Destroy() end end
                pen.id = id
                if dino then dinoModel(dino, view.incomes[i], pen.cf * CFrame.Angles(0, math.rad(200), 0), pen.holder) end
            end
            for _, model in pen.holder:GetChildren() do if model.Name == "PenDino" then model:SetAttribute("Income", if dino then view.incomes[i] else 0) end end
        end
    end

    -- slice 3: the owner presses "More room" at their gate. One buy per second per player; the repository checks the stored crystals, the
    -- stored spot count (the spot the player saw) and the lease in one transaction.
    local lastBuy: {[Player]: number} = {}
    local function buySpot(plot: Plot, player: Player)
        if plot.owner ~= player or os.clock() < (lastBuy[player] or 0) + 1 then return end
        lastBuy[player] = os.clock()
        local view = repository.penView(player)
        if not view or not view.canBuy then return end
        local ok, status = repository.buyPenSpot(player, view.spots + 1)
        if not ok and status ~= "stale" and not string.find(status, "^insufficient") then warn("[Be Dino] pen spot: " .. tostring(status)) end
        pcall(showPlot, plot)
    end

    local function claimPlot(player: Player)
        if byPlayer[player] then return end
        for _, plot in plots do
            if plot.owner == nil then
                plot.owner = player
                plot.model:SetAttribute("OwnerUserId", player.UserId) -- the client points "Your home!" at its own HomeMark
                byPlayer[player] = plot
                showPlot(plot)
                return
            end
        end
    end

    -- BD-1442: one credit (exactly once by the stored clock, ProfilePens). Returns the crystals paid (0 when nothing whole has grown).
    local function credit(player: Player): number
        local view = repository.penView(player) -- cached: nothing grown asks nothing (no store request)
        if not view or view.heap <= 0 then return 0 end
        local ok, status, paid, gift = repository.collectPens(player)
        if not ok then warn("[Be Dino] pen credit: " .. tostring(status)) return 0 end
        gifted(player, gift)
        if paid > 0 then player:SetAttribute("LastPenCollect", paid) end
        return paid
    end

    for _, plot in plots do plot.buy.Triggered:Connect(function(player: Player) buySpot(plot, player) end) end

    -- BD-1431 (docs/266 s8 slice 2): My Dinos "Put in pen" / "Take out". RemoteFunction SetPenDino(id: string, inPen: boolean) -> {ok, status,
    -- text?}. The shape is checked first (a string of 1-120 characters, a boolean, nothing else) before any profile read; the repository
    -- checks ownership, the spots and the lease in one transaction on the stored profile (exactly once). pen_full carries the kid line.
    local remotes = ReplicatedStorage:FindFirstChild("BeDinoRemotes")
    if not remotes then
        remotes = Instance.new("Folder")
        remotes.Name = "BeDinoRemotes"
        remotes.Parent = ReplicatedStorage
    end
    local existing = (remotes :: Instance):FindFirstChild("SetPenDino")
    if existing and not existing:IsA("RemoteFunction") then existing:Destroy() existing = nil end
    local setPen = (existing or Instance.new("RemoteFunction")) :: RemoteFunction
    setPen.Name = "SetPenDino"
    setPen.Parent = remotes
    setPen.OnServerInvoke = function(player: Player, id: any, inPen: any, ...)
        return PenService.setPenDino(player, id, inPen, ...)
    end
    function PenService.setPenDino(player: Player, id: any, inPen: any, ...): any
        if select("#", ...) ~= 0 or type(id) ~= "string" or #id < 1 or #id > 120 or type(inPen) ~= "boolean" then
            return {ok = false, status = "bad_request"}
        end
        local called, ok, status = pcall(repository.setPenDino, player, id, inPen)
        if not called then
            warn("[Be Dino] SetPenDino failed: " .. tostring(ok))
            return {ok = false, status = "save_failed"}
        end
        local plot = byPlayer[player]
        if plot and status == "applied" then pcall(showPlot, plot) end
        return {ok = ok == true, status = status, text = if status == "pen_full" then R.PenFullText else nil}
    end

    local function joined(player: Player)
        local function ready()
            if player:GetAttribute("ProfileState") ~= "Loaded" or byPlayer[player] then return end
            local _, _, _, gift = pcall(repository.refreshPens, player)
            gifted(player, gift)
            claimPlot(player)
            -- BD-1442: the time away (up to 4 h, docs/266 s5.5) is credited at once on arrival and told once
            local ok, paid = pcall(credit, player)
            if ok and paid > 0 then PrivateState.set(player, "PenWelcomeCrystals", paid) end
            nextCredit[player] = os.clock() + PenService.CreditSeconds
        end
        player:GetAttributeChangedSignal("ProfileState"):Connect(ready)
        ready()
    end
    Players.PlayerAdded:Connect(joined)
    for _, player in Players:GetPlayers() do task.spawn(joined, player) end
    Players.PlayerRemoving:Connect(function(player: Player)
        nextCredit[player] = nil
        lastBuy[player] = nil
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
            task.wait(PenService.TickSeconds)
            sinceRefresh += PenService.TickSeconds
            local refresh = sinceRefresh >= PenService.RefreshSeconds
            if refresh then sinceRefresh = 0 end
            for _, plot in plots do
                local owner = plot.owner
                if owner and owner.Parent then
                    if refresh and repository.pensStale(owner) then
                        local _, _, _, gift = pcall(repository.refreshPens, owner)
                        gifted(owner, gift)
                    end
                    pcall(showPlot, plot)
                end
            end
            -- BD-1442: every loaded player (with or without a plot) is paid on their own minute; a plot owner's dinos pop "+N"
            local now = os.clock()
            for player, due in nextCredit do
                if player.Parent and now >= due then
                    nextCredit[player] = now + PenService.CreditSeconds
                    local ok, paid = pcall(credit, player)
                    local plot = byPlayer[player]
                    if ok and paid > 0 and plot then plot.model:SetAttribute("CreditTick", (plot.model:GetAttribute("CreditTick") or 0) + 1) end
                end
            end
        end
    end)
    return folder
end

return PenService
