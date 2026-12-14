--!strict
-- BD-1479 the Dinos panel (Config.HudV3InventoryEnabled; OWNER 2026-12-11: "we also need an inventory, find out also where to open settings or
-- inventory in steal an egg and copy that"). The two top games' pets / dinosaurs panel, their layout and behaviour with our art: the PAW
-- square (or Q on a keyboard) opens it; a dark panel with a lime header (paw icon, "Dinos", "Dinos: N", search, the red X), the Sort column
-- (Rarity / Size / Newest, then the Size filter), a grid of cards (portrait, rarity frame, "x3", Shiny / size / mutation chips, "+N / min"
-- pen income, docs/266) and Eggs | Dinos side tabs. A tap (or hover) on a card shows the tooltip card: the rarity word big in its colour,
-- the species, "Earns in pen", "+N / min", Ride (the existing EquipSpecies path, the caught size word included) and Pen (only with the
-- pens on). It is the ONE inventory: the Index species page points here (DinoIndexPanels).
-- Required only by client/HudV3 (flag on). Everything is built through Shared/UiKit (docs/268 step 0: no colour, outline, corner or font of
-- its own; tools/verify_ui_kit.py), rules in Shared/HudV3Rules (tools/verify_hud_v3.py). Its own ScreenGui above BeDinoUI with a cover under
-- the panel (a tap outside closes, like GiftsPanel BD-1458), the HUD veiled while open (MenuManager.acquire), X / Escape / another screen
-- opening close it. Client presentation only: the list is the FusionAction "list" read the Index already uses; Ride sends the same equip
-- request as the Index EQUIP button; nothing new is stored or sent.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Http = game:GetService("HttpService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Rules = require(Shared:WaitForChild("HudV3Rules"))
local K = require(Shared:WaitForChild("UiKit"))
local MyDinos = require(Shared:WaitForChild("MyDinos"))
local Preview = require(Shared:WaitForChild("DinosaurPreview"))
local RarityWord = require(Shared:WaitForChild("RarityWord"))
local Wild = require(Shared:WaitForChild("WildCatchRules"))
local Icons = require(Shared:WaitForChild("UIIconAssets"))
local PrivateState = require(script.Parent:WaitForChild("PrivateState"))
local MenuManager = require(script.Parent:WaitForChild("MenuManager"))
local Panels = require(script.Parent:WaitForChild("DinoIndexPanels"))
local Toasts = require(script.Parent:WaitForChild("Toasts"))
local MutationBadge = require(script.Parent:WaitForChild("MutationBadge"))

local M = {}
local player = Players.LocalPlayer
local pensOn = (Config :: any).CrystalPensEnabled == true
-- BD-1532 (CardsV2Enabled): the shop test v2 dino card (client/DinoCard: rarity / mutation gradient, CAPS modifier words, round picture with
-- its black outline), the "Hotbar" button on the tooltip (tap-to-assign, this session only). Off = today's cards, DinoCard never loaded.
local cardsV2 = (Config :: any).CardsV2Enabled == true
local Card: any = if cardsV2 then require(script.Parent:WaitForChild("DinoCard")) else nil
-- live 3D portraits are not free (a v2 card draws the dino 5 times for its outline, so fewer): search and the Size filter reach the rest
M.MaxCards = if cardsV2 then 30 else 60

-- ================================================================ the data (shared with the hub hotbar)
local entries: {any} = {}
local listeners: {(entries: {any}) -> ()} = {}
local lastSig: string? = nil
local function deps(): any
    return {request = MyDinos.equipRequest, shiny = MyDinos.shinyOf, mutation = MyDinos.mutationOf,
        rarities = (Config :: any).SpeciesRarities, names = (Config :: any).SpeciesDisplayNames}
end
function M.refresh()
    Panels.loadAll(PrivateState.num("ProfileRevision"), function(ok: boolean)
        if not ok then return end
        local fresh = Rules.entries(Panels.cachedDinos(), deps())
        local sig = {}
        for _, e in fresh do table.insert(sig, e.key .. "#" .. e.count .. "#" .. tostring(e.favorited)) end
        local key = table.concat(sig, ",")
        if key == lastSig then return end -- the same list (a reload with no change must not redraw: an open tooltip stays)
        lastSig, entries = key, fresh
        for _, fn in listeners do task.spawn(fn, entries) end
    end)
end
function M.entries(): {any} return entries end
function M.onEntries(fn: (entries: {any}) -> ()) table.insert(listeners, fn) end

-- BD-1532: the cards you tapped into the hotbar (keys, oldest first; session only, nothing stored or sent). HudV3 reads them for its picks.
local pins: {string} = {}
function M.pins(): {string} return pins end
function M.togglePin(key: string)
    pins = Rules.togglePin(pins, key, #Rules.Keys)
    for _, fn in listeners do task.spawn(fn, entries) end
end

local function equippedAttrs(): any
    local ok, genes = pcall(function() return Http:JSONDecode(PrivateState.str("EquippedGenesJson", "null")) end)
    return {speciesId = PrivateState.str("EquippedSpeciesId", "compy"), genes = if ok and typeof(genes) == "table" then genes else nil,
        shiny = player:GetAttribute("EquippedShiny") == true, big = player:GetAttribute("EquippedBig") == true,
        mutationId = PrivateState.str("EquippedEventMutation"), sizeTag = player:GetAttribute("EquippedSizeTag")}
end
-- The card of the dino you ride now (the Index's own rule picks the copy, then its card).
function M.equippedKey(): string?
    local attrs = equippedAttrs()
    return Rules.keyOfCopy(entries, MyDinos.equippedId(Panels.cachedDinos(), attrs)) or Rules.equippedKey(entries, attrs)
end

-- BD-1528: the instance id of the copy you ride now (client/SellWindow marks it "Riding"; the server checks again)
function M.equippedInstanceId(): string?
    return MyDinos.equippedId(Panels.cachedDinos(), equippedAttrs())
end

-- Ride = the Index EQUIP request of that card's copy (species, exact variant key, the caught size word).
local equip: RemoteEvent? = nil
function M.ride(e: any)
    if typeof(e) ~= "table" or typeof(e.request) ~= "table" then return end
    if MenuManager.blocks("collection") then return end
    if equip == nil then
        local remotes = ReplicatedStorage:FindFirstChild("BeDinoRemotes")
        local found = remotes and remotes:FindFirstChild("EquipSpecies")
        equip = if found and found:IsA("RemoteEvent") then found else nil
    end
    if equip == nil then return end
    local q = e.request
    Toasts.notify("Equipping...", nil, {kind = "info"})
    ;(equip :: RemoteEvent):FireServer(q.speciesId, Http:GenerateGUID(false), q.variantKey, q.sizeTag)
end

-- ================================================================ the panel
local beDino: ScreenGui? = nil
local gui: ScreenGui? = nil
local st = {open = false, sort = "rarity", size = Rules.SizeAll, search = "", tip = nil :: string?}
local release: (() -> ())? = nil
local parts: any = {}

local function touchMode(): boolean
    if RunService:IsStudio() and beDino and beDino:GetAttribute("PhoneHudTouchTest") == true then return true end
    local ok, preferred = pcall(function() return (UserInputService :: any).PreferredInput end)
    if ok and preferred ~= nil then return preferred == (Enum :: any).PreferredInput.Touch end
    return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end
local function place(o: GuiObject, r: any)
    o.Position, o.Size = UDim2.fromOffset(math.floor(r.x + 0.5), math.floor(r.y + 0.5)), UDim2.fromOffset(math.floor(r.w + 0.5), math.floor(r.h + 0.5))
end
local function lineH(size: number): number return math.ceil(size * 1.15) end

local fillGrid: () -> ()
local draw: () -> ()
local function hideTip()
    st.tip = nil
    local tip = parts.tip :: Frame?
    if tip then tip:Destroy() parts.tip = nil end
end

local function showTip(e: any, card: GuiObject)
    local p, panel = parts.layout, parts.panel :: Frame?
    if not (p and panel) then return end
    if st.tip == e.key then return end -- a hover already opened it (a tap after the hover must not close it)
    hideTip()
    st.tip = e.key
    local info = Rules.tooltip(e, RarityWord.Names, pensOn)
    local tip = K.Panel(panel, "Tooltip")
    tip.ZIndex = 40
    parts.tip = tip
    local pad = 10
    local w = p.tip.w
    local y = pad
    local function line(name: string, text: string, size: number, kind: string?): TextLabel
        local t = K.Text(tip, name, text, size, kind, tip.ZIndex + 2)
        t.Position, t.Size = UDim2.fromOffset(pad, y), UDim2.fromOffset(w - 2 * pad, lineH(size))
        y += lineH(size)
        return t
    end
    K.rarity(line("Rarity", info.rarity, p.text.rarity, "title"), info.rank)
    line("Species", info.name, p.text.name, "body")
    if info.earn then line("Earn", info.earn, p.text.small, "hint") end
    if info.income then line("Income", info.income, p.text.income, "income") end
    y += 6
    local bh = if p.touch then 44 else 36
    local bw = if info.pen then math.floor((w - 2 * pad - 8) / 2) else w - 2 * pad
    local ride = K.Button(tip, "Ride", "primary", info.ride, p.text.button)
    ride.ZIndex = tip.ZIndex + 1
    ride.Position, ride.Size = UDim2.fromOffset(pad, y), UDim2.fromOffset(bw, bh)
    ride.Activated:Connect(function()
        M.ride(e)
        M.close()
    end)
    if info.pen then
        local pen = K.Button(tip, "Pen", "purple", info.pen, p.text.button)
        pen.ZIndex = tip.ZIndex + 1
        pen.Position, pen.Size = UDim2.fromOffset(pad + bw + 8, y), UDim2.fromOffset(bw, bh)
        -- PenService fills the pens with your best dinos by itself (no put-in-pen request exists): Pen says so
        pen.Activated:Connect(function() Toasts.notify(Rules.PenToast, nil, {kind = "info"}) end)
    end
    y += bh
    if cardsV2 then -- BD-1532: tap-to-assign for the hotbar (drag and drop is not built: HudV3Rules keeps the picks as a list of keys)
        y += 6
        local pinned = table.find(pins, e.key) ~= nil
        local pin = K.Button(tip, "Pin", "dark", if pinned then Rules.UnpinWord else Rules.PinWord, p.text.button)
        pin.ZIndex = tip.ZIndex + 1
        pin.Position, pin.Size = UDim2.fromOffset(pad, y), UDim2.fromOffset(w - 2 * pad, bh)
        pin.Activated:Connect(function() M.togglePin(e.key) end)
        y += bh
    end
    y += pad
    local o, po = card.AbsolutePosition, panel.AbsolutePosition
    local r = Rules.tooltipAt({x = o.X - po.X, y = o.Y - po.Y, w = card.AbsoluteSize.X, h = card.AbsoluteSize.Y}, w, y, panel.AbsoluteSize.X, panel.AbsoluteSize.Y)
    place(tip, r)
end

local function buildCard(grid: ScrollingFrame, e: any, r: any, equippedKey: string?)
    local p = parts.layout
    if cardsV2 then -- BD-1532: the v2 card (words instead of chips; the white border = the dino you ride)
        local v2 = Card.build(grid, e, {name = "Card_" .. e.speciesId, interactive = true, selected = e.key == equippedKey, nameSize = p.text.small,
            count = Rules.countBadge(e.count), income = if pensOn then Rules.incomeText(e.income) else nil}) :: any
        place(v2, r)
        v2.Activated:Connect(function() showTip(e, v2) end)
        if not p.touch then v2.MouseEnter:Connect(function() if st.tip ~= e.key then showTip(e, v2) end end) end
        return
    end
    local card = K.Card(grid, "Card_" .. e.speciesId, e.rank)
    place(card, r)
    local pic = Instance.new("Frame")
    pic.Name, pic.BackgroundTransparency, pic.ClipsDescendants, pic.ZIndex = "Portrait", 1, true, card.ZIndex + 1
    pic.Position, pic.Size = UDim2.fromOffset(4, 4), UDim2.new(1, -8, 0.62, -4)
    pic.Parent = card
    local view = Preview.add(pic, e.speciesId, e.stage)
    view.Position, view.Size, view.ZIndex = UDim2.new(), UDim2.fromScale(1, 1), pic.ZIndex + 1
    local small = p.text.small
    local name = K.Text(card, "Name", Rules.shortName(e.name, 11), small, "body", card.ZIndex + 3)
    name.Position, name.Size = UDim2.new(0, 2, 0.62, 0), UDim2.new(1, -4, 0, lineH(small))
    if pensOn then
        local pill = K.Pill(card, "Income", Rules.incomeText(e.income), small)
        pill.Position, pill.Size = UDim2.new(0, 4, 1, -(lineH(small) + 6)), UDim2.new(1, -8, 0, lineH(small) + 2)
    end
    local badge = Rules.countBadge(e.count)
    if badge then
        local t = K.Text(card, "Count", badge, small, "title", card.ZIndex + 4)
        t.AnchorPoint, t.Position, t.Size, t.TextXAlignment = Vector2.new(1, 0), UDim2.new(1, -6, 0, 4), UDim2.fromOffset(44, lineH(small)), Enum.TextXAlignment.Right
    end
    -- the look chips (the Index's Shiny / size / mutation chips): top left, one under the other
    local cy = 4
    local function chip(text: string, kind: string)
        local t = K.Text(card, "Chip", text, small, kind, card.ZIndex + 4)
        t.Position, t.Size, t.TextXAlignment = UDim2.fromOffset(6, cy), UDim2.new(1, -54, 0, lineH(small)), Enum.TextXAlignment.Left
        cy += lineH(small)
    end
    if e.shiny then chip("Shiny", "shiny") end
    if e.word ~= "normal" then chip(Wild.WordNames[e.word] or "", "body") end
    if e.mutationId then MutationBadge.chip(card, e.mutationId, UDim2.fromOffset(6, cy)) end
    if e.key == equippedKey then K.ring(card, "equipped") end
    card.Activated:Connect(function() showTip(e, card) end)
    if not p.touch then card.MouseEnter:Connect(function() if st.tip ~= e.key then showTip(e, card) end end) end
end

fillGrid = function()
    local grid, p = parts.grid :: ScrollingFrame?, parts.layout
    if not (grid and p) then return end
    hideTip()
    for _, child in grid:GetChildren() do child:Destroy() end
    local count = parts.count :: TextLabel?
    if count then count.Text = Rules.countText(entries) end
    local sizeButton = parts.sizeButton :: TextButton?
    local sizeWord = sizeButton and sizeButton:FindFirstChild("Word") :: TextLabel?
    if sizeWord then sizeWord.Text = Rules.sizeLabel(st.size) end
    local list = Rules.filter(Rules.sort(entries, st.sort), st.search, st.size)
    if #list == 0 then
        local t = K.Text(grid, "Empty", if #entries == 0 then "Catch dinos to fill this!" else "No dinos match", p.text.body, "body")
        t.Size = UDim2.new(1, -10, 0, lineH(p.text.body) * 2)
        grid.CanvasSize = UDim2.new()
        return
    end
    local key = M.equippedKey()
    local cw, ch, gap, cols = p.card.w, p.card.h, p.cardGap, p.cols
    local shown = math.min(#list, M.MaxCards)
    for i = 1, shown do
        local col, row = (i - 1) % cols, (i - 1) // cols
        buildCard(grid, list[i], {x = col * (cw + gap), y = row * (ch + gap), w = cw, h = ch}, key)
    end
    local rows = (shown + cols - 1) // cols
    local bottom = rows * (ch + gap)
    if shown < #list then
        local more = K.Text(grid, "More", "+" .. tostring(#list - shown) .. " more: search to find them", p.text.small, "hint")
        more.Position, more.Size = UDim2.fromOffset(0, bottom), UDim2.new(1, -10, 0, lineH(p.text.small))
        bottom += lineH(p.text.small) + gap
    end
    grid.CanvasSize = UDim2.fromOffset(0, bottom)
    if cardsV2 then Card.equalize({grid}) end -- one size for every modifier word in the grid
end

-- BD-1486 (LEAD 2026-12-11, Ride a Dino 01): the room HudV3 leaves for the panel (HudV3Rules.panelRoom: right of the left column, left of
-- EGG / PAW, above the hotbar and the timers). The HUD outside the panel stays in sight and usable (MenuManager keeps what it does not cover).
local room: any = nil
function M.setRoom(r: any)
    room = r
    -- deferred: HudV3 calls this in the middle of PhoneHud's layout, which shows its pieces again after it; the veil goes on after that
    if st.open then task.defer(function() if st.open then draw() end end) end
end
local function veil()
    local p = parts.layout
    if not (beDino and p) then return end
    local old = release
    release = MenuManager.acquire(beDino, "dinos", {p.panel, p.tabs[1], p.tabs[2]})
    if old then old() end
end

draw = function()
    local g = gui
    if g == nil then return end
    for _, child in g:GetChildren() do child:Destroy() end
    parts = {}
    local size = g.AbsoluteSize
    if size.X <= 0 or size.Y <= 0 then return end
    local p = Rules.panel(size.X, size.Y, touchMode(), room)
    parts.layout = p
    -- the backdrop: with a HUD room it covers only that room, clear (a tap there closes; the HUD around it keeps its taps), else the dim
    -- full-screen cover as before
    local cover = K.Cover(g, "DinosCover", room ~= nil)
    if room then place(cover, room) end
    cover.Activated:Connect(function() M.close() end)
    local panel = K.Panel(g, "DinosPanel")
    panel.ZIndex = 2
    place(panel, p.panel)
    parts.panel = panel
    local header = K.Header(panel, p.header.h)
    local icon = K.Icon(header, "Icon", Icons.dinos, header.ZIndex + 2) -- the paw icon is not drawn yet (art task): the uploaded DINOS icon stands in
    if icon then place(icon, p.icon) end
    local title = K.Text(header, "Title", Rules.Title, p.text.title, "title", header.ZIndex + 2)
    place(title, p.title)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Visible = p.title.w > 0 -- BD-1486: a narrow phone panel shows "Dinos: 12" alone
    local count = K.Text(header, "Count", Rules.countText(entries), p.text.count, "body", header.ZIndex + 2)
    place(count, p.count)
    count.TextXAlignment = Enum.TextXAlignment.Left
    parts.count = count
    -- BD-1528 (SellDinosEnabled): the red "Sell" button takes its room from the search box (header), or sits under the Size button when the
    -- header is too narrow (a phone); with the flag off nothing changes
    local searchRect, sellRect, sellParent = p.search, nil :: any, header :: GuiObject
    if (Config :: any).SellDinosEnabled == true then
        local sellW = math.max(60, math.ceil(p.text.button * 3.2))
        local roomLeft = p.search.w - sellW - 6
        if roomLeft >= 56 then
            searchRect = {x = p.search.x, y = p.search.y, w = roomLeft, h = p.search.h}
            sellRect = {x = p.search.x + roomLeft + 6, y = p.search.y, w = sellW, h = p.search.h}
        else
            local under = {x = p.sizeButton.x, y = p.sizeButton.y + p.sizeButton.h + 6, w = p.sizeButton.w, h = p.sizeButton.h}
            if under.y + under.h <= p.panel.h - 6 then sellRect, sellParent = under, panel end
        end
    end
    local search = K.Field(header, "Search", Rules.SearchHint, p.text.body)
    search.ZIndex = header.ZIndex + 2
    place(search, searchRect)
    if sellRect then
        local sellButton = K.Button(sellParent, "SellButton", "close", "Sell", p.text.button)
        sellButton.ZIndex = sellParent.ZIndex + 3
        place(sellButton, sellRect)
        sellButton.Activated:Connect(function()
            local window = script.Parent:FindFirstChild("SellWindow")
            if not window then return end
            M.close()
            require(window).open()
        end)
    end
    search.Text = st.search
    search:GetPropertyChangedSignal("Text"):Connect(function()
        if st.search == search.Text then return end
        st.search = search.Text
        fillGrid()
    end)
    local close = K.CloseButton(header, p.text.title)
    close.ZIndex = header.ZIndex + 2
    place(close, p.close)
    close.Activated:Connect(function() M.close() end)
    -- the Sort column
    local sortLabel = K.Text(panel, "SortLabel", "Sort", p.text.body, "body")
    place(sortLabel, p.sortLabel)
    local sortButtons: {TextButton} = {}
    local function paintSort()
        for i, b in sortButtons do
            local keyAt = if p.sortCycle then st.sort else Rules.SortKeys[i]
            K.select(b, p.sortCycle or keyAt == st.sort, "dark")
            local w = b:FindFirstChild("Word") :: TextLabel?
            if w then w.Text = Rules.SortLabels[keyAt] end
        end
    end
    for i, r in p.sort do
        local keyAt = Rules.SortKeys[i]
        local b = K.Button(panel, "Sort" .. i, "dark", Rules.SortLabels[keyAt], p.text.button)
        place(b, r)
        b.Activated:Connect(function()
            if p.sortCycle then
                local at = table.find(Rules.SortKeys, st.sort) or 1
                st.sort = Rules.SortKeys[at % #Rules.SortKeys + 1]
            else
                st.sort = keyAt
            end
            paintSort()
            fillGrid()
        end)
        table.insert(sortButtons, b)
    end
    paintSort()
    local sizeButton = K.Button(panel, "SizeButton", "dark", Rules.sizeLabel(st.size), p.text.button)
    place(sizeButton, p.sizeButton)
    sizeButton.Activated:Connect(function()
        st.size = Rules.nextSize(Rules.sizeOptions(entries), st.size)
        fillGrid()
    end)
    parts.sizeButton = sizeButton
    -- the grid
    local grid = Instance.new("ScrollingFrame")
    grid.Name, grid.BackgroundTransparency, grid.BorderSizePixel, grid.ScrollBarThickness, grid.ZIndex = "Grid", 1, 0, 8, panel.ZIndex + 1
    grid.ScrollingDirection, grid.CanvasSize = Enum.ScrollingDirection.Y, UDim2.new()
    place(grid, p.grid)
    grid.Parent = panel
    grid:GetPropertyChangedSignal("CanvasPosition"):Connect(hideTip)
    parts.grid = grid
    -- the side tabs (outside the panel's right edge): Eggs opens the eggs screen, Dinos is this panel
    local eggs = K.Tab(g, "EggsTab", Rules.EggsTab, false, p.text.button)
    place(eggs, p.tabs[1])
    eggs.Activated:Connect(function()
        M.close()
        if require(script.Parent:WaitForChild("HubTravelClient")).press("eggs", true) then return end
        require(script.Parent:WaitForChild("ShopScreens")).openScreen("eggs")
    end)
    local dinos = K.Tab(g, "DinosTab", Rules.DinosTab, true, p.text.button)
    place(dinos, p.tabs[2])
    -- BD-1527 (KitMenusV2Enabled): a third side tab, "Effects", under Dinos; EffectsWindow (client/EffectsWindow, the My Effects window of
    -- owned auras and trails) opens through its open(); the tab stays out when the panel has no room for it
    if (Config :: any).KitMenusV2Enabled == true then
        local last = p.tabs[2]
        local r3 = {x = last.x, y = last.y + last.h + 6, w = last.w, h = last.h}
        if r3.y + r3.h <= p.panel.y + p.panel.h then
            local effects = K.Tab(g, "EffectsTab", "Effects", false, p.text.button)
            place(effects, r3)
            effects.Activated:Connect(function()
                M.close()
                local m = script.Parent:FindFirstChild("EffectsWindow") if m then require(m).open() end
            end)
        end
    end
    -- Steal an Egg's side tabs: the word on top, the picture under it
    for _, item in {{eggs, Icons.egg_green, p.tabs[1]}, {dinos, Icons.dinos, p.tabs[2]}} do
        local tab, r = item[1] :: TextButton, item[3]
        local word = tab:FindFirstChild("Word") :: TextLabel?
        local wordH = lineH(p.text.button) + 4
        if word then word.Size = UDim2.new(1, 0, 0, wordH) end
        local pic = K.Icon(tab, "Icon", item[2], tab.ZIndex + 2)
        local side = math.max(0, math.min(r.w - 12, r.h - wordH - 8))
        if pic then pic.Position, pic.Size = UDim2.fromOffset(math.floor((r.w - side) / 2), wordH), UDim2.fromOffset(side, side) end
    end
    fillGrid()
    if st.open then veil() end -- the HUD it covers hides (again, at the new size)
end

local function ensureGui(): ScreenGui?
    if gui then return gui end
    local playerGui = player:FindFirstChildOfClass("PlayerGui")
    local found = playerGui and playerGui:FindFirstChild("BeDinoUI")
    if not (found and found:IsA("ScreenGui")) then return nil end
    beDino = found
    local made = Instance.new("ScreenGui")
    made.Name, made.ResetOnSpawn, made.DisplayOrder, made.Enabled, made.IgnoreGuiInset = "DinosInventoryGui", false, 41, false, found.IgnoreGuiInset
    -- DisplayOrder 41: above the playtest "Tell us!" chip (PlaytestFeedback, 40), which sat on the header on a phone (Studio gate)
    made.Parent = playerGui
    gui = made
    made:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() if st.open then draw() end end)
    -- another screen opening (the shared window's Screen attribute) closes this panel
    found:GetAttributeChangedSignal("Screen"):Connect(function()
        if st.open and MenuManager.screen() ~= "" then M.close() end
    end)
    return made
end

function M.isOpen(): boolean return st.open end
-- search: the Index species page opens the panel already searched to that species.
function M.open(search: string?)
    if st.open or MenuManager.blocks("collection") then return end
    local g = ensureGui()
    if g == nil then return end
    if MenuManager.screen() ~= "" then require(script.Parent:WaitForChild("ShopScreens")).closeScreen() end
    st.open, st.search, st.tip = true, if typeof(search) == "string" then search else "", nil
    g.Enabled = true
    draw() -- holds the HUD veil (MenuManager.acquire with the panel's boxes)
    if release == nil and beDino then release = MenuManager.acquire(beDino) end -- no layout yet (a zero-size canvas): the whole HUD hides
    M.refresh()
end
function M.close()
    if not st.open then return end
    st.open = false
    hideTip()
    if gui then gui.Enabled = false end
    local r = release
    release = nil
    if r then r() end
end
function M.toggle()
    if st.open then M.close() else M.open() end
end

M.onEntries(function() if st.open then fillGrid() end end)
PrivateState.onChanged("ProfileRevision", function() M.refresh() end)
for _, attr in {"EquippedShiny", "EquippedBig", "EquippedSizeTag"} do
    player:GetAttributeChangedSignal(attr):Connect(function() if st.open then fillGrid() end end)
end
PrivateState.onChanged("EquippedSpeciesId", function() if st.open then fillGrid() end end)
UserInputService.InputBegan:Connect(function(input, processed)
    if not st.open then return end
    if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB then M.close() end
end)
-- the Index species page's "See them in Dinos" (DinoIndexPanels, flag on)
Panels.openInventory = M.open

return M
