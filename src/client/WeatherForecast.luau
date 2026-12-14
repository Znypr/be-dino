--!strict
-- BD-1526 (owner 2026-12-14, "add the 5 new menus to the game"): the Weather window. A tap on the HUD weather timers (client/HudTimers) opens
-- it, only with Config.KitMenusV2Enabled (off by default: flag off = no tap target and this file is never loaded). Look reference: the
-- approved weather mock (build/rad-mockups/studio-menu-3-weather.jpg): storm-blue header; a NOW card (current weather icon, name, time
-- left, Growth / Speed / Food perks, the mutation chance); "All weather", the 7 events in the game's order with a rarity outline and one
-- even name size. The game knows only WHEN the next weather starts, not which kind, so there are no Next rows (Shared/WeatherForecastRules).
-- Built only through Shared/UiKit (docs/268, docs/271: no colour, outline, corner or font of its own; tools/verify_ui_kit.py). The icons are the
-- CURRENT weather icons (Theme.icon). Own ScreenGui above BeDinoUI with a cover under the panel (a tap outside closes), the HUD veiled while
-- open (MenuManager.acquire), X / Escape close it. Client presentation only: nothing is stored or sent.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local K = require(Shared:WaitForChild("UiKit"))
local Theme = require(Shared:WaitForChild("UITheme"))
local Rules = require(Shared:WaitForChild("WeatherForecastRules"))
local ProgressionConfig = require(Shared:WaitForChild("ProgressionConfig"))
local MenuManager = require(script.Parent:WaitForChild("MenuManager"))

local M = {}
local player = Players.LocalPlayer
local gui: ScreenGui? = nil
local beDino: ScreenGui? = nil
local open = false
local release: (() -> ())? = nil
local nowParts: any = nil
local draw: () -> ()

local function place(o: GuiObject, r: any)
    o.Position, o.Size = UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.h)
end

local function seconds(): number
    local id = workspace:GetAttribute("WeatherId") or "clear"
    local at = if id == "clear" then workspace:GetAttribute("NextWeatherAt") else workspace:GetAttribute("WeatherEndsAt")
    local now = workspace:GetServerTimeNow()
    return if typeof(at) == "number" then at - now else 0
end

-- The NOW card's changing words (the same sources as the HUD tile, HudTimers.refresh): redone every second while the window is open.
local function fillNow()
    local p = nowParts
    if p == nil or p.card.Parent == nil then return end
    local id = workspace:GetAttribute("WeatherId") or "clear"
    local m = Rules.now(id, workspace:GetAttribute("WeatherName"), seconds(), ProgressionConfig.Weather, ProgressionConfig.EventMutations)
    if p.id ~= id then draw() return end -- another weather started: the whole card is drawn again
    p.time.Text = m.time
end

local function nowCard(panel: Frame, lay: any)
    local id = workspace:GetAttribute("WeatherId") or "clear"
    local m = Rules.now(id, workspace:GetAttribute("WeatherName"), seconds(), ProgressionConfig.Weather, ProgressionConfig.EventMutations)
    local card = K.Card(panel, "Now", m.rank or 1)
    card.Active = false
    place(card, lay.now)
    local t, r = lay.text, lay.now
    local tag = K.Text(card, "Tag", Rules.NowTag, t.body, "income")
    tag.TextXAlignment = Enum.TextXAlignment.Left
    tag.Position, tag.Size = UDim2.fromOffset(14, 8), UDim2.fromOffset(80, t.body + 4)
    local side = math.min(math.floor(r.h * 0.46), 96)
    local art = Theme.icon(card, m.icon)
    if art then art.Position, art.Size = UDim2.fromOffset(14, t.body + 14), UDim2.fromOffset(side, side) end
    local x = 14 + side + 12
    local name = K.Text(card, "Name", m.name, t.big, "title")
    name.TextXAlignment = Enum.TextXAlignment.Left
    name.Position, name.Size = UDim2.fromOffset(x, t.body + 12), UDim2.fromOffset(r.w - x - 10, t.big + 4)
    local time = K.Text(card, "Time", m.time, t.body + 2, "timer")
    time.TextXAlignment = Enum.TextXAlignment.Left
    time.Position, time.Size = UDim2.fromOffset(x, t.body + 16 + t.big), UDim2.fromOffset(r.w - x - 10, t.body + 6)
    -- perks and the mutation chance under the picture
    local y = t.body + 22 + math.max(side, t.big + t.body + 8)
    for i, words in m.perks do
        local line = K.Text(card, "Perk" .. i, words, t.body, "income")
        line.TextXAlignment = Enum.TextXAlignment.Left
        line.Position, line.Size = UDim2.fromOffset(14 + ((i - 1) % 3) * math.floor((r.w - 28) / 3), y), UDim2.fromOffset(math.floor((r.w - 28) / 3), t.body + 4)
    end
    if #m.perks > 0 then y += t.body + 8 end
    if m.mutation then
        local line = K.Text(card, "Mutation", m.mutation, t.body, "shiny")
        line.TextXAlignment = Enum.TextXAlignment.Left
        line.Position, line.Size = UDim2.fromOffset(14, y), UDim2.fromOffset(r.w - 28, t.body + 4)
    end
    nowParts = {card = card, time = time, id = id}
end

local function strip(panel: Frame, lay: any)
    local label = K.Text(panel, "AllLabel", Rules.AllTitle, lay.text.body, "title")
    label.TextXAlignment = Enum.TextXAlignment.Left
    place(label, lay.allLabel)
    local list = Rules.strip(ProgressionConfig.Weather)
    local size = Rules.stripSize(list, lay.cellW)
    for i, e in list do
        local col, row = (i - 1) % lay.cols, math.floor((i - 1) / lay.cols)
        local cell = K.Card(panel, "Weather_" .. e.id, e.rank)
        cell.Active, cell.LayoutOrder = false, e.order
        place(cell, {x = lay.strip.x + col * (lay.cellW + lay.gap), y = lay.strip.y + row * (lay.cellH + lay.gap), w = lay.cellW, h = lay.cellH})
        local lines = 2
        local nameH = lines * (size + 2)
        local side = math.max(16, math.min(lay.cellW - 14, lay.cellH - nameH - 10))
        local art = Theme.icon(cell, e.icon)
        if art then art.Position, art.Size = UDim2.fromOffset(math.floor((lay.cellW - side) / 2), 5), UDim2.fromOffset(side, side) end
        local word = K.Text(cell, "Name", e.name, size, "body")
        word.TextWrapped, word.TextXAlignment = true, Enum.TextXAlignment.Center
        word.Position, word.Size = UDim2.fromOffset(2, lay.cellH - nameH - 3), UDim2.fromOffset(lay.cellW - 4, nameH)
    end
end

draw = function()
    local g = gui
    if g == nil then return end
    for _, child in g:GetChildren() do child:Destroy() end
    nowParts = nil
    local size = g.AbsoluteSize
    if size.X <= 0 or size.Y <= 0 then return end
    local lay = Rules.layout(size.X, size.Y, #ProgressionConfig.Weather)
    local cover = K.Cover(g, "WeatherCover", false)
    cover.Activated:Connect(function() M.close() end)
    local panel = K.Panel(g, "WeatherPanel")
    panel.ZIndex = 2
    place(panel, lay.panel)
    local header = K.Header(panel, lay.headerH)
    K.recolour(header, "blue") -- the storm-blue header of the approved mock
    local title = K.Text(header, "Title", Rules.Title, lay.text.title, "title", header.ZIndex + 2)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Position, title.Size = UDim2.fromOffset(16, 0), UDim2.new(1, -(lay.headerH + 24), 1, 0)
    local close = K.CloseButton(header, lay.text.title)
    close.ZIndex = header.ZIndex + 2
    local side = lay.headerH - 12
    close.Position, close.Size = UDim2.new(1, -(side + 8), 0, 6), UDim2.fromOffset(side, side)
    close.Activated:Connect(function() M.close() end)
    nowCard(panel, lay)
    strip(panel, lay)
end

local function ensureGui(): ScreenGui?
    if gui then return gui end
    local playerGui = player:FindFirstChildOfClass("PlayerGui")
    local found = playerGui and playerGui:FindFirstChild("BeDinoUI")
    if not (found and found:IsA("ScreenGui")) then return nil end
    beDino = found
    local made = Instance.new("ScreenGui")
    made.Name, made.ResetOnSpawn, made.DisplayOrder, made.Enabled, made.IgnoreGuiInset = "WeatherForecastGui", false, 41, false, found.IgnoreGuiInset
    made.Parent = playerGui
    gui = made
    made:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() if open then draw() end end)
    -- another screen opening (the shared window's Screen attribute) closes this window
    found:GetAttributeChangedSignal("Screen"):Connect(function()
        if open and MenuManager.screen() ~= "" then M.close() end
    end)
    return made
end

function M.isOpen(): boolean return open end

function M.open()
    if open or not Rules.enabled(Config) or MenuManager.screen() ~= "" then return end
    local g = ensureGui()
    if g == nil or beDino == nil then return end
    open = true
    g.Enabled = true
    release = MenuManager.acquire(beDino) -- the whole HUD hides while the window is open
    draw()
    task.spawn(function()
        while open do
            task.wait(1)
            if open then fillNow() end
        end
    end)
end

function M.close()
    if not open then return end
    open = false
    if gui then gui.Enabled = false end
    local r = release
    release = nil
    if r then r() end
end

function M.toggle()
    if open then M.close() else M.open() end
end

UserInputService.InputBegan:Connect(function(input)
    if open and (input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB) then M.close() end
end)

return M
