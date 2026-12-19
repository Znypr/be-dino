-- The local full desktop look follows an existing mutation. No reward, save or shop changes.
local Audio = require(script.Parent.Audio)
local render = require(script.Parent.Renderer)
local M = {}
-- Alternate badge art for event variants. The seven primary icons live in AssetSlots.
M.alternateIcons = { [4]="rbxassetid://121670510224523", [9]="rbxassetid://84525192509986" }
-- Each entry is {primary, optional alternate}. The server may select a variant with
-- MutationAuraVariant on the character. Studio can also inspect a slot via MutationAuraPreview.
local choices = {
    dewdrop = {8,9}, charged = {6}, frost = {5}, ember = {7},
    bloodmoon = {3}, aurora = {1,4}, seismic = {2},
}
function M.slot(id, character)
    if game:GetService("RunService"):IsStudio() then
        local preview = workspace:GetAttribute("MutationAuraPreview")
        if type(preview)=="number" and preview%1==0 and preview>=1 and preview<=9 then return preview end
    end
    local options = choices[id]
    if not options then return nil end
    return options[character:GetAttribute("MutationAuraVariant") or 1] or options[1]
end

function M.attach(slot, root, visual, scale, enabled, mixer, reveal)
    local folder = Instance.new("Folder")
    folder.Name = "LocalMutationAura"
    local self = {alive=true}
    local step
    local elapsed, averageCost = 0, 0
    local played = false
    local humanoid = root.Parent:FindFirstChildOfClass("Humanoid")
    local worker
    local function fail(message)
        warn("Falling back to standard mutation visuals", message)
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
return M
