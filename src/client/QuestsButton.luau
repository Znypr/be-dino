--!strict
-- BD-1534 (Config.QuestsV2Enabled, owner 2026-12-14; Ride a Dino's "Daily Quests" button with its 0/5 bar, top of the left stack): the HUD button
-- that opens the Quests window (client/QuestsWindow). HudV3 / PhoneHud (BD-1532) mounts it with
--     require(script.Parent.QuestsButton).mount(parent)
-- and places it (Position / Size) in its layout; mount only gives it a first size and the pieces: the Quests colour, the icon, the word, a green
-- bar with "n/5" (done quests of the five) and the red "!" ONLY while something can be claimed. Built through Shared/UiKit (docs/267, 268); the
-- counting is Shared/QuestsRules. Flag off: mount draws nothing visible and starts nothing (no fetch, no polling).
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Rules = require(Shared:WaitForChild("QuestsRules"))
local Slots = require(Shared:WaitForChild("AssetSlots"))
local K = require(Shared:WaitForChild("UiKit"))

local M = {}
M.Size = Vector2.new(150, 52) -- the first size; the HUD layout may change it
local ROLE = if K.Tokens.Roles.yellow then "yellow" else "paw" -- the Quests colour (a "yellow" token role when UiTokens has one)

-- parent: the HUD layer to put the button in. Returns the button (already wired); mounting twice in one parent returns the first one.
function M.mount(parent: GuiObject): TextButton
    local old = parent:FindFirstChild("QuestsButton")
    if old and old:IsA("TextButton") then return old end
    local b = K.Button(parent, "QuestsButton", ROLE)
    b.Size = UDim2.fromOffset(M.Size.X, M.Size.Y)
    if (Config :: any).QuestsV2Enabled ~= true then
        b.Visible = false -- flag off: nothing to show or to start
        return b
    end
    local window = require(script.Parent:WaitForChild("QuestsWindow"))
    local icon = K.Icon(b, "Icon", Slots.image("v3_hd2_quests"), b.ZIndex + 2)
    if icon then
        local ar = Instance.new("UIAspectRatioConstraint")
        ar.DominantAxis, ar.Parent = Enum.DominantAxis.Height, icon
        icon.AnchorPoint, icon.Position, icon.Size = Vector2.new(0, 0.5), UDim2.new(0, 6, 0.5, 0), UDim2.fromScale(0.3, 0.8)
    end
    local left = if icon then 0.3 else 0.04
    local word = K.Text(b, "Word", Rules.Title, 18, "body", b.ZIndex + 2)
    word.Position, word.Size = UDim2.fromScale(left + 0.05, 0.04), UDim2.fromScale(0.95 - left - 0.12, 0.46)
    local track = K.StatPlate(b, "Bar")
    track.Position, track.Size = UDim2.fromScale(left + 0.05, 0.54), UDim2.fromScale(0.95 - left - 0.1, 0.34)
    local fill = Instance.new("Frame")
    fill.Name, fill.BorderSizePixel, fill.ZIndex, fill.Size = "Fill", 0, track.ZIndex + 1, UDim2.fromScale(0, 1)
    K.surface(fill, "primary")
    fill.Parent = track
    local count = K.Text(track, "Count", Rules.summary({}).words, 14, "body", track.ZIndex + 3)
    count.Size = UDim2.fromScale(1, 1)
    local badge = K.Badge(b, 24)
    badge.Visible = false

    local function render()
        local s = Rules.summary(window.rows())
        count.Text = s.words
        fill.Visible = s.fraction > 0
        fill.Size = UDim2.fromScale(math.max(s.fraction, 0.08), 1)
        badge.Visible = s.badge -- the "!" only while something can be claimed (UI one job)
    end
    window.onChanged(render)
    b.Activated:Connect(function() window.toggle() end)
    window.start()
    render()
    return b
end

return M
