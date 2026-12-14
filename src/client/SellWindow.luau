--!strict
-- BD-1528 (OWNER 2026-12-14 "add the 5 new menus", menu 5 Sell Dinos; Config.SellDinosEnabled, off by default): the Sell Dinos window. Look:
-- build/rad-mockups/studio-menu-5-sell.jpg (red header, a grid of your dino cards with the price in yellow, tap = green "SELL" over the card,
-- a bar "N picked" / Clear / Sell). Opened by the red "Sell" button in the Dinos panel (client/DinosInventory), never anywhere else.
-- Client presentation only: the list is the FusionAction "list" the Dinos panel already reads (Panels.cachedDinos); the sale is ONE request,
-- SellDinos(ids), and the server decides everything again (Shared/SellRules + server/ProfileSell): the price shown here is a hint (the pen
-- income when the list carries it, else SellRules.price), the server's total is what is paid and what the toast says.
-- Built through Shared/UiKit like the Dinos panel (no colour, outline, corner or font of its own; tools/verify_ui_kit.py), panel layout from
-- Shared/HudV3Rules. Own ScreenGui above BeDinoUI, the HUD veiled while open (MenuManager.acquire), X / Escape / another screen close it.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Rules = require(Shared:WaitForChild("HudV3Rules"))
local Sell = require(Shared:WaitForChild("SellRules"))
local K = require(Shared:WaitForChild("UiKit"))
local Preview = require(Shared:WaitForChild("DinosaurPreview"))
local Icons = require(Shared:WaitForChild("UIIconAssets"))
local PrivateState = require(script.Parent:WaitForChild("PrivateState"))
local MenuManager = require(script.Parent:WaitForChild("MenuManager"))
local Panels = require(script.Parent:WaitForChild("DinoIndexPanels"))
local Toasts = require(script.Parent:WaitForChild("Toasts"))

local M = {}
local player = Players.LocalPlayer
M.MaxCards = 60 -- live 3D portraits are not free (like the Dinos panel)
M.SureSeconds = 4 -- the "Sure?" step ends by itself

local beDino: ScreenGui? = nil
local gui: ScreenGui? = nil
local release: (() -> ())? = nil
local parts: any = {}
local st = {open = false, chosen = {} :: {[string]: boolean}, sure = false, busy = false, sureAt = 0}
local draw: () -> ()
local update: () -> ()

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

-- ================================================================ the data
-- One row per owned dino: its card facts, the price hint and why it cannot be picked (SellRules.blocked).
local function rows(): {any}
    local equippedId: any = nil
    local ok, inv = pcall(function() return require(script.Parent:WaitForChild("DinosInventory")) end)
    if ok and typeof(inv) == "table" and typeof(inv.equippedInstanceId) == "function" then equippedId = inv.equippedInstanceId() end
    local out = {}
    local ranks = (Config :: any).SpeciesRarities
    for _, d in Panels.cachedDinos() do
        if typeof(d) == "table" and typeof(d.speciesId) == "string" and typeof(d.instanceId) == "string" then
            local rank = if typeof(ranks[d.speciesId]) == "number" then ranks[d.speciesId] else 1
            local price = if typeof(d.penIncome) == "number" then d.penIncome * Sell.PriceFactor
                else Sell.price({rarity = rank, sizeTag = d.sizeTag, big = d.big, shiny = d.shiny == true, mutationId = d.mutationId, stage = d.stage})
            table.insert(out, {id = d.instanceId, d = d, rank = rank, price = price, blocked = Sell.blocked(d, equippedId),
                name = ((Config :: any).SpeciesDisplayNames[d.speciesId] or d.speciesId)})
        end
    end
    table.sort(out, function(a, b) -- sellable first, cheapest first (the dinos a child lets go), then by id
        if (a.blocked == nil) ~= (b.blocked == nil) then return a.blocked == nil end
        if a.price ~= b.price then return a.price < b.price end
        return a.id < b.id
    end)
    return out
end

local function comma(n: number): string
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

local byId: {[string]: any} = {}
local function totals(): (number, number)
    local n, sum = 0, 0
    for id in st.chosen do
        local r = byId[id]
        if r then n += 1 sum += r.price end
    end
    return n, sum
end

-- ================================================================ the window
local function fillGrid()
    local grid, p = parts.grid :: ScrollingFrame?, parts.layout
    if not (grid and p) then return end
    for _, child in grid:GetChildren() do child:Destroy() end
    table.clear(parts.cards)
    local list = rows()
    byId = {}
    for _, r in list do byId[r.id] = r end
    for id in st.chosen do if byId[id] == nil or byId[id].blocked ~= nil then st.chosen[id] = nil end end -- a sold or newly blocked dino leaves the pick
    local minCard = if p.touch then 104 else 96
    local cols = math.max(2, math.min(5, math.floor((parts.gridRect.w + 8) / (minCard + 8))))
    local gap = 8
    local cw = math.floor((parts.gridRect.w - 10 - (cols - 1) * gap) / cols)
    local ch = math.floor(cw * 1.2)
    local small = p.text.small
    if #list == 0 then
        local t = K.Text(grid, "Empty", "Catch dinos to sell them!", p.text.body, "body")
        t.Size = UDim2.new(1, -10, 0, lineH(p.text.body) * 2)
        grid.CanvasSize = UDim2.new()
        update()
        return
    end
    local shown = math.min(#list, M.MaxCards)
    for i = 1, shown do
        local r = list[i]
        local col, row = (i - 1) % cols, (i - 1) // cols
        local card = K.Card(grid, "Card_" .. i, r.rank)
        place(card, {x = col * (cw + gap), y = row * (ch + gap), w = cw, h = ch})
        local pic = Instance.new("Frame")
        pic.Name, pic.BackgroundTransparency, pic.ClipsDescendants, pic.ZIndex = "Portrait", 1, true, card.ZIndex + 1
        pic.Position, pic.Size = UDim2.fromOffset(4, 4), UDim2.new(1, -8, 0.58, -4)
        pic.Parent = card
        local view = Preview.add(pic, r.d.speciesId, r.d.stage)
        view.Position, view.Size, view.ZIndex = UDim2.new(), UDim2.fromScale(1, 1), pic.ZIndex + 1
        local name = K.Text(card, "Name", r.name, small, "body", card.ZIndex + 3)
        name.Position, name.Size = UDim2.new(0, 2, 0.58, 0), UDim2.new(1, -4, 0, lineH(small))
        local words = if r.blocked then r.blocked else comma(r.price) -- the price in the crystal gold; a card that cannot go says why
        local price = K.Text(card, "Price", words, p.text.body, if r.blocked then "hint" else "shiny", card.ZIndex + 3)
        price.Position, price.Size = UDim2.new(0, 2, 1, -(lineH(p.text.body) + 4)), UDim2.new(1, -4, 0, lineH(p.text.body))
        -- the green "SELL" over a picked card (the kit's primary surface; it never takes the tap)
        local tick = Instance.new("Frame")
        tick.Name, tick.ZIndex, tick.Active, tick.Visible = "Picked", card.ZIndex + 6, false, st.chosen[r.id] == true
        tick.Size = UDim2.fromScale(1, 1)
        K.surface(tick, "primary")
        tick.BackgroundTransparency = 0.35 -- after the surface (it makes it solid): the card shows through
        tick.Parent = card
        local word = K.Text(tick, "Word", Sell.Words.Picked, p.text.button, "title", tick.ZIndex + 1)
        word.Size = UDim2.fromScale(1, 1)
        card.Activated:Connect(function()
            if r.blocked or st.busy then return end
            st.chosen[r.id] = if st.chosen[r.id] then nil else true
            tick.Visible = st.chosen[r.id] == true
            update()
        end)
        parts.cards[r.id] = tick
    end
    local rowsN = (shown + cols - 1) // cols
    local bottom = rowsN * (ch + gap)
    if shown < #list then
        local more = K.Text(grid, "More", "+" .. tostring(#list - shown) .. " more", small, "hint")
        more.Position, more.Size = UDim2.fromOffset(0, bottom), UDim2.new(1, -10, 0, lineH(small))
        bottom += lineH(small) + gap
    end
    grid.CanvasSize = UDim2.fromOffset(0, bottom)
    update()
end

-- The bar: "N picked", Clear, and Sell (the crystal total) which becomes "Sure?" and then sells.
update = function()
    local picked, sell, clear = parts.picked :: TextLabel?, parts.sell :: TextButton?, parts.clear :: TextButton?
    if not (picked and sell and clear) then return end
    local n, sum = totals()
    if n == 0 then st.sure = false end
    picked.Text = Sell.pickedText(n)
    local word = sell:FindFirstChild("Word") :: TextLabel?
    if word then
        word.Text = if n == 0 then Sell.Words.Sell elseif st.sure then Sell.Words.Sure .. " " .. comma(sum) else comma(sum)
    end
    K.recolour(sell, if n == 0 then "neutral" elseif st.sure then "close" else "primary")
end

local function sellNow()
    if st.busy then return end
    local ids = {}
    for id in st.chosen do table.insert(ids, id) end
    if #ids == 0 then return end
    table.sort(ids)
    st.busy = true
    task.spawn(function()
        local remotes = ReplicatedStorage:FindFirstChild("BeDinoRemotes")
        local remote = remotes and remotes:FindFirstChild("SellDinos")
        local ok, result = false, nil
        if remote and remote:IsA("RemoteFunction") then ok, result = pcall(function() return (remote :: RemoteFunction):InvokeServer(ids) end) end
        st.busy, st.sure = false, false
        if ok and typeof(result) == "table" and result.ok == true then
            st.chosen = {}
            Toasts.notify(if typeof(result.text) == "string" then result.text else "Sold!", nil, {kind = "good"})
            Panels.loadAll(-1, function(loaded: boolean) -- the profile revision moved: read the list again
                if loaded and st.open then fillGrid() end
            end)
        else
            local status = if ok and typeof(result) == "table" then result.status else "save_failed"
            Toasts.notify(Sell.statusText(status), nil, {kind = "warning"})
            if st.open then fillGrid() end
        end
    end)
end

draw = function()
    local g = gui
    if g == nil then return end
    for _, child in g:GetChildren() do child:Destroy() end
    parts = {cards = {}}
    local size = g.AbsoluteSize
    if size.X <= 0 or size.Y <= 0 then return end
    local p = Rules.panel(size.X, size.Y, touchMode(), nil)
    parts.layout = p
    local cover = K.Cover(g, "SellCover", false)
    cover.Activated:Connect(function() M.close() end)
    local panel = K.Panel(g, "SellPanel")
    panel.ZIndex = 2
    place(panel, p.panel)
    parts.panel = panel
    local header = K.Header(panel, p.header.h)
    K.recolour(header, "close") -- the red header of the Sell menu
    local icon = K.Icon(header, "Icon", Icons.dinos, header.ZIndex + 2)
    if icon then place(icon, p.icon) end
    local title = K.Text(header, "Title", Sell.Words.Title, p.text.title, "title", header.ZIndex + 2)
    local tx = p.icon.x + p.icon.w + math.floor(p.icon.w / 2)
    place(title, {x = tx, y = 0, w = math.max(40, p.close.x - tx - 8), h = p.header.h})
    title.TextXAlignment = Enum.TextXAlignment.Left
    local close = K.CloseButton(header, p.text.title)
    close.ZIndex = header.ZIndex + 2
    place(close, p.close)
    close.Activated:Connect(function() M.close() end)
    -- the body: the card grid, then the bar
    local pad = 8
    local barH = math.max(if p.touch then 48 else 40, lineH(p.text.button) + 14)
    local bar = K.StatPlate(panel, "Bar")
    local barRect = {x = pad, y = p.panel.h - pad - barH, w = p.panel.w - 2 * pad, h = barH}
    place(bar, barRect)
    local picked = K.Text(bar, "Picked", Sell.Words.Empty, p.text.body, "body")
    place(picked, {x = 8, y = 0, w = math.floor(barRect.w * 0.38), h = barH})
    picked.TextXAlignment = Enum.TextXAlignment.Left
    local clear = K.Button(bar, "Clear", "neutral", Sell.Words.Clear, p.text.button)
    place(clear, {x = math.floor(barRect.w * 0.42), y = 4, w = math.floor(barRect.w * 0.2), h = barH - 8})
    local sell = K.Button(bar, "Sell", "neutral", Sell.Words.Sell, p.text.button)
    place(sell, {x = math.floor(barRect.w * 0.64), y = 4, w = math.floor(barRect.w * 0.35), h = barH - 8})
    parts.picked, parts.sell, parts.clear = picked, sell, clear
    clear.Activated:Connect(function()
        if st.busy then return end
        st.chosen, st.sure = {}, false
        for _, tick in parts.cards do (tick :: GuiObject).Visible = false end
        update()
    end)
    sell.Activated:Connect(function()
        if st.busy then return end
        local n = totals()
        if n == 0 then return end
        if not st.sure then
            st.sure, st.sureAt = true, os.clock()
            local at = st.sureAt
            update()
            task.delay(M.SureSeconds, function() if st.sure and st.sureAt == at then st.sure = false update() end end)
            return
        end
        sellNow()
    end)
    local gridRect = {x = pad, y = p.header.h + pad, w = p.panel.w - 2 * pad, h = barRect.y - pad - (p.header.h + pad)}
    parts.gridRect = gridRect
    local grid = Instance.new("ScrollingFrame")
    grid.Name, grid.BackgroundTransparency, grid.BorderSizePixel, grid.ScrollBarThickness, grid.ZIndex = "Grid", 1, 0, 8, panel.ZIndex + 1
    grid.ScrollingDirection, grid.CanvasSize = Enum.ScrollingDirection.Y, UDim2.new()
    place(grid, gridRect)
    grid.Parent = panel
    parts.grid = grid
    fillGrid()
    if st.open then
        local old = release
        release = MenuManager.acquire(beDino :: ScreenGui, "sell", {p.panel})
        if old then old() end
    end
end

local function ensureGui(): ScreenGui?
    if gui then return gui end
    local playerGui = player:FindFirstChildOfClass("PlayerGui")
    local found = playerGui and playerGui:FindFirstChild("BeDinoUI")
    if not (found and found:IsA("ScreenGui")) then return nil end
    beDino = found
    local made = Instance.new("ScreenGui")
    made.Name, made.ResetOnSpawn, made.DisplayOrder, made.Enabled, made.IgnoreGuiInset = "SellWindowGui", false, 42, false, found.IgnoreGuiInset
    made.Parent = playerGui
    gui = made
    made:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() if st.open then draw() end end)
    found:GetAttributeChangedSignal("Screen"):Connect(function()
        if st.open and MenuManager.screen() ~= "" then M.close() end
    end)
    return made
end

function M.isOpen(): boolean return st.open end
function M.open()
    if (Config :: any).SellDinosEnabled ~= true or st.open or MenuManager.blocks("collection") then return end
    local g = ensureGui()
    if g == nil then return end
    if MenuManager.screen() ~= "" then require(script.Parent:WaitForChild("ShopScreens")).closeScreen() end
    st.open, st.chosen, st.sure, st.busy = true, {}, false, false
    g.Enabled = true
    draw()
    Panels.loadAll(PrivateState.num("ProfileRevision"), function(ok: boolean) if ok and st.open then fillGrid() end end)
end
function M.close()
    if not st.open then return end
    st.open, st.sure = false, false
    if gui then gui.Enabled = false end
    local r = release
    release = nil
    if r then r() end
end

PrivateState.onChanged("ProfileRevision", function()
    if st.open then Panels.loadAll(PrivateState.num("ProfileRevision"), function(ok: boolean) if ok and st.open then fillGrid() end end) end
end)
UserInputService.InputBegan:Connect(function(input)
    if not st.open then return end
    if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB then M.close() end
end)

return M
