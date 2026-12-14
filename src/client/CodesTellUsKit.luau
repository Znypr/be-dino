--!strict
-- BD-1525 (owner 2026-12-14 "add the 5 new menus to the game"): the Codes and Tell us! panels in the kit look the owner reviewed in the Studio
-- mock (build/studio-shop-test/menus_step.luau, CodesWindow + FeedbackWindow). ONLY used while Config.KitMenusV2Enabled is on (GiftsPanel and
-- FeedbackClient pick this builder; flag off = their old panels, unchanged).
-- Everything is drawn through Shared/UiKit (docs/267, docs/268, docs/271): no colour, outline, corner, gradient or font of its own. A blue
-- header for Codes, a purple one for Tell us!. Instances only, no remotes: the two scripts keep their own remotes and server rules.
-- Pure helpers (questions, clip, counter, send gate) are plain functions so tools/verify_kit_codes_tellus.py can drive them.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UiKit = require(Shared:WaitForChild("UiKit")) :: any

local M = {}

M.HeaderH = 56
M.MaxChars = 140 -- same as PlaytestFeedback.MaxTextLength (the check compares them)
M.Questions = table.freeze({
    {key = "fun", label = "Is it fun?", options = table.freeze({"Not really", "It's OK", "Love it!"})},
    {key = "level", label = "How hard?", options = table.freeze({"Too easy", "Just right", "Too hard"})},
    {key = "looks", label = "Looks?", options = table.freeze({"Not great", "It's OK", "Awesome!"})},
})
M.Words = table.freeze({
    codesHeader = "Codes",
    codesAsk = "Got a code? Type it here!",
    codesHint = "New codes come with updates!",
    redeem = "Redeem!",
    send = "Send!",
    tellHeader = "Tell us!",
    more = "Tell us more! (optional)",
    pickFirst = "Tap an answer first!",
})

-- The text cut to at most `max` letters (whole letters, never half of one).
function M.clip(text: string, max: number?): string
    local limit = max or M.MaxChars
    local n = utf8.len(text)
    if n == nil then return string.sub(text, 1, limit) end
    if n <= limit then return text end
    return string.sub(text, 1, (utf8.offset(text, limit + 1) or (#text + 1)) - 1)
end

function M.counter(text: string): string
    return string.format("%d/%d", utf8.len(text) or #text, M.MaxChars)
end

-- May Send go out? One answer or some words is enough (the server's PlaytestFeedback.sanitize says the same).
function M.canSend(picks: {[string]: number}, text: string): boolean
    for _, q in M.Questions do
        local n = picks[q.key]
        if n ~= nil and n >= 1 and n <= 3 then return true end
    end
    return text ~= ""
end

-- One kit window: a dark panel with a coloured header (role "blue" / "purple"), the title at the left and the kit X at the right.
-- Returns the panel, the body (a see-through frame under the header) and the close button.
function M.window(parent: Instance, name: string, title: string, role: string, width: number, height: number): (Frame, Frame, TextButton)
    local panel = UiKit.Panel(parent, name) :: Frame
    panel.AnchorPoint, panel.Position, panel.Size, panel.Visible = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(width, height), false
    local header = Instance.new("Frame")
    header.Name, header.Size, header.ZIndex = "Header", UDim2.new(1, 0, 0, M.HeaderH), panel.ZIndex + 1
    UiKit.surface(header, role)
    header.Parent = panel
    local words = UiKit.Text(header, "Title", title, 28, "title", header.ZIndex + 1) :: TextLabel
    words.Size, words.Position, words.TextXAlignment = UDim2.new(1, -80, 1, 0), UDim2.fromOffset(16, 0), Enum.TextXAlignment.Left
    local close = UiKit.CloseButton(header, 22) :: TextButton
    close.AnchorPoint, close.Position, close.Size = Vector2.new(1, 0.5), UDim2.new(1, -8, 0.5, 0), UDim2.fromOffset(44, 44)
    close.ZIndex = header.ZIndex + 1
    local body = Instance.new("Frame")
    body.Name, body.BackgroundTransparency, body.BorderSizePixel, body.ZIndex = "Body", 1, 0, panel.ZIndex + 1
    body.Position, body.Size = UDim2.fromOffset(0, M.HeaderH), UDim2.new(1, 0, 1, -M.HeaderH)
    body.Parent = panel
    return panel, body, close
end

-- A line of kit words inside `parent` (wraps, at the left or centred).
function M.line(parent: Instance, name: string, words: string, size: number, kind: string?, x: number, y: number, w: number, h: number, centre: boolean?): TextLabel
    local t = UiKit.Text(parent, name, words, size, kind or "body") :: TextLabel
    t.Position, t.Size, t.TextWrapped = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h), true
    t.TextXAlignment = if centre then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left
    return t
end

-- An answer / result line: green kit words for a good answer, white for the rest.
function M.say(label: TextLabel, words: string, good: boolean)
    label.Text = words
    UiKit.restyle(label, 18, if good then "income" else "body")
    label.TextWrapped = true
end

function M.button(parent: Instance, name: string, role: string, words: string, size: number, x: number, y: number, w: number, h: number): TextButton
    local b = UiKit.Button(parent, name, role, words, size) :: TextButton
    b.Position, b.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h)
    return b
end

-- The Codes window body: the ask line, the code box, the Redeem button, the answer line and the hint. Returns the parts.
function M.buildCodes(parent: Instance): {[string]: any}
    local panel, body, close = M.window(parent, "GiftsPanel", M.Words.codesHeader, "blue", 380, 280)
    local parts: {[string]: any} = {panel = panel, body = body, close = close}
    parts.ask = M.line(body, "CodeTitle", M.Words.codesAsk, 20, "body", 16, 10, 348, 28, true)
    local box = UiKit.Field(body, "CodeBox", "Type code here", 20) :: TextBox
    box.Position, box.Size = UDim2.fromOffset(16, 44), UDim2.fromOffset(348, 44)
    parts.box = box
    parts.redeem = M.button(body, "Redeem", "primary", M.Words.redeem, 20, 110, 98, 160, 44)
    parts.answer = M.line(body, "Answer", "", 18, "body", 16, 146, 348, 40, true)
    parts.groupTitle = M.line(body, "GroupTitle", "Group gift", 20, "body", 16, 196, 348, 24)
    parts.groupLine = M.line(body, "GroupLine", "", 16, "hint", 16, 222, 348, 36)
    parts.chest = M.button(body, "OpenChest", "paw", "Open", 20, 16, 264, 140, 44)
    parts.hint = M.line(body, "Hint", M.Words.codesHint, 16, "hint", 16, 0, 348, 22, true)
    local hint = parts.hint :: TextLabel
    hint.Position = UDim2.new(0, 16, 1, -30) -- the body's bottom: the panel is 280 high, 400 with the group chest
    return parts
end

-- The Tell us! window body: three questions with three answers each, the 140-letter box with its counter, Send! and the note line.
-- picks[key] = 1..3 is kept by the caller through onPick. Returns the parts.
function M.buildTellUs(parent: Instance, onPick: (string, number) -> ()): {[string]: any}
    local panel, body, close = M.window(parent, "FeedbackPanel", M.Words.tellHeader, "purple", 460, 410)
    local parts: {[string]: any} = {panel = panel, body = body, close = close}
    local choices: {[string]: {any}} = {}
    for i, q in M.Questions do
        local y = 12 + (i - 1) * 56
        M.line(body, "Label_" .. q.key, q.label, 18, "body", 16, y, 104, 44)
        choices[q.key] = {}
        for k, word in q.options do
            local b = M.button(body, "Face_" .. q.key .. "_" .. k, "neutral", word, 16, 122 + (k - 1) * 110, y, 102, 44)
            choices[q.key][k] = b
            b.Activated:Connect(function()
                onPick(q.key, k)
                for j, other in choices[q.key] do UiKit.select(other, j == k) end
            end)
        end
    end
    parts.choices = choices
    local box = UiKit.Field(body, "FeedbackText", M.Words.more, 18) :: TextBox
    box.Position, box.Size = UDim2.fromOffset(16, 184), UDim2.fromOffset(428, 76)
    box.MultiLine, box.TextWrapped, box.TextYAlignment = true, true, Enum.TextYAlignment.Top
    parts.box = box
    parts.count = M.line(body, "Count", M.counter(""), 16, "hint", 344, 264, 100, 20)
    ;(parts.count :: TextLabel).TextXAlignment = Enum.TextXAlignment.Right
    parts.status = M.line(body, "FeedbackStatus", "", 18, "body", 16, 264, 320, 24)
    parts.send = M.button(body, "FeedbackSend", "primary", M.Words.send, 22, 140, 296, 180, 48)
    box:GetPropertyChangedSignal("Text"):Connect(function()
        local cut = M.clip(box.Text)
        if cut ~= box.Text then box.Text = cut return end
        ;(parts.count :: TextLabel).Text = M.counter(box.Text)
    end)
    return parts
end

return M
