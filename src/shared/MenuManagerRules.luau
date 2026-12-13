--!strict
-- BD-1394 (owner playtest 2026-12-10: "menus are also overlapping with bars, it doesnt look like a real game, since nothing really fits each other",
-- the Dino Index opened under the hatch's purple bar; "menus are poorly placed, bad to read, small icons, overlapping with others"): the ONE screen
-- manager rule set, read while Config.MenuManagerEnabled is true. Pure numbers and decisions, no Instances, no requires:
-- tools/verify_menu_manager.py runs it (and its mutants) in the pinned Luau runner.
--   * One full menu at a time: the game has one shared menu window (Bootstrap's open() replaces its screen) plus the Fusion menu (opening it closes
--     the window first). The rules below decide what may open while the HATCH is the screen.
--   * Nothing opens over the hatch: a menu tapped or keyed during the hatch is refused; a screen the game opens by itself (run summary, crystal
--     reveal, tutorial, starter card) waits and opens once the hatch ends. The hatch's own steps (next egg, back to Eggs, the batch summary) go on.
--   * The hatch stage (veil, sunburst, purple storyboard bar) belongs to the hatch screen only. Root cause of the owner picture: the stage watcher
--     looked for the hatch's effect layer, which stays pooled in the menu window after the first hatch, so the stage stayed up over Eggs and the Index.
--   * Z-order: every HUD piece draws under the menu cover (BeDinoUI ModalScrim ZIndex 20); while a menu is open the HUD hides.
--   * The right tiles: an icon readable at 64 px (handbook s4.4 / docs/87), so a tile is at least 84 px (the icon fills 76 % of it).
--   * The Goals panel never runs under the right tiles: it stops a gap left of them.
local R = {}

R.HatchScreen = "hatch"
-- the hatch's own steps (Bootstrap: onNext -> open("hatch"), finishBatch -> open("eggs") / open("batchSummary"), the 8 s watchdog -> open("eggs"))
R.HatchFlow = {hatch = true, eggs = true, batchSummary = true}
-- screens the game opens by itself (not a tap): they wait for the hatch to end instead of being dropped
R.Deferred = {results = true, crystalReveal = true, tutorial = true, starter = true}

-- What open(name) does while `screen` is the window's current screen ("" = closed). "open" | "refuse" | "queue".
function R.openDecision(enabled: boolean, screen: string?, name: string): string
    if not enabled then return "open" end
    if screen ~= R.HatchScreen then return "open" end
    if R.HatchFlow[name] then return "open" end
    if R.Deferred[name] then return "queue" end
    return "refuse"
end

-- The Fusion menu (its own ScreenGui) and the rail travel ask the same question with "fusion" / a rail destination.
function R.mayLeaveHatch(enabled: boolean, screen: string?, name: string): boolean
    return R.openDecision(enabled, screen, name) == "open"
end

-- A queued screen opens once the screen is no longer the hatch (Eggs, the batch summary or a closed window). Returns the name to open now, or nil.
function R.flush(enabled: boolean, screen: string?, queued: string?): string?
    if not enabled or queued == nil then return nil end
    if screen == R.HatchScreen then return nil end
    return queued
end

-- Is the full hatch stage on? hasFx = the hatch effect layer exists in the menu window. Flag off = the old rule (the layer alone).
function R.hatchStageOn(enabled: boolean, shadeVisible: boolean, screen: string?, hasFx: boolean): boolean
    if not (shadeVisible and hasFx) then return false end
    if not enabled then return true end
    return screen == R.HatchScreen
end

-- Is any full menu up? (the shared window's cover, or the Fusion menu)
function R.menuOpen(shadeVisible: boolean, fusionOpen: boolean): boolean
    return shadeVisible or fusionOpen
end

-- Does the HUD hide now? Only with the flag, only while a menu is up.
function R.hudHidden(enabled: boolean, menuOpen: boolean): boolean
    return enabled and menuOpen
end

-- Z-order: the menu cover's ZIndex and the highest ZIndex a top-level HUD piece of BeDinoUI may use (always under the cover).
R.MenuZ = 20
R.HudMaxZ = 19
function R.hudUnderMenu(hudZ: number, menuZ: number?): boolean
    return hudZ < (menuZ or R.MenuZ)
end
-- BD-1462 (Studio QA 2026-12-11, 667 x 375 and 848 x 423): HUD ScreenGuis drawn ABOVE BeDinoUI (higher DisplayOrder) that still hide with a menu.
-- The run's catch counter "DINOS n/5" (WildTagClient's WildCatchHud, DisplayOrder 30) sat over menu titles and the GOLD tier tab.
R.AboveHudGuis = {WildCatchHud = true}
function R.hidesWithMenu(guiName: string, displayOrder: number, hudOrder: number): boolean
    if R.KeepGuis[guiName] then return false end
    return displayOrder <= hudOrder or R.AboveHudGuis[guiName] == true
end

-- Top-level BeDinoUI pieces that are NOT HUD and stay while a menu is open: the cover itself, the toasts, the hatch's own layers, the travel fade.
R.Keep = {ModalScrim = true, Toasts = true, HatchUiLayer = true, HatchTapCatcher = true, RevealFlash = true, HubTravelFade = true, PhoneHudParked = true}
-- Other ScreenGuis that are menus or stages, never HUD (they are left alone).
R.KeepGuis = {BeDinoFusionUI = true, HatchStageBackdrop = true, HatchStoryboardUI = true}
function R.isHudPiece(name: string): boolean
    return not R.Keep[name]
end

-- BD-1486 (LEAD 2026-12-11, Ride a Dino frame 01): a menu may keep the HUD behind it. The Dinos panel (HUD v3) keeps every piece of the phone
-- HUD layer (R.HudRoot: the stat rows and their "+", Shop / Index, the hotbar, the timers, EGG / PAW ...) that it does not cover; only
-- the covered pieces hide. Every other menu hides the whole HUD exactly as before (R.KeepBehind has only "dinos").
R.KeepBehind = {dinos = true}
R.HudRoot = "PhoneHud"
-- menu = the menu holding the veil (nil = a plain menu); rect = a HUD piece ({x, y, w, h}); covers = the menu's own boxes (panel, tabs);
-- canvas = the screen box (optional): a piece parked off the screen hides too, so it cannot come back on the screen under the panel
-- (Studio gate: the gear was parked while it was hidden, kept, then put back on its spot under the panel).
function R.keepBehind(menu: string?, rect: any, covers: {any}, canvas: any?): boolean
    if menu == nil or R.KeepBehind[menu] ~= true then return false end
    if typeof(rect) ~= "table" or rect.w <= 0 or rect.h <= 0 then return false end
    if canvas and not R.overlaps(rect, canvas) then return false end
    for _, c in covers do
        if R.overlaps(rect, c) then return false end
    end
    return true
end
-- Several menus at once (the veil is ref-counted): the HUD stays only while EVERY holder keeps it; one plain menu hides it all.
-- holders = the menu name of each holder (false = a plain menu). Returns the keeping menu's name, or nil = hide everything.
function R.keepingMenu(holders: {any}): string?
    local name: string? = nil
    for _, h in holders do
        if typeof(h) ~= "string" or R.KeepBehind[h] ~= true then return nil end
        name = h
    end
    return name
end

-- BD-1458 (Studio QA 2026-12-11, lead: the Gifts / Codes panel joins the manager): its own ScreenGui (GiftsGui), so the shared ModalScrim never
-- saw it: a tap outside did nothing and the HUD stayed around it. With the flag, while the panel is open: a cover behind it whose tap closes it,
-- the HUD veil held (acquire), its own Codes button hidden. Flag off or panel shut: none of that (the old panel). X still closes it.
R.GiftsCover = 0.55 -- the cover's transparency (a dim world behind the panel, like the menus)
function R.giftsState(enabled: boolean, open: boolean): {cover: boolean, veil: boolean, button: boolean}
    local managed = enabled and open
    return {cover = managed, veil = managed, button = not managed}
end

-- The right tiles: an icon readable at 64 px; PhoneHud draws the icon at 76 % of the tile.
R.ReadableIcon = 64
R.TileIconShare = 0.76
function R.readableTile(): number
    return math.ceil(R.ReadableIcon / R.TileIconShare) -- 85 px (84.2 rounded up)
end
-- The tile side for a canvas: the spec side, raised to the readable side (the layout still shrinks it to fit a short phone column).
function R.tileSide(specSide: number, enabled: boolean): number
    if not enabled then return specSide end
    return math.max(specSide, R.readableTile())
end

-- Settings: the gear picture (uploaded owner art AssetSlots.Images.station_settings, docs/77) instead of the shield.
R.GearIcon = "station_settings"
R.OldSettingsIcon = "shield"
function R.settingsIcon(enabled: boolean): string
    return if enabled then R.GearIcon else R.OldSettingsIcon
end

-- The Goals panel: x / w of the panel on screen, railLeft = the left edge of the right tile column (nil = no tiles found).
-- Returns the x move (<= 0) that ends the panel `gap` px left of the tiles; never further left than `minX`.
R.GoalsGap = 12
function R.goalsShift(x: number, w: number, railLeft: number?, gap: number?, minX: number?): number
    if railLeft == nil then return 0 end
    local limit = railLeft - (gap or R.GoalsGap)
    local over = x + w - limit
    if over <= 0 then return 0 end
    return -math.min(over, math.max(0, x - (minX or 0)))
end

-- BD-1453 (Studio QA 2026-12-11, every window size 1279 x 718 to 667 x 375): the Tasks pill (ObjectivesPanel, "Finish a run  Done!") is placed by
-- TouchLayout left of the Goals header's OLD spot; goalsShift then moved the Goals header left onto it, so "GOALS (tap)" lay under the pill.
-- The pill follows: on the Goals row it ends `gap` px left of the shifted Goals header, never further left than `leftLimit` (the right edge
-- of the HUD pieces left of it); with too little room (< TasksMinW) it keeps its place. tasks / goals = {x, y, w, h}; returns the new box.
R.TasksGap = 12
R.TasksMinW = 140
function R.tasksRow(tasks: any, goals: any, leftLimit: number?, gap: number?): any
    if typeof(tasks) ~= "table" or typeof(goals) ~= "table" then return tasks end
    if tasks.y >= goals.y + goals.h or goals.y >= tasks.y + tasks.h then return tasks end -- not on the Goals row
    local right = goals.x - (gap or R.TasksGap)
    if tasks.x + tasks.w <= right then return tasks end
    local w = math.min(tasks.w, right - math.max(0, leftLimit or 0))
    if w < R.TasksMinW then return tasks end
    return {x = right - w, y = tasks.y, w = w, h = tasks.h}
end

-- BD-1483 (Studio QA 2026-12-11, build/bd-1477 pictures): with the run HUD v2 (RunHudV3Enabled) the phone HUD no longer shows the build banner or the
-- SIZE plate, but it still publishes their rects (PhoneHud_banner 379-900 x 14-83, PhoneHud_sizePlate 460-819 x 88-141 at 1280 x 720). They reached
-- down into the Goals row, rowLeftLimit counted them as left limits (x 912), the pill then had < TasksMinW of room and kept its TouchLayout place
-- on top of the Goals header. A published rect only limits the pill when the piece is really drawn.
R.HiddenWithRunHud = {banner = true, sizePlate = true}
function R.rowPieceCounts(name: string, runHud: boolean?): boolean
    local piece = if string.sub(name, 1, 9) == "PhoneHud_" then string.sub(name, 10) else name
    if runHud == true and R.HiddenWithRunHud[piece] == true then return false end
    return true
end

-- BD-1453: the right edge (+ gap) of the HUD pieces on the pill's row and left of `right` (boxes = {x, y, w, h}); 0 when none.
function R.rowLeftLimit(row: any, boxes: {any}, right: number, gap: number?): number
    local left = 0
    for _, b in boxes do
        if b.y < row.y + row.h and row.y < b.y + b.h and b.x < right and b.x + b.w <= right then
            left = math.max(left, b.x + b.w + (gap or R.TasksGap))
        end
    end
    return left
end

-- BD-1483 (Studio QA 2026-12-11, 667 x 375 with the HUD v3 playtest): Shop / Index / Music fill the row left of the Goals header, so tasksRow finds
-- under TasksMinW of room (100 px) and the pill kept its place ON the Goals header. Then the pill drops under the Goals header instead: right edges
-- aligned, `gap` px below it, as wide as the free row allows (never wider than it was, never under TasksMinW, clear of every drawn HUD piece).
-- Returns the new box, or `tasks` unchanged when it does not touch the Goals header or no clear spot exists.
R.TasksBelowGap = 4
function R.tasksBelow(tasks: any, goals: any, boxes: {any}, gap: number?): any
    if typeof(tasks) ~= "table" or typeof(goals) ~= "table" then return tasks end
    local touches = tasks.x < goals.x + goals.w and goals.x < tasks.x + tasks.w and tasks.y < goals.y + goals.h and goals.y < tasks.y + tasks.h
    if not touches then return tasks end
    local y = goals.y + goals.h + (gap or R.TasksBelowGap)
    local right = goals.x + goals.w
    local row = {x = 0, y = y, w = right, h = tasks.h}
    local w = math.min(tasks.w, right - R.rowLeftLimit(row, boxes, right))
    if w < R.TasksMinW then return tasks end
    local moved = {x = right - w, y = y, w = w, h = tasks.h}
    for _, b in boxes do
        if R.overlaps(moved, b) then return tasks end
    end
    return moved
end

-- ------------------------------------------------------------------ the hatch reveal (lead 2026-12-11, play-mode picture 07-new-compy-hatch-reveal-play)
-- (a) the COMMON rarity ribbon sat over the hatched dino's head: the ribbon (444 x 167 art) is drawn at the top of the screen at min(30 % w,
--     520 x fitY) wide, but the storyboard's dino model reaches up to about 11 % h. With the flag the ribbon fits above the model's top.
R.RibbonAspect = 167 / 444
R.RibbonTop = 6 -- px from the screen top (as before)
R.RibbonGap = 8 -- px clear between the ribbon and the dino's head
R.RibbonMinW = 120 -- never smaller than this (the rarity word stays readable: about 22 px)
R.DinoFill = 0.47 -- share of its view the dino model fills (HatchStoryboardRules.DinoFill, measured in Studio 2026-11-22)
-- Top of the dino model on the screen (px): dinoY / dinoH are the reveal layout shares (HatchStage.Layout, the storyboard's values when it runs).
function R.dinoTop(h: number, dinoY: number, dinoH: number): number
    return h * dinoY - h * dinoH * R.DinoFill / 2
end
-- The ribbon: {w, h, cy} in px. Flag off = the old size and spot. With the flag it shrinks (never under RibbonMinW) to end RibbonGap above the
-- dino; when even the smallest one does not fit, the caller moves the dino down by `push` px.
function R.ribbon(enabled: boolean, w: number, h: number, dinoTop: number): {w: number, h: number, cy: number, push: number}
    local fitY = math.min(1, h / 793)
    local bw = math.min(w * 0.3, 520 * fitY)
    local bh = bw * R.RibbonAspect
    if not enabled then return {w = bw, h = bh, cy = bh / 2 + R.RibbonTop, push = 0} end
    local room = dinoTop - R.RibbonGap - R.RibbonTop
    if bh > room then
        bw = math.max(math.min(bw, R.RibbonMinW), room / R.RibbonAspect)
        bh = bw * R.RibbonAspect
    end
    local push = math.max(0, R.RibbonTop + bh + R.RibbonGap - dinoTop)
    return {w = bw, h = bh, cy = bh / 2 + R.RibbonTop, push = push}
end
-- The dino view for a push: its centre comes down by half the push and it gets push / DinoFill shorter, so the model's head comes down by `push`
-- and its feet stay on the pedestal. height = the view's new height; down = how far its centre moves (both 0-change for no push).
function R.dinoPush(push: number?, height: number): {height: number, down: number}
    local p = math.max(0, push or 0)
    return {height = math.max(height * 0.5, height - p / R.DinoFill), down = p / 2}
end
-- (b) NEXT overlapped PLAY AGAIN / HOME: on the last egg both were moved to the same spot under the name plate. The end row is the way on
--     there, so NEXT never shows while the end row does (flag off: both, as before).
function R.showNext(enabled: boolean, endsShown: boolean): boolean
    return not (enabled and endsShown)
end
function R.overlaps(a: {x: number, y: number, w: number, h: number}, b: {x: number, y: number, w: number, h: number}): boolean
    return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

return R
