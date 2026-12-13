--!strict
-- BD-1517 (docs/271 s4): the one motion of UI kit v2. A press shrinks a button to 0.92 (Quad Out, 0.1 s), the release springs it back
-- (Back Out, 0.3 s); a panel pops from 0.8 to 1 (Back Out, 0.3 s). The kit sounds: ui_click on a press, ui_open on a pop (Shared/Sfx,
-- which honours SOUND OFF). Reduce Motion (the player's ReduceMotion attribute) skips the tweens, the sounds stay.
-- (Shared/UIMotion, BD-1182, is the older preset table behind MotionPresetsEnabled; kit v2 pieces use this module instead.)
-- Pure numbers in KitMotion.Spec (checked offline by tools/verify_ui_skin.py); every Roblox call is inside a function.
local M = {}
M.Spec = {
    press = {scale = 0.92, time = 0.1, style = "Quad", dir = "Out"},
    release = {scale = 1, time = 0.3, style = "Back", dir = "Out"},
    pop = {from = 0.8, to = 1, time = 0.3, style = "Back", dir = "Out"},
    clickSound = "ui_click",
    openSound = "ui_open",
}

local function reduced(): boolean
    local player = game:GetService("Players").LocalPlayer
    return player ~= nil and player:GetAttribute("ReduceMotion") == true
end
local function play(name: string)
    local ok, Sfx = pcall(function() return require(script.Parent:WaitForChild("Sfx")) :: any end)
    if ok and Sfx then pcall(Sfx.play, name) end
end
local function scaleOf(o: GuiObject): UIScale
    local s = o:FindFirstChild("KitMotionScale") :: UIScale?
    if s then return s end
    local made = Instance.new("UIScale")
    made.Name = "KitMotionScale"
    made.Parent = o
    return made
end
local function tween(s: UIScale, to: number, spec: any)
    local info = TweenInfo.new(spec.time, (Enum.EasingStyle :: any)[spec.style], (Enum.EasingDirection :: any)[spec.dir])
    game:GetService("TweenService"):Create(s, info, {Scale = to}):Play()
end
local function pointer(input: InputObject): boolean
    return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

-- Press / release on a button (mouse and touch); an activation plays the kit click unless `silent`. Returns the connections.
function M.bind(button: GuiButton, silent: boolean?): {RBXScriptConnection}
    local s = scaleOf(button)
    local out = {}
    table.insert(out, button.InputBegan:Connect(function(input: InputObject)
        if pointer(input) and not reduced() then tween(s, M.Spec.press.scale, M.Spec.press) end
    end))
    table.insert(out, button.InputEnded:Connect(function(input: InputObject)
        if not pointer(input) then return end
        if reduced() then s.Scale = 1 else tween(s, M.Spec.release.scale, M.Spec.release) end
    end))
    if not silent then table.insert(out, button.Activated:Connect(function() play(M.Spec.clickSound) end)) end
    return out
end

-- A panel opening: 0.8 to 1 with a small overshoot, and the open sound unless `silent`.
function M.pop(panel: GuiObject, silent: boolean?)
    local s = scaleOf(panel)
    if reduced() then
        s.Scale = M.Spec.pop.to
    else
        s.Scale = M.Spec.pop.from
        tween(s, M.Spec.pop.to, M.Spec.pop)
    end
    if not silent then play(M.Spec.openSound) end
end

return M
