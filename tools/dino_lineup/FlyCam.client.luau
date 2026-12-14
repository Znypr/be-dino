--!strict
-- Dino line-up: fast free-fly camera, no avatar (owner 2026-12-14 "remove my avatar, enable fast camera flying").
-- WASD move, E up, Q down, Shift = 4x, hold right mouse to look, mouse wheel = speed.
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local cam = workspace.CurrentCamera
local speed = 40
local pos = Vector3.new(30, 625, -40)
local pitch, yaw = CFrame.lookAt(pos, Vector3.new(30, 600, 40)):ToEulerAnglesYXZ()
UIS.InputChanged:Connect(function(io)
    if io.UserInputType == Enum.UserInputType.MouseWheel then
        speed = math.clamp(speed * (if io.Position.Z > 0 then 1.25 else 0.8), 5, 400)
    elseif io.UserInputType == Enum.UserInputType.MouseMovement and UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
        yaw -= io.Delta.X * 0.004
        pitch = math.clamp(pitch - io.Delta.Y * 0.004, -1.5, 1.5)
    end
end)
RunService:BindToRenderStep("FlyCam", Enum.RenderPriority.Camera.Value + 1, function(dt)
    cam.CameraType = Enum.CameraType.Scriptable
    UIS.MouseBehavior = if UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then Enum.MouseBehavior.LockCurrentPosition else Enum.MouseBehavior.Default
    local rot = CFrame.fromEulerAnglesYXZ(pitch, yaw, 0)
    local move = Vector3.zero
    if UIS:IsKeyDown(Enum.KeyCode.W) then move += rot.LookVector end
    if UIS:IsKeyDown(Enum.KeyCode.S) then move -= rot.LookVector end
    if UIS:IsKeyDown(Enum.KeyCode.D) then move += rot.RightVector end
    if UIS:IsKeyDown(Enum.KeyCode.A) then move -= rot.RightVector end
    if UIS:IsKeyDown(Enum.KeyCode.E) then move += Vector3.yAxis end
    if UIS:IsKeyDown(Enum.KeyCode.Q) then move -= Vector3.yAxis end
    if move.Magnitude > 0 then
        pos += move.Unit * speed * (if UIS:IsKeyDown(Enum.KeyCode.LeftShift) then 4 else 1) * dt
    end
    cam.CFrame = CFrame.new(pos) * rot
end)
