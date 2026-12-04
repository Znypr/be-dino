--!nonstrict
-- FX lab prototype (BD-1378, owner 2026-12-04 "this could be used for a trail" + "try packs first"): the "dual twirl" from the free
-- Creator Store "Anime VFX Pack" (13295712552, P05 in the lab) as a dino trail. Lab places only; nothing here ships yet.
-- The pack's look: two camera-facing Beams with the same scrolling twist texture (5942218263, TextureSpeed 0.8):
--   core  LightEmission 0 (normal blend: the texture's dark strands draw dark)   glow  LightEmission 1 (additive), coloured, wider.
-- As a trail: SEG beam segments chained along the last SPAN seconds of the tail's path (bends with the path), tapering and fading.
local RunService = game:GetService("RunService")
local TEX = "rbxassetid://5942218263" -- third-party (P05 pack); register in docs/77 before any game use
local SEG, SPAN = 4, 1.0
local CORE_W, GLOW_W, GLOW_BRIGHT = 10, 16, 4

local M = {}

-- dino: a Model with "head" and "tail" parts; colours: {core = Color3, glow = Color3}. Returns {update = fn(t), destroy = fn()}.
function M.attach(dino: Model, colours, parent: Instance)
    local cf, size = dino:GetBoundingBox()
    local head, tail
    for _, p in dino:GetDescendants() do
        if p:IsA("BasePart") then
            local n = p.Name:lower()
            if n:find("head") then head = p elseif n:find("tail") then tail = p end
        end
    end
    local pts = {}
    for k = 0, SEG do
        local p = Instance.new("Part")
        p.Anchored, p.Transparency, p.CanCollide, p.CanQuery, p.CanTouch, p.Size = true, 1, false, false, false, Vector3.one * 0.2
        p.Parent = parent
        pts[k] = {part = p, att = Instance.new("Attachment", p)}
    end
    for k = 1, SEG do
        local f0, f1 = (k - 1) / SEG, k / SEG
        local function beam(w, col, le, bright)
            local b = Instance.new("Beam")
            b.Attachment0, b.Attachment1 = pts[k - 1].att, pts[k].att
            b.Texture, b.TextureMode, b.TextureLength, b.TextureSpeed = TEX, Enum.TextureMode.Stretch, 1, 0.8
            b.FaceCamera, b.Segments = true, 20
            b.Width0, b.Width1 = w * (1 - 0.7 * f0), w * (1 - 0.7 * f1)
            b.LightEmission, b.LightInfluence, b.Brightness = le, 0, bright
            b.Color = ColorSequence.new(col)
            b.Transparency = NumberSequence.new(math.min(1, f0 * 0.9), math.min(1, f1 * 0.9))
            b.Parent = pts[k - 1].part
        end
        beam(CORE_W, colours.core, 0, 1)
        beam(GLOW_W, colours.glow, 1, GLOW_BRIGHT)
    end
    local hist = {}
    local function sample(at)
        for j = 1, #hist - 1 do
            local a, b = hist[j], hist[j + 1]
            if a.t >= at and b.t <= at then return a.p:Lerp(b.p, (a.t - at) / math.max(a.t - b.t, 1e-4)) end
        end
        return hist[#hist].p
    end
    local self = {}
    function self.update(t: number)
        local tp = (tail or head).Position
        table.insert(hist, 1, {t = t, p = tp})
        while #hist > 3 and hist[#hist].t < t - SPAN - 0.1 do table.remove(hist) end
        for k = 0, SEG do pts[k].part.CFrame = CFrame.new(sample(t - SPAN * k / SEG) + Vector3.new(0, 0.25 * k / SEG, 0)) end
    end
    function self.destroy() for k = 0, SEG do pts[k].part:Destroy() end end
    return self
end

M.Colours = {
    packPurple = {core = Color3.new(1, 1, 1), glow = Color3.fromRGB(118, 0, 255)},
    violetPink = {core = Color3.fromRGB(120, 40, 200), glow = Color3.fromRGB(255, 110, 240)},
    navyCyan = {core = Color3.fromRGB(30, 60, 160), glow = Color3.fromRGB(60, 230, 255)},
    redFire = {core = Color3.fromRGB(160, 30, 10), glow = Color3.fromRGB(255, 150, 30)},
}

return M
