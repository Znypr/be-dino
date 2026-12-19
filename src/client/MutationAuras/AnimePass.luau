local M={}
local KP,CKP=NumberSequenceKeypoint.new,ColorSequenceKeypoint.new
local V3=Vector3.new
local sin,cos,pi,noise,clamp=math.sin,math.cos,math.pi,math.noise,math.clamp
local FLOOR_SPIN={-48,48,30,-12}
local FLOOR_RIPPLE={.35,.7,.4,.9}
local function floorStep(i,r)
 local f=r.floor if not f then return end
 local t=r.time local pw=r.power or 1
 f.part.CFrame=CFrame.new(r.pos+V3(0,.05,0))
 f.base.Rotation=(FLOOR_SPIN[i]*t*(f.update and .35 or 1))%360
 if f.update then f.update(t) end
 f.base.ImageTransparency=1-clamp((.85+.15*sin(t*2.4))*pw,0,1)
 for k,q in f.ripples do
  local ph=(t*.55+k*.5)%1
  q.Size=UDim2.fromScale(.35+.65*ph,.35+.65*ph)
  q.ImageTransparency=1-sin(pi*ph)*FLOOR_RIPPLE[i]*pw
 end
end
function M.setup(ctx)
 local rigs,new,C,V,masks,Assets=ctx.rigs,ctx.new,ctx.C,ctx.V,ctx.masks,ctx.Assets
 for i,r in rigs do
  if i>4 or i==3 then continue end
  r.heroIdle=.65
  r.streakLoop=true
  local s=r.magnification
  local part=new("Part",r.root,{Name="AuraFloor",Anchored=true,CanCollide=false,CanQuery=false,CanTouch=false,CastShadow=false,Transparency=1,Size=V(10.5*s,.05,10.5*s)})
  local sg=new("SurfaceGui",part,{Face=Enum.NormalId.Top,LightInfluence=0,Brightness=4.5,CanvasSize=Vector2.new(512,512),ClipsDescendants=false})
  local floor=require(if i==2 then script.Parent.GoldB else script.Parent.FloorV2)
  local base=new("ImageLabel",sg,{Size=UDim2.fromScale(1,1),AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),BackgroundTransparency=1,ImageContent=floor.image(Assets,i)})
  local update,burst=floor.rising(i,part,s,new,masks)
  r.floor={part=part,base=base,ripples={},update=update}
  r.burst=burst
  r.soft=true
 end
 return floorStep
end
return M
