--!strict
-- BD-1380 (Config.WeatherPackFxEnabled): the FX-lab pack layer of the weather. Built once by WeatherVisuals, only while the flag is on.
--   * Layers (Shared/WeatherPackFx.Layers) are appended to the weather's own rig tables, so the main loop drives them exactly like the
--     existing emitters: only the active weather emits, ramped with it, Settings Weather Full / Lite / Off, phone density, zoom growth
--     (except `fixed` sky layers), nothing inside the cave hall and nothing with Reduce Motion.
--   * hit(kind, position) plays a pooled one-shot set (WeatherPackFx.Hits) where a bolt lands, a lava bomb lands or a quake crack opens.
--     The callers (WeatherStrikes, WeatherQuake) only call it through ctx.packHit, which is nil while the flag is off.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local P = require(Shared.WeatherPackFx)
local Kit = require(script.Parent.PackFxKit)
type Emitter = {e: ParticleEmitter, rate: number, fixed: boolean}

return function(ctx: any, rig: {[string]: {Emitter}}, rigParts: {[string]: {{part: Part, offset: Vector3, base: Vector3}}})
    local folder: Folder = ctx.folder
    local DENSITY: number = ctx.DENSITY
    local volume = ctx.kit.volume

    local function v3(t: {number}): Vector3 return Vector3.new(t[1], t[2], t[3]) end
    local function place(id: string, part: Part, offset: Vector3, items: {Emitter})
        rig[id] = rig[id] or {} rigParts[id] = rigParts[id] or {}
        for _, item in items do table.insert(rig[id], item) end
        table.insert(rigParts[id], {part = part, offset = offset, base = part.Size})
    end

    for weatherId, layers in P.Layers do
        for _, l in layers do
            local vol = (P.Volumes :: any)[l.at]
            if vol.ring then
                -- four volumes around the player, each with a quarter of the rate
                for _, dir in {Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis} do
                    local part = volume(v3(vol.size))
                    local e = Kit.layerEmitter(part, l)
                    place(weatherId, part, v3(vol.offset) + dir * vol.ring, {{e = e, rate = l.rate / 4 * DENSITY, fixed = true}})
                end
            else
                local part = volume(v3(vol.size))
                local e = Kit.layerEmitter(part, l)
                place(weatherId, part, v3(vol.offset), {{e = e, rate = l.rate * DENSITY, fixed = l.fixed == true}})
            end
        end
    end

    -- pooled hit sets: POOL holders per kind, each with one attachment + emitter per step
    local PARKED = Vector3.new(0, -4000, 0)
    local POOL = 3
    type Slot = {holder: Part, steps: {{e: ParticleEmitter, hit: P.Hit}}, busyUntil: number}
    local pools: {[string]: {Slot}} = {}
    for kind, hits in P.Hits do
        pools[kind] = {}
        for _ = 1, POOL do
            local holder = Kit.holder(folder)
            holder.Position = PARKED
            local steps = {}
            for _, h in hits do
                local a = Instance.new("Attachment")
                a.Position = Vector3.new(0, h.lift or 0, 0)
                a.Parent = holder
                table.insert(steps, {e = Kit.hitEmitter(a, h), hit = h})
            end
            table.insert(pools[kind], {holder = holder, steps = steps, busyUntil = 0})
        end
    end
    local function hit(kind: string, position: Vector3)
        local pool = pools[kind]
        if not pool then return end
        local now = os.clock()
        for _, slot in pool do
            if slot.busyUntil <= now then
                slot.busyUntil = now + 1.6
                slot.holder.Position = position
                for _, step in slot.steps do step.e:Emit(Kit.count(step.hit, DENSITY)) end
                return
            end
        end
    end
    return {hit = hit}
end
