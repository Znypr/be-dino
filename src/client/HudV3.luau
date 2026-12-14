--!strict
-- BD-1479 HUD v3 (Config.HudV3InventoryEnabled, on top of the HUD v2 run HUD; OWNER 2026-12-11 with the Ride a Dino frame: "match closer hud
-- and ui to this reference ... also feature for adding money or other stuff, and directing to shop"). Required ONLY by client/PhoneHud while
-- the flag is on; flag off = never loaded, the HUD v2 exactly as before. PhoneHud still owns the adopted Bootstrap buttons (Shop, Index, EGG,
-- the gear, Home, Potions) and the stat rows; Shared/HudV3Rules moves them (layout) and this file draws the new pieces, all through
-- Shared/UiKit (docs/267 look, docs/268 step 0: no colour, outline, corner or font of its own, tools/verify_ui_kit.py):
--   * the green "+" on the size and crystals rows: the Shop's potions / crystals page (HudV3Rules.plusRoute; never a Robux prompt);
--   * the Music switch under Shop / Index (Steal an Egg's small switch): music off / back to your last level (SettingsModel, saved);
--   * the PAW square (the Dinos panel, client/DinosInventory; Q on a keyboard);
--   * the red "!" on Index (mirrors the Index's own new-pattern dot, IndexTabs);
--   * the hub hotbar: your dinos (the one you ride, favourites, the best earners) bottom centre, a tap or 1-5 rides that dino;
--   * the next biome and the next weather bottom right: an icon and "in 3 min", no plate.
-- Everything lives under PhoneHud's layer, so the MenuManager veil hides it while a menu is open. Client presentation only.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Rules = require(Shared:WaitForChild("HudV3Rules"))
local K = require(Shared:WaitForChild("UiKit"))
local Model = require(Shared:WaitForChild("SettingsModel"))
local Preview = require(Shared:WaitForChild("DinosaurPreview"))
local Biome = require(Shared:WaitForChild("BiomeRotation"))
local RunRules = require(Shared:WaitForChild("RunHudRules"))
local Icons = require(Shared:WaitForChild("UIIconAssets"))
local Slots = require(Shared:WaitForChild("AssetSlots"))
local Inventory = require(script.Parent:WaitForChild("DinosInventory"))
local Shop = require(script.Parent:WaitForChild("ShopScreens"))
-- BD-1532 (CardsV2Enabled): the hub hotbar shows the v2 dino cards (client/DinoCard) in 7 slots: 5 dinos (+ the cards you tapped into it in the
-- Dinos panel) and 2 egg slots (a tap opens Eggs). Flag off: DinoCard is never loaded and the 5 plain slots stay exactly as they were.
local cardsV2 = (Config :: any).CardsV2Enabled == true
local Card: any = if cardsV2 then require(script.Parent:WaitForChild("DinoCard")) else nil

local M = {}
local player = Players.LocalPlayer
local biomeOn = Biome.enabled(Config)
local ctx: any = nil
local lay: any = nil
local inRun = false
local ui: any = {}
local picks: {any} = {}

local function place(o: GuiObject, r: any)
    o.Position, o.Size = UDim2.fromOffset(math.floor(r.x + 0.5), math.floor(r.y + 0.5)), UDim2.fromOffset(math.floor(r.w + 0.5), math.floor(r.h + 0.5))
end
local OFF = {x = -2000, y = -2000, w = 1, h = 1}

-- The kit face of an adopted Bootstrap button (Shop = primary, Index = blue, EGG = egg, the gear = neutral, Home = primary, Potions = purple).
function M.skin(face: GuiObject, role: string)
    K.reskin(face, role)
end
-- BD-1486: PhoneHud's hub counter numbers in Steal an Egg's look (UiKit.counterLook: white, the money row green, the dark stroke)
function M.counterLook(number: TextLabel, money: boolean)
    K.counterLook(number, money)
end

-- ================================================================ the "+" routes
local function plus(stat: string)
    local route = Rules.plusRoute(stat)
    if not route then return end
    if require(script.Parent:WaitForChild("HubTravelClient")).press(route.travel, true) then return end
    Shop.openPage(route.tab, route.screen)
end

-- ================================================================ the Music switch
local lastMusic: number? = nil
local function paintMusic()
    local level = Model.get().music
    if Rules.musicOn(level) then lastMusic = level end
    if ui.switch then K.setToggle(ui.switch, Rules.musicOn(level)) end
end
local function toggleMusic()
    Model.set("music", Rules.musicToggle(Model.get().music, lastMusic))
    paintMusic()
end

-- ================================================================ the timers' icon (BD-1486)
-- The words are right-aligned in their row; the icon sits just left of where they start (TextBounds), so a short "in 40 s" keeps its icon close.
-- BD-1486 (OWNER 2026-12-13, Ride a Dino 09): each timer sits on the counters' dark plate, as wide as its icon + words, right-aligned to the
-- timers' box (the plate's right edge on the box's right edge).
local function alignTimer(frame: Frame, text: TextLabel)
    local tr = lay and lay.hud3 and lay.hud3.timers
    local icon = frame:FindFirstChild("Icon") :: ImageLabel?
    if not (tr and icon) then return end
    local pad, ig = tr.pad or 4, tr.iconGap or 6
    local words = math.min(math.ceil(text.TextBounds.X), tr.w - tr.icon - ig - 2 * pad)
    local w = pad + tr.icon + ig + words + pad
    local y = frame:GetAttribute("RowY")
    frame.Position = UDim2.fromOffset(tr.x + tr.w - w, if typeof(y) == "number" then y else frame.Position.Y.Offset)
    frame.Size = UDim2.fromOffset(w, tr.row)
    icon.Position = UDim2.fromOffset(pad, math.floor((tr.row - tr.icon) / 2))
    text.TextXAlignment = Enum.TextXAlignment.Left
    text.Position, text.Size = UDim2.fromOffset(pad + tr.icon + ig, 0), UDim2.fromOffset(words + 2, tr.row)
end
local function plateLook(frame: Frame)
    local plate = K.StatPlate(frame, "Plate") -- the HUD's dark see-through plate, under the icon and the words
    plate.ZIndex, plate.Size = frame.ZIndex, UDim2.fromScale(1, 1)
end

-- ================================================================ the hub hotbar
-- BD-1532: a v2 card brings its own border, so the slot's plate and ring step back while a card (or an egg picture) sits in it
local function platePlay(s: any, bare: boolean)
    local ring = s.button:FindFirstChildOfClass("UIStroke") :: UIStroke?
    if ring then ring.Enabled = not bare end
    s.button.BackgroundTransparency = if bare then 1 else s.plate
end
local function drawSlot(i: number)
    local s = ui.slots and ui.slots[i]
    if not (s and lay) then return end
    local egg = s.egg == true
    local e = if egg then nil else picks[i]
    local r = lay.hud3.hotbar[i]
    local key = if egg then "egg" elseif e then e.key .. "|" .. tostring(e.key == ui.equipped) else ""
    key ..= "|" .. tostring(r and r.w) .. "|" .. tostring(lay.text.slotName)
    if s.key == key then return end
    s.key = key
    for _, child in s.holder:GetChildren() do child:Destroy() end
    if egg then -- an egg slot (v2 only): the egg picture, a tap opens Eggs
        K.ring(s.button, "empty")
        platePlay(s, false)
        local pic = K.Icon(s.holder, "Egg", Icons.egg_green, s.holder.ZIndex + 1)
        if pic then pic.Position, pic.Size = UDim2.fromScale(0.12, 0.08), UDim2.fromScale(0.76, 0.76) end
        s.name.Text = "Eggs"
        K.size(s.name, lay.text.slotName)
        return
    end
    if e == nil then
        K.ring(s.button, "empty")
        if cardsV2 then platePlay(s, false) end
        s.name.Text = ""
        return
    end
    if cardsV2 then
        platePlay(s, true)
        local card = Card.build(s.holder, e, {name = "Card", small = true, selected = e.key == ui.equipped, nameSize = lay.text.slotName}) :: any
        card.Size = UDim2.fromScale(1, 1)
        s.name.Text = "" -- the card carries its own name
        return
    end
    K.ring(s.button, if e.key == ui.equipped then "equipped" else "rarity", e.rank)
    local view = Preview.add(s.holder, e.speciesId, e.stage)
    view.Position, view.Size, view.ZIndex = UDim2.new(), UDim2.fromScale(1, 1), s.holder.ZIndex + 1
    s.name.Text = Rules.shortName(e.name, 7)
    K.size(s.name, lay.text.slotName)
end
-- BD-1532: every modifier word on the hotbar's cards one size (the smallest any needs)
local function evenWords()
    if not (cardsV2 and ui.slots) then return end
    local roots = {}
    for _, s in ui.slots do table.insert(roots, s.holder) end
    Card.equalize(roots)
end
local function refreshHotbar()
    ui.equipped = Inventory.equippedKey()
    picks = Rules.hotbarPicks(Inventory.entries(), ui.equipped, if cardsV2 then Inventory.pins() else nil)
    for i = 1, #ui.slots do drawSlot(i) end
    evenWords()
end
local function rideSlot(i: number)
    if inRun then return end -- BD-1486: the hotbar stays in sight and usable while the Dinos panel is open (Ride a Dino 01)
    if i > #Rules.Keys then -- an egg slot (v2): the Eggs screen, like the Dinos panel's Eggs tab
        if require(script.Parent:WaitForChild("HubTravelClient")).press("eggs", true) then return end
        require(script.Parent:WaitForChild("ShopScreens")).openScreen("eggs")
        return
    end
    local e = picks[i]
    if e and e.key ~= ui.equipped then Inventory.ride(e) end
end

-- ================================================================ build
local function build(root: GuiObject)
    ui.plusSize = K.HitButton(root, "PlusSize", "primary", K.PlusWord, 22)
    ui.plusCrystals = K.HitButton(root, "PlusCrystals", "primary", K.PlusWord, 22)
    ui.plusSize.Activated:Connect(function() plus("size") end)
    ui.plusCrystals.Activated:Connect(function() plus("crystals") end)
    -- the Music switch: the word and the switch on one dark button (the whole row is the tap target)
    local music = K.Button(root, "MusicToggle", "dark")
    ui.music = music
    ui.musicWord = K.Text(music, "Word", "Music", 18, "body", music.ZIndex + 2)
    ui.musicWord.TextXAlignment = Enum.TextXAlignment.Left
    ui.switch = K.Toggle(music, 36, 20)
    music.Activated:Connect(toggleMusic)
    -- the PAW square: the Dinos panel
    local paw = K.Button(root, "PawButton", "paw")
    ui.paw = paw
    -- BD-1486 / BD-1484: the one-outline paw (same outline as the EGG square's hud_egg) once the owner uploads it; until then the DINOS icon
    ui.pawIcon = K.Icon(paw, "Icon", Slots.image("hud_paw") or Icons.dinos)
    paw.Activated:Connect(function() Inventory.toggle() end)
    -- the hub hotbar
    ui.slots = {}
    local slotKeys = table.clone(Rules.Keys)
    if cardsV2 then for _ = 1, Rules.EggSlots do table.insert(slotKeys, "") end end -- the egg slots have no number key
    for i, key in slotKeys do
        local b = K.HotbarSlot(root, "HubSlot" .. i)
        local holder = Instance.new("Frame")
        holder.Name, holder.BackgroundTransparency, holder.ClipsDescendants, holder.ZIndex = "Portrait", 1, not cardsV2, b.ZIndex + 1
        holder.Position, holder.Size = if cardsV2 then UDim2.new() else UDim2.fromOffset(2, 2), if cardsV2 then UDim2.fromScale(1, 1) else UDim2.new(1, -4, 1, -4)
        holder.Parent = b
        local name = K.Text(b, "Name", "", 16, "body", b.ZIndex + 3)
        name.AnchorPoint, name.Position = Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, 1)
        local hint = if key ~= "" then K.KeyHint(b, key, 14) else nil
        b.Activated:Connect(function() rideSlot(i) end)
        table.insert(ui.slots, {button = b, holder = holder, name = name, hint = hint, key = "", egg = key == "", plate = b.BackgroundTransparency})
    end
    -- BD-1486 (OWNER 2026-12-13 "remove the q, not needed here"): no key hint on PAW (nor EGG); the Q key still opens the Dinos panel
    -- the biome / weather timers (no plate)
    ui.biome, ui.biomeText = K.Timer(root, "BiomeTimer", Icons.weather, 20)
    ui.weather, ui.weatherText = K.Timer(root, "WeatherTimer", Icons.weather, 20)
    for _, item in {{ui.biome, ui.biomeText}, {ui.weather, ui.weatherText}} do
        local frame, text = item[1] :: Frame, item[2] :: TextLabel
        plateLook(frame)
        text:GetPropertyChangedSignal("TextBounds"):Connect(function() alignTimer(frame, text) end)
    end
    -- QA 2026-12-14 (players could not open the Weather window: its tap sat on the old, parked weather tile, HudTimers BD-1526): with
    -- Config.KitMenusV2Enabled one see-through tap area covers both timer rows and opens the Weather window. Flag off = none.
    if (Config :: any).KitMenusV2Enabled == true then
        local tap = K.Cover(root, "TimersTap", true) -- (the kit's see-through tap area)
        tap.ZIndex = ui.weather.ZIndex + 8
        tap.Activated:Connect(function() require(script.Parent:WaitForChild("WeatherForecast")).toggle() end)
        ui.timersTap = tap
    end
end

-- the red "!" on Index mirrors the Index's own dot (IndexTabs.attachDot, a child of the same button); the old dot is not drawn
local function watchIndexDot(button: GuiObject)
    local badge = K.Badge(button, 20)
    badge.Visible = false
    ui.badge = badge
    local function hook(dot: Instance)
        if dot.Name ~= "IndexDot" or not dot:IsA("GuiObject") then return end
        dot.BackgroundTransparency = 1
        local edge = dot:FindFirstChildOfClass("UIStroke")
        if edge then edge.Enabled = false end
        local function sync() badge.Visible = dot.Visible end
        dot:GetPropertyChangedSignal("Visible"):Connect(sync)
        sync()
    end
    for _, child in button:GetChildren() do hook(child) end
    button.ChildAdded:Connect(function(child) task.defer(hook, child) end)
end

-- ctx = {gui, root, index (the adopted Index button), relayout}
function M.start(c: any)
    ctx = c
    build(c.root)
    if c.index then watchIndexDot(c.index) end
    Model.onChange(function() paintMusic() end)
    paintMusic()
    Inventory.onEntries(function() refreshHotbar() end)
    for _, attr in {"EquippedShiny", "EquippedBig", "EquippedSizeTag"} do player:GetAttributeChangedSignal(attr):Connect(refreshHotbar) end
    require(script.Parent:WaitForChild("PrivateState")).onChanged("EquippedSpeciesId", refreshHotbar)
    Inventory.refresh()
    UserInputService.InputBegan:Connect(function(input, processed)
        if processed or UserInputService:GetFocusedTextBox() ~= nil or inRun then return end
        if input.KeyCode == Enum.KeyCode.Q then Inventory.toggle() return end
        local slot = table.find({Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five}, input.KeyCode)
        if slot and slot <= #Rules.Keys then rideSlot(slot) end
    end)
    task.spawn(function()
        while c.root.Parent do
            M.tick()
            task.wait(0.5)
        end
    end)
end

-- ================================================================ layout (PhoneHud calls this right after PhoneHudLayout.compute)
function M.layout(newLay: any, running: boolean)
    inRun = running == true
    lay = newLay
    lay.eggSlots = if cardsV2 then Rules.EggSlots else 0 -- BD-1532: 7 hotbar slots with the v2 cards
    Rules.layout(lay, {inRun = inRun, quests = (Config :: any).QuestsV2Enabled == true})
    if not ctx then return lay end
    local h3, t = lay.hud3, lay.text
    -- QA 2026-12-14: the Quests button (QuestsButton.mount, PhoneHud) sat at 0,0 over Shop; it is the top of the left stack now
    local quests = ctx.root and ctx.root:FindFirstChild("QuestsButton")
    if quests and quests:IsA("GuiObject") then
        quests:SetAttribute("HudRole", "quests")
        place(quests, h3.quests or OFF)
    end
    local touch = lay.touch
    place(ui.plusSize, h3.plusSize)
    place(ui.plusCrystals, h3.plusCrystals)
    for i, b in {ui.plusSize, ui.plusCrystals} do
        local badge = if i == 1 then h3.badgeSize else h3.badgeCrystals
        local tap = if i == 1 then h3.plusSize else h3.plusCrystals
        local w = b:FindFirstChild("Word", true) :: TextLabel?
        if badge then -- BD-1486 the hub: Steal an Egg's small green "+" badge on the counter icon's corner; the tap area stays the 44 px rect
            K.faceAt(b, badge.x - tap.x, badge.y - tap.y, badge.w)
            if w then K.size(w, math.floor(badge.w * 1.3)) end
        else
            local face = if i == 1 then h3.plusFaceSize else h3.plusFaceCrystals
            if face then -- BD-1520: the drawn square at the left of its tap area, next to the plate (HudV3Rules)
                K.faceAt(b, face.x - tap.x, face.y - tap.y, face.w)
            else
                K.face(b, h3.plusVisual) -- the drawn square (a phone: the row's height); the tap area is the whole 44 px rect
            end
            if w then K.size(w, math.max(t.plus, math.floor(h3.plusVisual * 1.2))) end -- Ride a Dino: the "+" fills most of its square (FredokaOne's "+" is ~45 % of the TextSize)
        end
    end
    -- hub only: the Music switch, the hotbar; the PAW square is placed by PhoneHud as a right tile (M.placePaw)
    place(ui.music, if inRun then OFF else h3.toggle)
    local sw = h3.switch
    local r = h3.toggle
    ui.switch.Size = UDim2.fromOffset(sw.w, sw.h)
    local knob = ui.switch:FindFirstChild("Knob") :: Frame?
    if knob then knob.Size = UDim2.fromOffset(sw.h - 6, sw.h - 6) end
    if h3.toggleLabelAbove then -- BD-1486 a phone hub: Steal an Egg's "Slow Mode" (the word over a small switch, one narrow box)
        local wordH = math.ceil(t.toggle * 1.15)
        ui.musicWord.TextXAlignment = Enum.TextXAlignment.Center
        ui.musicWord.Position, ui.musicWord.Size = UDim2.fromOffset(2, 1), UDim2.fromOffset(r.w - 4, wordH)
        ui.switch.Position = UDim2.fromOffset(math.floor((r.w - sw.w) / 2), math.min(r.h - sw.h - 3, wordH + 2))
    else
        ui.musicWord.TextXAlignment = Enum.TextXAlignment.Left
        ui.switch.Position = UDim2.fromOffset(r.w - sw.w - 6, math.floor((r.h - sw.h) / 2))
        ui.musicWord.Position, ui.musicWord.Size = UDim2.fromOffset(8, 0), UDim2.fromOffset(r.w - sw.w - 18, r.h)
    end
    K.size(ui.musicWord, t.toggle)
    paintMusic()
    for i, s in ui.slots do
        local rect = h3.hotbar[i]
        place(s.button, if inRun then OFF else rect)
        s.name.Size = UDim2.fromOffset(rect.w, math.ceil(t.slotName * 1.15))
        if s.hint then
            s.hint.Visible = not touch
            local hk = s.hint:FindFirstChild("Key") :: TextLabel?
            if hk then K.size(hk, t.hotKey) end
            s.hint.Size = UDim2.fromOffset(t.hotKey + 8, t.hotKey + 8)
            if cardsV2 then s.hint.AnchorPoint, s.hint.Position = Vector2.new(1, 0), UDim2.new(1, -3, 0, 3) end -- the card's words own the top left
        end
        s.key = "" -- redraw at the new size
        drawSlot(i)
    end
    evenWords()
    if ui.badge then
        local side = math.max(20, math.floor(lay.left[2].h * 0.42))
        ui.badge.Size = UDim2.fromOffset(side, side)
        local mark = ui.badge:FindFirstChild("Mark") :: TextLabel?
        if mark then K.size(mark, math.max(14, math.floor(side * 0.8))) end
    end
    -- the timers: two rows, each on a dark plate (icon + words) right-aligned to the box (BD-1486, Ride a Dino 09 "in 4m 31s")
    local tr = h3.timers
    for i, item in {{ui.biome, ui.biomeText}, {ui.weather, ui.weatherText}} do
        local frame, text = item[1] :: Frame, item[2] :: TextLabel
        place(frame, {x = tr.x, y = tr.y + (i - 1) * (tr.row + tr.gap), w = tr.w, h = tr.row})
        frame:SetAttribute("RowY", tr.y + (i - 1) * (tr.row + tr.gap))
        local icon = frame:FindFirstChild("Icon") :: ImageLabel?
        if icon then icon.Size = UDim2.fromOffset(tr.icon, tr.icon) end
        text.Size = UDim2.fromOffset(tr.w - tr.icon - 6, tr.row)
        K.size(text, t.eventTimer)
        alignTimer(frame, text)
    end
    -- (the Weather window's tap area: both timer rows; parked with them when the timers are parked)
    if ui.timersTap then place(ui.timersTap, {x = tr.x, y = tr.y, w = tr.w, h = 2 * tr.row + tr.gap}) end
    -- the rects (Studio captures and checks read them)
    for _, item in Rules.pieces(lay) do
        local p = item.rect
        ctx.gui:SetAttribute("PhoneHud_hud3_" .. item.name, Rect.new(p.x, p.y, p.x + p.w, p.y + p.h))
    end
    -- BD-1486 (c, d): the goals pill's room and its open sheet's room (client/ObjectivesPanel places the ONE kit pill there); nil in a run
    local function asRect(b: any): Rect? return if b then Rect.new(b.x, b.y, b.x + b.w, b.y + b.h) else nil end
    ctx.gui:SetAttribute("HudV3TasksRoom", asRect(h3.tasksRoom))
    ctx.gui:SetAttribute("HudV3SheetRoom", asRect(h3.sheetRoom))
    -- BD-1486 (b): the Dinos panel opens in the room the HUD leaves (the stat rows, the hotbar and the timers stay in sight)
    local panelRoom = Rules.panelRoom(lay)
    Inventory.setRoom(panelRoom)
    -- QA 2026-12-14 (the pen panel covered EGG / PAW at 1280 and the hotbar, EGG / PAW and jump at 667): client/PenPanel docks in the
    -- same room as the Dinos panel (nil in a run, where it never shows)
    -- (under the chip row: its fold tab stands left of it, where the test chip / Tell us! row runs)
    local penRoom = panelRoom
    if panelRoom and h3.chipBottom and panelRoom.y < h3.chipBottom + 6 then
        local top = h3.chipBottom + 6
        penRoom = {x = panelRoom.x, y = top, w = panelRoom.w, h = math.max(0, panelRoom.y + panelRoom.h - top)}
    end
    ctx.gui:SetAttribute("HudV3PanelRoom", asRect(penRoom))
    -- BD-1535 rows (QA 2026-12-14: they sat at y = 0, and at 667 under the run's right column): right-aligned to h3.ampRows, left of the column
    local amps = ctx.root:FindFirstChild("AmplifierRows")
    if amps and amps:IsA("GuiObject") then
        local a = h3.ampRows or OFF
        amps.AnchorPoint = Vector2.new(1, 0)
        amps.Position = UDim2.fromOffset(a.x + a.w, a.y)
    end
    M.tick()
    return lay
end

-- The PAW square on its right-tile spot (nil = hidden: a run).
function M.placePaw(r: any?)
    if not ui.paw then return end
    place(ui.paw, r or OFF)
    if r and ui.pawIcon then
        local s = math.floor(r.h * 0.76)
        ui.pawIcon.Position, ui.pawIcon.Size = UDim2.fromOffset(math.floor((r.w - s) / 2), math.floor((r.h - s) / 2)), UDim2.fromOffset(s, s)
    end
end

-- ================================================================ the timers' words
local function setIcon(frame: Frame, key: string?)
    local icon = frame:FindFirstChild("Icon") :: ImageLabel?
    local id = if key then (Icons :: any)[key] else nil
    if icon and typeof(id) == "string" and icon.Image ~= id then icon.Image = id end
end
function M.tick()
    if not (ctx and lay) then return end
    local now = workspace:GetServerTimeNow()
    -- the next biome (BiomeRotation clock, the same the island uses)
    local biomeText: string? = nil
    if biomeOn then
        local s = Biome.state(Biome.clock(now, workspace:GetAttribute("BiomeTestOffset"), RunService:IsStudio()))
        biomeText = Rules.timerText(s.left)
        setIcon(ui.biome, RunRules.BiomeIcons[s.next])
    end
    ui.biome.Visible = biomeText ~= nil
    if biomeText and ui.biomeText.Text ~= biomeText then ui.biomeText.Text = biomeText end
    -- the next weather (while the sky is clear; a running event has its own banner)
    local id = workspace:GetAttribute("WeatherId") or "clear"
    local at = workspace:GetAttribute("NextWeatherAt")
    local weatherText = if (id == "clear" or id == "") and typeof(at) == "number" then Rules.timerText(at - now) else nil
    setIcon(ui.weather, "weather")
    ui.weather.Visible = weatherText ~= nil
    if weatherText and ui.weatherText.Text ~= weatherText then ui.weatherText.Text = weatherText end
end

return M
