--!strict
-- BD-149 / BD-150 / BD-151 Dino Index species page: big drag-to-turn hero, "My dinos" grid (every owned copy as a
-- card with its real pattern and colors), per-copy details/percent lines, per-copy EQUIP and one Sort and filter
-- sheet. Data comes from the existing FusionAction remote ("list" pages + "details", read-only, server-validated);
-- all rules live in Shared.MyDinos / Shared.FusionSelection (tools/verify_inspect.py). Opened from Bootstrap's
-- name == "detail" branch through Panels.species(ctx); if FusionAction is missing Bootstrap keeps the old page.
-- Previews: one hero ViewportFrame + at most MyDinos.PageSize card viewports (SHOW MORE adds a page); Preview.add
-- loads a model only while its viewport is visible, through the same patient LoadGate loader as everywhere else,
-- so there is never a box fallback and off-screen cards cost nothing.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local ProgressionConfig = require(Shared.ProgressionConfig)
local EggGenetics = require(Shared.EggGenetics)
local Theme = require(Shared.UITheme)
local Chip = require(Shared.ChipStyle)
local Preview = require(Shared.DinosaurPreview)
local Sel = require(Shared.FusionSelection)
local MyDinos = require(Shared.MyDinos)
local HubScale = require(Shared.HubScaleRules) -- BD-1452: the card's start number uses the run's drawn growth (small spawn)
local MutationLook = require(Shared.MutationLook)
local MutationBadge = require(script.Parent.MutationBadge)
local PreviewTraits = require(script.Parent.PreviewTraits)
local InspectView = require(script.Parent.InspectView)
local W = require(script.Parent.FusionWidgets)
local EggOrigin = require(Shared.EggOrigin)
local EggPicture = require(script.Parent.EggPicture)
local C = W.Colors

local Panels = {}
Panels.RequestTimeout = 12
Panels.PageLimit = 200
Panels.MaxPages = 10

local player = Players.LocalPlayer
local ColourBonus = require(ReplicatedStorage.Shared.ColourBonus)
local catalog = Sel.buildCatalog(Config, ProgressionConfig, EggGenetics.Patterns)
catalog.colourBonus = function(genes) return ColourBonus.text(ProgressionConfig.EggColors, genes) end -- BD-172

local function remote(): RemoteFunction?
    local folder = ReplicatedStorage:FindFirstChild("BeDinoRemotes")
    local found = folder and folder:FindFirstChild("FusionAction")
    return if found and found:IsA("RemoteFunction") then found else nil
end
function Panels.supported(): boolean return remote() ~= nil end

local function call(payload)
    local fn = remote()
    if not fn then return {ok = false, reason = "unavailable"} end
    local done, response = false, nil
    task.spawn(function()
        local ok, result = pcall(function() return (fn :: RemoteFunction):InvokeServer(payload) end)
        if ok then response = result end
        done = true
    end)
    local started = os.clock()
    while not done and os.clock() - started < Panels.RequestTimeout do task.wait(.05) end
    return response
end

-- One shared copy of the player's dinos, reloaded only when the profile revision changes.
local cache = {revision = -1, dinos = {} :: {any}, loading = false, waiters = {} :: {(boolean) -> ()}}
local function loadAll(revision: number, done: (boolean) -> ())
    if cache.revision == revision then done(true) return end
    table.insert(cache.waiters, done)
    if cache.loading then return end
    cache.loading = true
    task.spawn(function()
        local all, cursor, pages, ok = {}, nil, 0, true
        repeat
            local response = call({action = "list", cursor = cursor, limit = Panels.PageLimit})
            if type(response) ~= "table" or response.ok ~= true or type(response.dinosaurs) ~= "table" then ok = false break end
            for _, d in response.dinosaurs do if type(d) == "table" and type(d.instanceId) == "string" then table.insert(all, d) end end
            cursor = response.nextCursor
            pages += 1
        until cursor == nil or pages >= Panels.MaxPages
        if ok then cache.dinos, cache.revision = all, revision end
        cache.loading = false
        local waiters = cache.waiters
        cache.waiters = {}
        for _, w in waiters do w(ok) end
    end)
end

-- BD-1479 (HudV3InventoryEnabled): the Dinos panel (client/DinosInventory) reads the same cached list and sets openInventory.
Panels.loadAll = loadAll
function Panels.cachedDinos(): {any} return cache.dinos end
Panels.openInventory = nil :: ((string?) -> ())?

local StageColors = {base = Color3.fromRGB(86, 82, 104), gold = C.gold, emerald = Color3.fromRGB(46, 196, 120), diamond = C.blue}

local function pill(parent: GuiObject, text: string, color: Color3, size: UDim2, position: UDim2, textColor: Color3?): TextLabel
    local p = Instance.new("TextLabel")
    p.Size, p.Position, p.Font, p.Text = size, position, Enum.Font.FredokaOne, text
    Chip.apply(p, color, nil, true) -- BD-1077: the shared small chunky tag (rounded rectangle, dark outline, flat fill)
    p.TextColor3, p.TextScaled, p.ZIndex = textColor or C.text, true, parent.ZIndex + 3
    local limit = Instance.new("UITextSizeConstraint") limit.MaxTextSize, limit.MinTextSize, limit.Parent = 14, 14, p -- docs/114 s4.4: tags never shrink under 14 px; callers size them to fit
    p.Parent = parent
    return p
end

local function chipButton(parent: GuiObject, text: string, height: number, on: boolean, swatch: Color3?, callback: () -> ()): TextButton
    local b = Instance.new("TextButton")
    b.AutomaticSize, b.Size = Enum.AutomaticSize.X, UDim2.fromOffset(0, height)
    b.BackgroundColor3 = if on then C.gold:Lerp(C.panel, .35) else C.card
    b.Font, b.Text, b.TextSize, b.TextColor3 = Enum.Font.FredokaOne, text, 18, if on then C.outline else C.text
    b.AutoButtonColor = true
    local pad = Instance.new("UIPadding")
    pad.PaddingLeft, pad.PaddingRight = UDim.new(0, if swatch then 36 else 14), UDim.new(0, 14)
    pad.Parent = b
    local corner = Instance.new("UICorner") corner.CornerRadius = UDim.new(0, 10) corner.Parent = b
    local stroke = Instance.new("UIStroke")
    stroke.Color, stroke.Thickness = if on then C.gold else C.outline, if on then 3 else 2
    stroke.Parent = b
    if swatch then
        local s = Instance.new("Frame")
        s.Name, s.BackgroundColor3, s.Size = "Swatch", swatch, UDim2.fromOffset(20, 20)
        s.AnchorPoint, s.Position = Vector2.new(0, .5), UDim2.new(0, -26, .5, 0)
        local c = Instance.new("UICorner") c.CornerRadius = UDim.new(0, 5) c.Parent = s
        local st = Instance.new("UIStroke") st.Color, st.Thickness, st.Parent = C.outline, 1.5, s
        s.Parent = b
    end
    b.Activated:Connect(callback)
    b.Parent = parent
    return b
end


-- Owner 2026-10-16: the small egg button shows this copy's ACTUAL original egg (same genes as the popup), generic egg otherwise.
local function paintEggButton(hit: GuiObject, details: any)
    for _, child in hit:GetChildren() do if child:IsA("GuiObject") then child:Destroy() end end
    local view = if type(details) == "table" then EggOrigin.view(details, catalog, Sel, function(id) local c = EggGenetics.condition(id) return if c then c.name else nil end) else nil
    local genes = if view and view.kind == "egg" and view.genes and EggGenetics.valid(view.genes) then view.genes else nil
    hit:SetAttribute("EggOrigin", genes ~= nil)
    if genes then
        local egg = EggPicture.baked(hit, genes, 40)
        egg.Position, egg.ZIndex = UDim2.fromOffset(4, 4), hit.ZIndex + 1
        for _, item in egg:GetDescendants() do if item:IsA("GuiObject") then item.Active = false end end
    else
        local generic = Theme.icon(hit, "egg_green")
        if generic then generic.Size, generic.Position, generic.ZIndex = UDim2.fromOffset(40, 40), UDim2.fromOffset(4, 4), hit.ZIndex + 1 end
        local noEgg = view and view.kind ~= "egg" and view.kind ~= "loading" -- the "No egg" tip needs the lower strip: draw the generic egg smaller above it
        if generic and noEgg then generic.Size, generic.Position = UDim2.fromOffset(28, 28), UDim2.fromOffset(10, 3) end
        if view and view.kind ~= "egg" and view.kind ~= "loading" then
            local tip = Instance.new("TextLabel")
            tip.Name, tip.Text, tip.BackgroundTransparency, tip.TextSize, tip.Font = "EggTip", "No egg", 1, 14, Enum.Font.GothamBold
            local ink = if Theme.Toybox then Theme.Toybox.Kit.Tone.value else nil -- dark ink, no outline, on the cream egg chip
            tip.TextColor3, tip.Size, tip.Position, tip.ZIndex, tip.Parent = if ink then Color3.fromRGB(ink[1], ink[2], ink[3]) else C.text, UDim2.fromOffset(48, 16), UDim2.fromOffset(0, 31), hit.ZIndex + 2, hit
        end
    end
end

-- BD-175: popup with the ORIGINAL egg of one dino copy. details = server details copy (or nil while loading/unavailable).
local function eggPopup(host: GuiObject, details: any, loading: boolean)
    local scrim = Instance.new("TextButton")
    scrim.Name, scrim.Text, scrim.AutoButtonColor, scrim.Size = "EggPopup", "", false, UDim2.fromScale(1, 1)
    scrim.BackgroundColor3, scrim.BackgroundTransparency, scrim.ZIndex, scrim.Parent = Color3.new(0, 0, 0), .45, 40, host
    local card = W.box(scrim, UDim2.fromOffset(580, 390), UDim2.new(), C.panel, 24)
    card.Name, card.AnchorPoint, card.Position, card.ZIndex = "EggPopupCard", Vector2.new(.5, .5), UDim2.fromScale(.5, .5), 41
    local view = if loading then {kind = "loading", title = "Looking...", lines = {}} else EggOrigin.view(details, catalog, Sel, function(id) local c = EggGenetics.condition(id) return if c then c.name else nil end)
    W.label(card, view.title, UDim2.new(1, -24, 0, 38), UDim2.fromOffset(12, 6), 30, C.gold, true).ZIndex = 42
    -- BD-392: the egg is big and shows THIS dino's colours, pattern and egg look (same baked egg as the hatch).
    local stage = EggPicture.stage(card, 270, 270, C.blue)
    stage.Name, stage.Position, stage.ZIndex = "EggStage", UDim2.fromOffset(14, 52), 42
    local genes = if view.kind == "egg" and view.genes and EggGenetics.valid(view.genes) then view.genes else nil
    local egg = EggPicture.baked(stage, genes, 262)
    egg.Position = UDim2.fromOffset(4, 4)
    if view.kind ~= "egg" then
        for _, item in egg:GetDescendants() do
            if item:IsA("ImageLabel") then item.ImageTransparency = .6 end
            if item:IsA("ViewportFrame") then item.ImageTransparency = .6 end
        end
    end
    -- BD-352: the dino's mutation next to its original egg (own colour, 14 px word; no new art).
    if view.mutationId then
        local chip = MutationBadge.chip(card, view.mutationId, UDim2.fromOffset(14, 332))
        if chip then chip.ZIndex = 43 end
    end
    local list = Instance.new("Frame")
    list.Name, list.BackgroundTransparency, list.Size, list.Position, list.ZIndex, list.Parent = "EggFacts", 1, UDim2.fromOffset(268, 250), UDim2.fromOffset(300, 56), 42, card
    local layout = Instance.new("UIListLayout") layout.Padding, layout.Parent = UDim.new(0, 6), list
    for i, text in view.lines do
        local l = W.label(list, text, UDim2.new(1, 0, 0, if #text > 22 then 50 else 30), UDim2.new(), 21, if i == 1 and view.kind == "egg" then C.purple else nil, true)
        l.LayoutOrder, l.ZIndex = i, 43
    end
    local close = W.button(card, "OK", UDim2.fromOffset(140, math.max(48, W.Touch)), UDim2.new(.5, -70, 1, -(math.max(48, W.Touch) + 10)), C.accent, function() scrim:Destroy() end)
    close.ZIndex = 43
    scrim.Activated:Connect(function() scrim:Destroy() end)
end

-- ctx: body, speciesId, owned, color, fallbackStage, fallbackLine, scale(), equipped() -> attrs, equip(id, key),
-- notify(text, color?), onBack(), revision() -> number; dupRow(parent, dinos, top, height) -> used height (optional, BD-1170)
function Panels.species(ctx)
    local speciesId: string = ctx.speciesId
    local speciesName = Config.SpeciesDisplayNames[speciesId] or require(Shared.SecretSpeciesConfig).name(speciesId) -- BD-604
    local T = math.max(W.Touch, math.ceil(W.Touch / math.max(.3, ctx.scale())))
    -- BD-1189 (docs/232): with Config.ToyboxUIEnabled (Theme.Toybox) the page is two cream panels placed by the Toybox layout helpers; flag off = the page as before.
    local TB: any = Theme.Toybox
    local L: any = if TB then require(Shared.ToyboxLayout) else nil
    local Kit: any = if TB then L.Kit else nil
    local bigH, smallH = 0, 0
    if TB then bigH, smallH = Kit.buttonHeights(ctx.scale()) end
    local GREY = Color3.fromRGB(128, 142, 158) -- the grey gloss button; the only coloured (green) button of the page is EQUIP
    local offColor = if TB then GREY else C.card
    local gridPad, gridCols = if TB then Kit.Gutter else 8, 4
    local bodyW, bodyH = 824, 402 -- the body that is really on screen (wider / shorter on a compact window); the flag-off page keeps 824 x 402
    if TB and ctx.bodySize then bodyW, bodyH = ctx.bodySize() end
    local rightW = bodyW - 296 - 12
    local rightContentW = rightW - 24
    local gridCellW = if TB then Kit.cellWidth(rightContentW, gridCols, Kit.Gutter) else 0
    local oddsPercent: string? = nil
    if TB then
        local total, mine = 0, 0
        for _, row in Config.ChestSpeciesWeights do total += row.weight if row.speciesId == speciesId then mine = row.weight end end
        if mine > 0 and total > 0 then oddsPercent = Sel.pct(100 * mine / total) .. " of eggs" end
    end
    local root = Instance.new("Frame")
    root.Name, root.Size, root.BackgroundTransparency = "DinoIndexSpecies", if TB then UDim2.fromOffset(bodyW, bodyH) else UDim2.fromScale(1, 1), 1 -- offsets, not scale: a short compact body never grows a scroll bar from it
    root.Parent = ctx.body
    local connections: {RBXScriptConnection} = {}
    root.Destroying:Once(function() for _, c in connections do c:Disconnect() end end)

    local left = Instance.new("Frame")
    left.Name, left.Size, left.BackgroundTransparency, left.Parent = "Hero", UDim2.fromOffset(296, if TB then bodyH else 402), 1, root
    local right = Instance.new("Frame")
    right.Name, right.Size, right.Position, right.BackgroundTransparency, right.Parent = "MyDinos", UDim2.fromOffset(if TB then rightW else 516, if TB then bodyH else 402), UDim2.fromOffset(308, 0), 1, root

    local function backButton(position: UDim2, size: UDim2)
        W.button(left, "BACK", size, position, C.blue, function() ctx.onBack() end)
    end

    -- Undiscovered species: black silhouette and one plain line, nothing else.
    if not ctx.owned and TB then
        local pad = Kit.PanelPad
        local width = 296 - 2 * pad
        local panel = L.panel(left, "Panel", UDim2.fromScale(1, 1), UDim2.new())
        local stage = L.preview(panel, UDim2.fromOffset(width, 196), UDim2.fromOffset(pad, pad))
        local view = Preview.add(stage, speciesId, "silhouette")
        view.Size, view.Position = UDim2.fromScale(1, .9), UDim2.fromScale(0, .05)
        L.text(panel, "Not discovered yet", UDim2.fromOffset(width, 32), UDim2.fromOffset(pad, pad + 196 + Kit.Gutter), Kit.Type.heading)
        local line = L.text(panel, "Hatch eggs to find " .. speciesName .. ".", UDim2.fromOffset(width, 48), UDim2.fromOffset(pad, pad + 196 + Kit.Gutter + 36), Kit.Type.body, "label")
        line.TextWrapped = true
        L.actionButton(panel, "BACK", UDim2.fromOffset(width, bigH), UDim2.fromOffset(pad, bodyH - pad - bigH), GREY, false, function() ctx.onBack() end).Name = "Back"
        return root
    end
    if not ctx.owned then
        local stage = W.box(left, UDim2.fromOffset(296, 250), UDim2.new(), Color3.fromRGB(62, 64, 74), 24)
        local view = Preview.add(stage, speciesId, "silhouette")
        view.Size, view.Position = UDim2.fromScale(1, .9), UDim2.fromScale(0, .05)
        W.label(left, "Not discovered yet", UDim2.fromOffset(296, 44), UDim2.fromOffset(0, 262), 30, C.gold)
        W.label(left, "Hatch eggs to find " .. speciesName .. ".", UDim2.fromOffset(296, 36), UDim2.fromOffset(0, 308), 20)
        backButton(UDim2.fromOffset(0, 350), UDim2.fromOffset(296, math.max(48, T)))
        return root
    end

    local st = {list = {} :: {any}, byId = {} :: {[string]: any}, chosen = {} :: {[string]: any}, sortKey = "rarest",
        visible = MyDinos.PageSize, selected = nil :: string?, details = {} :: {[string]: any}, loaded = false, equippedId = nil :: string?}
    local hero: InspectView.Handle? = nil
    local cards: {[string]: {stroke: UIStroke, tag: GuiObject?, button: TextButton, index: number, mount: () -> (), unmount: () -> (), mounted: boolean}} = {}
    local grid: ScrollingFrame? = nil
    local filterButton: TextButton? = nil
    local equipButton: TextButton? = nil
    local rowsHost: GuiObject? = nil
    local rightHost: GuiObject = right
    local traitsList: ScrollingFrame? = nil
    local eggHit: TextButton? = nil
    local titleLabel: TextLabel? = nil
    local buildLeft: () -> ()
    local buildRight: () -> ()

    local function viewList(): {any} return MyDinos.view(st.list, st.chosen, st.sortKey, catalog) end
    local function refreshEquipped()
        local best = MyDinos.view(st.list, {}, "rarest", catalog)
        st.equippedId = MyDinos.equippedId(best, ctx.equipped())
        for id, entry in cards do
            if entry.tag then entry.tag.Visible = id == st.equippedId end
        end
        if equipButton then
            local on = st.selected ~= nil and st.selected == st.equippedId
            equipButton.Text = if on then "EQUIPPED" else "EQUIP"
            equipButton.BackgroundColor3 = if on then offColor else C.accent
        end
    end
    for _, attribute in {"EquippedSpeciesId", "EquippedGenesJson", "EquippedShiny", "EquippedBig", "EquippedEventMutation", "EquippedSizeTag"} do
        table.insert(connections, player:GetAttributeChangedSignal(attribute):Connect(function() if st.loaded then refreshEquipped() end end))
    end

    -- BD-1452: the picked copy wears a gold ring. Toybox cards are cream with no outline, so only the picked one shows its (border) stroke.
    local function paintStroke(stroke: UIStroke, on: boolean)
        stroke.Color, stroke.Thickness = if on then C.gold else C.outline, if on then 5 else 3
        if TB then stroke.Transparency = if on then 0 else 1 end
    end
    local function selectCopy(id: string)
        if st.selected == id then return end
        st.selected = id
        for key, entry in cards do paintStroke(entry.stroke, key == id) end
        buildLeft()
    end

    -- BD-1189: the facts of the selected copy as label / value rows (no inline colours, nothing clipped); the egg badge is painted from the details.
    local function fillRows(d: any)
        local host = rowsHost
        if not host or not host.Parent then return end
        host:ClearAllChildren()
        local response = st.details[d.instanceId]
        if type(response) == "table" and eggHit and eggHit.Parent then paintEggButton(eggHit, response) end
        local g = d.genes or {}
        local rows: {{string}} = {
            {"Pattern", Sel.name(catalog, "patterns", g.patternId, "Plain")},
            {"Class", require(script.Parent.ClassRow).label(d.speciesId or speciesId)},
            {"Stage", Sel.stageTitle(d.stage)},
        }
        if oddsPercent then table.insert(rows, {"Found in", oddsPercent}) end
        if type(response) == "table" then
            for _, row in Sel.details(response, catalog).traits do
                if row.label == "Boost" or row.label == "Colour bonus" then table.insert(rows, {row.label, row.value}) end
            end
        end
        local special: {string} = {}
        if MyDinos.shinyOf(d) then table.insert(special, "Shiny") end -- BD-1471: + a caught copy's wildTraits (flag-gated by the server)
        if d.big == true then table.insert(special, "BIG") end
        local mutation = MyDinos.mutationOf(d)
        if mutation then table.insert(special, Sel.name(catalog, "mutations", mutation)) end
        if #special > 0 then table.insert(rows, {"Special", table.concat(special, " • ")}) end
        local sizeText = MyDinos.sizeLabel(d, Config, HubScale) -- BD-1452: "Big 47", the number the run really starts at
        if sizeText then table.insert(rows, {"Size", sizeText}) end
        for i, row in rows do L.row(host, i, 296 - 2 * Kit.PanelPad, row[1], row[2]) end
    end

    local function fillDetails(d: any)
        if TB then fillRows(d) return end
        local list, label = traitsList, titleLabel
        if not list or not label then return end
        for _, child in list:GetChildren() do if child:IsA("TextLabel") or child.Name == "ClassRow" then child:Destroy() end end
        local response = st.details[d.instanceId]
        if response == "loading" then
            W.label(list, "Loading details...", UDim2.new(1, -10, 0, 26), UDim2.new(), 18, C.gold, true)
            return
        end
        if type(response) ~= "table" then
            W.label(list, "Tap the dino again to load details.", UDim2.new(1, -10, 0, 40), UDim2.new(), 18, C.red, true)
            return
        end
        if eggHit and eggHit.Parent then paintEggButton(eggHit, response) end
        local view = Sel.details(response, catalog)
        label.Text = view.title
        local order = 0
        local function line(text: string, color: Color3?)
            order += 1
            local l = W.label(list, text, UDim2.new(1, -10, 0, if #text > 30 then 40 else 22), UDim2.new(), 17, color, true)
            l.LayoutOrder = order
            require(Shared.RarityWord).paintLabel(l) -- BD-1120: the tier word in its colour
        end
        require(script.Parent.ClassRow).row(list, d.speciesId or speciesId, 1) -- BD-1099: the class icon and word under the title
        order = 1
        for _, row in view.traits do line(require(Shared.GeneBoost).traitLine(row.label, row.value), if row.label == "Stage" then C.gold else nil) end
        line(view.prestige or "", C.gold)
    end

    local function loadDetails(d: any)
        local id = d.instanceId
        if st.details[id] ~= nil and st.details[id] ~= "loading" then fillDetails(d) return end
        st.details[id] = "loading"
        fillDetails(d)
        task.spawn(function()
            local response = call({action = "details", instanceId = id})
            st.details[id] = if type(response) == "table" and response.ok == true and type(response.dinosaur) == "table" then response.dinosaur else nil
            if root.Parent and st.selected == id then fillDetails(d) end
        end)
    end

    local function buildLeftT()
        if hero then hero.destroy() hero = nil end
        left:ClearAllChildren()
        rowsHost, eggHit = nil, nil
        local d = if st.selected then st.byId[st.selected] else nil
        local stageName = if d then d.stage else ctx.fallbackStage
        local lay = Kit.detailLayout(ctx.scale(), 0, false, false, bodyW, bodyH) -- the preview takes what the rows and the button leave
        local panel = L.panel(left, "Panel", UDim2.fromScale(1, 1), UDim2.new())
        local width, rowsH, rowsTop = lay.rows.w, lay.rows.h, lay.rows.y
        local stage = L.preview(panel, UDim2.fromOffset(lay.preview.w, lay.preview.h), UDim2.fromOffset(lay.preview.x, lay.preview.y))
        local view = Preview.add(stage, speciesId, if stageName == nil then "base" else stageName)
        view.Size, view.Position = UDim2.new(1, 0, 1, -34), UDim2.new() -- the model sits above a 34 px band; the "Drag to turn" pill lives in that band, never over the head
        PreviewTraits.add(view, if d then {shiny = MyDinos.shinyOf(d), big = d.big, mutationId = if d.stage == "base" then MyDinos.mutationOf(d) else nil, genes = if d.stage == "base" then d.genes else nil} else nil) -- BD-1471: + wildTraits
        hero = InspectView.attach(view, {uiParent = stage, hintPosition = UDim2.new(0, 76, 1, -4), resetPosition = UDim2.new(1, -6, 0, 6)})
        local pad = lay.rows.x
        if not d then
            local line = L.text(panel, ctx.fallbackLine, UDim2.fromOffset(width, rowsH), UDim2.fromOffset(pad, rowsTop), Kit.Type.body)
            line.TextWrapped, line.TextYAlignment = true, Enum.TextYAlignment.Top
        else
            local host = Instance.new("ScrollingFrame") -- a very short window shows fewer rows and scrolls; the button stays at the foot
            host.Name, host.BackgroundTransparency, host.BorderSizePixel, host.Size, host.Position, host.ZIndex = "Facts", 1, 0, UDim2.fromOffset(width, rowsH), UDim2.fromOffset(pad, rowsTop), panel.ZIndex + 1
            host.ScrollBarThickness, host.ScrollingDirection, host.AutomaticCanvasSize, host.CanvasSize = 4, Enum.ScrollingDirection.Y, Enum.AutomaticSize.Y, UDim2.new()
            host.Parent = panel
            rowsHost = host
            local hit = Instance.new("TextButton")
            hit.Name, hit.Text, hit.BackgroundColor3, hit.BackgroundTransparency = "EggButton", "", L.tone("card"), 0 -- a cream chip with a dark outline: the dark "No egg" word reads on it
            hit.Size, hit.Position, hit.ZIndex, hit.Parent = UDim2.fromOffset(48, 48), UDim2.new(1, -54, 1, -54), stage.ZIndex + 6, stage
            local hitCorner = Instance.new("UICorner") hitCorner.CornerRadius = UDim.new(.5, 0) hitCorner.Parent = hit
            local hitLine = Instance.new("UIStroke") hitLine.Color, hitLine.Thickness, hitLine.Parent = C.outline, Kit.PanelStroke, hit
            eggHit = hit
            paintEggButton(hit, if type(st.details[d.instanceId]) == "table" then st.details[d.instanceId] else nil)
            hit.Activated:Connect(function()
                local response = st.details[d.instanceId]
                eggPopup(root, if type(response) == "table" then response else nil, response == "loading")
            end)
            loadDetails(d)
        end
        local equip = L.actionButton(panel, "EQUIP", UDim2.fromOffset(lay.equip.w, lay.equip.h), UDim2.fromOffset(lay.equip.x, lay.equip.y), C.accent, false, function()
            if d then
                if st.equippedId == d.instanceId then ctx.notify("Already equipped", C.gold) return end
                local request = MyDinos.equipRequest(d)
                if request then ctx.equip(request.speciesId, request.variantKey, request.sizeTag) end
            else
                ctx.equip(speciesId, nil)
            end
        end)
        equip.Name, equipButton = "Equip", equip
        if st.loaded then refreshEquipped() end
    end

    buildLeft = function()
        if TB then buildLeftT() return end
        if hero then hero.destroy() hero = nil end
        left:ClearAllChildren()
        local d = if st.selected then st.byId[st.selected] else nil
        local stageName = if d then d.stage else ctx.fallbackStage
        local backdrop = if stageName == "base" or stageName == nil then ctx.color else (StageColors[stageName] or ctx.color)
        local stage = W.box(left, UDim2.fromOffset(296, 196), UDim2.new(), backdrop, 24)
        stage.ClipsDescendants = true
        local view = Preview.add(stage, speciesId, if stageName == nil then "base" else stageName)
        view.Size, view.Position = UDim2.fromScale(1, 1), UDim2.new()
        PreviewTraits.add(view, if d then {shiny = MyDinos.shinyOf(d), big = d.big, mutationId = if d.stage == "base" then MyDinos.mutationOf(d) else nil, genes = if d.stage == "base" then d.genes else nil} else nil) -- BD-1471: + wildTraits
        hero = InspectView.attach(view, {hintPosition = UDim2.new(.5, 0, 0, 34), resetPosition = UDim2.new(1, -6, 0, 6)})
        titleLabel = W.label(left, speciesName, UDim2.fromOffset(296, 26), UDim2.fromOffset(0, 200), 22, C.text)
        if not d then
            W.label(left, ctx.fallbackLine, UDim2.fromOffset(296, 100), UDim2.fromOffset(0, 232), 20)
        else
            local list = W.scroll(left, UDim2.fromOffset(296, 108), UDim2.fromOffset(0, 228))
            W.list(list, 2)
            traitsList = list
            loadDetails(d)
        end
        if d then
            local hit = Instance.new("TextButton")
            hit.Name, hit.Text, hit.BackgroundColor3, hit.BackgroundTransparency = "EggButton", "", C.card, .25
            hit.Size, hit.Position, hit.ZIndex, hit.Parent = UDim2.fromOffset(48, 48), UDim2.new(1, -54, 1, -54), stage.ZIndex + 6, stage
            local hitCorner = Instance.new("UICorner") hitCorner.CornerRadius = UDim.new(.5, 0) hitCorner.Parent = hit
            eggHit = hit
            paintEggButton(hit, if type(st.details[d.instanceId]) == "table" then st.details[d.instanceId] else nil)
            hit.Activated:Connect(function()
                local response = st.details[d.instanceId]
                eggPopup(root, if type(response) == "table" then response else nil, response == "loading")
            end)
        end
        local equip = W.button(left, "EQUIP", UDim2.fromOffset(196, math.max(52, T)), UDim2.fromOffset(0, 402 - math.max(52, T)), C.accent, function()
            if d then
                if st.equippedId == d.instanceId then ctx.notify("Already equipped", C.gold) return end
                local request = MyDinos.equipRequest(d)
                if request then ctx.equip(request.speciesId, request.variantKey, request.sizeTag) end
            else
                ctx.equip(speciesId, nil)
            end
        end)
        equip.Name, equipButton = "Equip", equip
        backButton(UDim2.fromOffset(204, 402 - math.max(52, T)), UDim2.fromOffset(92, math.max(52, T)))
        if st.loaded then refreshEquipped() end
    end

    local openSheet: () -> ()

    local function buildCard(d: any, order: number, parent: GuiObject)
        local button = Instance.new("TextButton")
        button.Name, button.Text, button.AutoButtonColor, button.LayoutOrder = "Dino_" .. order, "", false, order
        local stroke: UIStroke
        if TB then
            button.BackgroundColor3 = L.tone("card", button.Parent) -- a cream card; the stage is the pill on it
            local round = Instance.new("UICorner") round.CornerRadius = UDim.new(0, Kit.CardCorner) round.Parent = button
            -- BD-1452 (QA: no gold ring on the picked card): a new UIStroke defaults to Contextual, which on a TextButton strokes its (empty)
            -- TEXT, not the card, so the ring never showed since the Toybox page (BD-1189). Border strokes the card edge.
            stroke = Instance.new("UIStroke") stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border stroke.Parent = button
        else
            button.BackgroundColor3 = StageColors[d.stage] or StageColors.base
            Theme.decorate(button, 8)
            stroke = button:FindFirstChildOfClass("UIStroke") :: UIStroke
        end
        paintStroke(stroke, d.instanceId == st.selected)
        button.Parent = parent
        button.Activated:Connect(function() selectCopy(d.instanceId) end)
        local g = d.genes or {}
        -- BD-507: ribbons first, because the thumbnail takes the height that is left above them (MyDinos.cardRows).
        local ribbons = MyDinos.ribbons(d, catalog)
        local mutationId: string? = nil
        local pills: {string} = {}
        for _, text in ribbons do
            local found: string? = nil
            for _, entry in MutationLook.Entries do
                if string.upper(entry.name) == text then found = entry.id end
            end
            if found then mutationId = found else table.insert(pills, text) end
        end
        local sizeText = MyDinos.sizeLabel(d, Config, HubScale) -- BD-1452: a caught copy shows its real start, "Big 47" (nil for every other dino)
        if sizeText then table.insert(pills, sizeText) end
        local function pillWidth(text: string): number
            return if text == "SHINY" then 54 elseif text == sizeText then math.min(MyDinos.Card.w - 8, 12 + 8 * #text) else 40
        end
        local widths: {number} = {}
        for i, text in pills do widths[i] = pillWidth(text) end
        local fit = MyDinos.pillsThatFit(widths, if TB then gridCellW else MyDinos.Card.w) -- BD-1471: never past the card edge
        while #pills > fit do table.remove(pills) end
        local rows = MyDinos.cardRows(#pills, mutationId ~= nil)
        local previewView: ViewportFrame? = nil
        local entryRef: any = nil
        local function mount()
            if previewView then return end
            local view = Preview.add(button, speciesId, if d.stage == "base" then "base" else d.stage)
            view.Position, view.Size = UDim2.fromOffset(MyDinos.Card.top, MyDinos.Card.top), UDim2.new(1, -2 * MyDinos.Card.top, 0, rows.thumbH)
            local cardMutation = MyDinos.mutationOf(d) -- BD-1471: + a caught copy's wildTraits mutation (nil without the flag)
            if d.stage == "base" and (d.genes or cardMutation) then PreviewTraits.add(view, {genes = d.genes, mutationId = cardMutation}) end
            previewView = view
            entryRef.mounted = true
        end
        local function unmount()
            if previewView then previewView:Destroy() previewView = nil end
            entryRef.mounted = false
        end
        pill(button, string.upper(Sel.stageTitle(d.stage)), StageColors[d.stage] or StageColors.base, UDim2.fromOffset(74, 17), UDim2.new(1, -80, 0, 7), if d.stage == "base" then C.text else C.outline)
        -- BD-507: SHINY / BIG pills in one row, the mutation badge in its own row, both UNDER the thumbnail (never over the dino).
        local pillX = 4
        for _, text in pills do
            local width = pillWidth(text)
            pill(button, text, if text == "SHINY" then C.gold else C.purple, UDim2.fromOffset(width, MyDinos.Card.pillH), UDim2.fromOffset(pillX, rows.pillY), if text == "SHINY" then C.outline else C.text)
            pillX += width + 4
        end
        if mutationId then MutationBadge.chip(button, mutationId, UDim2.fromOffset(4, rows.chipY)) end -- BD-352: a real badge (own colour, 14 px word, dot)
        local nameLabel = W.label(button, Sel.name(catalog, "patterns", g.patternId, "Plain"), UDim2.new(1, -8, 0, MyDinos.Card.labelH), UDim2.fromOffset(4, rows.labelY), 14)
        if TB then L.ink(nameLabel) end
        if not TB or g.primaryColorId ~= nil then -- Toybox: a copy with no colours draws no empty dark bar
            W.swatch(button, g, UDim2.new(1, -16, 0, MyDinos.Card.swatchH), UDim2.fromOffset(8, rows.swatchY))
        end
        local tag = pill(button, "EQUIPPED", C.accent, UDim2.new(1, -8, 0, MyDinos.Card.tagH), UDim2.fromOffset(4, rows.tagY), C.outline)
        tag.Visible = d.instanceId == st.equippedId
        cards[d.instanceId] = {stroke = stroke, tag = tag, button = button, index = order, mount = mount, unmount = unmount, mounted = false}
        entryRef = cards[d.instanceId]
    end

    local function updateWindow()
        local g = grid
        if not g then return end
        local total = 0
        for _ in cards do total += 1 end
        local first, last = MyDinos.window(g.CanvasPosition.Y, g.AbsoluteWindowSize.Y / math.max(.3, ctx.scale()), MyDinos.Card.h, gridPad, gridCols, total)
        for _, entry in cards do
            if entry.index >= first and entry.index <= last then entry.mount() else entry.unmount() end
        end
    end

    local function buildGrid()
        local target = grid
        if not target then return end
        for _, child in target:GetChildren() do if not child:IsA("UIGridLayout") then child:Destroy() end end
        table.clear(cards)
        local view = viewList()
        if #view == 0 and TB then
            local empty = L.text(rightHost, "No dinos match, clear filters", UDim2.fromOffset(rightContentW, 32), UDim2.fromOffset(12, 150), Kit.Type.heading, "value", Enum.TextXAlignment.Center)
            empty.Name = "EmptyState"
            L.actionButton(rightHost, "Clear filters", UDim2.fromOffset(220, smallH), UDim2.fromOffset((rightW - 220) // 2, 204), GREY, true, function()
                st.chosen, st.sortKey = {}, "rarest"
                empty:Destroy()
                buildRight()
            end).Name = "ClearFilters"
            return
        end
        if #view == 0 then
            local empty = W.label(right, "No dinos match, clear filters", UDim2.fromOffset(516, 44), UDim2.fromOffset(0, 150), 24, C.gold)
            empty.Name = "EmptyState"
            W.button(right, "Clear filters", UDim2.fromOffset(220, T), UDim2.fromOffset(148, 204), C.blue, function()
                st.chosen, st.sortKey = {}, "rarest"
                empty:Destroy()
                buildRight()
            end).Name = "ClearFilters"
            return
        end
        local count, more = MyDinos.page(view, st.visible)
        for i = 1, count do buildCard(view[i], i, target) end
        if TB and more == 0 then -- empty slots finish the last row and give at least two rows, so the grid never looks unfinished
            for k = 1, Kit.emptySlots(count, gridCols, 2) do L.emptySlot(target, gridCellW, Kit.Detail.cardH, count + k) end
        end
        updateWindow()
        if more > 0 then
            local b = W.button(target, "SHOW MORE (" .. more .. ")", UDim2.new(), UDim2.new(), C.blue, function()
                st.visible += MyDinos.PageSize
                buildGrid()
            end)
            b.LayoutOrder = count + 1
        end
    end

    local function buildRightT()
        right:ClearAllChildren()
        grid, filterButton = nil, nil
        local pad, gut = Kit.PanelPad, Kit.Gutter
        local width = rightW - 2 * pad
        local panel = L.panel(right, "Panel", UDim2.fromScale(1, 1), UDim2.new())
        rightHost = panel
        if not st.loaded then
            L.text(panel, "Loading your dinos...", UDim2.fromOffset(width, 32), UDim2.fromOffset(pad, 150), Kit.Type.heading, "label", Enum.TextXAlignment.Center)
            return
        end
        local active = MyDinos.activeChips(st.chosen, catalog)
        local count = #active + (if st.sortKey ~= "rarest" then 1 else 0)
        local usedDup = false
        if ctx.dupRow then -- the "3 of 6 for Gold!" bars sit at the foot of the panel (BD-1170); the page only reserves the row when they show something
            usedDup = ctx.dupRow(panel, st.list, bodyH - pad - smallH, smallH, width, pad) > 0
        end
        local lay = Kit.detailLayout(ctx.scale(), if #active > 0 then T + 4 else 0, usedDup, count > 0, bodyW, bodyH)
        gridCols, gridCellW = lay.columns, lay.cellW -- 4 to 6 equal columns, by the width of the panel
        L.text(panel, Kit.copiesHeading(speciesName, #st.list), UDim2.fromOffset(lay.heading.w, lay.heading.h), UDim2.fromOffset(lay.heading.x, lay.heading.y), Kit.Type.heading).Name = "Header"
        L.actionButton(panel, "BACK", UDim2.fromOffset(lay.back.w, lay.back.h), UDim2.fromOffset(lay.back.x, lay.back.y), GREY, true, function() ctx.onBack() end).Name = "Back"
        local fb = L.actionButton(panel, if count > 0 then "SORT (" .. count .. ")" else "SORT", UDim2.fromOffset(lay.sort.w, lay.sort.h), UDim2.fromOffset(lay.sort.x, lay.sort.y), GREY, true, function() openSheet() end)
        fb.Name, filterButton = "FilterButton", fb
        if #active > 0 then
            local row = Instance.new("ScrollingFrame")
            row.Name, row.Size, row.Position = "ActiveFilters", UDim2.fromOffset(lay.filters.w, lay.filters.h), UDim2.fromOffset(lay.filters.x, lay.filters.y)
            row.BackgroundTransparency, row.BorderSizePixel, row.ScrollBarThickness = 1, 0, 0
            row.ScrollingDirection, row.AutomaticCanvasSize, row.CanvasSize = Enum.ScrollingDirection.X, Enum.AutomaticSize.X, UDim2.new()
            row.Parent = panel
            W.list(row, 6, true)
            for _, chip in active do
                chipButton(row, chip.text .. "  X", T, true, if chip.group == "colorId" then W.colorOf(chip.value) else nil, function()
                    st.chosen[chip.group] = nil
                    st.visible = MyDinos.PageSize
                    st.selected = MyDinos.settleSelection(viewList(), st.selected)
                    buildRight()
                    buildLeft()
                end)
            end
        end
        local g = W.scroll(panel, UDim2.fromOffset(lay.grid.w, lay.grid.h), UDim2.fromOffset(lay.grid.x, lay.grid.y)) -- the scroll bar sits in the right padding
        g.Name = "DinoCards"
        local layout = Instance.new("UIGridLayout")
        layout.CellSize, layout.CellPadding, layout.SortOrder = UDim2.fromOffset(lay.cellW, lay.cellH), UDim2.fromOffset(gut, gut), Enum.SortOrder.LayoutOrder
        layout.Parent = g
        grid = g
        table.insert(connections, g:GetPropertyChangedSignal("CanvasPosition"):Connect(updateWindow))
        buildGrid()
        local settled = MyDinos.settleSelection(viewList(), st.selected)
        if settled ~= st.selected then st.selected = settled buildLeft() end
    end

    buildRight = function()
        -- BD-1479: with HUD v3 the Dinos panel is the ONE inventory: this column points there (searched to this species)
        if (Config :: any).HudV3InventoryEnabled == true and Panels.openInventory then
            right:ClearAllChildren()
            grid, filterButton = nil, nil
            W.label(right, MyDinos.header(speciesName, #st.list), UDim2.fromOffset(516, 44), UDim2.fromOffset(0, 120), 30, C.text, true).Name = "Header"
            W.button(right, "See them in Dinos", UDim2.fromOffset(300, math.max(T, 44)), UDim2.fromOffset(108, 180), C.blue, function()
                local open = Panels.openInventory
                if open then open(speciesName) end
            end).Name = "OpenDinos"
            return
        end
        if TB then buildRightT() return end
        right:ClearAllChildren()
        grid, filterButton = nil, nil
        if not st.loaded then
            W.label(right, "Loading your dinos...", UDim2.fromOffset(516, 44), UDim2.fromOffset(0, 150), 26, C.gold)
            return
        end
        W.label(right, MyDinos.header(speciesName, #st.list), UDim2.fromOffset(300, 44), UDim2.new(), 32, ctx.color:Lerp(C.text, .35), true).Name = "Header"
        local active = MyDinos.activeChips(st.chosen, catalog)
        local sortChanged = st.sortKey ~= "rarest"
        local count = #active + (if sortChanged then 1 else 0)
        local fb = W.button(right, if count > 0 then "Sort/filter (" .. count .. ")" else "Sort/filter", UDim2.fromOffset(204, T), UDim2.fromOffset(312, 0), C.purple, function() openSheet() end)
        fb.Name, filterButton = "FilterButton", fb
        local top = 50
        if #active > 0 then
            local row = Instance.new("ScrollingFrame")
            row.Name, row.Size, row.Position = "ActiveFilters", UDim2.fromOffset(516, T + 4), UDim2.fromOffset(0, 48)
            row.BackgroundTransparency, row.BorderSizePixel, row.ScrollBarThickness = 1, 0, 0
            row.ScrollingDirection, row.AutomaticCanvasSize, row.CanvasSize = Enum.ScrollingDirection.X, Enum.AutomaticSize.X, UDim2.new()
            row.Parent = right
            W.list(row, 6, true)
            for _, chip in active do
                chipButton(row, chip.text .. "  X", T, true, if chip.group == "colorId" then W.colorOf(chip.value) else nil, function()
                    st.chosen[chip.group] = nil
                    st.visible = MyDinos.PageSize
                    st.selected = MyDinos.settleSelection(viewList(), st.selected)
                    buildRight()
                    buildLeft()
                end)
            end
            top = 48 + T + 8
        end
        if ctx.dupRow then top += ctx.dupRow(right, st.list, top, T) end -- BD-1170: progress toward Gold / Emerald / Diamond (nil while Config.DupProgressEnabled is false)
        local g = W.scroll(right, UDim2.fromOffset(516, 402 - top), UDim2.fromOffset(0, top))
        g.Name = "DinoCards"
        local layout = Instance.new("UIGridLayout")
        layout.CellSize, layout.CellPadding, layout.SortOrder = UDim2.fromOffset(MyDinos.Card.w, MyDinos.Card.h), UDim2.fromOffset(8, 8), Enum.SortOrder.LayoutOrder
        layout.Parent = g
        grid = g
        table.insert(connections, g:GetPropertyChangedSignal("CanvasPosition"):Connect(updateWindow))
        buildGrid()
        local settled = MyDinos.settleSelection(viewList(), st.selected)
        if settled ~= st.selected then st.selected = settled buildLeft() end
    end

    -- Sort and filter sheet ---------------------------------------------------------------------------
    openSheet = function()
        if right:FindFirstChild("FilterSheet") then return end
        local sheet = Instance.new("Frame")
        sheet.Name, sheet.Size, sheet.BackgroundColor3, sheet.ZIndex = "FilterSheet", UDim2.fromOffset(if TB then rightW else 516, if TB then bodyH else 402), C.panel, 10
        Theme.decorate(sheet, 12)
        sheet.Active = true
        sheet.Parent = right
        W.label(sheet, "Sort and filter", UDim2.fromOffset(250, 40), UDim2.fromOffset(12, 4), 28, C.gold, true).ZIndex = 11
        local function close()
            sheet:Destroy()
            st.visible = MyDinos.PageSize
            st.selected = MyDinos.settleSelection(viewList(), st.selected)
            buildRight()
            buildLeft()
        end
        local done = W.button(sheet, "DONE", UDim2.fromOffset(110, T), UDim2.new(1, -118, 0, 4), C.accent, close)
        done.ZIndex = 11
        local clear = W.button(sheet, "CLEAR", UDim2.fromOffset(110, T), UDim2.new(1, -236, 0, 4), C.red, function()
            st.chosen, st.sortKey = {}, "rarest"
            sheet:Destroy()
            openSheet()
        end)
        clear.ZIndex = 11
        local list = W.scroll(sheet, UDim2.new(1, -16, 1, -(T + 14)), UDim2.fromOffset(8, T + 10))
        list.ZIndex = 11
        W.list(list, 6)
        local options = MyDinos.options(st.list, catalog)
        local order = 0
        local function addRow(title: string, items: {any}, groupId: string?)
            if #items == 0 then return end
            order += 1
            local row = Instance.new("Frame")
            row.Name, row.Size, row.BackgroundTransparency, row.LayoutOrder, row.ZIndex = "Row_" .. title, UDim2.new(1, -10, 0, T + 24), 1, order, 11
            row.Parent = list
            local caption = W.label(row, title, UDim2.new(1, 0, 0, 20), UDim2.new(), 16, C.blue, true)
            caption.ZIndex = 11
            local chips = Instance.new("ScrollingFrame")
            chips.Name, chips.Size, chips.Position, chips.BackgroundTransparency = "Chips", UDim2.new(1, 0, 0, T + 4), UDim2.fromOffset(0, 22), 1
            chips.BorderSizePixel, chips.ScrollBarThickness, chips.ZIndex = 0, 0, 11
            chips.ScrollingDirection, chips.AutomaticCanvasSize, chips.CanvasSize = Enum.ScrollingDirection.X, Enum.AutomaticSize.X, UDim2.new()
            chips.Parent = row
            W.list(chips, 6, true)
            for _, item in items do
                local on, text, swatch
                if groupId then
                    on = st.chosen[groupId] == item
                    text = MyDinos.valueName(groupId, item, catalog)
                    swatch = if groupId == "colorId" then W.colorOf(item) else nil
                else
                    on = st.sortKey == item
                    text = MyDinos.SortLabels[item]
                end
                chipButton(chips, text, T, on, swatch, function()
                    if groupId then st.chosen[groupId] = if st.chosen[groupId] == item then nil else item else st.sortKey = item end
                    local scroll = list.CanvasPosition
                    sheet:Destroy()
                    openSheet()
                    local again = right:FindFirstChild("FilterSheet")
                    if again then
                        local l = again:FindFirstChildOfClass("ScrollingFrame")
                        if l then l.CanvasPosition = scroll end
                    end
                end).ZIndex = 12
            end
        end
        addRow("Sort by", MyDinos.SortKeys, nil)
        for _, group in MyDinos.FilterGroups do addRow(MyDinos.GroupLabels[group], options[group] or {}, group) end
    end

    -- Load every copy of this species, then build the grid; fall back to the species-only page on failure.
    local answered = false
    loadAll(ctx.revision(), function(ok: boolean)
        answered = true
        if not root.Parent then return end
        if not ok and TB then
            right:ClearAllChildren()
            local panel = L.panel(right, "Panel", UDim2.fromScale(1, 1), UDim2.new())
            L.text(panel, "Could not load your dinos", UDim2.fromOffset(rightContentW, 32), UDim2.fromOffset(12, 140), Kit.Type.heading, "value", Enum.TextXAlignment.Center)
            L.actionButton(panel, "TRY AGAIN", UDim2.fromOffset(220, smallH), UDim2.fromOffset((rightW - 220) // 2, 196), GREY, true, function()
                cache.revision = -1
                root:Destroy()
                Panels.species(ctx)
            end)
            return
        end
        if not ok then
            right:ClearAllChildren()
            W.label(right, "Could not load your dinos", UDim2.fromOffset(516, 44), UDim2.fromOffset(0, 140), 26, C.red)
            W.button(right, "TRY AGAIN", UDim2.fromOffset(220, T), UDim2.fromOffset(148, 196), C.blue, function()
                cache.revision = -1
                root:Destroy()
                Panels.species(ctx)
            end)
            return
        end
        st.list = MyDinos.forSpecies(cache.dinos, speciesId)
        st.byId = {}
        for _, d in st.list do st.byId[d.instanceId] = d end
        st.loaded = true
        st.selected = MyDinos.defaultSelection(st.list, catalog)
        -- Hero first: it takes the scarce EditableImages (pattern textures) before the card previews do.
        if st.selected then buildLeft() end
        buildRight()
        refreshEquipped()
    end)
    if not answered then
        buildLeft()
        buildRight()
    end
    return root
end

return Panels
