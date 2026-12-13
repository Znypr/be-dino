--!nocheck
-- QA context shots (docs/160 s6): CLIENT half. Paste once per play session into execute_luau (Client).
--   shared.ctx.device(name)            -- "QA Desktop 1280" (1280x720 desktop) or "QA Phone 667" (667x375 phone); creates it once
--   shared.ctx.cam(dist, height, side) -- player-like camera: behind the dino, a little above, looking past it
--   shared.ctx.portrait(dist, h, deg)  -- front three-quarter view of the dino (mutation looks)
--   shared.ctx.free()               -- give the camera back to the game
--   shared.ctx.closeMenus()            -- close open panels WITHOUT the Escape key (Escape opens Roblox's own menu and
--                                         then every MCP click and key is swallowed; docs/160 s6)
--   shared.ctx.state()                 -- viewport, Location, MenuIsOpen (must be false before a click)
local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local ctx = {}
local DEVICES = {
    ["QA Desktop 1280"] = {Name = "QA Desktop 1280", Width = 1280, Height = 720, PixelDensity = 96, DeviceForm = Enum.DeviceForm.Desktop},
    ["QA Phone 667"] = {Name = "QA Phone 667", Width = 667, Height = 375, PixelDensity = 326, DeviceForm = Enum.DeviceForm.Phone},
}

function ctx.device(name)
    local sim = game:GetService("StudioDeviceSimulatorService")
    pcall(function() sim:CreateDeviceAsync(DEVICES[name]) end)
    sim:SetDeviceAsync(name)
    pcall(function() sim:SetScalingModeAsync(Enum.DeviceSimulatorScalingMode.ActualResolution) end)
    task.wait(2)
    return tostring(workspace.CurrentCamera.ViewportSize)
end

function ctx.cam(dist, height, side)
    local cam = workspace.CurrentCamera
    local c = Players.LocalPlayer.Character
    if not c then return "no character" end
    local cf = c:GetPivot()
    local look = cf.LookVector
    local right = cf.RightVector
    local eye = cf.Position - look * (dist or 14) + Vector3.new(0, height or 6, 0) + right * (side or 0)
    local target = cf.Position + look * 30 + Vector3.new(0, 1, 0)
    -- like the game camera: a trunk or rock between the dino and the eye pulls the camera in front of it
    local head = cf.Position + Vector3.new(0, 2, 0)
    local params = RaycastParams.new()
    params.FilterDescendantsInstances = {c}
    params.FilterType = Enum.RaycastFilterType.Exclude
    local hit = workspace:Raycast(head, eye - head, params)
    if hit then eye = hit.Position + (head - eye).Unit * 1.5 end
    cam.CameraType = Enum.CameraType.Scriptable
    cam.CFrame = CFrame.lookAt(eye, target)
    return if hit then "cam set (pulled in by " .. hit.Instance.Name .. ")" else "cam set"
end

-- Front three-quarter view of the dino (mutation looks, skins): `angle` degrees off its face, looking at it.
function ctx.portrait(dist, height, angle)
    local cam = workspace.CurrentCamera
    local c = Players.LocalPlayer.Character
    if not c then return "no character" end
    local cf = c:GetPivot()
    local a = math.rad(angle or 35)
    local dir = cf.LookVector * math.cos(a) + cf.RightVector * math.sin(a)
    local target = cf.Position + Vector3.new(0, 1.5, 0)
    cam.CameraType = Enum.CameraType.Scriptable
    cam.CFrame = CFrame.lookAt(target + dir * (dist or 10) + Vector3.new(0, height or 3, 0), target)
    return "portrait set"
end

function ctx.free()
    workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
    return "cam free"
end

function ctx.closeMenus()
    local gui = Players.LocalPlayer:WaitForChild("PlayerGui")
    local closed = 0
    for _, d in gui:GetDescendants() do
        if d.Name == "ModalScrim" and d:IsA("GuiObject") and d.Visible then d.Visible = false closed += 1 end
    end
    return "closed " .. closed .. " modal(s); MenuIsOpen=" .. tostring(GuiService.MenuIsOpen)
end

function ctx.state()
    local p = Players.LocalPlayer
    return string.format("vp=%s loc=%s menu=%s touch=%s", tostring(workspace.CurrentCamera.ViewportSize), tostring(p:GetAttribute("Location")),
        tostring(GuiService.MenuIsOpen), tostring(game:GetService("UserInputService").TouchEnabled))
end

shared.ctx = ctx
return "ctx client ready"
