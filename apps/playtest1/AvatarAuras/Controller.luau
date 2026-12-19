-- Desktop avatar effects only. IDs are the shop contract, independent of catalog order.
local M = {}
local slots = {
    eventide = 1,
    still_hour = 2,
    null_plume = 3,
    gale_crown = 4,
    rime_bloom = 5,
    stormbreak = 6,
    solar_eruption = 7,
    tidal_spiral = 8,
    sakura_reverie = 9,
    binary_rain = 10,
}
function M.slot(id)
    return slots[id]
end

local function full(slot, root, visual, scale, enabled, mixer, reveal)
    local Audio = require(script.Parent.Audio)
    local render = require(script.Parent.Renderer)
    local folder = Instance.new("Folder")
    folder.Name = "LocalAvatarAura"
    local self = {alive=true}
    local step
    local elapsed, averageCost = 0, 0
    local played = false
    local humanoid = root.Parent:FindFirstChildOfClass("Humanoid")
    local worker
    local function fail(message)
        warn("Falling back to lightweight avatar visuals", message)
        folder:Destroy()
        self.alive=false
    end
    function self:destroy()
        self.alive=false
        if worker and coroutine.status(worker)=="suspended" then task.cancel(worker) end
        folder:Destroy()
        Audio.stop()
    end
    function self:update(dt, currentScale)
        if not self.alive then return false end
        if not enabled() then Audio.stop() end
        if not step then return false end
        -- Detach the entire hierarchy, including lights and emitters, outside the view.
        local camera=workspace.CurrentCamera
        if not camera then return true end
        local screen=camera:WorldToViewportPoint(root.Position)
        local size=camera.ViewportSize
        local radius=10*currentScale
        local margin=radius*size.Y/(2*math.max(screen.Z,0.1)*math.tan(math.rad(camera.FieldOfView)*.5))
        if screen.Z < -radius or screen.Z > 100*currentScale or
            screen.X < -margin or screen.X > size.X+margin or screen.Y < -margin or screen.Y > size.Y+margin then
            if folder.Parent then folder.Parent=nil end
            return true
        end
        -- Heartbeat already caps this at 30 Hz. Ease back under load and at distance.
        elapsed+=dt
        local far=screen.Z>40*currentScale
        local interval=if far then 1/10 elseif averageCost>.001 then 1/15 else 0
        if folder.Parent and elapsed<interval then return true end
        local started=os.clock()
        local facing=root.CFrame.LookVector
        local flat=Vector3.new(facing.X,0,facing.Z)
        if flat.Magnitude<.001 then flat=-Vector3.zAxis end
        local height=if humanoid then humanoid.HipHeight+root.Size.Y/2 else 1.7*currentScale
        if humanoid and humanoid.RigType==Enum.HumanoidRigType.R6 then
            local leg=visual:FindFirstChild("Left Leg")
            height=root.Size.Y/2+(leg and leg.Size.Y or 2)
        end
        local feet=root.Position-Vector3.yAxis*height
        local ok,err=pcall(step,math.min(elapsed,.15),feet,flat.Unit)
        elapsed=0
        averageCost+=.12*(os.clock()-started-averageCost)
        if not ok then fail(err) return false end
        if not folder.Parent then
            folder.Parent=workspace
            if reveal and not played then Audio.play(slot,enabled,mixer) end
            played=true
        end
        return true
    end
    worker=task.defer(function()
        local ok,result=pcall(render,slot,folder,visual,math.clamp(scale*1.17,.45,2.5))
        if not ok then fail(result) return end
        step=result
    end)
    return self
end

-- Match the existing FxRig update/destroy interface. Never build both looks at once.
function M.attach(rig, owner, root, item, reveal)
    local player = game:GetService("Players").LocalPlayer
    local function lite()
        return rig.attach(root, "aura", item, {detail="lite"})
    end
    local slot = slots[item.id]
    if not slot or not player or owner ~= player or rig.device() ~= "desktop"
        or player:GetAttribute("LabSetFx") == false then
        return lite()
    end
    local function audible()
        return player:GetAttribute("LabSetPopSound") ~= false
    end
    local ok, effect = pcall(full, slot, root, root.Parent, 1, audible, nil, reveal)
    if not ok then
        warn("Avatar aura unavailable", effect)
        return lite()
    end
    local fallback
    local last = os.clock()
    local handle = {}
    function handle:update(scale, now, moving)
        if fallback then
            fallback:update(scale, now, moving)
        elseif effect.alive then
            effect:update(math.max(0, now-last), scale)
        else
            effect:destroy()
            fallback = lite()
        end
        last = now
    end
    function handle:destroy()
        if fallback then fallback:destroy() else effect:destroy() end
    end
    return handle
end
return M
