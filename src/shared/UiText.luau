--!strict
-- BD-1516 (docs/271 s3): the one text style of UI kit v2. FredokaOne for buttons and body text, LuckiestGuy for big numbers and titles,
-- a few sizes (a share of the viewport height, never under the 19 px phone / 14 px desktop floors of docs/114 s13), white words with
-- one dark UIStroke (Contextual, round joins, ~10 % of the size; StrokeSizingMode.ScaledSize where Studio has it, so the stroke follows
-- the font size, else a fixed px thickness). Pure numbers first (checked offline by tools/verify_ui_skin.py), then UiText.apply.
local Tok = require(script.Parent.UiTokens)

local U = {}
U.Faces = {
    fredoka = "rbxasset://fonts/families/FredokaOne.json",
    luckiest = "rbxasset://fonts/families/LuckiestGuy.json",
}
-- share: of the viewport height; face: U.Faces key
U.Styles = {
    small = {face = "fredoka", share = 0.022},
    body = {face = "fredoka", share = 0.026},
    button = {face = "fredoka", share = 0.03},
    number = {face = "luckiest", share = 0.036},
    title = {face = "luckiest", share = 0.046},
}
U.PhoneFloor, U.DesktopFloor = 19, 14
U.StrokeShare, U.StrokeMin = 0.10, 2
U.StrokeColour = Tok.Outline.text
U.White = Tok.White

-- The text size of a style on a viewport `viewportH` px tall (touch: the phone floor).
function U.size(style: string, viewportH: number, touch: boolean): number
    local s = U.Styles[style] or U.Styles.body
    return math.max(if touch then U.PhoneFloor else U.DesktopFloor, math.floor(viewportH * s.share + 0.5))
end

-- The stroke in px for a text size (the fixed-thickness fallback).
function U.stroke(size: number): number
    return math.max(U.StrokeMin, math.floor(size * U.StrokeShare + 0.5))
end

function U.face(style: string): string
    local s = U.Styles[style] or U.Styles.body
    return U.Faces[s.face]
end

-- Style a TextLabel / TextButton / TextBox: font, size, white, the one dark stroke. Returns the stroke.
function U.apply(label: TextLabel | TextButton | TextBox, style: string, size: number?): UIStroke
    local px = size or label.TextSize
    label.FontFace = Font.new(U.face(style), Enum.FontWeight.Bold, Enum.FontStyle.Normal)
    label.TextSize, label.TextColor3 = px, Color3.fromHex(U.White)
    label.TextStrokeTransparency = 1
    local stroke = label:FindFirstChildOfClass("UIStroke") or Instance.new("UIStroke")
    stroke.ApplyStrokeMode, stroke.LineJoinMode = Enum.ApplyStrokeMode.Contextual, Enum.LineJoinMode.Round
    stroke.Color = Color3.fromHex(U.StrokeColour)
    local scaled = pcall(function() (stroke :: any).StrokeSizingMode = (Enum :: any).StrokeSizingMode.ScaledSize end)
    stroke.Thickness = if scaled then U.StrokeShare else U.stroke(px) -- (ScaledSize on text: Thickness is a share of the font size)
    stroke.Parent = label
    label:SetAttribute("UiTextStyle", style)
    return stroke
end

return U
