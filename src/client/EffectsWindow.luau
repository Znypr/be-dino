--!strict
-- BD-1527 (owner 2026-12-14, "add the 5 new menus to the game"): the My Effects window, with Config.KitMenusV2Enabled (off by default; flag
-- off = nothing here is loaded: the inventory's Effects tab (BD-1528) requires this file and calls open() only with the flag). Look reference:
-- the approved effects mock (build/rad-mockups/studio-menu-4-effects.jpg): orange header; one row per effect kind (Aura, Trail) with an Off
-- tile and one tile per item, "ON" on the chosen one, a tile you do not own = dark veil + the yellow word "Shop" (a tap opens that shop page).
-- The mock's Footsteps / Finisher / Teleport rows are not in the game. Equipping sends the SAME request as the shop pages (ShopScreens.transact:
-- ProgressionAction equipAura / equipTrail, id "" = off); PerDinoCosmeticsEnabled is the server's business (same request). No new remote, nothing stored.
-- Built only through Shared/UiKit (no colour, outline, corner or font of its own; tools/verify_ui_kit.py). Own ScreenGui above BeDinoUI with a
-- cover under the panel (a tap outside closes), the HUD veiled while open (MenuManager.acquire), X / Escape close it.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local K = require(Shared:WaitForChild("UiKit"))
local Theme = require(Shared:WaitForChild("UITheme"))
local Rules = require(Shared:WaitForChild("EffectsWindowRules"))
local ProgressionConfig = require(Shared:WaitForChild("ProgressionConfig"))
local MenuManager = require(script.Parent:WaitForChild("MenuManager"))
local PrivateState = require(script.Parent:WaitForChild("PrivateState"))

local M = {}
local player = Players.LocalPlayer
local gui: ScreenGui? = nil
local beDino: ScreenGui? = nil
local open = false
local release: (() -> ())? = nil
local pendingToken: string? = nil
local remote: RemoteEvent? = nil
local draw: () -> ()

local function place(o: GuiObject, r: any)
    o.Position, o.Size = UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.h)
end

-- The player's own progression (the same private value the shop pages read): owned auras / trails and the chosen ones.
local function progression(): any
    local ok, data = pcall(function() return HttpService:JSONDecode(PrivateState.str("ProgressionJson", "{}")) end)
    return if ok and typeof(data) == "table" then data else {}
end

local function send(action: string, id: string)
    if not Rules.Actions[action] or pendingToken ~= nil then return end
    if remote == nil then
        local folder = ReplicatedStorage:FindFirstChild("BeDinoRemotes")
        local found = folder and folder:FindFirstChild("ProgressionAction")
        remote = if found and found:IsA("RemoteEvent") then found else nil
    end
    if remote == nil then return end
    local token = HttpService:GenerateGUID(false)
    pendingToken = token
    task.delay(4, function() if pendingToken == token then pendingToken = nil end end) -- never stuck if the answer is lost
    ;(remote :: RemoteEvent):FireServer(action, id, token, false) -- the shop's own request: (action, id, token, replace)
end

local function tapTile(spec: any, tile: any)
    local what = Rules.tap(spec, tile)
    if what == nil then return end
    if what.open == "shop" then
        M.close()
        require(script.Parent:WaitForChild("ShopScreens")).openPage(what.tab, "auras") -- the existing shop page, no purchase here
        return
    end
    send(what.action, what.id)
end

local function drawRow(panel: Frame, lay: any, i: number, spec: any, p: any)
    local row = lay.rows[i]
    local label = K.Text(panel, spec.title .. "Label", spec.title, lay.text.row, "title")
    label.TextXAlignment = Enum.TextXAlignment.Left
    place(label, row.label)
    local list = if spec.kind == "aura" then p.auras else p.trails
    local chosen = if spec.kind == "aura" then p.equippedAura else p.equippedTrail
    local tiles = Rules.tiles(spec, (ProgressionConfig :: any)[spec.list], list, chosen)
    local scroll = Instance.new("ScrollingFrame")
    scroll.Name, scroll.BackgroundTransparency, scroll.BorderSizePixel, scroll.ScrollBarThickness, scroll.ZIndex = spec.title .. "Row", 1, 0, 4, panel.ZIndex + 1
    scroll.ScrollingDirection, scroll.CanvasSize = Enum.ScrollingDirection.X, UDim2.fromOffset(Rules.canvasWidth(#tiles, lay.tile), 0)
    place(scroll, row.strip)
    scroll.Parent = panel
    local size = Rules.nameSize(tiles, lay.tile.w)
    for n, tile in tiles do
        local b = K.HotbarSlot(scroll, "Tile_" .. (if tile.off then "off" else tile.id))
        b.Position, b.Size = UDim2.fromOffset((n - 1) * (lay.tile.w + lay.tile.gap), 0), UDim2.fromOffset(lay.tile.w, lay.tile.h - 6)
        K.ring(b, if tile.state == "on" then "equipped" elseif tile.off or tile.state == "locked" then "empty" else "rarity", tile.rank)
        b.Activated:Connect(function() tapTile(spec, tile) end)
        local nameH = 2 * (size + 2)
        if tile.icon then
            local side = math.max(16, math.min(lay.tile.w - 14, lay.tile.h - 6 - nameH - lay.text.perk - 14))
            local art = Theme.icon(b, tile.icon)
            if art then art.Position, art.Size = UDim2.fromOffset(math.floor((lay.tile.w - side) / 2), 4), UDim2.fromOffset(side, side) end
        end
        local word = K.Text(b, "Name", if tile.state == "locked" then Rules.ShopWord else tile.name, size, if tile.state == "locked" then "shiny" else "body", b.ZIndex + 8)
        word.TextWrapped, word.TextXAlignment = true, Enum.TextXAlignment.Center
        if tile.off then
            word.Position, word.Size = UDim2.fromOffset(2, 0), UDim2.new(1, -4, 1, 0)
        else
            word.Position, word.Size = UDim2.fromOffset(2, lay.tile.h - 6 - nameH - lay.text.perk - 10), UDim2.fromOffset(lay.tile.w - 4, nameH)
        end
        if tile.perk ~= "" and tile.state ~= "locked" then
            local perk = K.Text(b, "Perk", tile.perk, lay.text.perk, "income", b.ZIndex + 8)
            perk.Position, perk.Size = UDim2.fromOffset(2, lay.tile.h - 6 - lay.text.perk - 8), UDim2.fromOffset(lay.tile.w - 4, lay.text.perk + 4)
        end
        if tile.state == "locked" then
            local veil = K.StatPlate(b, "Lock") -- the dark veil over the picture; the yellow word stays above it
            veil.ZIndex, veil.Size = b.ZIndex + 5, UDim2.fromScale(1, 1)
        end
        if tile.state == "on" then
            local on = K.Text(b, "On", Rules.OnWord, lay.text.perk + 2, "income", b.ZIndex + 8)
            on.Position, on.Size = UDim2.new(1, -34, 0, 2), UDim2.fromOffset(32, lay.text.perk + 6)
        end
    end
end

draw = function()
    local g = gui
    if g == nil then return end
    for _, child in g:GetChildren() do child:Destroy() end
    local size = g.AbsoluteSize
    if size.X <= 0 or size.Y <= 0 then return end
    local lay = Rules.layout(size.X, size.Y, #Rules.Kinds)
    local cover = K.Cover(g, "EffectsCover", false)
    cover.Activated:Connect(function() M.close() end)
    local panel = K.Panel(g, "EffectsPanel")
    panel.ZIndex = 2
    place(panel, lay.panel)
    local header = K.Header(panel, lay.headerH)
    K.recolour(header, "paw") -- the orange header of the approved mock
    local title = K.Text(header, "Title", Rules.Title, lay.text.title, "title", header.ZIndex + 2)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Position, title.Size = UDim2.fromOffset(16, 0), UDim2.new(1, -(lay.headerH + 24), 1, 0)
    local close = K.CloseButton(header, lay.text.title)
    close.ZIndex = header.ZIndex + 2
    local side = lay.headerH - 12
    close.Position, close.Size = UDim2.new(1, -(side + 8), 0, 6), UDim2.fromOffset(side, side)
    close.Activated:Connect(function() M.close() end)
    local p = progression()
    for i, spec in Rules.Kinds do drawRow(panel, lay, i, spec, p) end
end

local function ensureGui(): ScreenGui?
    if gui then return gui end
    local playerGui = player:FindFirstChildOfClass("PlayerGui")
    local found = playerGui and playerGui:FindFirstChild("BeDinoUI")
    if not (found and found:IsA("ScreenGui")) then return nil end
    beDino = found
    local made = Instance.new("ScreenGui")
    made.Name, made.ResetOnSpawn, made.DisplayOrder, made.Enabled, made.IgnoreGuiInset = "EffectsWindowGui", false, 41, false, found.IgnoreGuiInset
    made.Parent = playerGui
    gui = made
    made:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() if open then draw() end end)
    -- another screen opening (the shared window's Screen attribute) closes this window
    found:GetAttributeChangedSignal("Screen"):Connect(function()
        if open and MenuManager.screen() ~= "" then M.close() end
    end)
    -- the answer to an equip (the shop's own result event) frees the next tap; the new choice arrives as the private ProgressionJson
    task.spawn(function()
        local folder = ReplicatedStorage:WaitForChild("BeDinoRemotes", 60)
        local result = folder and folder:WaitForChild("ProgressionResult", 60)
        if result and result:IsA("RemoteEvent") then
            result.OnClientEvent:Connect(function(token: any)
                if pendingToken == token then pendingToken = nil end
            end)
        end
    end)
    PrivateState.onChanged("ProgressionJson", function() if open then draw() end end)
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
