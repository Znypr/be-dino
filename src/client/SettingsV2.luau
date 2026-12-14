--!strict
-- BD-1533 (owner 2026-12-13/14, mock build/studio-shop-test/settings_step.luau; behind Config.SettingsV2Enabled): Settings v2 = a category rail on
-- the left (Sound, Look, Controls, Chat, Help, More) and ONE page per group on the right, with small sub-headings, so there is no long scroll.
-- Every setting of the four old tabs is kept (Sound / Look / Controls as groups, Help stays drawn by SmallScreens in the page area, see helpHost).
-- New: the Chat group (rare-spawn minimum, Weather news, Others' catches) and a More group (Codes, Tell us!, shown only while HUD v3 moves them
-- here). Built only from Shared/UiKit pieces (plates, buttons, toggles, text): no colour of its own except the Secret word, which is BLACK
-- letters with a WHITE outline everywhere (owner 2026-12-14, never pink). Changes go through SettingsModel exactly like the old tabs.
-- "Player chat on/off" is NOT here: TextChatService has no client way to hide other players' messages (OnIncomingMessage cannot blank a
-- message; ShouldDeliverCallback is server only), so the row stays out.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Kit: any = require(Shared:WaitForChild("UiKit"))
local Theme = require(Shared:WaitForChild("UITheme"))
local Model = require(Shared:WaitForChild("SettingsModel"))
local Mixer = require(Shared:WaitForChild("AudioMixer"))
local Config: any = require(Shared:WaitForChild("Config"))

local V2 = {}

local RAIL_W = 194 -- design px (the body is 824 x 402)
local PAGE_X = 206
local PAGE_W = 824 - PAGE_X
local BODY_H = 402
local BTN = 48
local LEVEL_TEXT = {full = "FULL", lite = "LITE", off = "OFF"}
local SIZE_TEXT = {small = "S", normal = "M", big = "L"}
local scrollMemory: {[string]: number} = {}
local order = 0

function V2.enabled(): boolean
    return Config.SettingsV2Enabled == true
end

-- Same rule as SettingsMenu.fitMetrics: a control is 44 px on screen, at 1:1 it is 48.
local function fitMetrics()
    local scale = 1
    local ok, s = pcall(function() return require(script.Parent:WaitForChild("ModalCompact")).bodyScale() end)
    if ok and typeof(s) == "number" and s > 0 then scale = s end
    BTN = math.max(48, math.ceil(44 / scale))
end

-- which groups exist: More only while Codes or Tell us! live in Settings (HUD v3)
function V2.groups(codes: boolean, tell: boolean): {string}
    local out = {}
    for _, id in Model.Groups do
        if id ~= "more" or codes or tell then table.insert(out, id) end
    end
    return out
end

local function nextOrder(): number
    order += 1
    return order
end

local function plate(page: Instance, name: string): TextButton
    local p: TextButton = Kit.HotbarSlot(page, name)
    p.Size, p.LayoutOrder = UDim2.new(1, -12, 0, BTN), nextOrder()
    return p
end

local function label(p: Instance, text: string, widthScale: number): TextLabel
    local l: TextLabel = Kit.Text(p, "RowLabel", text, 24, "body")
    l.Position, l.Size, l.TextXAlignment = UDim2.fromOffset(14, 0), UDim2.new(widthScale, 0, 1, 0), Enum.TextXAlignment.Left
    return l
end

local function subHeading(page: Instance, text: string)
    local t: TextLabel = Kit.Text(page, "Sub_" .. text, text, 20, "hint")
    t.Size, t.LayoutOrder, t.TextXAlignment = UDim2.new(1, -12, 0, 28), nextOrder(), Enum.TextXAlignment.Left
end

local function note(page: Instance, name: string, text: string, height: number?)
    local t: TextLabel = Kit.Text(page, name, text, 18, "hint")
    t.Size, t.LayoutOrder, t.TextXAlignment = UDim2.new(1, -12, 0, height or 26), nextOrder(), Enum.TextXAlignment.Left
    t.TextWrapped = true
end

local function toggleRow(page: Instance, ctx: any, text: string, on: boolean, change: () -> ())
    local p = plate(page, "Row_" .. text)
    label(p, text, 0.62)
    local track: Frame = Kit.Toggle(p, 84, 40)
    track.AnchorPoint, track.Position = Vector2.new(1, 0.5), UDim2.new(1, -14, 0.5, 0)
    Kit.setToggle(track, on)
    p.Activated:Connect(function() change() ctx.open("settings") end)
end

-- chips: one per option, the picked one primary (green). styler(chip, id) lets a row dress one chip (the Secret word).
local function choiceRow(page: Instance, ctx: any, text: string, options: {string}, names: {[string]: string}, selected: string, pick: (string) -> (), styler: ((TextButton, string) -> ())?)
    local p = plate(page, "Row_" .. text)
    label(p, text, 0.34)
    local n = math.max(#options, 1)
    local w = 0.625 / n
    for i, id in options do
        local chip: TextButton = Kit.Button(p, "Choice_" .. text .. "_" .. id, if id == selected then "primary" else "neutral", names[id], 20)
        chip.AnchorPoint, chip.Position, chip.Size = Vector2.new(0, 0.5), UDim2.new(0.36 + (i - 1) * w, 0, 0.5, 0), UDim2.new(w, -6, 1, -10)
        chip.Activated:Connect(function() pick(id) ctx.open("settings") end)
        if styler then styler(chip, id) end
    end
end

local function buttonRow(page: Instance, text: string, word: string, name: string, tap: () -> ())
    local p = plate(page, "Row_" .. text)
    label(p, text, 0.5)
    local b: TextButton = Kit.Button(p, name, "neutral", word, 20)
    b.AnchorPoint, b.Position, b.Size = Vector2.new(1, 0.5), UDim2.new(1, -8, 0.5, 0), UDim2.new(0.4, 0, 1, -10)
    b.Activated:Connect(tap)
end

-- the Secret word: black letters, white outline (OWNER 2026-12-14), the same on every surface
function V2.secretStyle(word: TextLabel)
    word.TextColor3 = Color3.fromHex(Model.SecretWord.text)
    local s = word:FindFirstChildOfClass("UIStroke")
    if s then s.Color = Color3.fromHex(Model.SecretWord.outline) end
end

-- ---------------------------------------------------------------- pages
local function soundKeys(): {string}
    local keys = table.clone(Mixer.Order)
    if Config.AudioPolishEnabled == true then table.insert(keys, "music") end
    return keys
end

local function soundLabAllowed(): boolean
    local player = game:GetService("Players").LocalPlayer
    return game:GetService("RunService"):IsStudio() or (player ~= nil and player:GetAttribute("IsAdmin") == true)
end

local function drawSound(page: Instance, ctx: any, hooks: any)
    local Volume = require(script.Parent:WaitForChild("VolumeSliders"))
    local keys = soundKeys()
    subHeading(page, "Volume")
    for _, key in keys do
        local holder = Instance.new("Frame")
        holder.Name, holder.BackgroundTransparency, holder.Size, holder.LayoutOrder = "Slot_" .. key, 1, UDim2.new(1, -12, 0, BTN), nextOrder()
        holder.Parent = page
        Volume.row(holder, key, 4, (BTN - 40) // 2, PAGE_W - 24, if page:IsA("GuiObject") then page.ZIndex + 2 else 3, function() Model.set(key, Mixer.get(key)) end)
    end
    subHeading(page, "Sounds")
    toggleRow(page, ctx, "Hatch sound", Theme.HatchSoundEnabled ~= false, function() Theme.HatchSoundEnabled = Theme.HatchSoundEnabled == false end)
    buttonRow(page, "Reset", "RESET SOUND", "Button_ResetSound", function()
        Mixer.reset()
        for _, key in keys do Model.set(key, Mixer.get(key)) end
        ctx.open("settings")
    end)
    if soundLabAllowed() then -- a test page: Studio and admins only
        buttonRow(page, "Test sounds", "SOUND LAB", "Button_SoundLab", function() hooks.setLab(true) ctx.open("settings") end)
    end
end

local function drawLook(page: Instance, ctx: any)
    local s = Model.get()
    subHeading(page, "Effects")
    choiceRow(page, ctx, "Effects", Model.Levels, LEVEL_TEXT, s.effects, function(id) Model.set("effects", id) end)
    toggleRow(page, ctx, "Calm motion", s.calm, function() Model.set("calm", not Model.calm()) end)
    toggleRow(page, ctx, "Fast mode", Model.isFast(s), function() Model.set("fast", not Model.isFast(Model.get())) end)
    note(page, "FastNote", "Fast mode: less sparkle for slow phones")
    subHeading(page, "World")
    choiceRow(page, ctx, "Weather", Model.Levels, LEVEL_TEXT, s.weather, function(id) Model.set("weather", id) end)
end

local function drawControls(page: Instance, ctx: any)
    local s = Model.get()
    subHeading(page, "Move")
    buttonRow(page, "Camera", "RESET", "Button_CameraReset", function() ctx.cameraReset() ctx.notify("Camera reset", Theme.Colors.blue) end)
    choiceRow(page, ctx, "Jump button", Model.JumpSizes, SIZE_TEXT, s.jumpSize, function(id) Model.set("jumpSize", id) end)
    -- BD-288 / BD-391 / BD-405: the Cave hub travel switch, as in the old Controls tab
    if Config.CaveHub and (Config.FastTravelPerk ~= true or require(script.Parent:WaitForChild("HubTravelClient")).ownsFastTravel()) then
        toggleRow(page, ctx, if Config.FastTravelPerk == true then "Fast travel" else "Teleport to shops", Model.teleportShops(), function() Model.set("teleportShops", not Model.teleportShops()) end)
    end
    -- BD-570: "Gifts from" only with the gift flag and a GiftAction remote
    if Config.GiftClaimEnabled == true then
        local Gifts = require(script.Parent:WaitForChild("GiftSettings"))
        if Gifts.available() then
            local GiftUi = require(Shared:WaitForChild("GiftUiModel"))
            subHeading(page, "Friends")
            choiceRow(page, ctx, GiftUi.RowLabel, GiftUi.Options, GiftUi.OptionLabels, Gifts.controller().current(), function(id)
                task.spawn(function()
                    if not Gifts.controller().choose(id) and Gifts.rowShowing() then ctx.open("settings") end
                end)
            end)
            Gifts.refresh(function() if Gifts.rowShowing() then ctx.open("settings") end end)
        end
    end
    -- BD-374: the keys (or phone controls) in short lines, from the real input code
    subHeading(page, "Keys")
    local lines = require(Shared:WaitForChild("FtueP1")).controlsLines(game:GetService("UserInputService").TouchEnabled, Config.CombatEnabled == true)
    for i, line in lines do note(page, "ControlsLine" .. i, line) end
end

local function drawChat(page: Instance, ctx: any)
    local s = Model.get()
    subHeading(page, "News")
    choiceRow(page, ctx, "Rare spawns", Model.ChatRareMins, Model.ChatRareLabels, s.chatRareMin, function(id) Model.set("chatRareMin", id) end, function(chip, id)
        if id == "secret" then
            local word = chip:FindFirstChild("Word")
            if word and word:IsA("TextLabel") then V2.secretStyle(word) end
        end
    end)
    toggleRow(page, ctx, "Weather news", s.chatWeather, function() Model.set("chatWeather", not Model.get().chatWeather) end)
    subHeading(page, "People")
    toggleRow(page, ctx, "Others' catches", s.chatCatches, function() Model.set("chatCatches", not Model.get().chatCatches) end)
end

local function drawMore(page: Instance, ctx: any, codes: boolean, tell: boolean)
    local player = game:GetService("Players").LocalPlayer
    local function ask(attribute: string)
        if ctx.close then ctx.close() end
        player:SetAttribute(attribute, os.clock()) -- the panel (GiftsPanel / FeedbackClient) watches this
    end
    if codes then
        local b: TextButton = Kit.Button(page, "Button_Codes", "blue", "CODES", 24)
        b.Size, b.LayoutOrder = UDim2.new(1, -12, 0, BTN), nextOrder()
        b.Activated:Connect(function() ask("OpenCodesAt") end)
    end
    if tell then
        local b: TextButton = Kit.Button(page, "Button_TellUs", "purple", "TELL US!", 24)
        b.Size, b.LayoutOrder = UDim2.new(1, -12, 0, BTN), nextOrder()
        b.Activated:Connect(function() ask("OpenFeedbackAt") end)
    end
end

-- ---------------------------------------------------------------- build
-- body = the 824 x 402 settings body; hooks = {tab() -> string, setGroup(id), setLab(bool), extras() -> (codes, tell)}. Returns the open group
-- id; "help" tells SmallScreens to draw the Help content into helpHost().
function V2.build(body: Instance, ctx: any, hooks: any): string
    fitMetrics()
    order = 0
    local codes, tell = hooks.extras()
    local ids = V2.groups(codes, tell)
    local group: string = hooks.tab()
    if not table.find(ids, group) then group = "sound" hooks.setGroup(group) end
    local z = if body:IsA("GuiObject") then body.ZIndex else 1

    local rail = Instance.new("ScrollingFrame")
    rail.Name, rail.BackgroundTransparency, rail.BorderSizePixel, rail.Active = "Rail", 1, 0, true
    rail.Position, rail.Size, rail.ZIndex = UDim2.fromOffset(0, 0), UDim2.fromOffset(RAIL_W, BODY_H), z + 1
    rail.ScrollBarThickness, rail.ScrollingDirection, rail.AutomaticCanvasSize, rail.CanvasSize = 6, Enum.ScrollingDirection.Y, Enum.AutomaticSize.Y, UDim2.new()
    rail.Parent = body
    local railList = Instance.new("UIListLayout")
    railList.SortOrder, railList.Padding = Enum.SortOrder.LayoutOrder, UDim.new(0, 8)
    railList.Parent = rail
    for i, id in ids do
        local tab: TextButton = Kit.Tab(rail, "Tab_" .. id, Model.GroupLabels[id], id == group, 22)
        tab.Size, tab.LayoutOrder = UDim2.new(1, -10, 0, BTN), i
        tab.Activated:Connect(function() hooks.setGroup(id) ctx.open("settings") end)
    end

    if group == "help" then return group end -- SmallScreens draws the Help content into helpHost()
    local page = Instance.new("ScrollingFrame")
    page.Name, page.BackgroundTransparency, page.BorderSizePixel, page.Active = "Page_" .. group, 1, 0, true
    page.Position, page.Size, page.ZIndex = UDim2.fromOffset(PAGE_X, 0), UDim2.fromOffset(PAGE_W, BODY_H), z + 1
    page.ScrollBarThickness, page.ScrollingDirection, page.AutomaticCanvasSize, page.CanvasSize = 8, Enum.ScrollingDirection.Y, Enum.AutomaticSize.Y, UDim2.new()
    page.Parent = body
    local list = Instance.new("UIListLayout")
    list.SortOrder, list.Padding = Enum.SortOrder.LayoutOrder, UDim.new(0, 8)
    list.Parent = page
    local pad = Instance.new("UIPadding")
    pad.PaddingBottom = UDim.new(0, 10)
    pad.Parent = page
    if group == "sound" then drawSound(page, ctx, hooks)
    elseif group == "look" then drawLook(page, ctx)
    elseif group == "controls" then drawControls(page, ctx)
    elseif group == "chat" then drawChat(page, ctx)
    elseif group == "more" then drawMore(page, ctx, codes, tell) end
    -- a tap redraws the page: keep the scroll place
    local saved = scrollMemory[group] or 0
    if saved > 0 then task.defer(function() if page.Parent then page.CanvasPosition = Vector2.new(0, saved) end end) end
    page:GetPropertyChangedSignal("CanvasPosition"):Connect(function() scrollMemory[group] = page.CanvasPosition.Y end)
    return group
end

-- The Help group's content is drawn by SmallScreens in 824 px design coordinates: a host to the right of the rail, scaled to fit.
function V2.helpHost(body: Instance): Instance
    local host = Instance.new("Frame")
    host.Name, host.BackgroundTransparency, host.BorderSizePixel = "HelpHost", 1, 0
    host.Position, host.Size = UDim2.fromOffset(PAGE_X, 0), UDim2.fromOffset(824, BODY_H)
    host.ZIndex = if body:IsA("GuiObject") then body.ZIndex + 1 else 1
    local fit = Instance.new("UIScale")
    fit.Scale = PAGE_W / 824
    fit.Parent = host
    host.Parent = body
    return host
end

return V2
