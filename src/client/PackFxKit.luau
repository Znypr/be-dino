--!strict
-- BD-1380: turns Shared/WeatherPackFx recipes (layers and hits) into ParticleEmitters. Used by WeatherPack (weather layers and hits) and
-- MutationStrike (the mutation strike). Pure property mapping plus two small builders; no loop of its own.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local P = require(Shared.WeatherPackFx)
local Kit = {}

local function num(points: {{number}}, k: number?): NumberSequence
    local list = {}
    for i, kp in points do list[i] = NumberSequenceKeypoint.new(kp[1], kp[2] * (k or 1)) end
    if #list == 1 then return NumberSequence.new(list[1].Value) end
    return NumberSequence.new(list)
end
Kit.num = num

-- resolve(slot) turns a MutationLook slot name into {r,g,b}; plain {r,g,b} entries pass through
local function rgbOf(entry: any, resolve: ((string) -> {number})?): Color3
    local c: any = entry
    if type(entry) == "string" then c = if resolve then resolve(entry) else {255, 255, 255} end
    return Color3.fromRGB(c[1], c[2], c[3])
end
function Kit.colours(list: {any}, resolve: ((string) -> {number})?): ColorSequence
    if #list <= 1 then return ColorSequence.new(rgbOf(list[1] or {255, 255, 255}, resolve)) end
    return ColorSequence.new(rgbOf(list[1], resolve), rgbOf(list[#list], resolve))
end

local function texProps(e: ParticleEmitter, key: string)
    local t = P.Tex[key]
    e.Texture = "rbxassetid://" .. tostring(t.id)
    local layout = P.layout(t.grid)
    if layout then
        e.FlipbookLayout = (Enum.ParticleFlipbookLayout :: any)[layout]
        e.FlipbookMode = (Enum.ParticleFlipbookMode :: any)[t.mode]
        if t.fps then e.FlipbookFramerate = NumberRange.new(t.fps) end
    end
end

-- A continuous layer emitter (Rate is driven by the weather loop; it starts off).
function Kit.layerEmitter(parent: Instance, l: P.Layer): ParticleEmitter
    local e = Instance.new("ParticleEmitter")
    e.Name = "WeatherPack_" .. l.name
    texProps(e, l.tex)
    e.Enabled, e.Rate, e.LockedToPart = false, 0, false
    e.Lifetime = NumberRange.new(l.life[1], l.life[2])
    e.Speed = NumberRange.new(l.speed[1], l.speed[2])
    e.EmissionDirection = (Enum.NormalId :: any)[l.dir]
    if l.spread then e.SpreadAngle = Vector2.new(l.spread[1], l.spread[2]) end
    e.Size = num(l.size, l.scale)
    e.Transparency = num(l.transparency)
    e.Color = Kit.colours(l.color)
    e.LightEmission, e.Brightness, e.LightInfluence = l.light, l.bright, 0
    e.Orientation = (Enum.ParticleOrientation :: any)[l.orient]
    if l.rot then e.Rotation = NumberRange.new(l.rot[1], l.rot[2]) end
    if l.rotSpeed then e.RotSpeed = NumberRange.new(l.rotSpeed[1], l.rotSpeed[2]) end
    if l.accel then e.Acceleration = Vector3.new(l.accel[1], l.accel[2], l.accel[3]) end
    if l.drag then e.Drag = l.drag end
    if l.squash then e.Squash = num(l.squash) end
    if l.startRandom then e.FlipbookStartRandom = true end
    e.Parent = parent
    return e
end

-- A one-shot emitter for a hit step (fired with :Emit). Flat hits lie on the ground: VelocityPerpendicular, emitted up at almost no speed.
function Kit.hitEmitter(parent: Instance, h: P.Hit, resolve: ((string) -> {number})?): ParticleEmitter
    local e = Instance.new("ParticleEmitter")
    e.Name = "PackHit_" .. h.tex
    texProps(e, h.tex)
    e.Enabled, e.Rate, e.LockedToPart = false, 0, false
    e.Lifetime = NumberRange.new(h.life[1], h.life[2])
    if h.flat then
        e.Orientation, e.EmissionDirection, e.Speed = Enum.ParticleOrientation.VelocityPerpendicular, Enum.NormalId.Top, NumberRange.new(0.01)
    else
        e.Orientation = (Enum.ParticleOrientation :: any)[h.orient or "FacingCamera"]
        local s = h.speed or {0, 0}
        e.Speed, e.EmissionDirection = NumberRange.new(s[1], s[2]), Enum.NormalId.Top
    end
    if h.spread then e.SpreadAngle = Vector2.new(h.spread[1], h.spread[2]) end
    e.Size = num(h.size or {{0, 1}, {1, 1}}, h.scale)
    e.Transparency = num(h.transparency or {{0, 0}, {0.8, 0}, {1, 1}})
    e.Color = Kit.colours(h.color, resolve)
    e.LightEmission, e.Brightness, e.LightInfluence = h.light or 0.2, h.bright or 1, 0
    if h.rot then e.Rotation = NumberRange.new(h.rot[1], h.rot[2]) end
    if h.rotSpeed then e.RotSpeed = NumberRange.new(h.rotSpeed[1], h.rotSpeed[2]) end
    if h.accel then e.Acceleration = Vector3.new(h.accel[1], h.accel[2], h.accel[3]) end
    e.Parent = parent
    return e
end

-- An invisible anchored holder part (no collision, no queries).
function Kit.holder(parent: Instance, size: Vector3?): Part
    local part = Instance.new("Part")
    part.Name = "PackFxHolder"
    part.Size, part.Transparency = size or Vector3.new(1, 0.2, 1), 1
    part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = true, false, false, false, false
    part.Parent = parent
    return part
end

-- Emit count, at least 1 for single big flipbooks; density = phone/tablet factor.
function Kit.count(h: P.Hit, density: number): number
    if h.count <= 1 then return 1 end
    return math.max(1, math.floor(h.count * density + 0.5))
end

return Kit
