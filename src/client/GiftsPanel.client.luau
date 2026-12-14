--!strict
-- BD-1233 (docs/242 gap 18): the Gifts button with the code box and the group gift chest. ONLY while Config.CodesEnabled is on (playtest profile):
-- otherwise this script returns on its first lines. The client sends WORDS only (what the player typed, or "open the chest") through the
-- CodeAction remote; the SERVER (CodeService) checks the code table, the group and the one-use token and answers in kid words, shown here.
-- Style: a cream panel with an ink outline (style tile R1), chunky tags (Chip.apply), FredokaOne, text at least 14 px, buttons at least 44 px.
-- Placement: the button sits on the right edge, under the top bar, and hides while another menu window is open.
-- BD-1458: with Config.MenuManagerEnabled the open panel is a managed menu (a tap outside closes it, the HUD hides; Shared/MenuManagerRules.giftsState).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
if Config.CodesEnabled ~= true then return end

local Players = game:GetService("Players")
local Chip = require(Shared:WaitForChild("ChipStyle"))
local Theme = require(Shared:WaitForChild("UITheme")) :: any
local remote = (ReplicatedStorage:WaitForChild("BeDinoRemotes", 60) :: Folder):WaitForChild("CodeAction", 60)
if not (remote and remote:IsA("RemoteFunction")) then return end

local player = Players.LocalPlayer
local function rgb(t: {number}): Color3 return Color3.fromRGB(t[1], t[2], t[3]) end
local CREAM, INK, LINE = rgb({255, 247, 227}), rgb({58, 47, 30}), Theme.Colors.outline -- the style tile cream panel and ink (the kit panel and value tones), the shared dark outline
local GREEN, GOLD = Theme.Colors.accent, Theme.Colors.gold

local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "GiftsGui", false, 6
gui.Parent = player:WaitForChild("PlayerGui")

local function text(parent: Instance, name: string, words: string, size: number, color: Color3): TextLabel
    local label = Instance.new("TextLabel")
    label.Name, label.BackgroundTransparency, label.Text, label.Font = name, 1, words, Enum.Font.FredokaOne
    label.TextSize, label.TextColor3, label.TextWrapped = size, color, true
    label.Parent = parent
    return label
end

local function button(parent: Instance, name: string, words: string, fill: Color3, size: UDim2, position: UDim2): TextButton
    local b = Instance.new("TextButton")
    b.Name, b.Size, b.Position, b.Text, b.AutoButtonColor = name, size, position, words, true
    b.Font, b.TextSize, b.TextColor3 = Enum.Font.FredokaOne, 20, Color3.new(1, 1, 1)
    b.TextStrokeTransparency, b.TextStrokeColor3 = 0, Theme.Colors.outline
    Chip.apply(b, fill)
    b.Parent = parent
    return b
end

-- The Gifts button: right edge, under the crystals plate and the friend chip slot (44 px target).
-- BD-1237 (docs/240 R3): with Config.MenusCohesionEnabled the HUD button is the kit grey (gold is a rarity colour and CHOMP / Explore is the one green)
local open = button(gui, "GiftsButton", "Codes", if (Config :: any).MenusCohesionEnabled == true then Color3.fromRGB(128, 142, 158) else GOLD, UDim2.fromOffset(110, 44), UDim2.new(1, -128, 0, 162)) -- under the crystals plate and the friend chip
-- BD-1479 (HUD v3): a small kit chip beside Tell us! in the top corner (docs/267 outline + gradient)
if (Config :: any).HudV3InventoryEnabled == true and (Config :: any).RunHudV3Enabled == true then require(Shared:WaitForChild("UiKit")).chip(open, "Codes", 16) end

-- BD-1458 (Config.MenuManagerEnabled only; nil = flag off): the cover behind the open panel, a tap on it closes the panel (as every menu)
local Manager = if Config.MenuManagerEnabled == true then require(Shared:WaitForChild("MenuManagerRules")) else nil
local cover: TextButton? = nil
if Manager then
    local c = Instance.new("TextButton")
    c.Name, c.Text, c.AutoButtonColor, c.BorderSizePixel = "GiftsCover", "", false, 0
    c.Size, c.BackgroundColor3, c.BackgroundTransparency, c.ZIndex, c.Visible = UDim2.fromScale(1, 1), Color3.new(0, 0, 0), Manager.GiftsCover, 0, false
    -- BD-1463 (Studio QA 2026-12-11): the gui keeps the top-bar inset, so the dim stopped 58 px under the top edge; the cover reaches up over it
    local inset = game:GetService("GuiService"):GetGuiInset()
    c.Position, c.Size = UDim2.fromOffset(0, -inset.Y), UDim2.new(1, 0, 1, inset.Y)
    c.Parent = gui
    cover = c
end

-- The panel: centred, cream with an ink outline.
-- BD-1525 (Config.KitMenusV2Enabled, off by default): the panel is the kit window of the owner-reviewed Studio mock (client/CodesTellUsKit:
-- blue header, code box, Redeem!, answer line). Same remote, same words from the server. Flag off: the cream panel below, unchanged.
local KIT = Config.KitMenusV2Enabled == true
local panel: any, close: any, box: any, redeem: any, chest: any, answer: any, groupTitle: any, groupLine: any
if KIT then
    local parts = require(script.Parent:WaitForChild("CodesTellUsKit")).buildCodes(gui)
    panel, close, box, redeem, chest, answer = parts.panel, parts.close, parts.box, parts.redeem, parts.chest, parts.answer
    groupTitle, groupLine = parts.groupTitle, parts.groupLine
else
    panel = Instance.new("Frame")
    panel.Name, panel.AnchorPoint, panel.Position, panel.Size = "GiftsPanel", Vector2.new(.5, .5), UDim2.fromScale(.5, .5), UDim2.fromOffset(360, 330)
    panel.BackgroundColor3, panel.Visible = CREAM, false
    Chip.apply(panel, CREAM, LINE)
    panel.Parent = gui
    local title = text(panel, "Title", "Gifts", 28, INK)
    title.Size, title.Position = UDim2.new(1, -60, 0, 40), UDim2.fromOffset(16, 10)
    title.TextXAlignment = Enum.TextXAlignment.Left
    close = button(panel, "Close", "X", Theme.Colors.red, UDim2.fromOffset(44, 44), UDim2.new(1, -54, 0, 8))

    local codeTitle = text(panel, "CodeTitle", "Got a code?", 20, INK)
    codeTitle.Size, codeTitle.Position = UDim2.new(1, -32, 0, 26), UDim2.fromOffset(16, 58)
    codeTitle.TextXAlignment = Enum.TextXAlignment.Left
    box = Instance.new("TextBox")
    box.Name, box.Size, box.Position = "CodeBox", UDim2.new(1, -150, 0, 44), UDim2.fromOffset(16, 88)
    box.Font, box.TextSize, box.Text, box.PlaceholderText, box.ClearTextOnFocus = Enum.Font.FredokaOne, 20, "", "Type it here", false
    box.TextColor3, box.PlaceholderColor3, box.BackgroundColor3 = INK, Color3.fromRGB(150, 140, 120), Color3.new(1, 1, 1)
    Chip.apply(box, Color3.new(1, 1, 1), LINE)
    box.Parent = panel
    redeem = button(panel, "Redeem", "GO", GREEN, UDim2.fromOffset(110, 44), UDim2.new(1, -126, 0, 88))

    groupTitle = text(panel, "GroupTitle", "Group gift", 20, INK)
    groupTitle.Size, groupTitle.Position = UDim2.new(1, -32, 0, 26), UDim2.fromOffset(16, 150)
    groupTitle.TextXAlignment = Enum.TextXAlignment.Left
    groupLine = text(panel, "GroupLine", "", 16, INK)
    groupLine.Size, groupLine.Position = UDim2.new(1, -32, 0, 40), UDim2.fromOffset(16, 176)
    groupLine.TextXAlignment = Enum.TextXAlignment.Left
    chest = button(panel, "OpenChest", "Open", GOLD, UDim2.fromOffset(140, 44), UDim2.fromOffset(16, 220))

    answer = text(panel, "Answer", "", 18, INK)
    answer.Size, answer.Position = UDim2.new(1, -32, 0, 44), UDim2.new(0, 16, 1, -56)
end
-- a word on the Open button: the old button carries it as its Text, a kit button as its "Word" label
local function chestWords(words: string)
    local w = if KIT then chest:FindFirstChild("Word") else nil
    if w then w.Text = words else chest.Text = words end
end

local busy = false
local function ask(request: any): any
    if busy then return nil end
    busy = true
    local ok, result = pcall(function() return (remote :: RemoteFunction):InvokeServer(request) end)
    busy = false
    return if ok and type(result) == "table" then result else nil
end

local function show(result: any)
    if KIT then
        local Kit = require(script.Parent:WaitForChild("CodesTellUsKit"))
        if result == nil then Kit.say(answer, "Please wait a moment.", false) return end
        Kit.say(answer, if type(result.text) == "string" and #result.text <= 60 then result.text else "", result.ok == true)
        return
    end
    if result == nil then answer.Text = "Please wait a moment." return end
    answer.Text = if type(result.text) == "string" and #result.text <= 60 then result.text else ""
    answer.TextColor3 = if result.ok == true then Color3.fromRGB(46, 140, 40) else INK
end

local function loadInfo()
    local info = ask({action = "info"})
    local hasGroup = info ~= nil and info.group == true
    groupTitle.Visible, groupLine.Visible, chest.Visible = hasGroup, hasGroup, hasGroup
    if KIT then panel.Size = UDim2.fromOffset(380, if hasGroup then 400 else 280) -- BD-1525: the kit window, short without the chest
    else panel.Size = UDim2.fromOffset(360, if hasGroup then 330 else 200) end -- no group id yet: a short panel without the empty chest space
    if hasGroup and info then
        local n = if type(info.groupCrystals) == "number" then info.groupCrystals else 0
        groupLine.Text = if info.groupDone == true then "You opened it already!" else string.format("Join our group, then open it for %d crystals!", n)
        chestWords(if info.groupDone == true then "Opened" else "Open")
    end
end

require(Shared:WaitForChild("UiKit")).popOnShow(panel) -- BD-1517: the kit pop + open sound (MotionPresetsEnabled)
open.Activated:Connect(function()
    panel.Visible = not panel.Visible
    answer.Text = ""
    if panel.Visible then loadInfo() end
end)
close.Activated:Connect(function() panel.Visible = false end)
local function tryCode()
    if box.Text == "" then return end
    show(ask({action = "code", text = string.sub(box.Text, 1, 64)}))
end
redeem.Activated:Connect(tryCode)
box.FocusLost:Connect(function(enter: boolean) if enter then tryCode() end end)
chest.Activated:Connect(function()
    show(ask({action = "group"}))
    loadInfo()
end)

-- Hide the button while another menu window is open or a run is going (the panel stays a calm, between-runs thing).
local ui: Instance? = nil
local function refresh()
    local u = ui
    local screen = if u then u:GetAttribute("Screen") else nil
    local character = player.Character
    local running = character ~= nil and character:GetAttribute("RunState") == "Active"
    local allowed = (screen == nil or screen == "") and not running
    -- BD-1486 (LEAD gate on #833): with HUD v3 Codes is a row in Settings (docs/267 s12), not a HUD chip; the panel itself is unchanged
    local inSettings = u ~= nil and u:GetAttribute("HudChipsInSettings") == true
    player:SetAttribute("CodesAvailable", not running)
    -- (BD-1521: the Settings row now exists in a run too; Codes stay a between-runs thing, so a run still closes the panel)
    if running or (not allowed and not inSettings) then panel.Visible = false end
    open.Visible = allowed and (Manager == nil or Manager.giftsState(true, panel.Visible).button) and not inSettings -- BD-1458: hidden with the HUD while the panel is open
end
-- BD-1486: Settings' "Codes" row asks for the panel (SettingsMenu sets OpenCodesAt after closing itself)
player:GetAttributeChangedSignal("OpenCodesAt"):Connect(function()
    panel.Visible = true
    answer.Text = ""
    loadInfo()
end)
-- BD-1458 (Config.MenuManagerEnabled): the panel is a menu like the others: the cover behind it closes it on a tap, the HUD veil is held
-- while it is open (MenuManager.acquire, shared with the other menus) and the Codes button hides. Flag off: no cover, no veil (the old panel).
if Manager and cover then
    local rules, coverButton = Manager, cover :: TextButton
    local release: (() -> ())? = nil
    local function sync()
        local state = rules.giftsState(true, panel.Visible)
        coverButton.Visible = state.cover
        if state.veil and release == nil then
            local u = player:WaitForChild("PlayerGui"):FindFirstChild("BeDinoUI")
            if u and u:IsA("ScreenGui") then release = require(script.Parent:WaitForChild("MenuManager")).acquire(u) end
        elseif not state.veil and release then
            local r = release
            release = nil
            r()
        end
        refresh()
    end
    coverButton.Activated:Connect(function() panel.Visible = false end)
    panel:GetPropertyChangedSignal("Visible"):Connect(sync)
    sync()
end
local function watchCharacter(character: Model)
    character:GetAttributeChangedSignal("RunState"):Connect(refresh)
    refresh()
end
if player.Character then watchCharacter(player.Character) end
player.CharacterAdded:Connect(watchCharacter)
task.spawn(function()
    ui = player:WaitForChild("PlayerGui"):WaitForChild("BeDinoUI", 60)
    local u = ui
    if u then
        u:GetAttributeChangedSignal("Screen"):Connect(refresh)
        u:GetAttributeChangedSignal("HudChipsInSettings"):Connect(refresh)
    end
    refresh()
    -- BD-1241 (docs/240 R8): with MenusCohesionEnabled the button keeps clear of the HUD pieces BeDinoUI publishes (the weather chip moves up on
    -- short canvases and sat under Codes at 1274 x 481). Flag off: the old fixed spot.
    if u and Config.MenusCohesionEnabled == true then
        local Spot = require(Shared:WaitForChild("CodesButtonSpot"))
        local function place()
            local size = gui.AbsoluteSize
            if size.X <= 0 or size.Y <= 0 then return end
            local chip = u:GetAttribute("PhoneHudCodesSpot") -- BD-1258 (owner 2026-11-21): the phone HUD's chip row, top-left, when it fits
            if typeof(chip) == "Rect" then
                open.Position, open.Size = UDim2.fromOffset(chip.Min.X, chip.Min.Y), UDim2.fromOffset(chip.Width, chip.Height)
                return
            end
            open.Size = UDim2.fromOffset(110, 44)
            local blockers, hard, core = {}, {}, {}
            for name, value in u:GetAttributes() do
                if Spot.isBlockerName(name) then -- BD-1454: also the phone HUD's PhoneHud_<piece> rects (the right tiles, SHOP / DINOS)
                    local r = Spot.fromAttribute(value)
                    if r then
                        table.insert(blockers, r)
                        if not Spot.isSoftBlockerName(name) then table.insert(hard, r) end -- BD-1461: never on a tile to dodge the open Tasks list
                        if Spot.isCoreBlockerName(name) then table.insert(core, r) end -- BD-1461: nor to dodge a stale desktop rect
                    end
                end
            end
            local r = Spot.place({x = size.X - 128, y = 162, w = 110, h = 44}, blockers, size.X, size.Y, hard, core)
            open.Position = UDim2.fromOffset(r.x, r.y)
        end
        u.AttributeChanged:Connect(function(name: string) if Spot.isBlockerName(name) or name == "PhoneHudCodesSpot" then place() end end)
        gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
        place()
    end
end)
