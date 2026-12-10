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
-- Top-level BeDinoUI pieces that are NOT HUD and stay while a menu is open: the cover itself, the toasts, the hatch's own layers, the travel fade.
R.Keep = {ModalScrim = true, Toasts = true, HatchUiLayer = true, HatchTapCatcher = true, RevealFlash = true, HubTravelFade = true, PhoneHudParked = true}
-- Other ScreenGuis that are menus or stages, never HUD (they are left alone).
R.KeepGuis = {BeDinoFusionUI = true, HatchStageBackdrop = true, HatchStoryboardUI = true}
function R.isHudPiece(name: string): boolean
    return not R.Keep[name]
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

return R
