--!strict
-- Creature rig pipeline, game side (owner 2026-12-15: 35 creatures, Compy is the proof of concept). Poses a SKINNED low-poly model
-- (MeshParts weighted to Bones, built by tools/blender/creature_rig) by setting Bone.Transform every step:
--   * body-plan poses from CreatureRigData (generated from the same templates Blender previews), blended by weight
--     (sneak 0..1 eases in and out, so idle -> sneak idle -> sneak walk never pops);
--   * legs by 2-bone IK onto ankle targets that stay planted on the ground: lowering the pelvis bends the knees instead of
--     sinking the feet, and the walk cycle moves the targets with a stride matched to the ground speed (no foot sliding);
--   * small procedural idle (breath, tail swish, head look) and walk (pelvis bob, counter-sway, arm swing) layers.
-- Nothing species-specific here: joint positions are read from the model's own Bones, everything else from the data module.
local Data = require(script.Parent.CreatureRigData)

local CreatureRig = {}

local rad = math.rad
local TAU = math.pi * 2

type Leg = {upper: number, lower: number, foot: number, parent: number, hip: Vector3, knee: Vector3, ankle: Vector3,
    l1: number, l2: number, pole: Vector3, side: number}

local function ease(cur: number, target: number, rate: number, dt: number): number
    return cur + (target - cur) * math.min(1, dt * rate)
end

-- Bones of a visual in parent-first order, with their rest frames in the RootPart's space (the model space everything is posed in).
function CreatureRig.attach(visual: Model, height: number): any?
    local speciesId = visual:GetAttribute("LPSpecies")
    local sp = if type(speciesId) == "string" then (Data.species :: any)[speciesId] else nil
    local tpl = sp and (Data.templates :: any)[sp.template]
    if not tpl then return nil end
    local rootPart: BasePart? = nil
    for _, d in visual:GetDescendants() do
        if d:IsA("Bone") and d.Parent and d.Parent:IsA("BasePart") then rootPart = d.Parent :: BasePart break end
    end
    if not rootPart then return nil end
    local list, index = {}, {}
    local function walk(inst: Instance, parentIdx: number?)
        for _, c in inst:GetChildren() do
            if c:IsA("Bone") then
                local restLocal = c.CFrame
                local rest = (if parentIdx then list[parentIdx].rest else CFrame.identity) * restLocal
                table.insert(list, {inst = c, parent = parentIdx, rest = rest, restInv = rest:Inverse()})
                index[c.Name] = #list
                walk(c, #list)
            end
        end
    end
    walk(rootPart, nil)
    -- the model's own facing: data is written for forward = -Z, up = +Y, but an imported rig root can face any way (Studio 2026-12-15:
    -- the Compy rig faced +Z in its root's space). F turns data space into this model's space: the horizontal pelvis -> head direction.
    local first, last = index[tpl.spine[1]], index[tpl.spine[#tpl.spine]]
    local yaw = 0
    if first and last then
        local f = list[last].rest.Position - list[first].rest.Position
        if Vector3.new(f.X, 0, f.Z).Magnitude > 1e-3 then yaw = math.atan2(-f.X, -f.Z) end
    end
    local F = CFrame.Angles(0, yaw, 0)
    local legs: {Leg} = {}
    for _, l in tpl.legs do
        local u, lo, f = index[l.upper], index[l.lower], index[l.foot]
        if not (u and lo and f) then return nil end -- the model is missing a leg bone: leave it unposed rather than half posed
        local hip, knee, ankle = list[u].rest.Position, list[lo].rest.Position, list[f].rest.Position
        -- the knee bends the way it already points at rest (the species file places it): no flip when the IK takes over
        local axis = (ankle - hip).Unit
        local off = (knee - hip) - axis * (knee - hip):Dot(axis)
        local pole = if off.Magnitude > 1e-3 then off.Unit else F * Vector3.new(0, 0, -1)
        table.insert(legs, {upper = u, lower = lo, foot = f, parent = list[u].parent or u, hip = hip, knee = knee, ankle = ankle,
            l1 = (knee - hip).Magnitude, l2 = (ankle - knee).Magnitude, pole = pole, side = l.side})
    end
    local legLen, reach, restDy = 0, math.huge, 0
    for _, leg in legs do
        legLen = math.max(legLen, leg.l1 + leg.l2)
        reach = math.min(reach, (leg.l1 + leg.l2) * 0.96)
        restDy = math.max(restDy, leg.hip.Y - leg.ankle.Y)
    end
    -- poses resolved to bone indexes once (species tweaks applied: {"*": scale} or per bone {x, y, move})
    local poses = {}
    for name, steps in tpl.poses do
        local tw = (sp.poseTweaks or {})[name] or {}
        local k = tw["*"] or 1
        local rows = {}
        for _, s in steps do
            local i = index[s.bone]
            if i then
                local o = tw[s.bone] or {}
                local mv = o.move or s.move
                table.insert(rows, {i = i, x = rad((o.x or s.x) * k), y = rad((o.y or s.y) * k),
                    move = if mv then F * Vector3.new(mv[1], mv[2], mv[3]) * height * k else nil})
            end
        end
        poses[name] = rows
    end
    local function idx(names: {string}): {number}
        local out = {}
        for _, n in names do if index[n] then table.insert(out, index[n]) end end
        return out
    end
    -- how far the sneak pose already lowers the pelvis (the walk only adds what the stride still needs)
    local sneakDrop = 0
    for _, row in poses.sneak or {} do
        if row.i == index[tpl.spine[1]] and row.move then sneakDrop = -row.move.Y end
    end
    return {root = rootPart, bones = list, index = index, legs = legs, legLen = math.max(legLen, 0.1), height = height, poses = poses,
        reach = if reach < math.huge then reach else 1, restDy = restDy, sneakDrop = sneakDrop,
        F = F, Finv = F:Inverse(),
        spine = idx(tpl.spine), tail = idx(tpl.tail), arms = idx(tpl.arms),
        ax = table.create(#list, 0), ay = table.create(#list, 0), mv = {}, D = table.create(#list, CFrame.identity),
        sneak = 0, walk = 0, phase = 0, omega = 0, stride = 0, seed = math.random() * 10, posed = false}
end

local function addPose(st: any, name: string, w: number)
    if w <= 1e-3 then return end
    for _, r in st.poses[name] or {} do
        st.ax[r.i] += r.x * w
        st.ay[r.i] += r.y * w
        if r.move then st.mv[r.i] = (st.mv[r.i] or Vector3.zero) + r.move * w end
    end
end

function CreatureRig.reset(st: any)
    for _, b in st.bones do b.inst.Transform = CFrame.identity end
    st.posed = false
end

-- One step. speed = ground speed in studs/s; sneaking = the stalk flag of the owner model.
function CreatureRig.step(st: any, now: number, dt: number, amp: number, speed: number, sneaking: boolean)
    if not st.root.Parent then return end
    if amp <= 0 then
        if st.posed then CreatureRig.reset(st) end
        return
    end
    st.posed = true
    local h = st.height
    -- blend weights (about 0.3 s): sneak and walk ease independently, so every mix of idle / sneak idle / walk / sneak walk is reachable
    st.sneak = ease(st.sneak, if sneaking then 1 else 0, 5, dt)
    if speed < 0.15 then speed = 0 end
    st.walk = ease(st.walk, math.clamp(speed / 1.5, 0, 1), 6, dt)
    local s, w = st.sneak, st.walk
    -- stride: half step length A and cadence omega so a planted foot moves back exactly as fast as the body moves forward
    local aMax = st.legLen * (0.5 - 0.1 * s)
    local a = math.clamp(speed * 0.22, 0, aMax)
    st.stride = ease(st.stride, a, 8, dt)
    st.omega = ease(st.omega, if a > 1e-3 then speed * math.pi / (2 * a) else st.omega * 0.5, 8, dt)
    st.phase = (st.phase + dt * st.omega) % TAU
    local ph, t = st.phase, now + st.seed

    local ax, ay, mv = st.ax, st.ay, st.mv
    for i = 1, #st.bones do ax[i] = 0 ay[i] = 0 end
    table.clear(mv)
    addPose(st, "sneak", s)
    -- idle: breath through the spine, a slow tail swish (smaller and lower while stalking), a small look around (still while stalking)
    local still = 1 - w
    local sp, tl = st.spine, st.tail
    if sp[2] then ax[sp[2]] += rad(1.6) * math.sin(t * 2.1) * still end
    for n, i in tl do ay[i] += rad(4 - 1.5 * s) * math.sin(t * 1.3 - n * 0.55) * (1 - 0.5 * w) end
    if sp[5] then ay[sp[5]] += rad(5) * math.sin(t * 0.41) * still * (1 - 0.8 * s) end
    -- walk: pelvis yaw with the legs, spine and tail counter-sway, arms swing, a run lean
    local sw = math.sin(ph)
    if sp[1] then
        ay[sp[1]] += rad(5) * sw * w
        ax[sp[1]] -= rad(6) * math.clamp((speed - 8) / 10, 0, 1)
        local bob = h * (0.022 - 0.01 * s) * w * (1 - math.cos(2 * ph)) * 0.5
        -- a near-straight leg cannot reach a step ahead or behind: lower the pelvis just enough that the stride stays in reach
        -- (the knees bend like a real walk; Studio 2026-12-15: the clamped IK dragged the planted foot along)
        local allowed = math.sqrt(math.max(0, st.reach * st.reach - st.stride * st.stride))
        local need = math.max(0, st.restDy - st.sneakDrop * s - allowed) - math.max(0, st.restDy - st.sneakDrop * s - st.reach)
        mv[sp[1]] = (mv[sp[1]] or Vector3.zero) + Vector3.new(0, -bob - need, 0)
    end
    if sp[2] then ay[sp[2]] -= rad(3) * sw * w end
    if sp[5] then ay[sp[5]] -= rad(2) * sw * w end -- the head stays on target
    if tl[1] then ay[tl[1]] -= rad(6) * sw * w end
    for n, i in st.arms do ax[i] += rad(10) * (if n == 1 then sw else -sw) * w * (1 - 0.6 * s) end

    -- forward pass: each bone takes its parent's delta, then its own turn about its (current) head
    local D, bones, F, Finv = st.D, st.bones, st.F, st.Finv
    for i, b in bones do
        local d = if b.parent then D[b.parent] else CFrame.identity
        if ax[i] ~= 0 or ay[i] ~= 0 then
            local pivot = (d * b.rest).Position
            d = CFrame.new(pivot) * F * CFrame.Angles(0, ay[i], 0) * CFrame.Angles(ax[i], 0, 0) * Finv * CFrame.new(-pivot) * d
        end
        if mv[i] then d = CFrame.new(mv[i]) * d end
        D[i] = d
    end
    -- legs: 2-bone IK onto planted ankle targets (rest ankle + walk offset), feet keep their rest angle (+ a small toe-off)
    local rootCF = st.root.CFrame
    local holdR = st.legLen * 0.75
    for _, leg in st.legs do
        local lp = (ph + (if leg.side < 0 then 0 else math.pi)) % TAU
        -- stance (first half): the planted foot moves back at a steady rate that equals the body speed (a sine stance slid ~45%);
        -- swing (second half): the lifted foot eases forward again
        local fwd = if lp < math.pi then st.stride * (1 - 2 * lp / math.pi) else -st.stride * math.cos(lp - math.pi)
        local lift = math.max(0, -math.sin(lp)) * h * (0.06 - 0.025 * s) * math.min(1, st.stride / (aMax * 0.3 + 1e-3))
        local target = leg.ankle + F * Vector3.new(0, lift, -fwd)
        -- foot lock: a foot that touches down keeps its WORLD spot for the whole stance, whatever the body's speed, turning or
        -- network jitter do (speed matching alone still slid ~15%, Studio 2026-12-15); it lets go early only if the body turned
        -- too far away from it, and the swing starts from where it really lifted
        local swing = lp >= math.pi
        if not swing and st.stride > 0.02 then
            if not leg.locked then leg.locked = rootCF * Vector3.new(target.X, leg.ankle.Y, target.Z); leg.liftFrom = nil end
            local held = rootCF:PointToObjectSpace(leg.locked)
            local off = Vector3.new(held.X - leg.ankle.X, 0, held.Z - leg.ankle.Z)
            if off.Magnitude > holdR then
                -- out of reach (sharp turn, speed burst): the foot drags along at the edge instead of snapping
                held = Vector3.new(leg.ankle.X, held.Y, leg.ankle.Z) + off.Unit * holdR
                leg.locked = rootCF * held
            end
            target = Vector3.new(held.X, target.Y, held.Z)
        else
            if leg.locked then leg.liftFrom = rootCF:PointToObjectSpace(leg.locked); leg.locked = nil end
            if swing and leg.liftFrom then
                local k = (lp - math.pi) / math.pi
                k = k * k * (3 - 2 * k)
                target = Vector3.new(leg.liftFrom.X + (target.X - leg.liftFrom.X) * k, target.Y, leg.liftFrom.Z + (target.Z - leg.liftFrom.Z) * k)
            elseif not swing then
                leg.liftFrom = nil
            end
        end
        local Dp = D[leg.parent]
        local H = Dp * leg.hip
        local dv = target - H
        local dist = math.clamp(dv.Magnitude, 1e-3, (leg.l1 + leg.l2) * 0.999)
        local u = dv.Unit
        local p = leg.pole - u * leg.pole:Dot(u)
        p = if p.Magnitude > 1e-4 then p.Unit else F * Vector3.new(0, 0, -1)
        local along = (leg.l1 * leg.l1 - leg.l2 * leg.l2 + dist * dist) / (2 * dist)
        local K = H + u * along + p * math.sqrt(math.max(0, leg.l1 * leg.l1 - along * along))
        local A = H + u * dist
        local Dt = Dp
        local r1 = CFrame.fromRotationBetweenVectors(Dt.Rotation * (leg.knee - leg.hip), K - H)
        Dt = CFrame.new(H) * r1 * CFrame.new(-H) * Dt
        local K0 = Dt * leg.knee
        local r2 = CFrame.fromRotationBetweenVectors(Dt.Rotation * (leg.ankle - leg.knee), A - K0)
        D[leg.upper] = Dt
        D[leg.lower] = CFrame.new(K0) * r2 * CFrame.new(-K0) * Dt
        local toe = -rad(14) * math.max(0, -math.sin(lp)) * w
        D[leg.foot] = CFrame.new(A) * F * CFrame.Angles(toe, 0, 0) * Finv * CFrame.new(-leg.ankle)
    end
    -- Transform = rest^-1 * (parent delta^-1 * own delta) * rest (posed = parent posed * local rest * Transform)
    for i, b in bones do
        local rel = if b.parent then D[b.parent]:Inverse() * D[i] else D[i]
        b.inst.Transform = b.restInv * rel * b.rest
    end
end

return CreatureRig
