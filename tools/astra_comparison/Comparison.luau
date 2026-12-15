-- Only packaged by the separate comparison builder. No server state or inventory changes.
local Run = game:GetService("RunService")
if not Run:IsStudio() then return end
local Assets = game:GetService("AssetService")
local player = game.Players.LocalPlayer
local Pose = require(game.ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LowPolyPose"))
local cache, hidden = {}, {}
local selected, loading, crouch, flap = nil, false, false, false
local ui = Instance.new("ScreenGui")
ui.Name = "CreatureComparison"
ui.ResetOnSpawn = false
ui.DisplayOrder = 1500
ui.Parent = player:WaitForChild("PlayerGui")
local panel = Instance.new("Frame")
panel.BackgroundTransparency = 1
panel.Position = UDim2.new(1,-198,.5,-135)
panel.Size = UDim2.fromOffset(188,270)
panel.Parent = ui
local function button(name,text,i)
    local obj = Instance.new("TextButton")
    obj.Name, obj.Text = name, text
    obj.Position = UDim2.fromOffset(0,46*i)
    obj.Size = UDim2.fromOffset(188,44)
    obj.BackgroundColor3 = Color3.fromRGB(25,41,57)
    obj.TextColor3 = Color3.new(1,1,1)
    obj.Font, obj.TextSize = Enum.Font.GothamBold, 15
    Instance.new("UICorner",obj)
    obj.Parent = panel
    return obj
end
local header = button("Toggle","DEV  •  Creatures  +",0)
local stego = button("Stego","Stegosaurus",1)
local eagle = button("Astra","Astra eagle",2)
local action = button("Action","Sneak",3)
local reset = button("Restore","Original creature",4)
local status = button("Status","Choose a model",5)
local opened = false
local function refresh()
    for _,obj in panel:GetChildren() do obj.Visible = opened or obj==header end
    header.Text = opened and "DEV  •  Creatures  −" or "DEV  •  Creatures  +"
    action.Visible = opened and selected~=nil
    action.Text = selected and selected.eagle and (flap and "End flap preview" or "Preview flight") or (crouch and "Stand" or "Sneak")
end
header.Activated:Connect(function() opened=not opened refresh() end)
refresh()

local function cf(a,k)
    return CFrame.new(a[1]*k,a[2]*k,a[3]*k,a[4],a[5],a[6],a[7])
end
local function partFor(rig,data)
    local mesh = assert(Assets:CreateEditableMesh(),"EditableMesh memory limit")
    local ids, colors, normals, joints = {}, {}, {}, {}
    local k = rig.scale
    local low,high = Vector3.one*1e5,Vector3.one*-1e5
    for _,v in data.v do
        local p = Vector3.new(v[1],v[2],v[3])*k
        low,high = low:Min(p),high:Max(p)
    end
    local center = (low+high)*.5
    local rest = {}
    for i,b in rig.bones do
        rest[i] = cf(b[3],k)-center
        joints[i] = mesh:AddBone({Name=b[1],ParentId=joints[b[2]],CFrame=rest[i],Virtual=false})
    end
    for i,v in data.v do
        local id = mesh:AddVertex(Vector3.new(v[1],v[2],v[3])*k-center)
        ids[i] = id
        local refs = {}
        for j,n in v[4] do refs[j]=joints[n] end
        mesh:SetVertexBones(id,refs)
        mesh:SetVertexBoneWeights(id,v[5])
        if i%2500==0 then task.wait() end
    end
    for i,f in data.f do
        local face = mesh:AddTriangle(ids[f[1]],ids[f[2]],ids[f[3]])
        local rgb=f[4]
        local c=colors[rgb] or mesh:AddColor(Color3.fromHex(string.format("%06x",rgb)),1)
        colors[rgb]=c
        mesh:SetFaceColors(face,{c,c,c})
        local flat = f[5]==0 and mesh:AddNormal()
        local ns={}
        for j=1,3 do
            local v=f[j]
            ns[j]=flat or normals[v] or mesh:AddNormal()
            if not flat then normals[v]=ns[j] end
        end
        mesh:SetFaceNormals(face,ns)
        if i%2500==0 then task.wait() end
    end
    local p=Assets:CreateMeshPartAsync(Content.fromObject(mesh),{CollisionFidelity=Enum.CollisionFidelity.Box})
    assert(p.HasSkinnedMesh,"Skin binding failed")
    p.Anchored,p.CanCollide,p.CanQuery,p.CanTouch=true,false,false,false
    p.Material=data.gloss and Enum.Material.SmoothPlastic or Enum.Material.Plastic
    p.Color=Color3.new(1,1,1)
    p.Name=data.gloss and "Eyes" or "PlumageAndBody"
    local bones={}
    for i,b in rig.bones do
        local joint=Instance.new("Bone")
        joint.Name=b[1]
        joint.CFrame=if b[2]==0 then rest[i] else rest[b[2]]:ToObjectSpace(rest[i])
        joint.Parent=bones[b[2]] or p
        bones[i]=joint
    end
    p.CFrame=CFrame.new(center)
    p.Parent=rig.model
    table.insert(rig.skins,{mesh=mesh,bones=bones})
end

local function import(name)
    local chunks={}
    for i=1,100 do
        local chunk=script:FindFirstChild(name..i)
        if not chunk then break end
        chunks[i]=require(chunk)
    end
    local rig=game.HttpService:JSONDecode(table.concat(chunks))
    rig.model=Instance.new("Model")
    rig.model.Name="Experimental"..name
    rig.eagle=name=="Astra"
    rig.skins={}
    rig.model.WorldPivot=CFrame.identity
    for _,part in rig.parts do partFor(rig,part) end
    rig.parts=nil
    for _,clip in rig.clips do
        for _,frame in clip do
            for i,a in frame do frame[i]=cf(a,rig.scale) end
        end
    end
    return rig
end

local function restore()
    for p,value in hidden do
        if p.Parent then p.LocalTransparencyModifier=value end
    end
    table.clear(hidden)
end
local function choose(name)
    if loading then return end
    if name and not cache[name] then
        loading=true
        status.Text="Loading "..name
        local ok,result=pcall(import,name)
        loading=false
        if not ok then warn(result) status.Text="Import failed" return end
        cache[name]=result
    end
    if selected then selected.model.Parent=nil end
    restore()
    crouch,flap=false,false
    selected=cache[name]
    if selected then
        selected.time,selected.lower,selected.pose,selected.state=0,0,{},nil
    end
    status.Text=selected and "Ready" or "Original active"
    refresh()
end
stego.Activated:Connect(function() choose("Stego") end)
eagle.Activated:Connect(function() choose("Astra") end)
reset.Activated:Connect(function() choose(nil) end)
action.Activated:Connect(function()
    if not selected then return end
    if selected.eagle then flap=not flap else crouch=not crouch end
    refresh()
end)

local function step(r,dt,speed,air)
    local moving=speed>.6
    local state,rate="Idle",1
    if r.eagle then
        if air or flap then state="Jump"
        elseif moving then state,rate="Walk",math.clamp(speed/4,.7,2.4) end
    else
        local sneak=crouch or player:GetAttribute("LabStalk")==true
        r.lower=math.clamp(r.lower+(sneak and dt or -dt),0,1)
        if r.lower>0 and r.lower<1 then state="Stand to Sneak"
        elseif sneak then state=moving and "Sneak Walk" or "Sneak Idle"
        elseif moving then state=speed>r.scale*1.65 and "Run" or "Walk" end
        local contact=({Run=2.35,Walk=.94,["Sneak Walk"]=.32})[state]
        if contact then rate=math.clamp(speed/(contact*r.scale),.5,3.55) end
    end
    if state~=r.state then
        r.state,r.time,r.fade,r.prev=state,0,0,table.clone(r.pose)
        r.model:SetAttribute("Clip",state)
    end
    r.time+=dt*rate
    r.fade=math.min(1,r.fade+dt*6)
    local frames=r.clips[state]
    local phase=r.time*30%(#frames-1)
    if state=="Stand to Sneak" then phase=math.min(#frames-1.001,r.lower*(#frames-1)) end
    if state=="Jump" then phase=(#frames-1)*.5 end
    local idx=math.floor(phase)+1
    for i,b in r.bones do
        local value=frames[idx][i]:Lerp(frames[idx+1][i],phase%1)
        if r.eagle and b[1]=="Body" and state=="Walk" then
            value+=Vector3.yAxis*.065
        end
        if state=="Jump" and (b[1]=="ArmR" or b[1]=="ArmL") then
            value*=CFrame.Angles(0,0,(b[1]=="ArmR" and 1 or -1)*Pose.airFlap(r.time,0)*1.8)
        end
        r.pose[i]=r.prev[i] and r.prev[i]:Lerp(value,r.fade) or value
        for _,skin in r.skins do skin.bones[i].Transform=r.pose[i]+r.pose[i].Position*(r.model:GetScale()-1) end
    end
    if not loading then status.Text=state=="Jump" and "Flight" or state end
end

local current, visibleParts = nil, {}
Run:BindToRenderStep("StudioCreatureComparison",Enum.RenderPriority.Camera.Value+2,function(dt)
    local r=selected
    if not r then return end
    local char=player.Character
    local root=char and char:FindFirstChild("HumanoidRootPart")
    local h=char and char:FindFirstChildOfClass("Humanoid")
    local visual=char and (char:FindFirstChild("LocalMeshVisual") or char:FindFirstChild("DinoVisual"))
    if current~=visual then
        restore()
        current=visual
        visibleParts=visual and visual:GetDescendants() or {}
    end
    if not root or not h or h.Health<=0 or not visual then r.model.Parent=nil restore() return end
    for _,p in visibleParts do
        if p:IsA("BasePart") then
            if hidden[p]==nil then hidden[p]=p.LocalTransparencyModifier end
            p.LocalTransparencyModifier=1
        end
    end
    local scale=char:GetAttribute("VisualScale") or 1
    if r.model:GetScale()~=scale then r.model:ScaleTo(scale) end
    local height=root.Size.Y*.5+h.HipHeight
    if h.RigType==Enum.HumanoidRigType.R6 then
        local leg=char:FindFirstChild("Left Leg")
        height+=leg and leg.Size.Y or 2
    end
    local vel=root.AssemblyLinearVelocity
    local air=h:GetState()==Enum.HumanoidStateType.Jumping or h:GetState()==Enum.HumanoidStateType.Freefall
    step(r,dt,Vector3.new(vel.X,0,vel.Z).Magnitude/scale,air)
    r.model:PivotTo(root.CFrame*CFrame.new(0,-height-r.floor*r.scale*scale,0))
    r.model.Parent=workspace
end)
