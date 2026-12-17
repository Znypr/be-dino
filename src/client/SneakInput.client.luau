--!strict
-- One intent for phone toggle and held Shift. Server owns the state and speed.
local Players=game:GetService("Players")
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local Input=game:GetService("UserInputService")
local CAS=game:GetService("ContextActionService")
local GuiService=game:GetService("GuiService")
local RunService=game:GetService("RunService")
local Config=require(ReplicatedStorage.Shared.Config)
if not Config.SneakEnabled then return end
local player=Players.LocalPlayer
local gui=player:WaitForChild("PlayerGui"):WaitForChild("BeDinoUI") :: ScreenGui
local shade=gui:WaitForChild("ModalScrim") :: GuiObject
local remote=ReplicatedStorage:WaitForChild("BeDinoRemotes"):WaitForChild("SneakAction") :: RemoteEvent
local button=Instance.new("TextButton")
button.Name="SneakButton"
button.Font=Enum.Font.FredokaOne
button.TextSize=19
button.TextColor3=Color3.new(1,1,1)
button.BackgroundColor3=Color3.fromRGB(36,33,25)
button.BorderSizePixel=0
button.ZIndex=9
button.Visible=false
button.AutoButtonColor=false
button.Parent=gui
local corner=Instance.new("UICorner")
corner.CornerRadius=UDim.new(0,12)
corner.Parent=button
local stroke=Instance.new("UIStroke")
stroke.Thickness=2
stroke.Color=Color3.fromRGB(220,225,209)
stroke.Parent=button

local held: {[Enum.KeyCode]: boolean} = {}
local wanted=false
local lastTap=-math.huge
local charConnections: {RBXScriptConnection} = {}
local function active(): boolean
    local c=player.Character
    local h=if c then c:FindFirstChildOfClass("Humanoid") else nil
    return c ~= nil and h ~= nil and h.Health > 0 and c:GetAttribute("RunState") == "Active"
        and not shade.Visible and gui.Enabled and not GuiService.MenuIsOpen
end
local function touchMode(): boolean
    if RunService:IsStudio() and gui:GetAttribute("PhoneHudTouchTest")==true then return true end
    local ok,preferred=pcall(function() return Input.PreferredInput end)
    if ok then return preferred==Enum.PreferredInput.Touch end
    return Input.TouchEnabled and not Input.KeyboardEnabled
end
local function request(on: boolean)
    local c=player.Character
    local runId=if c then c:GetAttribute("RunId") else nil
    if typeof(runId)~="string" or (on and not active()) then return end
    wanted=on
    remote:FireServer(runId,on)
end
local function clear()
    table.clear(held)
    local c=player.Character
    if wanted or (c and c:GetAttribute("Sneaking")==true) then request(false) end
    wanted=false
end
local function refresh()
    local c=player.Character
    local on=c~=nil and c:GetAttribute("Sneaking")==true
    local r=gui:GetAttribute("SneakButtonRect")
    button.Visible=active() and touchMode() and typeof(r)=="Rect"
    if typeof(r)=="Rect" then
        button.Position=UDim2.fromOffset(r.Min.X,r.Min.Y)
        button.Size=UDim2.fromOffset(r.Width,r.Height)
    end
    button.Text=if on then "STAND" else "SNEAK"
    button.BackgroundColor3=if on then Color3.fromRGB(48,103,54) else Color3.fromRGB(36,33,25)
    stroke.Color=if on then Color3.fromRGB(166,231,124) else Color3.fromRGB(220,225,209)
end
local function changed()
    if not active() then clear() end
    refresh()
end
button.Activated:Connect(function()
    if not active() or not button.Visible or os.clock()-lastTap < 0.2 then return end
    lastTap=os.clock()
    local c=player.Character
    request(not (c and c:GetAttribute("Sneaking")==true))
end)
CAS:BindActionAtPriority("BeDinoSneakHold",function(_,state,input)
    if state==Enum.UserInputState.End or state==Enum.UserInputState.Cancel then
        local wasHeld=held[input.KeyCode]
        held[input.KeyCode]=nil
        if wasHeld then
            if next(held)==nil then request(false) end
            return Enum.ContextActionResult.Sink
        end
    elseif state==Enum.UserInputState.Begin and active() and not Input:GetFocusedTextBox() then
        held[input.KeyCode]=true
        if not wanted then request(true) end
        return Enum.ContextActionResult.Sink
    end
    return Enum.ContextActionResult.Pass
end,false,Enum.ContextActionPriority.High.Value,Enum.KeyCode.LeftShift,Enum.KeyCode.RightShift)
local function hook(c: Model)
    for _,conn in charConnections do conn:Disconnect() end
    table.clear(charConnections)
    wanted=false
    table.clear(held)
    table.insert(charConnections,c:GetAttributeChangedSignal("Sneaking"):Connect(refresh))
    table.insert(charConnections,c:GetAttributeChangedSignal("RunState"):Connect(changed))
    table.insert(charConnections,c:GetAttributeChangedSignal("RunId"):Connect(changed))
    local h=c:FindFirstChildOfClass("Humanoid")
    if h then table.insert(charConnections,h.Died:Connect(changed)) end
    changed()
end
player.CharacterAdded:Connect(hook)
player.CharacterRemoving:Connect(function() clear() button.Visible=false end)
if player.Character then hook(player.Character) end
gui:GetAttributeChangedSignal("SneakButtonRect"):Connect(refresh)
gui:GetAttributeChangedSignal("PhoneHudTouchTest"):Connect(refresh)
gui:GetPropertyChangedSignal("Enabled"):Connect(changed)
shade:GetPropertyChangedSignal("Visible"):Connect(changed)
GuiService:GetPropertyChangedSignal("MenuIsOpen"):Connect(changed)
Input.LastInputTypeChanged:Connect(refresh)
Input.WindowFocusReleased:Connect(clear)
pcall(function() Input:GetPropertyChangedSignal("PreferredInput"):Connect(refresh) end)
refresh()
