--!strict
-- BD-1534 (Config.QuestsV2Enabled, owner 2026-12-14 shop test v2 "implement the quest menu"): the QUESTS window and its data, on the game's REAL
-- objectives (Shared/ObjectiveConfig through the server view: ObjectiveAction {action = "view"} / {action = "claim", id, token}, the same remote the
-- old Tasks panel uses; no reward, progress or clock is made up here). Required only by client/QuestsButton, which HudV3 mounts while the flag
-- is on: flag off = never loaded, the goals pill and panel as before. Built through Shared/UiKit (docs/267, 268, 271: no colour, outline, corner
-- or font of its own, tools/verify_ui_kit.py); the picking and the words are Shared/QuestsRules (tools/verify_quests_v2.py).
-- Look (the mock build/studio-shop-test/quests_step.luau): a yellow header with the reset clock, one dark row per quest (icon, words, progress
-- bar, crystal reward, Claim!), a "Finish all" row, the world dimmed behind. Everything draws once and updates on data changes only.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rules = require(Shared:WaitForChild("QuestsRules"))
local Panel = require(Shared:WaitForChild("ObjectivePanelRules")) -- the claim answers and the retry rule are the Tasks panel's own
local Slots = require(Shared:WaitForChild("AssetSlots"))
local K = require(Shared:WaitForChild("UiKit"))

local M = {}
local state = {view = nil :: any, fetchedAt = 0, nextFetch = 0, fetching = false, started = false, open = false, message = "", messageUntil = 0}
local listeners: {() -> ()} = {}
local busy: {[string]: boolean} = {}
local tokens: {[string]: string} = {}
local ui: any = nil -- the built window (nil until the first open)
local ROLE = if K.Tokens.Roles.yellow then "yellow" else "paw" -- the Quests colour (a "yellow" token role when UiTokens has one)

-- ---------------------------------------------------------------- data
local function remote(): RemoteFunction?
    local folder = ReplicatedStorage:FindFirstChild("BeDinoRemotes")
    local fn = folder and folder:FindFirstChild("ObjectiveAction")
    if fn and fn:IsA("RemoteFunction") then return fn end
    return nil
end
local function call(request: any): any
    local fn = remote()
    if not fn then return nil end
    local ok, response = pcall(function() return (fn :: RemoteFunction):InvokeServer(request) end)
    if ok and typeof(response) == "table" then return response end
    return nil
end
local function changed()
    for _, fn in listeners do fn() end
end
local function setView(view: any)
    state.view, state.fetchedAt = view, os.clock()
    changed()
end

function M.rows(): {any}
    return Rules.rows(state.view)
end
-- The listener is called on every data change (a fetch, a claim). Returns its own disconnect.
function M.onChanged(fn: () -> ()): () -> ()
    table.insert(listeners, fn)
    return function()
        local at = table.find(listeners, fn)
        if at then table.remove(listeners, at) end
    end
end

function M.fetch(force: boolean?)
    local now = os.clock()
    if state.fetching or (not force and now < state.nextFetch) then return end
    state.fetching, state.nextFetch = true, now + 2
    task.spawn(function()
        local response = call({action = "view"})
        state.fetching = false
        if response and response.ok == true and typeof(response.view) == "table" then setView(response.view) end
    end)
end

function M.claim(id: string)
    if busy[id] then return end
    local current: any = nil
    for _, r in Rules.rows(state.view) do if r.id == id then current = r end end
    if not current or not current.claimable then return end
    busy[id] = true
    changed()
    local token = tokens[id] or HttpService:GenerateGUID(false)
    tokens[id] = token
    task.spawn(function()
        local response = call({action = "claim", id = id, token = token})
        busy[id] = nil
        local code = if response == nil then "error" elseif response.ok == true then response.status else response.reason
        if not Panel.keepToken(code) then tokens[id] = nil end -- a definite answer frees the id; a lost one retries with the SAME token (claim-once)
        if response and typeof(response.view) == "table" then state.view, state.fetchedAt = response.view, os.clock() end
        if code == "claimed" and response and typeof(response.grant) == "table" then state.message = Panel.rewardText(response.grant)
        else state.message = Panel.claimMessage(code) end
        state.messageUntil = os.clock() + 2.5
        changed()
        if not (response and response.ok == true) then M.fetch(true) end
    end)
end

-- Polls while the HUD button exists (called by QuestsButton): every Panel.PollSeconds, not during a run (the hub is where quests are claimed).
function M.start()
    if state.started then return end
    state.started = true
    M.fetch(true)
    local since = 0
    RunService.Heartbeat:Connect(function(dt)
        since += dt
        if since < 1 then return end
        since = 0
        local character = Players.LocalPlayer.Character
        local inRun = character ~= nil and character:GetAttribute("RunState") == "Active"
        if state.open and inRun then M.close() end
        local left = Rules.resetSeconds(state.view, Rules.rows(state.view))
        local late = left ~= nil and left - (os.clock() - state.fetchedAt) <= 0 and os.clock() - state.fetchedAt > 5
        if not inRun and (os.clock() - state.fetchedAt >= Panel.PollSeconds or state.view == nil or late) then M.fetch(state.view == nil) end
        if ui and state.open then M.render() end -- the clock and the message timeout
    end)
end

-- ---------------------------------------------------------------- the window
local ROWS = Rules.Max + 1 -- the quests and the "finish all" row

local function bar(parent: GuiObject, name: string): (Frame, Frame, TextLabel)
    local track = K.StatPlate(parent, name)
    local fill = Instance.new("Frame")
    fill.Name, fill.BorderSizePixel, fill.ZIndex = "Fill", 0, track.ZIndex + 1
    fill.Size = UDim2.fromScale(0, 1)
    K.surface(fill, "primary")
    fill.Parent = track
    local count = K.Text(track, "Count", "", 15, "body", track.ZIndex + 3)
    count.Size = UDim2.fromScale(1, 1)
    return track, fill, count
end

local function buildRow(body: ScrollingFrame, i: number): any
    local row = K.StatPlate(body, "Row" .. i)
    local icon = K.Icon(row, "Icon", Slots.image(if i == ROWS then "v3_hd2_trophy" else "v3_hd2_quests"), row.ZIndex + 1)
    if icon then
        local ar = Instance.new("UIAspectRatioConstraint")
        ar.DominantAxis, ar.Parent = Enum.DominantAxis.Height, icon
        icon.AnchorPoint, icon.Position, icon.Size = Vector2.new(0, 0.5), UDim2.new(0, 8, 0.5, 0), UDim2.fromScale(0.1, 0.78)
    end
    local name = K.Text(row, "Words", "", 18, "body", row.ZIndex + 2)
    name.TextXAlignment, name.TextTruncate = Enum.TextXAlignment.Left, Enum.TextTruncate.AtEnd
    local track, fill, count = bar(row, "Bar")
    local gem = K.Icon(row, "Gem", Slots.image("v3_hd2_crystal"), row.ZIndex + 1)
    if gem then
        local ar = Instance.new("UIAspectRatioConstraint")
        ar.DominantAxis, ar.Parent = Enum.DominantAxis.Height, gem
        gem.AnchorPoint, gem.Size = Vector2.new(0, 0.5), UDim2.fromScale(0.1, 0.5)
    end
    local reward = K.Text(row, "Reward", "", 20, "income", row.ZIndex + 2)
    reward.TextXAlignment = Enum.TextXAlignment.Left
    local claim = K.Button(row, "Claim", "neutral", "Claim!", 18)
    claim.AnchorPoint = Vector2.new(1, 0.5)
    local at = {icon = icon ~= nil, gem = gem ~= nil}
    -- places the pieces for this row width; the pieces keep their own sizes
    local function place(w: number, h: number)
        local left = (if at.icon then h * 0.78 + 20 else 12)
        name.Position, name.Size = UDim2.fromOffset(left, 2), UDim2.fromOffset(w * 0.5 - left, h * 0.46)
        track.Position, track.Size = UDim2.fromOffset(left, h * 0.54), UDim2.fromOffset(w * 0.36, h * 0.3)
        local rx = w * 0.57
        if gem then gem.Position = UDim2.new(0, rx, 0.5, 0) end
        reward.Position, reward.Size = UDim2.fromOffset(rx + (if at.gem then h * 0.5 + 4 else 0), 0), UDim2.fromOffset(w * 0.14, h)
        claim.Position, claim.Size = UDim2.new(1, -8, 0.5, 0), UDim2.fromOffset(math.max(96, w * 0.2), h - 14)
    end
    return {frame = row, name = name, fill = fill, count = count, reward = reward, claim = claim, place = place, gem = gem}
end

local function build(): any
    local player = Players.LocalPlayer
    local gui = Instance.new("ScreenGui")
    gui.Name, gui.ResetOnSpawn, gui.IgnoreGuiInset, gui.DisplayOrder, gui.Enabled = "QuestsWindow", false, true, 40, false
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.Parent = player:WaitForChild("PlayerGui")
    local cover = K.Cover(gui, "Cover")
    local panel = K.Panel(gui, "Window")
    local header = K.Header(panel, 56)
    K.recolour(header, ROLE) -- the Quests colour
    local title = K.Text(header, "Title", Rules.Title, 28, "title", header.ZIndex + 3)
    title.TextXAlignment, title.Position, title.Size = Enum.TextXAlignment.Left, UDim2.fromOffset(16, 0), UDim2.new(0.4, 0, 1, 0)
    local clock = K.Text(header, "Reset", "", 18, "body", header.ZIndex + 3)
    clock.TextXAlignment, clock.TextTruncate = Enum.TextXAlignment.Right, Enum.TextTruncate.AtEnd
    local close = K.CloseButton(header, 22)
    close.ZIndex = header.ZIndex + 4
    local body = Instance.new("ScrollingFrame")
    body.Name, body.BackgroundTransparency, body.BorderSizePixel, body.ZIndex = "Body", 1, 0, panel.ZIndex + 1
    body.ScrollBarThickness, body.ScrollingDirection, body.ScrollBarImageColor3 = 6, Enum.ScrollingDirection.Y, K.White
    pcall(function() body.ElasticBehavior = Enum.ElasticBehavior.Never end)
    body.Parent = panel
    local rows = {}
    for i = 1, ROWS do rows[i] = buildRow(body, i) end
    -- the "finish all" row looks like the others but its plate is the Quests colour and it has no button or reward (the data has none)
    K.reskin(rows[ROWS].frame, ROLE)
    rows[ROWS].claim.Visible, rows[ROWS].reward.Visible = false, false
    if rows[ROWS].gem then rows[ROWS].gem.Visible = false end
    K.popOnShow(panel)
    local built = {gui = gui, cover = cover, panel = panel, header = header, title = title, clock = clock, close = close, body = body, rows = rows}
    close.Activated:Connect(function() M.close() end)
    cover.Activated:Connect(function() M.close() end)
    for i = 1, Rules.Max do
        rows[i].claim.Activated:Connect(function()
            local r = Rules.rows(state.view)[i]
            if r then M.claim(r.id) end
        end)
    end
    return built
end

-- The room between the top bar and the hotbar (QuestsRules.fitBand; HudV3 publishes each hotbar slot as PhoneHud_hot<n> on BeDinoUI).
local function hotbarTop(): number?
    local main = Players.LocalPlayer:FindFirstChild("PlayerGui") and Players.LocalPlayer.PlayerGui:FindFirstChild("BeDinoUI")
    if not (main and main:IsA("ScreenGui")) then return nil end
    local slots: {{y: number, h: number}} = {}
    for name, value in main:GetAttributes() do
        if string.match(name, "^PhoneHud_hot%d+$") and typeof(value) == "Rect" then
            table.insert(slots, {y = value.Min.Y + main.AbsolutePosition.Y, h = value.Height})
        end
    end
    return Rules.hotbarTop(slots)
end

local function layout()
    if not ui then return end
    local size = ui.gui.AbsoluteSize
    local W, H = size.X, size.Y
    local rowH = math.clamp(math.floor(H * 0.095), 52, 72)
    local gap = 8
    local headerH = math.clamp(math.floor(H * 0.09), 48, 64)
    local pad = 12
    local width = math.min(math.clamp(math.floor(W * 0.46), 400, 600), W - 16)
    local natural = headerH + pad + ROWS * (rowH + gap) + pad - gap
    local band = Rules.fitBand(H, 0, hotbarTop())
    local win = {x = math.floor((W - width) / 2), y = math.floor((H - natural) / 2), w = width, h = natural}
    local plan = Rules.fitPlan(win, band, true) -- a scrolling window: its natural width, only shorter
    local height = if plan.mode == "keep" then natural else plan.h
    local y = if plan.mode == "keep" then win.y else plan.y
    ui.panel.Position, ui.panel.Size = UDim2.fromOffset(win.x, y), UDim2.fromOffset(width, height)
    ui.header.Size = UDim2.new(1, 0, 0, headerH)
    ui.clock.Position, ui.clock.Size = UDim2.new(0.4, 0, 0, 0), UDim2.new(0.6, -(headerH + 12), 1, 0)
    ui.close.AnchorPoint, ui.close.Position, ui.close.Size = Vector2.new(1, 0.5), UDim2.new(1, -8, 0.5, 0), UDim2.fromOffset(headerH - 14, headerH - 14)
    ui.body.Position, ui.body.Size = UDim2.fromOffset(pad, headerH + pad), UDim2.new(1, -2 * pad, 1, -(headerH + 2 * pad))
    ui.body.CanvasSize = UDim2.fromOffset(0, ROWS * (rowH + gap) - gap)
    local inner = width - 2 * pad - 8 -- room for the scroll bar
    for i, r in ui.rows do
        r.frame.Position, r.frame.Size = UDim2.fromOffset(0, (i - 1) * (rowH + gap)), UDim2.fromOffset(inner, rowH)
        r.place(inner, rowH)
    end
end

function M.render()
    if not ui then return end
    local rows = Rules.rows(state.view)
    for i = 1, Rules.Max do
        local r, row = rows[i], ui.rows[i]
        row.frame.Visible = r ~= nil
        if r then
            row.name.Text = r.name
            row.count.Text = Rules.count(r)
            row.fill.Visible = r.fraction > 0
            row.fill.Size = UDim2.fromScale(math.max(r.fraction, 0.08), 1)
            row.reward.Text = Rules.reward(r)
            local b = Rules.button(r, busy[r.id] == true)
            row.claim.Word.Text = b.word
            K.recolour(row.claim, if b.ready then "primary" else "neutral")
            row.claim.Active = b.ready
        end
    end
    local bonus = Rules.bonus(rows)
    local row = ui.rows[ROWS]
    row.name.Text = bonus.words
    row.count.Text = bonus.count
    row.fill.Visible = bonus.fraction > 0
    row.fill.Size = UDim2.fromScale(math.max(bonus.fraction, 0.08), 1)
    -- the header's right side: the clock, or the claim answer for 2.5 s
    local left = Rules.resetSeconds(state.view, rows)
    if state.message ~= "" and os.clock() < state.messageUntil then ui.clock.Text = state.message
    elseif left ~= nil then ui.clock.Text = Rules.resetWords(left - (os.clock() - state.fetchedAt))
    elseif state.view ~= nil and #rows == 0 then ui.clock.Text = Rules.Empty
    else ui.clock.Text = "" end
end

function M.isOpen(): boolean
    return state.open
end

function M.open()
    if state.open then return end
    if not ui then
        ui = build()
        M.onChanged(function() if ui and state.open then M.render() end end)
        ui.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
    end
    state.open = true
    M.fetch(true)
    layout()
    M.render()
    ui.gui.Enabled = true
end

function M.close()
    if not state.open then return end
    state.open = false
    if ui then ui.gui.Enabled = false end
end

function M.toggle()
    if state.open then M.close() else M.open() end
end

return M
