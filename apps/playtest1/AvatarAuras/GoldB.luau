local atlas=require(script.Parent.Textures)
local M={}
local noise,sqrt,exp,sin,cos,atan2,abs,clamp,pi,max,min,floor=math.noise,math.sqrt,math.exp,math.sin,math.cos,math.atan2,math.abs,math.clamp,math.pi,math.max,math.min,math.floor
local function knob(_,d) return d end

local function texture(_,key) return atlas[key] or Content.fromUri("rbxasset://textures/particles/sparkles_main.dds") end
function M.image() return atlas.Gold end
function M.rising(i,part,s,new,masks)
 local V,C=Vector3.new,Color3.fromRGB
 local NS,KP=NumberSequence.new,NumberSequenceKeypoint.new
 local S=part.Size.X
 local R=S*.45
 local rng=Random.new(29)
 local upd={}


 local burst=0 -- 0 = continuous aura, up to 1 = teleport peak
 local function beam(p0,p1,w0,w1,c0,c1,tr,br)
  local a0=new("Attachment",part,{Position=p0}) local a1=new("Attachment",part,{Position=p1})
  return new("Beam",part,{Attachment0=a0,Attachment1=a1,FaceCamera=true,LightEmission=1,LightInfluence=0,Brightness=br or 2,Segments=2,
   Width0=w0,Width1=w1,Color=ColorSequence.new(c0,c1),Transparency=tr})
 end
 local top=3.4*R
 local hl={}
 for k=1,8 do
  local x=rng:NextNumber(-1,1)*R*.45*rng:NextNumber(.2,1)
  local z=rng:NextNumber(-.3,.3)
  local y0=rng:NextNumber(0,.6)*R
  local h=rng:NextNumber(.8,2.6)*R
  local b=beam(V(x,y0,z),V(x,y0+h,z),rng:NextNumber(.02,.04)*s,.005,C(255,235,160),C(255,190,50),NS({KP(0,1),KP(.2,.4),KP(.7,.6),KP(1,1)}),1.5)
  hl[k]={b=b,ph=rng:NextNumber(0,6)}
 end
 local function card(name,size,face,ppx,bright,img)
  local p=new("Part",part,{Name=name,Anchored=true,CanCollide=false,CanQuery=false,CanTouch=false,CastShadow=false,Transparency=1,Size=size})
  local sg=new("SurfaceGui",p,{Face=face,LightInfluence=0,Brightness=bright,PixelsPerStud=ppx,SizingMode=Enum.SurfaceGuiSizingMode.PixelsPerStud})
  local il=new("ImageLabel",sg,{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,ImageContent=img})
  return p,sg,il
 end
 local pw=R*1.7
 local pil,psg=card("GoldPillar",V(pw,top,.05),Enum.NormalId.Front,40,1.5,atlas.Pillar)
 -- G6 celestial dial: 2048-master layers, each rotating on its own; card is 2x the ring radius so flares can reach out
 local dialR=R*.7875
 local dial,dsg,dimg=card("GoldDial",V(4*dialR,4*dialR,.05),Enum.NormalId.Front,30,2.4,texture(nil,"dial_flares"))
 local function dlayer(name,z) return new("ImageLabel",dsg,{Name=name,AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromScale(.5,.5),BackgroundTransparency=1,ZIndex=z,ImageContent=texture(nil,name)}) end

 local dInner=dlayer("dial_inner",2)
 local dOuter=dlayer("dial_outer",3)

 local ribR=R*1.25
 local rib,rsg,rimg=card("GoldRibbon",V(2*ribR,.05,2*ribR),Enum.NormalId.Top,50,2.2,atlas.Ribbon)
 -- ===== Blender layers =====
 local fsg=part:FindFirstChildWhichIsA("SurfaceGui")
 local fbright=fsg and fsg.Brightness or 4.5
 local last=os.clock()
 table.insert(upd,function(t)
  local dt=math.min(os.clock()-last,.1) last=os.clock()
  burst=max(burst-dt/1.4,0)
  local b=burst>0 and (burst>.82 and (1-burst)/.18 or burst/.82)^1.5 or 0 -- fast rise, slower fall
  local K=knob("AuraK",.85)*(1+2.4*b)
  -- view: fade upright/orbit parts when looking down so they don't dominate the top view
  local cam=workspace.CurrentCamera
  local pitch=-cam.CFrame.LookVector.Y
  local topFade=clamp((pitch-.55)/.30,0,1)
  -- core layers

  dOuter.Rotation=(-t*18)%360 dInner.Rotation=(t*32)%360
  dimg.ImageTransparency=.12-.12*sin(t*1.6) -- flares breathe
  dsg.Brightness=knob("DialBright",2.2)*K*(1+.1*sin(t*2.1))
  -- continuous aura is radial: the pillar only exists during the teleport burst
  psg.Enabled=b>.02 psg.Brightness=1.5*K*(.4+1.6*b)
  for _,h in hl do h.b.Enabled=b>.02 end
  rsg.Brightness=2.2*K*(1+.15*sin(t*1.3))
  rimg.ImageTransparency=topFade rsg.Enabled=topFade<.99
  rimg.Rotation=(t*22)%360 -- the hot head travels round the ribbon
  if fsg then fsg.Brightness=fbright*K*(1+.06*sin(t*1.9)) end
  for _,h in hl do h.b.Brightness=(.8+1.0*max(sin(t*2.3+h.ph),0))*K end
  pil.Size=V(pw*(1+.6*b),top,.05)
  dial.Size=V(4*dialR*(1+.12*b),4*dialR*(1+.12*b),.05)
  -- placement
  local base=part.CFrame
  local dp=(base*CFrame.new(0,.84*R,-.3)).Position
  local look=cam.CFrame.Position-dp look=V(look.X,0,look.Z)
  if look.Magnitude<.01 then look=V(0,0,1) end
  dial.CFrame=CFrame.lookAt(dp,dp+look.Unit)
  local pp=(base*CFrame.new(0,top/2,.05)).Position
  pil.CFrame=CFrame.lookAt(pp,pp+look.Unit)
  rib.CFrame=base*CFrame.new(0,.9*R,0)*CFrame.Angles(math.rad(13),0,math.rad(-6))*CFrame.Angles(0,t*.8,0)
 end)
 return function(t) for _,f in upd do f(t) end end, function() burst=1 end
end


return M
