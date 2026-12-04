--!nonstrict
-- FX lab fly camera (tools/fx_showcase/README.md): free camera to inspect effects up close. Studio lab places only.
-- Hold right mouse to look, WASD to move, E / Space up, Q / Ctrl down, Shift = faster. shared.fly.go(pos, target) jumps there.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local player = Players.LocalPlayer
local cam = workspace.CurrentCamera

-- park the avatar on a small anchored pad far below the stage, so it never walks into the shots
local function park(char)
    local hrp = char:WaitForChild("HumanoidRootPart", 10)
    for _ = 1, 10 do -- the showcase script moves the avatar once after building; keep it parked and hidden
        if hrp then hrp.Anchored = true hrp.CFrame = CFrame.new(0, 520, -60) end
        for _, p in char:GetDescendants() do if p:IsA("BasePart") or p:IsA("Decal") then p.LocalTransparencyModifier = 1 end end
        task.wait(1)
    end
end
if player.Character then task.spawn(park, player.Character) end
player.CharacterAdded:Connect(park)
local pad = Instance.new("Part")
pad.Anchored, pad.Size, pad.CFrame, pad.Transparency = true, Vector3.new(8, 1, 8), CFrame.new(0, 516, -60), 1
pad.Parent = workspace

local pos = Vector3.new(80, 618, -40)
local yaw, pitch = math.rad(180), math.rad(-18)
local function look(target: Vector3)
    local d = (target - pos).Unit
    yaw = math.atan2(-d.X, -d.Z)
    pitch = math.asin(math.clamp(d.Y, -0.99, 0.99))
end
look(Vector3.new(80, 602, 60))
shared.fly = {go = function(p: Vector3, target: Vector3) pos = p look(target) end}

local keys = {}
UIS.InputBegan:Connect(function(i, gp) if not gp and i.KeyCode ~= Enum.KeyCode.Unknown then keys[i.KeyCode] = true end end)
UIS.InputEnded:Connect(function(i) keys[i.KeyCode] = nil end)

RunService:BindToRenderStep("LabFlyCam", Enum.RenderPriority.Last.Value + 60, function(dt)
    cam.CameraType = Enum.CameraType.Scriptable
    if UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
        UIS.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
        local d = UIS:GetMouseDelta()
        yaw -= d.X * 0.004
        pitch = math.clamp(pitch - d.Y * 0.004, -1.5, 1.5)
    else
        UIS.MouseBehavior = Enum.MouseBehavior.Default
    end
    local rot = CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
    local move = Vector3.zero
    if keys[Enum.KeyCode.W] then move += rot.LookVector end
    if keys[Enum.KeyCode.S] then move -= rot.LookVector end
    if keys[Enum.KeyCode.D] then move += rot.RightVector end
    if keys[Enum.KeyCode.A] then move -= rot.RightVector end
    if keys[Enum.KeyCode.E] or keys[Enum.KeyCode.Space] then move += Vector3.yAxis end
    if keys[Enum.KeyCode.Q] or keys[Enum.KeyCode.LeftControl] then move -= Vector3.yAxis end
    local speed = if keys[Enum.KeyCode.LeftShift] then 60 else 18
    pos += move * speed * dt
    cam.CFrame = CFrame.new(pos) * rot
end)
