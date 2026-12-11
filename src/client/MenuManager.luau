--!strict
-- BD-1394 (Config.MenuManagerEnabled): the ONE screen manager on the client. Rules: Shared/MenuManagerRules (tools/verify_menu_manager.py).
-- Required only while the flag is on (ShopScreens.attach, HubTravelClient.press, KitWindow, GoalsPanel, HatchStageWatch, MenuManager.client):
-- flag off = this file is never loaded and every screen behaves exactly as before. Client presentation only: nothing is stored or sent.
--   attach(open)     Bootstrap's open (handed over through ShopScreens.attach, which Bootstrap calls before it builds the rail): sets the
--                    ModalGuard gate (open() asks it first), swaps the Settings icon to the gear and flushes a screen that waited for the hatch.
--   blocks(dest)     a rail / tile / travel press during the hatch: true = refused (the hatch keeps the screen).
--   acquire(gui)     hide the HUD while a menu is open (ref-counted: the menu watcher and the kit window share it, so neither restores the
--                    other's pieces); returns its own release.
--   goalsShift(x, w) the x move that keeps the Goals panel left of the right tiles.
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Rules = require(Shared:WaitForChild("MenuManagerRules"))
local Nav = require(Shared:WaitForChild("NavigationArtwork"))

local M = {}
local ENABLED = true -- this module is only required with the flag on
local openFn: ((string) -> ())? = nil
local queued: string? = nil

local function ui(): ScreenGui?
    local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
    local found = playerGui and playerGui:FindFirstChild("BeDinoUI")
    return if found and found:IsA("ScreenGui") then found else nil
end
-- The shared window's current screen (Bootstrap's updateNavigation writes it as the BeDinoUI "Screen" attribute, BD-1166; "" = closed).
function M.screen(): string
    local gui = ui()
    local s = gui and gui:GetAttribute("Screen")
    return if typeof(s) == "string" then s else ""
end

local function gate(name: string): boolean
    local decision = Rules.openDecision(ENABLED, M.screen(), name)
    if decision == "queue" then queued = name return true end
    return decision == "refuse"
end

function M.blocks(destination: string): boolean
    return not Rules.mayLeaveHatch(ENABLED, M.screen(), destination)
end

local flushHooked = false
local function hookFlush()
    if flushHooked then return end
    local gui = ui()
    if not gui then return end
    flushHooked = true
    gui:GetAttributeChangedSignal("Screen"):Connect(function()
        local name = Rules.flush(ENABLED, M.screen(), queued)
        if name and openFn then
            queued = nil
            local open = openFn
            task.defer(function() open(name) end) -- after the screen that ended the hatch has drawn
        end
    end)
end

function M.attach(open: (string) -> ())
    openFn = open
    require(script.Parent.ModalGuard).gate = gate
    -- the gear (owner upload AssetSlots.Images.station_settings) on the Settings rail button and tile; the rail is built after this call
    ;(Nav :: any).settings = Rules.settingsIcon(ENABLED)
    hookFlush()
end

-- ------------------------------------------------------------------ the HUD veil (ref-counted)
local holders = 0
local wanted: {[Instance]: boolean} = {}
local conns: {RBXScriptConnection} = {}
local function hold(object: Instance, prop: string)
    if wanted[object] ~= nil then return end
    wanted[object] = (object :: any)[prop]
    ;(object :: any)[prop] = false
    table.insert(conns, object:GetPropertyChangedSignal(prop):Connect(function()
        if (object :: any)[prop] == true and holders > 0 then wanted[object] = true (object :: any)[prop] = false end
    end))
end
local function hideAll(gui: ScreenGui)
    -- every top-level BeDinoUI piece that is HUD (visible or not: a piece a script shows meanwhile is remembered, not shown)
    for _, child in gui:GetChildren() do
        if child:IsA("GuiObject") and Rules.isHudPiece(child.Name) then hold(child, "Visible") end
    end
    -- other ScreenGuis drawn at or under BeDinoUI that are not a menu or the hatch stage, and the HUD guis above it (Rules.AboveHudGuis)
    local playerGui = gui.Parent
    if playerGui then
        for _, other in playerGui:GetChildren() do
            -- BD-1462: Rules.hidesWithMenu also takes the HUD guis drawn above BeDinoUI (the run's DINOS n/5 catch counter)
            if other ~= gui and other:IsA("ScreenGui") and other.Enabled and Rules.hidesWithMenu(other.Name, other.DisplayOrder, gui.DisplayOrder) then
                hold(other, "Enabled")
            end
        end
    end
end
local function showAll()
    for _, c in conns do c:Disconnect() end
    table.clear(conns)
    for object, value in wanted do
        if object.Parent then (object :: any)[if object:IsA("ScreenGui") then "Enabled" else "Visible"] = value end
    end
    table.clear(wanted)
end
function M.acquire(gui: ScreenGui): () -> ()
    holders += 1
    if holders == 1 then hideAll(gui) end
    local done = false
    return function()
        if done then return end
        done = true
        holders -= 1
        if holders == 0 then showAll() end
    end
end

-- ------------------------------------------------------------------ the Goals panel and the right tiles
local tiles: {GuiObject} = {}
local function findTiles(gui: ScreenGui)
    if #tiles > 0 then return end
    for _, d in gui:GetDescendants() do
        if d:IsA("GuiButton") and d:GetAttribute("Destination") ~= nil then table.insert(tiles, d) end
    end
end
-- The left edge of the right tile column in BeDinoUI offset space (nil = no tile on the right half).
function M.rightRailLeft(gui: ScreenGui): number?
    findTiles(gui)
    local half = gui.AbsoluteSize.X / 2
    local left: number? = nil
    for _, b in tiles do
        if b.Parent and b.Visible and b:GetAttribute("PhoneHudOwned") == true and b.AbsoluteSize.X > 0 then
            local x = b.AbsolutePosition.X - gui.AbsolutePosition.X
            if x + b.AbsoluteSize.X / 2 > half then left = if left then math.min(left, x) else x end
        end
    end
    return left
end
function M.goalsShift(gui: ScreenGui, x: number, w: number): number
    return Rules.goalsShift(x, w, M.rightRailLeft(gui), Rules.GoalsGap, 0)
end

return M
