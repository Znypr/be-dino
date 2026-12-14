--!strict
-- Playtest feedback button (docs/128), behind Config.PlaytestFeedbackEnabled (default false). Own ScreenGui and module so
-- Bootstrap.client.luau (local limit) is untouched. A small "Tell us!" button (48 px high, above the 44 px touch
-- minimum) opens three emoji ratings (Fun / Hard / Looks) and an optional short text box. BD-507: its spot comes from
-- TouchLayout.feedback, published by Bootstrap as the BeDinoUI FeedbackRect attribute, so it never covers the egg plate. The server filters the text and
-- rate-limits; this script only sends {fun, level, looks, text}. Copy follows docs/72: short, plain, no jargon.
-- PLACEHOLDER art: plain text and emoji only; final icons are a separate art task (docs/72).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
if (Config :: any).PlaytestFeedbackEnabled ~= true then return end
local Rules = require(Shared:WaitForChild("PlaytestFeedback"))
local PhoneScale = require(Shared:WaitForChild("PhoneScale"))

local folder = ReplicatedStorage:WaitForChild("BeDinoRemotes", 15)
local remote = if folder then folder:WaitForChild("PlaytestFeedback", 15) else nil
if not remote or not remote:IsA("RemoteEvent") then return end

local player = Players.LocalPlayer
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "PlaytestFeedback", false, 40
gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets -- same pixel space as BeDinoUI (BD-054), so FeedbackRect lines up
gui.Parent = player:WaitForChild("PlayerGui")

local function make(class: string, parent: Instance, name: string, size: UDim2, pos: UDim2): any
    local o = Instance.new(class)
    o.Name, o.Size, o.Position = name, size, pos
    o.Parent = parent
    return o
end
local function round(o: Instance, r: number)
    local c = Instance.new("UICorner") c.CornerRadius = UDim.new(0, r) c.Parent = o
end
local function style(b: any, text: string, fill: Color3, textSize: number)
    b.Text, b.BackgroundColor3, b.TextColor3, b.TextSize = text, fill, Color3.new(1, 1, 1), textSize
    b.Font, b.AutoButtonColor = Enum.Font.FredokaOne, true
    round(b, 10)
end

local PANEL, CARD, ACCENT = Color3.fromRGB(42, 40, 53), Color3.fromRGB(61, 58, 73), Color3.fromRGB(93, 237, 31)

-- BD-507 / BD-524: ONE function, pin(), owns the button's Position and Size. Every other part of this script (the run-end watcher, respawn, the
-- toasts) only touches Visible. pin() runs on the FeedbackRect attribute, whenever something else moves the button, whenever Visible flips
-- (a run ended, a respawn), and whenever the egg plate moves; a last check nudges the button above the real EggsPlate if the two ever overlap.
-- First position (before Bootstrap publishes the layout) = straight above the egg plate, the desktop rule.
local FALLBACK_POS, FALLBACK_SIZE = UDim2.new(0, 18, 1, -138), UDim2.fromOffset(120, 48)
local open = make("TextButton", gui, "TellUsButton", FALLBACK_SIZE, FALLBACK_POS)
style(open, "Tell us!", if (Config :: any).MenusCohesionEnabled == true then Color3.fromRGB(128, 142, 158) else Color3.fromRGB(194, 86, 255), 24) -- BD-1237 (docs/240 R3): grey with the flag, purple is a rarity colour
if (Config :: any).MenusCohesionEnabled == true then open.TextStrokeTransparency, open.TextStrokeColor3 = 0, Color3.fromRGB(13, 15, 20) end -- R2: white with an ink outline on colour
-- BD-1479 (HUD v3): a small kit chip in the top corner (docs/267 outline + gradient), not the flat grey pill
if (Config :: any).HudV3InventoryEnabled == true and (Config :: any).RunHudV3Enabled == true then require(Shared:WaitForChild("UiKit")).chip(open, "Tell us!", 16) end
local uiRoot: Instance? = nil
local function pin()
    local phone = if uiRoot then uiRoot:GetAttribute("PhoneHudFeedbackRect") else nil -- BD-1258: the phone HUD's spot under DINOS wins (flag on only)
    local r = if typeof(phone) == "Rect" then phone elseif uiRoot then uiRoot:GetAttribute("FeedbackRect") else nil
    local pos, size = FALLBACK_POS, FALLBACK_SIZE
    if typeof(r) == "Rect" then pos, size = UDim2.fromOffset(r.Min.X, r.Min.Y), UDim2.fromOffset(r.Width, r.Height) end
    local plate = if uiRoot and typeof(phone) ~= "Rect" then uiRoot:FindFirstChild("EggsPlate", true) else nil
    if plate and plate:IsA("GuiObject") and plate.AbsoluteSize.X > 0 then
        -- Safety net: resolve the target spot to pixels; if it still touches the real egg plate, sit just above the plate instead.
        local space = gui.AbsoluteSize
        local x, y = pos.X.Scale * space.X + pos.X.Offset, pos.Y.Scale * space.Y + pos.Y.Offset
        local w, h = size.X.Offset, size.Y.Offset
        local pa, pb = plate.AbsolutePosition - gui.AbsolutePosition, plate.AbsoluteSize
        if x < pa.X + pb.X and pa.X < x + w and y < pa.Y + pb.Y and pa.Y < y + h then
            pos = UDim2.fromOffset(x, math.max(0, pa.Y - 6 - h))
        end
    end
    open.Position, open.Size = pos, size -- equal values fire no change event, so the guards below cannot loop
end
open:GetPropertyChangedSignal("Position"):Connect(pin)
open:GetPropertyChangedSignal("Visible"):Connect(pin)
task.spawn(function()
    local ui = player:WaitForChild("PlayerGui"):WaitForChild("BeDinoUI", 30)
    if not ui then return end
    uiRoot = ui
    ui:GetAttributeChangedSignal("FeedbackRect"):Connect(pin)
    ui:GetAttributeChangedSignal("PhoneHudFeedbackRect"):Connect(pin)
    local function hookPlate(plate: Instance)
        if plate.Name ~= "EggsPlate" or not plate:IsA("GuiObject") then return end
        plate:GetPropertyChangedSignal("AbsolutePosition"):Connect(pin)
        plate:GetPropertyChangedSignal("AbsoluteSize"):Connect(pin)
    end
    local existing = ui:FindFirstChild("EggsPlate", true)
    if existing then hookPlate(existing) end
    ui.DescendantAdded:Connect(hookPlate)
    pin()
end)
open.Visible = false -- BD-441: hidden until the first run has ended (Rules.showButton)

-- BD-1525 (Config.KitMenusV2Enabled, off by default): the panel is the kit window of the owner-reviewed Studio mock (client/CodesTellUsKit:
-- purple header, 3 questions x 3 answers, a 140-letter box with its counter, Send!). Same remote, same payload, same server limits.
-- Flag off: the dark panel with faces below, unchanged.
local KIT = (Config :: any).KitMenusV2Enabled == true
local KitMod: any = if KIT then require(script.Parent:WaitForChild("CodesTellUsKit")) else nil
local choice = {fun = 0, level = 0, looks = 0}
local panel: any, box: any, status: any, send: any, close: any
if KitMod then
    local parts = KitMod.buildTellUs(gui, function(key: string, n: number) choice[key] = n end)
    panel, box, status, send, close = parts.panel, parts.box, parts.status, parts.send, parts.close
else
    panel = make("Frame", gui, "FeedbackPanel", UDim2.fromOffset(420, 330), UDim2.new(0.5, -210, 0.5, -165))
    panel.BackgroundColor3, panel.Visible = PANEL, false
    round(panel, 14)

    local rows = {
        {key = "fun", label = "Fun?", faces = {"😞", "🙂", "😍"}},
        {key = "level", label = "Hard?", faces = {"😴", "🙂", "😰"}},
        {key = "looks", label = "Looks?", faces = {"😞", "🙂", "😍"}},
    }
    local faceButtons: {[string]: {any}} = {}
    for i, row in rows do
        local y = 12 + (i - 1) * 60
        local l = make("TextLabel", panel, "Label_" .. row.key, UDim2.fromOffset(100, 48), UDim2.fromOffset(12, y))
        l.BackgroundTransparency, l.Text, l.TextColor3, l.TextSize, l.Font = 1, row.label, Color3.new(1, 1, 1), 24, Enum.Font.FredokaOne
        l.TextXAlignment = Enum.TextXAlignment.Left
        faceButtons[row.key] = {}
        for n, face in row.faces do
            local b = make("TextButton", panel, "Face_" .. row.key .. "_" .. n, UDim2.fromOffset(88, 48), UDim2.fromOffset(120 + (n - 1) * 96, y))
            style(b, face, CARD, 28)
            faceButtons[row.key][n] = b
            b.Activated:Connect(function()
                choice[row.key] = n
                for m, other in faceButtons[row.key] do other.BackgroundColor3 = if m == n then ACCENT else CARD end
            end)
        end
    end

    box = make("TextBox", panel, "FeedbackText", UDim2.fromOffset(396, 48), UDim2.fromOffset(12, 192))
    box.BackgroundColor3, box.TextColor3, box.PlaceholderText = CARD, Color3.new(1, 1, 1), "Tell us more (optional)"
    box.PlaceholderColor3, box.TextSize, box.Font, box.Text = Color3.fromRGB(190, 190, 200), 20, Enum.Font.FredokaOne, ""
    box.ClearTextOnFocus, box.TextXAlignment = false, Enum.TextXAlignment.Left
    box.MaxVisibleGraphemes = Rules.MaxTextLength
    round(box, 10)

    status = make("TextLabel", panel, "FeedbackStatus", UDim2.fromOffset(396, 28), UDim2.fromOffset(12, 246))
    status.BackgroundTransparency, status.Text, status.TextColor3, status.TextSize, status.Font = 1, "", Color3.fromRGB(255, 210, 43), 20, Enum.Font.FredokaOne

    send = make("TextButton", panel, "FeedbackSend", UDim2.fromOffset(190, 48), UDim2.fromOffset(12, 276))
    style(send, "SEND", ACCENT, 24)
    send.TextColor3 = Color3.fromRGB(13, 15, 20)
    close = make("TextButton", panel, "FeedbackClose", UDim2.fromOffset(190, 48), UDim2.fromOffset(218, 276))
    style(close, "CLOSE", CARD, 24)
end
-- a result line: the kit window shows it in kit words (green for the thanks), the old panel keeps its yellow
local function say(words: string, good: boolean?)
    if KitMod then KitMod.say(status, words, good == true) else status.Text = words end
end
-- BD-1525: a tap outside closes the kit window (no dim: the world stays), and with the screen manager on the HUD veil is held while it is open
if KitMod then
    local cover = require(Shared:WaitForChild("UiKit")).Cover(gui, "FeedbackCover", true) :: TextButton
    cover.Visible = false
    local release: (() -> ())? = nil
    panel:GetPropertyChangedSignal("Visible"):Connect(function()
        cover.Visible = panel.Visible
        if panel.Visible and release == nil and (Config :: any).MenuManagerEnabled == true then
            local u = player:WaitForChild("PlayerGui"):FindFirstChild("BeDinoUI")
            if u and u:IsA("ScreenGui") then release = require(script.Parent:WaitForChild("MenuManager")).acquire(u) end
        elseif not panel.Visible and release then
            local r = release
            release = nil
            r()
        end
    end)
    cover.Activated:Connect(function() panel.Visible = false end)
end

-- BD-538: on a phone-landscape canvas the button is hidden while a game menu is open (the ModalScrim of BeDinoUI, like the Admin button), because it
-- covered the lower-left of the menu (the egg card's chips). Both inputs re-run refresh() below when they change.
-- BD-1130: MenuWatch also sees the Fusion menu (its own ScreenGui, made on first use), which the old one-time scrim look-up never did (picture 440).
local menuWatch: any = nil
local function menuOpen(): boolean
    return menuWatch ~= nil and menuWatch.scrimOpen()
end
local function fusionOpen(): boolean
    return menuWatch ~= nil and menuWatch.fusionOpen()
end
local function compactCanvas(): boolean
    local height = if uiRoot then (uiRoot :: any).AbsoluteSize.Y else 0
    return height > 0 and PhoneScale.isCompact(height)
end

-- BD-441: watch the character's RunState. Active then anything else = a run ended. Own state, no Bootstrap locals.
do
    local Ftue = require(Shared:WaitForChild("FtueRules"))
    local PrivateState = require(script.Parent:WaitForChild("PrivateState"))
    local sawActive, sawRunEnd = false, false
    local function refresh()
        local c = player.Character
        local active = c ~= nil and c:GetAttribute("RunState") == "Active"
        if active then sawActive = true elseif sawActive then sawRunEnd = true end
        local okJson, decoded = pcall(function() return game:GetService("HttpService"):JSONDecode(PrivateState.str("CollectionJson", "{}")) end)
        local found = Ftue.hasFoundEgg({activeEggs = PrivateState.get("ActiveChestCount"), waitingEggs = PrivateState.get("QueuedEggsWaiting"),
            lastRunEggs = PrivateState.get("LastRunEggCount"), copies = Ftue.collectionCopies(if okJson then decoded else {})})
        local shown = Rules.showButton({sawRunEnd = sawRunEnd, foundEgg = found, runActive = active, menuOpen = menuOpen(), compact = compactCanvas(), fusionOpen = fusionOpen()})
            and not (active and (Config :: any).RunHudV3Enabled == true) -- BD-1467: in a run the dino card owns the top-left corner; Tell us waits for home
        -- BD-1486 (LEAD gate on #833): with HUD v3 "Tell us!" is a row in Settings (docs/267 s12), not a HUD chip
        local inSettings = uiRoot ~= nil and (uiRoot :: any):GetAttribute("HudChipsInSettings") == true
        player:SetAttribute("FeedbackAvailable", Rules.showButton({sawRunEnd = sawRunEnd, foundEgg = found, runActive = active, menuOpen = false, compact = false, fusionOpen = false}))
        open.Visible = shown and not inSettings
        if not shown and not inSettings then panel.Visible = false end
    end
    local function watch(c: Model)
        c:GetAttributeChangedSignal("RunState"):Connect(refresh)
        refresh()
    end
    player.CharacterAdded:Connect(watch)
    if player.Character then watch(player.Character) end
    for _, name in {"CollectionJson", "ActiveChestCount", "QueuedEggsWaiting", "LastRunEggCount"} do PrivateState.onChanged(name, refresh) end
    refresh()
    menuWatch = require(script.Parent:WaitForChild("MenuWatch")).watch(player:WaitForChild("PlayerGui"), refresh)
    task.spawn(function()
        local ui = player:WaitForChild("PlayerGui"):WaitForChild("BeDinoUI", 30)
        if not ui then return end
        local root: any = ui
        root:GetPropertyChangedSignal("AbsoluteSize"):Connect(refresh)
        root:GetAttributeChangedSignal("HudChipsInSettings"):Connect(refresh)
        refresh()
    end)
end
-- BD-1486: Settings' "Tell us!" row asks for the panel (SettingsMenu sets OpenFeedbackAt after closing itself)
player:GetAttributeChangedSignal("OpenFeedbackAt"):Connect(function() status.Text = "" panel.Visible = true end)

require(Shared:WaitForChild("UiKit")).popOnShow(panel) -- BD-1517: the kit pop + open sound (MotionPresetsEnabled)
open.Activated:Connect(function() status.Text = "" panel.Visible = not panel.Visible end)
close.Activated:Connect(function() panel.Visible = false end)
send.Activated:Connect(function()
    if choice.fun == 0 and choice.level == 0 and choice.looks == 0 and box.Text == "" then
        say(if KitMod then KitMod.Words.pickFirst else "Pick a face first!")
        return
    end
    remote:FireServer({fun = choice.fun, level = choice.level, looks = choice.looks, text = string.sub(box.Text, 1, Rules.MaxTextLength * 4)})
end)
remote.OnClientEvent:Connect(function(result: any)
    if result == "ok" then
        say("Thank you!", true)
        box.Text = ""
        task.delay(1.2, function() panel.Visible = false end)
    elseif result == "wait" then
        say("Try again in a little while")
    elseif result == "limit" then
        say("Thanks! That is all for today")
    end
end)
