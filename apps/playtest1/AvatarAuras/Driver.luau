-- Playtest 1. Bind avatars on equipment changes, then step only active rigs.
local Controller = require(script.Parent.Controller)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

return function(Rig, catalog, dinoRigs)
    if not Rig then return end
    local me = Players.LocalPlayer
    local states, active = {}, {}
    local function clear(list)
        for _, connection in list do connection:Disconnect() end
        table.clear(list)
    end
    local function remove(st, kind)
        if st[kind] then st[kind]:destroy() end
        st[kind] = nil
    end
    local function unbind(st)
        clear(st.characterEvents)
        active[st] = nil
        remove(st, "aura")
        remove(st, "trail")
        st.root, st.auraId, st.trailId = nil, nil, nil
    end
    local function equip(st, kind, id, reveal)
        remove(st, kind)
        if id == "" then return end
        local items = if kind == "aura" then catalog.Auras else catalog.Trails
        for _, item in items do
            if item.id ~= id then continue end
            local ok, rig
            if kind == "aura" and Controller.slot(id) then
                ok, rig = pcall(Controller.attach, Rig, st.owner, st.root, item, reveal)
            else
                local lite = kind == "trail" and st.aura ~= nil
                ok, rig = pcall(Rig.attach, st.root, kind, item, {detail=if lite then "lite" else "full"})
            end
            if ok then st[kind] = rig else warn("[Lab] Avatar effect", rig) end
            break
        end
    end
    local function bind(st, character)
        unbind(st)
        if not character then return end
        local function sync()
            local root = character:FindFirstChild("HumanoidRootPart")
            local changed = root ~= st.root
            local aura = character:GetAttribute("EquippedAuraId") or ""
            local trail = character:GetAttribute("EquippedTrailId") or ""
            local reduced = me:GetAttribute("LabSetFx") == false
            local refresh = changed or aura ~= st.auraId or reduced ~= st.reduced
            st.root = root
            if not root then
                remove(st, "aura")
                remove(st, "trail")
            else
                if refresh then equip(st, "aura", aura, not changed and aura ~= st.auraId) end
                if refresh or trail ~= st.trailId then equip(st, "trail", trail, false) end
            end
            st.auraId, st.trailId, st.reduced = aura, trail, reduced
            active[st] = if st.aura or st.trail then true else nil
        end
        local function child(part)
            if part.Name == "HumanoidRootPart" then sync() end
        end
        st.characterEvents = {
            character.ChildAdded:Connect(child),
            character.ChildRemoved:Connect(child),
            character:GetAttributeChangedSignal("EquippedAuraId"):Connect(sync),
            character:GetAttributeChangedSignal("EquippedTrailId"):Connect(sync),
        }
        if st.owner == me then
            table.insert(st.characterEvents, me:GetAttributeChangedSignal("LabSetFx"):Connect(sync))
        end
        sync()
    end
    local function add(p)
        if states[p] then return end
        local st = {owner=p, characterEvents={}}
        states[p] = st
        st.events = {
            p.CharacterAdded:Connect(function(c) bind(st,c) end),
            p.CharacterRemoving:Connect(function() unbind(st) end),
        }
        bind(st,p.Character)
    end
    local function drop(p)
        local st = states[p]
        if not st then return end
        clear(st.events)
        unbind(st)
        states[p] = nil
    end
    local events = {Players.PlayerAdded:Connect(add), Players.PlayerRemoving:Connect(drop)}
    for _, p in Players:GetPlayers() do add(p) end
    local elapsed = 0
    table.insert(events, RunService.Heartbeat:Connect(function(dt)
        elapsed += dt
        if elapsed < 1/30 then return end
        elapsed %= 1/30
        local t = os.clock()
        for st in active do
            local v = st.root.AssemblyLinearVelocity
            local moving = v.X*v.X + v.Z*v.Z > 1
            if st.aura then st.aura:update(1,t,moving) end
            if st.trail then st.trail:update(1,t,moving) end
        end
        for model, rig in dinoRigs do
            if model.Parent then pcall(rig.update,rig,1,t,true) end
        end
    end))
    return function()
        clear(events)
        for p in states do drop(p) end
    end
end
