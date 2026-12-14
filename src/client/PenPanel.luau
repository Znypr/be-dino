--!strict
-- BD-1535 (OWNER 2026-12-14, the "shop test v2" PEN PANEL brought into the game; Config.PenPanelEnabled, off by default): the dark list docked at
-- the right while the player is OFF the island (the pens, the homes, the hub), never while hunting. Look: build/rad-mockups/studio-pen*.
-- "n/4 Active" and "n stored", "Earning +N / min", one row per dino (portrait, name, income per minute, red Unequip / green Equip), a green
-- "Equip Best" under the list and a red fold tab on its left edge.
-- Client presentation only. The rows are the Dinos list the client already holds (Panels.cachedDinos: inPen and penIncome come from the SERVER);
-- every press is the EXISTING remote SetPenDino(id, inPen) (server/PenService -> ProfilePens.setPenDino), which re-checks ownership, the
-- spots, the lease and the rate limit; "pen_full" never swaps silently. Equip Best = Shared/PenRules.equipBestPlan, a list of those same
-- calls, one at a time, stopping at the first refusal. Nothing here changes money, and nothing is sent that the Dinos panel's own
-- Put in pen / Take out could not send.
-- Built through Shared/UiKit like the Dinos panel (no colour, outline, corner or font of its own; tools/verify_ui_kit.py rules).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Pen = require(Shared:WaitForChild("PenRules"))
local K = require(Shared:WaitForChild("UiKit"))
local Preview = require(Shared:WaitForChild("DinosaurPreview"))
local PrivateState = require(script.Parent:WaitForChild("PrivateState"))
local MenuManager = require(script.Parent:WaitForChild("MenuManager"))
local Panels = require(script.Parent:WaitForChild("DinoIndexPanels"))
local Toasts = require(script.Parent:WaitForChild("Toasts"))

local M = {}
local player = Players.LocalPlayer
M.CheckSeconds = 0.5 -- how often the "off the island?" test runs

local gui: ScreenGui? = nil
local parts: any = {}
local st = {shown = false, folded = false, busy = false, rows = {} :: {any}}
local fill: () -> ()

local function touchMode(): boolean
    local ok, preferred = pcall(function() return (UserInputService :: any).PreferredInput end)
    if ok and preferred ~= nil then return preferred == (Enum :: any).PreferredInput.Touch end
    return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end
local function place(o: GuiObject, x: number, y: number, w: number, h: number)
    o.Position, o.Size = UDim2.fromOffset(math.floor(x + 0.5), math.floor(y + 0.5)), UDim2.fromOffset(math.floor(w + 0.5), math.floor(h + 0.5))
end
local function lineH(size: number): number return math.ceil(size * 1.15) end

-- ================================================================ the data
local function dinoRows(): {any}
    local out = {}
    for _, d in Panels.cachedDinos() do
        if typeof(d) == "table" and typeof(d.speciesId) == "string" and typeof(d.instanceId) == "string" then
            local ranks = Config.SpeciesRarities
            table.insert(out, {id = d.instanceId, d = d, income = if typeof(d.penIncome) == "number" then d.penIncome else 0, inPen = d.inPen == true,
                rank = if typeof(ranks) == "table" and typeof(ranks[d.speciesId]) == "number" then ranks[d.speciesId] else 1,
                name = (Config.SpeciesDisplayNames and Config.SpeciesDisplayNames[d.speciesId]) or d.speciesId})
        end
    end
    return out
end

local function spots(): number
    return Pen.spots(PrivateState.get("PenSpots"))
end

-- One SetPenDino call. Returns ok, status (the server's words), never throws.
local function setPen(id: string, inPen: boolean): (boolean, string)
    local remotes = ReplicatedStorage:FindFirstChild("BeDinoRemotes")
    local remote = remotes and remotes:FindFirstChild("SetPenDino")
    if not (remote and remote:IsA("RemoteFunction")) then return false, "save_failed" end
    local ok, result = pcall(function() return (remote :: RemoteFunction):InvokeServer(id, inPen) end)
    if ok and typeof(result) == "table" and typeof(result.status) == "string" then return result.ok == true, result.status end
    return false, "save_failed"
end

local function reload()
    Panels.loadAll(PrivateState.num("ProfileRevision"), function(ok: boolean)
        if ok and st.shown then fill() end
    end)
end

local function pressOne(id: string, inPen: boolean)
    if st.busy then Toasts.notify(Pen.PanelWords.Busy, nil, {kind = "warning"}) return end
    st.busy = true
    task.spawn(function()
        local ok, status = setPen(id, inPen)
        st.busy = false
        if not ok then Toasts.notify(Pen.statusText(status), nil, {kind = "warning"}) end
        reload() -- the profile revision moved (or the answer was a refusal): read the list again
    end)
end

local function equipBest()
    if st.busy then Toasts.notify(Pen.PanelWords.Busy, nil, {kind = "warning"}) return end
    local plan = Pen.equipBestPlan(dinoRows(), spots())
    if #plan == 0 then return end
    st.busy = true
    task.spawn(function()
        for _, step in plan do
            local ok, status = setPen(step.id, step.inPen)
            if not ok and status ~= "unchanged" then
                Toasts.notify(Pen.statusText(status), nil, {kind = "warning"})
                break
            end
        end
        st.busy = false
        reload()
    end)
end

-- ================================================================ the panel
-- the HUD's panel room (client/HudV3's HudV3PanelRoom on BeDinoUI, the same canvas as this ScreenGui), or nil (no HUD v3, or a run)
local function roomRect(): Rect?
    local playerGui = player:FindFirstChildOfClass("PlayerGui")
    local hud = playerGui and playerGui:FindFirstChild("BeDinoUI")
    local r = hud and hud:GetAttribute("HudV3PanelRoom")
    if typeof(r) == "Rect" and r.Width > 0 and r.Height > 0 then return r end
    return nil
end

local function build()
    local g = gui
    if g == nil then return end
    for _, child in g:GetChildren() do child:Destroy() end
    parts = {}
    local size = g.AbsoluteSize
    if size.X <= 0 or size.Y <= 0 then return end
    local touch = touchMode()
    local body = if touch then 19 else 16
    local small = if touch then 19 else 14
    local pw = math.clamp(math.floor(size.X * 0.26), 250, 380)
    local ph = math.clamp(math.floor(size.Y * 0.55), 240, 460)
    local margin = 12
    local px, py = size.X - pw - margin, math.floor((size.Y - ph) * 0.45)
    -- QA 2026-12-14 (it covered EGG / PAW at 1280; at 667 the hotbar, EGG / PAW and the jump button): with HUD v3 the panel docks at the
    -- right of the room the HUD leaves for panels (HudV3Rules.panelRoom, published by client/HudV3; the Dinos panel's room), fold tab included
    local room = roomRect()
    if room then
        local tabW = if touch then 44 else 36
        pw = math.min(pw, room.Width - tabW)
        ph = math.min(ph, room.Height)
        px, py = room.Min.X + room.Width - pw, room.Min.Y
    end
    parts.rect = {x = px, y = py, w = pw, h = ph}
    parts.small, parts.body, parts.touch = small, body, touch

    local holder = Instance.new("Frame")
    holder.Name, holder.BackgroundTransparency, holder.ZIndex = "PenPanel", 1, 2
    place(holder, px, py, pw, ph)
    holder.Parent = g
    parts.holder = holder

    local panel = K.Panel(holder, "Panel")
    panel.ZIndex = 2
    panel.Size = UDim2.fromScale(1, 1)
    parts.panel = panel

    local pad = 8
    local titleH = lineH(body + 4)
    local title = K.Text(panel, "Title", "", body + 4, "title", panel.ZIndex + 2)
    title.TextXAlignment = Enum.TextXAlignment.Left
    place(title, pad, pad, math.floor(pw * 0.58), titleH)
    local stored = K.Text(panel, "Stored", "", small, "hint", panel.ZIndex + 2)
    stored.TextXAlignment = Enum.TextXAlignment.Right
    place(stored, math.floor(pw * 0.55), pad + 2, pw - math.floor(pw * 0.55) - pad, lineH(small))
    local rate = K.Text(panel, "Rate", "", small, "income", panel.ZIndex + 2)
    rate.TextXAlignment = Enum.TextXAlignment.Left
    place(rate, pad, pad + titleH, pw - 2 * pad, lineH(small))
    parts.title, parts.stored, parts.rate = title, stored, rate

    local listY = pad + titleH + lineH(small) + 4
    local bestH = if touch then 48 else 40
    local listH = ph - listY - bestH - 2 * pad
    local list = Instance.new("ScrollingFrame")
    list.Name, list.BackgroundTransparency, list.BorderSizePixel, list.ScrollBarThickness, list.ZIndex = "List", 1, 0, 8, panel.ZIndex + 1
    list.ScrollingDirection, list.CanvasSize = Enum.ScrollingDirection.Y, UDim2.new()
    place(list, pad, listY, pw - 2 * pad, listH)
    list.Parent = panel
    parts.list = list

    local best = K.Button(panel, "EquipBest", "primary", Pen.PanelWords.Best, body)
    place(best, pad, ph - pad - bestH, pw - 2 * pad, bestH)
    best.Activated:Connect(equipBest)
    parts.best = best

    -- the fold tab on the panel's left edge (red ">"; folded it sits at the screen's right edge as "<")
    local tabW, tabH = if touch then 44 else 36, if touch then 64 else 56
    local tab = K.Button(g, "Fold", "close", if st.folded then "<" else ">", body)
    tab.ZIndex = 3
    place(tab, if st.folded then size.X - tabW - 2 else px - tabW + 2, py + math.floor(ph * 0.12), tabW, tabH)
    tab.Activated:Connect(function()
        st.folded = not st.folded
        build()
        fill()
    end)
    parts.tab = tab
    holder.Visible = not st.folded
end

fill = function()
    local list, p = parts.list :: ScrollingFrame?, parts.rect
    if not (list and p) then return end
    for _, child in list:GetChildren() do child:Destroy() end
    local view = Pen.panelRows(dinoRows(), spots())
    st.rows = view.rows
    local small, body = parts.small :: number, parts.body :: number
    local titleLabel, storedLabel, rateLabel = parts.title :: TextLabel, parts.stored :: TextLabel, parts.rate :: TextLabel
    titleLabel.Text = Pen.activeText(view.active, view.spots)
    storedLabel.Text = Pen.storedText(view.stored)
    rateLabel.Text = "Earning " .. Pen.rateText(view.rate)
    if #view.rows == 0 then
        local empty = K.Text(list, "Empty", Pen.PanelWords.Empty, body, "body")
        empty.Size = UDim2.new(1, -10, 0, lineH(body) * 2)
        list.CanvasSize = UDim2.new()
        return
    end
    local rowH = math.max(if parts.touch then 56 else 48, lineH(body) + lineH(small) + 8)
    local gap = 6
    local width = p.w - 16 - 10
    local shown = math.min(#view.rows, Pen.PanelMaxRows)
    for i = 1, shown do
        local r = view.rows[i]
        local card = K.StatPlate(list, "Row_" .. i)
        place(card, 0, (i - 1) * (rowH + gap), width, rowH)
        K.ring(card :: any, if r.inPen then "equipped" else "empty", nil)
        local pic = Instance.new("Frame")
        pic.Name, pic.BackgroundTransparency, pic.ClipsDescendants, pic.ZIndex = "Portrait", 1, true, card.ZIndex + 1
        place(pic, 4, 4, rowH - 8, rowH - 8)
        pic.Parent = card
        local viewport = Preview.add(pic, r.d.speciesId, r.d.stage)
        viewport.Position, viewport.Size, viewport.ZIndex = UDim2.new(), UDim2.fromScale(1, 1), pic.ZIndex + 1
        local btnW = math.floor(width * 0.3)
        local textX = rowH
        local name = K.Text(card, "Name", r.name, small, "body", card.ZIndex + 2)
        name.TextXAlignment, name.TextTruncate = Enum.TextXAlignment.Left, Enum.TextTruncate.AtEnd
        place(name, textX, 4, width - textX - btnW - 10, lineH(small))
        K.rarity(name, r.rank)
        local income = K.Text(card, "Income", Pen.rateText(r.income), small, "income", card.ZIndex + 2)
        income.TextXAlignment = Enum.TextXAlignment.Left
        place(income, textX, 4 + lineH(small), width - textX - btnW - 10, lineH(small))
        local act = K.Button(card, "Act", if r.inPen then "close" else "primary", if r.inPen then Pen.PanelWords.Unequip else Pen.PanelWords.Equip, small)
        place(act, width - btnW - 6, 6, btnW, rowH - 12)
        act.Activated:Connect(function() pressOne(r.id, not r.inPen) end)
    end
    list.CanvasSize = UDim2.fromOffset(0, shown * (rowH + gap))
end

-- ================================================================ showing it
local function ensureGui(): ScreenGui?
    if gui then return gui end
    local playerGui = player:FindFirstChildOfClass("PlayerGui")
    local found = playerGui and playerGui:FindFirstChild("BeDinoUI")
    if not (found and found:IsA("ScreenGui")) then return nil end
    local made = Instance.new("ScreenGui")
    made.Name, made.ResetOnSpawn, made.DisplayOrder, made.Enabled, made.IgnoreGuiInset = "PenPanelGui", false, 20, false, found.IgnoreGuiInset
    made.Parent = playerGui
    gui = made
    made:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        if st.shown then build() fill() end
    end)
    found:GetAttributeChangedSignal("HudV3PanelRoom"):Connect(function() -- (the HUD laid out again: follow its room)
        if st.shown then build() fill() end
    end)
    return made
end

local function wanted(): boolean
    if MenuManager.screen() ~= "" then return false end
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
    if not root then return false end
    return Pen.panelVisible(root.Position.X, root.Position.Z)
end

local function setShown(on: boolean)
    if on == st.shown then return end
    local g = ensureGui()
    if g == nil then return end
    st.shown = on
    g.Enabled = on
    if on then
        build()
        fill()
        reload()
    end
end

function M.isShown(): boolean return st.shown end

-- Called once by Bootstrap.client while Config.PenPanelEnabled is true (never required otherwise).
function M.start()
    if Config.PenPanelEnabled ~= true or Config.CrystalPensEnabled ~= true then return end
    local since = 0
    RunService.Heartbeat:Connect(function(dt: number)
        since += dt
        if since < M.CheckSeconds then return end
        since = 0
        setShown(wanted())
    end)
    PrivateState.onChanged("ProfileRevision", function()
        if st.shown then reload() end
    end)
end

return M
