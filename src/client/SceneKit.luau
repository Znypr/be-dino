--!strict
-- BD-1364 (docs/257): the scene transition and mini cutscene player. One ScreenGui ("SceneTransitions") with an iris ring,
-- a solid cover and two letterbox bars, plus a short camera swoop. All numbers and curves come from Shared/TransitionRules
-- (tools/verify_scene_transitions.py). Every entry point returns at once while Config.SceneTransitionsEnabled is false.
-- Plain UI shapes only (a circle ring and bars), no art asset; an egg-shaped iris mask is a later Blender task (BD-1370).
-- Reduce Motion (Settings.calm): a short plain fade, no iris, no bars, no camera move.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local R = require(Shared:WaitForChild("TransitionRules"))
local Settings = require(Shared:WaitForChild("SettingsModel"))

local Kit = {}
local DISPLAY_ORDER = 35 -- above the HUD, below the biome title card (40) and the loading screen (100)

local ui: any = nil
local gateShown, gateTarget = 0, 0 -- iris cover while the player stands in the Island Gate
local playing = 0 -- serial of the running open/cutscene; 0 = idle
local follow: any = nil -- {back, up}: where the follow camera sits behind the dino, measured while idle (the swoop ends there: no snap)

local function measureFollow()
    local camera = workspace.CurrentCamera
    local character = Players.LocalPlayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not camera or camera.CameraType ~= Enum.CameraType.Custom or not root or not root:IsA("BasePart") then return end
    local d = camera.CFrame.Position - root.Position
    follow = {back = Vector3.new(d.X, 0, d.Z).Magnitude, up = d.Y}
end

local function enabled(): boolean return (Config :: any).SceneTransitionsEnabled == true end
local function rgb(name: string): Color3
    local c = R.Colors[name] or R.Colors.plum
    return Color3.fromRGB(c[1], c[2], c[3])
end

local function build(): any
    if ui then return ui end
    local player = Players.LocalPlayer
    local gui = Instance.new("ScreenGui")
    gui.Name, gui.ResetOnSpawn, gui.IgnoreGuiInset, gui.DisplayOrder = "SceneTransitions", false, true, DISPLAY_ORDER
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    local cover = Instance.new("Frame") -- solid cover: fades, and the last pixels of a closed iris
    cover.Name, cover.Size, cover.BorderSizePixel, cover.BackgroundTransparency, cover.Visible = "Cover", UDim2.fromScale(1, 1), 0, 1, false
    cover.Active = false
    cover.Parent = gui
    local hole = Instance.new("Frame") -- the iris: an empty circle whose thick outline covers everything outside it
    hole.Name, hole.AnchorPoint, hole.Position, hole.BackgroundTransparency, hole.Visible = "Iris", Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), 1, false
    local corner = Instance.new("UICorner") corner.CornerRadius = UDim.new(0.5, 0) corner.Parent = hole
    local ring = Instance.new("UIStroke") ring.Name, ring.ApplyStrokeMode, ring.LineJoinMode = "Ring", Enum.ApplyStrokeMode.Border, Enum.LineJoinMode.Round
    ring.Parent = hole
    hole.Parent = gui
    local function bar(name: string, bottom: boolean): Frame
        local b = Instance.new("Frame")
        b.Name, b.BorderSizePixel, b.BackgroundColor3, b.Size, b.Visible = name, 0, rgb("bar"), UDim2.fromScale(1, 0), false
        b.AnchorPoint, b.Position = Vector2.new(0, if bottom then 1 else 0), UDim2.fromScale(0, if bottom then 1 else 0)
        b.Parent = gui
        return b
    end
    ui = {gui = gui, cover = cover, hole = hole, ring = ring, top = bar("BarTop", false), bottom = bar("BarBottom", true)}
    gui.Parent = player:WaitForChild("PlayerGui")
    return ui
end

-- Draw one cover amount (0 clear .. 1 covered) with a recipe.
local function draw(recipe: any, amount: number)
    local u = build()
    local color = rgb(recipe.color)
    if recipe.kind == "iris" then
        local size = u.gui.AbsoluteSize
        local radius = R.irisRadius(amount, size.X, size.Y)
        local solid = amount > 0 and radius < R.SolidBelow
        u.cover.BackgroundColor3, u.cover.BackgroundTransparency, u.cover.Visible = color, 0, solid
        u.hole.Visible = amount > 0 and not solid
        if u.hole.Visible then
            local reach = math.sqrt(size.X ^ 2 + size.Y ^ 2) -- the ring is always thick enough to reach every corner
            u.hole.Size = UDim2.fromOffset(radius * 2, radius * 2)
            u.ring.Color, u.ring.Thickness = color, reach
        end
    else
        u.hole.Visible = false
        u.cover.BackgroundColor3, u.cover.BackgroundTransparency, u.cover.Visible = color, 1 - amount, amount > 0
    end
end

local function bars(fraction: number)
    local u = build()
    local on = fraction > 0
    u.top.Visible, u.bottom.Visible = on, on
    u.top.Size, u.bottom.Size = UDim2.fromScale(1, fraction), UDim2.fromScale(1, fraction)
end

-- HubGateClient calls this every frame with the gate dwell progress (0..1). The iris closes over the last part of the dwell,
-- so the screen is shut when the run starts; stepping out opens it again. Ignored while an opening is playing.
function Kit.gate(progress: number)
    if not enabled() then return end
    gateTarget = R.gateCover(progress, Settings.calm())
end

-- Play the opening half (screen starts covered) of a moment, optionally with the arrival swoop. Never yields.
-- intro (BD-1367) = optional {anchors = {{x, y, z, size}...}, center = {x, z}}: shots of the world before the swoop (forces the swoop).
function Kit.arrive(moment: string, swoop: boolean, intro: any?)
    if not enabled() then return end
    playing += 1
    local mine = playing
    local calm = Settings.calm()
    local recipe = R.recipe(moment, calm)
    local anchors = if intro and not calm and typeof(intro.anchors) == "table" then intro.anchors else {}
    local shots = #anchors
    local introLen = R.introLength(shots)
    local doSwoop = (swoop or shots > 0) and not calm
    gateShown, gateTarget = 0, 0
    draw(recipe, 1)
    local u = build()
    u.gui:SetAttribute("Arrivals", (u.gui:GetAttribute("Arrivals") or 0) + 1) -- QA: how many arrivals played (Studio checks)
    u.gui:SetAttribute("LastSwoop", doSwoop)
    u.gui:SetAttribute("LastIntroShots", shots)
    task.spawn(function()
        local camera = workspace.CurrentCamera
        local player = Players.LocalPlayer
        local skip = false
        local tap = if doSwoop then UserInputService.InputBegan:Connect(function(input: InputObject)
            local t = input.UserInputType
            if t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Keyboard or t == Enum.UserInputType.Gamepad1 then skip = true end
        end) else nil
        local prevType = camera and camera.CameraType
        if doSwoop and camera then camera.CameraType = Enum.CameraType.Scriptable end
        local lastCF: CFrame? = nil
        -- Studio 2026-12-03: Bootstrap's characterAdded sets Custom once during the join cutscene; take it back in the same frame
        -- (with the last cutscene camera), so no frame of the follow camera flashes in.
        local guard = if doSwoop and camera then camera:GetPropertyChangedSignal("CameraType"):Connect(function()
            if playing == mine and camera.CameraType ~= Enum.CameraType.Scriptable then
                camera.CameraType = Enum.CameraType.Scriptable
                if lastCF then camera.CFrame = lastCF end
            end
        end) else nil
        local total = if doSwoop then introLen + math.max(R.Swoop.seconds, recipe.open) else recipe.open
        local finish = R.swoopEnd(follow)
        local t, dt = 0, 0
        while playing == mine do
            t = R.swoopStep(t, dt) -- a load hitch counts as one short step, so the glide is never skipped
            if skip then t = total end
            draw(recipe, math.max(R.openCover(recipe, t), R.introDip(t, shots))) -- the iris blinks shut at each intro cut
            if doSwoop then
                bars(R.letterbox(t, total))
                if camera and camera.CameraType ~= Enum.CameraType.Scriptable then camera.CameraType = Enum.CameraType.Scriptable end -- keep it for the cutscene
                local eye, target
                local shot, along = R.introShot(t, shots)
                if shot then
                    eye, target = R.shotCamera(anchors[shot], intro and intro.center, along)
                else
                    local character = player.Character
                    local root = character and character:FindFirstChild("HumanoidRootPart")
                    if root and root:IsA("BasePart") then
                        local p, look = root.Position, root.CFrame.LookVector
                        eye, target = R.swoopCamera(t - introLen, {x = p.X, y = p.Y, z = p.Z}, {x = look.X, z = look.Z}, finish)
                    end
                end
                if camera and eye and target then
                    lastCF = CFrame.lookAt(Vector3.new(eye.x, eye.y, eye.z), Vector3.new(target.x, target.y, target.z))
                    camera.CFrame = lastCF :: CFrame
                end
            end
            if t >= total then break end
            dt = RunService.RenderStepped:Wait()
        end
        if tap then tap:Disconnect() end
        if guard then guard:Disconnect() end -- before the hand-back below, which sets Custom on purpose
        if doSwoop and playing == mine and camera and camera.CameraType == Enum.CameraType.Scriptable then -- a newer arrival owns the camera otherwise
            camera.CameraType = if prevType and prevType ~= Enum.CameraType.Scriptable then prevType else Enum.CameraType.Custom
        end
        if playing == mine then
            bars(0)
            draw(recipe, 0)
            playing = 0
        end
    end)
end

-- BD-1377: close the screen for a moment and hold it covered until Kit.arrive opens it. After `timeout` seconds without an
-- arrival the screen opens by itself (it is never left covered). Never yields.
function Kit.close(moment: string, timeout: number)
    if not enabled() then return end
    playing += 1
    local mine = playing
    local recipe = R.recipe(moment, Settings.calm())
    gateShown, gateTarget = 0, 0
    task.spawn(function()
        local t, dt = 0, 0
        while playing == mine and t < recipe.close do
            t = R.swoopStep(t, dt)
            draw(recipe, R.closeCover(recipe, t))
            dt = RunService.RenderStepped:Wait()
        end
        if playing == mine then draw(recipe, 1) end
    end)
    task.delay(timeout, function()
        if playing == mine then
            draw(recipe, 0)
            playing = 0
        end
    end)
end

-- Start the per-frame gate drawing once (called by SceneTransitions.client).
local started = false
function Kit.start()
    if not enabled() or started then return end
    started = true
    build()
    local iris = R.Recipes.iris
    RunService.RenderStepped:Connect(function(dt: number)
        if playing ~= 0 then return end
        measureFollow()
        local before = gateShown
        gateShown = R.settle(gateShown, gateTarget, dt)
        if gateShown ~= before or gateShown > 0 then draw(if Settings.calm() then R.Recipes.calm else iris, gateShown) end
    end)
end

return Kit
