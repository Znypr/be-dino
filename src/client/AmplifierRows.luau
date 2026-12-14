--!strict
-- BD-1535 (owner 2026-12-14, the shop test v2 AMPLIFIER rows; Config.AmplifiersEnabled, off by default): the HUD rows "+10% Growth",
-- "+15% Speed", "+20% Food", one per kind the player's owned bundle parts really add (the server's AmplifierService publishes the whole percents
-- to the owner as the private state AmpGrowthPct / AmpSpeedPct / AmpFoodPct, from the CACHED profile; this file only reads and draws them).
-- Rows with a percent of 0 are not drawn, so a player with no pack sees nothing. Owner 2026-12-13: the rows show while hunting (on the island)
-- and give their slot to the pen panel off the island, so a row is hidden while PenRules.panelVisible says the player stands off the island and
-- the pen panel is on.
-- BD-1532 (the HUD) calls AmplifierRows.mount(parent) and places the returned frame; nothing else requires this file. Built through Shared/UiKit.
--   local rows = AmplifierRows.mount(parent)   -- rows.frame (a transparent Frame, AutomaticSize Y, top right), rows.destroy()
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Amps = require(Shared:WaitForChild("AmplifierRules"))
local Pen = require(Shared:WaitForChild("PenRules"))
local V2 = require(Shared:WaitForChild("ShopV2Rules"))
local Slots = require(Shared:WaitForChild("AssetSlots"))
local K = require(Shared:WaitForChild("UiKit"))
local PrivateState = require(script.Parent:WaitForChild("PrivateState"))

local M = {}
M.RowW = 190
M.CheckSeconds = 0.5

-- The part picture of one kind (the first bundle whose slot holds an upload), or nil: the row then shows its words only.
local function iconFor(kind: string): any
    for _, bundle in V2.Bundles do
        for _, part in bundle.parts do
            if part.perk and part.perk.kind == kind then
                local id = Slots.image(V2.partSlot(bundle, part.id))
                if id then return id end
            end
        end
    end
    return nil
end

local function touchMode(): boolean
    local ok, preferred = pcall(function() return (UserInputService :: any).PreferredInput end)
    if ok and preferred ~= nil then return preferred == (Enum :: any).PreferredInput.Touch end
    return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function totals(): any
    local t = {}
    for kind, name in Amps.AttributeNames do t[kind] = PrivateState.num(name) end
    return t
end

function M.mount(parent: Instance): {frame: Frame, destroy: () -> ()}
    local player = Players.LocalPlayer
    local frame = Instance.new("Frame")
    frame.Name, frame.BackgroundTransparency, frame.AutomaticSize = "AmplifierRows", 1, Enum.AutomaticSize.Y
    frame.AnchorPoint, frame.Position, frame.Size = Vector2.new(1, 0), UDim2.new(1, -12, 0, 0), UDim2.fromOffset(M.RowW, 0)
    local layout = Instance.new("UIListLayout")
    layout.SortOrder, layout.Padding, layout.HorizontalAlignment = Enum.SortOrder.LayoutOrder, UDim.new(0, 4), Enum.HorizontalAlignment.Right
    layout.Parent = frame
    frame.Parent = parent
    local connections: {RBXScriptConnection} = {}
    local size = if touchMode() then 19 else 16
    local rowH = size + 14

    local function draw()
        for _, child in frame:GetChildren() do if child:IsA("GuiObject") then child:Destroy() end end
        if Config.AmplifiersEnabled ~= true then return end
        for i, row in Amps.rows(totals()) do
            local plate = K.StatPlate(frame, "Amp_" .. row.kind)
            plate.LayoutOrder, plate.Size = i, UDim2.fromOffset(M.RowW, rowH)
            local textX = 6
            local icon = K.Icon(plate, "Icon", iconFor(row.kind), plate.ZIndex + 1)
            if icon then
                icon.Position, icon.Size = UDim2.fromOffset(4, 2), UDim2.fromOffset(rowH - 4, rowH - 4)
                textX = rowH + 4
            end
            local words = K.Text(plate, "Words", row.text, size, "income", plate.ZIndex + 2)
            words.TextXAlignment = Enum.TextXAlignment.Left
            words.Position, words.Size = UDim2.fromOffset(textX, 0), UDim2.new(1, -textX - 4, 1, 0)
        end
    end
    local function visible(): boolean
        if Config.PenPanelEnabled ~= true then return true end
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
        if not root then return true end
        return not Pen.panelVisible(root.Position.X, root.Position.Z) -- off the island the pen panel takes this slot
    end

    for _, name in Amps.AttributeNames do
        table.insert(connections, PrivateState.onChanged(name, draw))
    end
    local since = 0
    table.insert(connections, RunService.Heartbeat:Connect(function(dt: number)
        since += dt
        if since < M.CheckSeconds then return end
        since = 0
        local on = visible()
        if frame.Visible ~= on then frame.Visible = on end
    end))
    draw()
    return {
        frame = frame,
        destroy = function()
            for _, c in connections do c:Disconnect() end
            frame:Destroy()
        end,
    }
end

return M
