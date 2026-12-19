-- RaptorMagic v76. Build only the local mutation, in a detached folder until ready.
local atlas=require(script.Parent.Textures)
local mask=atlas.rect
local sheets={[5]=atlas.Glow}
local abs=math.abs
local function build(slot,container,visual,scale)
local camera=workspace.CurrentCamera

local V,C,cf3=Vector3.new,Color3.fromRGB,CFrame.new
local sin,cos,pi=math.sin,math.cos,math.pi
local L=game.Lighting
local function new(kind,parent,props)
 local o=Instance.new(kind)
 if kind=="ImageLabel" and type(props.ImageContent)=="table" then
  atlas.apply(o,props.ImageContent)
  props.ImageContent=nil
 end
 for k,v in props or {} do o[k]=v end
 o.Parent=parent
 return o
end
local function anchor(pos,size)
 return new("Part",container,{Anchored=true,CanCollide=false,CanTouch=false,CanQuery=false,Transparency=1,Position=pos,Size=size or Vector3.one,Name="Emitter"})
end
local white=C(255,255,255)
local colors={C(177,70,251),C(255,195,63),C(234,18,40),C(128,244,105),C(135,226,255),C(46,102,255),C(255,123,14),C(0,193,241),C(255,61,134),C(53,255,42)}
local names={"Eventide","Still Hour","Null Plume","Gale Crown","Rime Bloom","Stormbreak","Solar Eruption","Tidal Spiral","Sakura Reverie","Binary Rain"} -- kidtext-ok: internal effect names, including the approved Null Plume
local function seq(a,b,c,d)
 return NumberSequence.new({NumberSequenceKeypoint.new(0,a),NumberSequenceKeypoint.new(.18,b),NumberSequenceKeypoint.new(.65,c),NumberSequenceKeypoint.new(1,d)})
end
local masks={}
for k,id in {fire="fire_main.dds",mist="smoke_main.dds",star="sparkles_main.dds",shard="SquareParticle.png",line="fire_sparks_main.dds",arc="forcefield_vortex_main.dds",halo="explosion01_shockwave_main.dds"} do
 masks[k]=Content.fromUri("rbxasset://textures/particles/"..id)
end
-- Periodic noise sampled around a circle gives a seamless 16-frame cycle.
local N=144
local function sprite(r,bone,style,width,height,offset,phase)
 local gui=new("BillboardGui",r.root,{Adornee=r.root,Size=UDim2.fromScale(width,height),LightInfluence=0,Brightness=1.85,ClipsDescendants=false})
 local img=new("ImageLabel",gui,{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,ImageContent=sheets[style],ImageRectSize=Vector2.new(N,N)})
 table.insert(r.cards,{gui,img,bone,offset,phase,width,height,style})
end
local rigs={}
local function beam(root,width,a,b)
 a=a or new("Attachment",root)
 b=b or new("Attachment",root)
 return new("Beam",root,{Attachment0=a,Attachment1=b,FaceCamera=true,LightEmission=1,LightInfluence=0,Width0=width,Width1=width,Segments=10})
end
local function emit(r,parent,texture,rate,size,speed,alpha,spread)
 speed*=r.magnification
 local e=new("ParticleEmitter",parent,{TextureContent=masks[texture],LightInfluence=0,LightEmission=.92,Rate=rate,
 Size=seq(size*.55,size,size*.71,0),Transparency=seq(1,alpha,alpha+.35*(1-alpha),1),
 Speed=NumberRange.new(speed*.55,speed*1.35),Lifetime=NumberRange.new(.58,1.22),
 SpreadAngle=Vector2.new(spread,spread),Rotation=NumberRange.new(-16,16),RotSpeed=NumberRange.new(-18,18)})
 table.insert(r.particles,{e,rate,size,speed,alpha,texture=="halo" and "A" or (texture=="mist" or texture=="arc") and "E" or "F"})
 return e
end

-- Non-rendered sockets for species without a matching skeleton. +X points forwards.
local pose={{0,0,0},{-.5,2.2,0},{0,2.28,0},{.76,2.51,0},{1.32,3.26,0},{1.54,3.97,0},{1.28,3.8,0},{.75,2.54,-.56},{.94,1.95,-.93},{.75,2.54,.56},{.97,1.95,.93},{-.89,2.27,0},{-1.69,2.18,0},{-2.57,2.29,0},{-3.48,2.54,0},{-.54,2.34,-.71},{.03,1.64,-.97},{-.72,.6,-1.24},{-.54,2.34,.71},{.03,1.64,.97},{-.72,.6,1.24}}
local pos=Vector3.zero
local root=anchor(pos)
root.Name=names[slot]
local bones={}
-- Only the sockets used by particles, cards or a limb path need instances.
local compact=slot==3 or slot==4 or slot>=6
local arcSteps=6
local coreCount=4*arcSteps
for k,v in pose do
 if k==1 or k==7 or k==8 or k==10 or k==16 or k==19 then continue end
 if compact and slot~=6 and (k==9 or k==11) then continue end
 bones[k]=new("Bone",root,{CFrame=cf3(V(table.unpack(v))*scale)})
end
do
 local i=slot
 local r={magnification=scale,basis=CFrame.identity,skins={{bones=bones}},root=root,pos=pos,bodyLight=1,particles={},show={A=true,B=true,C=true,D=true,E=true,F=true},lines={},power=1,speed=1,size=1,density=1,hue=0,time=0}
 rigs[i]=r
 r.cards={} r.alt=i~=2 r.bits={}
 local head=bones[6]
 -- Keep a glow on each major region without stacking cards at the same joints.
 local sockets=if compact then {2,4,5,6,12,14,15,17,20,18,21} else {2,3,4,5,6,12,13,14,15,17,20,18,21}
 for j,k in sockets do
  local w=k==6 and 4.35 or k>=14 and 2.45 or 3.4
  sprite(r,bones[k],5,w,w*1.25,V(0,.27,0),j*7)
 end
 if not compact then
  for j,point in {V(2.94,3.83,0),V(2.05,4.04,0),V(2.72,3.42,0)} do
   sprite(r,head,5,2.64,2.54,Vector3.zero,11*j)
   r.cards[#r.cards].localOffset=head.WorldCFrame:PointToObjectSpace(r.basis* (point*scale))
  end
  for _,k in {9,11,18,21} do
   sprite(r,bones[k],5,2.15,2.26,V(.19,.04,0),k*3)
  end
 end
 r.edge=new("Highlight",root,{Adornee=visual,DepthMode=Enum.HighlightDepthMode.Occluded})
 r.light=new("PointLight",new("Attachment",root,{Position=V(0,1.45,0)*scale}),{Range=8*scale})
 local back=new("Attachment",root,{Name=i==5 and "RimeBacklight" or i==2 and "StillHourBacklight" or i==1 and "EventideBacklight" or names[i].."Backlight"})
 r.backlight=new("PointLight",back,{Name="C",Range=5.65*scale,Shadows=false,Brightness=0})
 if i<=2 then
  local ring=emit(r,root,"halo",2,7,.01,.23,0)
  ring.Orientation=Enum.ParticleOrientation.VelocityPerpendicular
  ring.Size=NumberSequence.new(2,8)
  ring.ZOffset=.04
  r.ring=ring
 end
 for _,k in {2,3,5,6,12,13,14,15,17,20,18,21} do
  local node=bones[k]
  if i==1 then
   local curl=emit(r,node,"arc",i==1 and 2 or 1,2.22,1.56,i==1 and .57 or .74,30)
   curl.ZOffset=-.48 curl.LightEmission=.53 curl.RotSpeed=NumberRange.new(-95,95)
  end
  if i~=8 and k~=18 and k~=21 then
  local brightMist=i==2 or i==5 or i==7
  local mist=emit(r,node,"mist",i==1 and 7 or 5,i==1 and 3.67 or brightMist and 4.2 or 3.36,1.46,i==1 and .77 or i==7 and .86 or .89,26)
  mist.ZOffset=-.49 mist.LightEmission=.32
  if brightMist then mist.Brightness=1.45 end
  end
  if i==7 then
   local ember=emit(r,node,"fire",2,1.26,2.52,.83,19)
   ember.ZOffset=-.65 ember.Acceleration=V(0,2,0)
  end
  -- Skip overlapping spark emitters along the torso and tail.
  if i>2 and (not compact or (k~=3 and k~=5 and k~=13 and k~=14)) then
  local dust=emit(r,node,(i==4) and "star" or "shard",i==4 and 1 or 3,(i==4) and .23 or .085,2.35,.17,36)
  if i==9 then dust.Acceleration=V(.23,.48,0) dust.LightEmission=1 end
  if i==5 then dust.Acceleration=V(.65,-6,0) end
  if i==8 then dust.Acceleration=V(.25,-8,0) end
  dust.RotSpeed=NumberRange.new(-95,95)
  end
 end
 r.detail=1 r.idleTime=0 r.cast=.15 r.layers={}
end

local cycling=false
local solarMix={
 {-1.32,2.1,3.38,-28,7},{1.57,-.48,3.76,51,8},{-1.87,.55,2.5,-64,8},
 {-1.78,-.46,2.14,-109,8},{-4.03,-2.75,1.94,-47,5},{4.03,-2.75,1.94,47,5},{2.84,-2.43,1.41,33,5}
}
local floorStyle={
 [3]={"PlumeCuts",-23,3}, [4]={"WindLeaves",32,4},
 [6]={"StormRing",-29,6}, [7]={"SunWheel",18,8}, [8]={"TidePool",-22,3}
}
-- Crossfire 38. Snap and Loop retain their audition settings at default power.
-- Creator Store decals 14329059840 and 9968322633.
local function crossfire(r)
 local function channel(a,name,texture,angle,fps,brightness,life,color)
  local nr=NumberRange.new
  return new("ParticleEmitter",a,{
   Name=name,Texture="rbxassetid://"..texture,Enabled=false,
   FlipbookLayout=Enum.ParticleFlipbookLayout.Grid4x4,FlipbookMode=Enum.ParticleFlipbookMode.Loop,
   FlipbookStartRandom=true,FlipbookFramerate=nr(fps),Rotation=nr(angle-10,angle+10),
   LightEmission=1,LightInfluence=0,Brightness=brightness*.62,
   Color=ColorSequence.new(color,C(78,133,255)),Speed=nr(0),LockedToPart=true,
   Lifetime=nr(life*.85,life*1.14),Rate=8,
   Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,.27),NumberSequenceKeypoint.new(.2,.07),
    NumberSequenceKeypoint.new(.68,.24),NumberSequenceKeypoint.new(1,1)})
  })
 end
 local arcs={}
 for j=1,5 do
  local a=new("Attachment",r.root,{Name=j==1 and "CrossfireCrest" or "CrossfireSpine"..j})
  arcs[j]={a,channel(a,"Snap",14329059802,100,23,4.2,.4,C(158,206,255)),
   channel(a,"Loop",9968322623,-38,17,3.5,.48,C(78,154,255))}
 end
 local lastHue
 return function(view,unit,t,hit,charge)
  local function tint(c)
   local h,s,v=c:ToHSV()
   return Color3.fromHSV((h+r.hue/360)%1,s,v)
  end
  for j,p in arcs do
   local bones=r.skins[1].bones
   local crest=j==1
   local bone=bones[({6,4,2,13,15})[j]]
   local forward=r.basis.RightVector
   local alignment=forward:Dot(view.RightVector)
   local side=alignment>=0 and 1 or -1
   local lift=({.87,.76,.89,.92,.73})[j]
   local anchor=bone.TransformedWorldCFrame.Position+(forward*(crest and .72 or j>=4 and .35 or .14)+V(0,lift,0))*unit
   local w=(crest and 4.02 or j==5 and 3.82 or 2.43)*(.96+.29*hit-.13*charge+.036*sin(8*t+j))
   local h=w*(crest and .55 or j==5 and .34 or .44+.065*sin(j*4+t*4))
   local angle=math.atan2(-forward:Dot(view.UpVector),math.abs(alignment)+.23)*(crest and .55 or .88)
   angle+=math.max(0,1-3*math.abs(alignment))*(1.16-angle)
   if not crest then angle+=.065*sin(t*4+j*2.7)+(j==5 and -.08 or 0) end
   local dx=.388*w*cos(angle)-.31*h*sin(angle)
   local dy=.388*w*sin(angle)+.31*h*cos(angle)
   local loc=anchor+(-view.RightVector*(side*dx)+view.UpVector*dy)*unit*r.size
   local depth=crest and -.19 or -.13
   local f=depth*unit/math.max(1,(loc-view.Position):Dot(view.LookVector))
   p[1].WorldPosition=loc+(loc-view.Position)*f
   local size=w*(1+f)*r.size*unit*.64
   local power=r.power*r.detail
   local enabled=r.show[crest and "D" or "G"] and power>.005 and r.density>0
   for k=2,3 do
    local e=p[k]
    if lastHue~=r.hue then
     e.Color=ColorSequence.new(tint(k==2 and C(158,206,255) or C(78,154,255)),tint(C(78,133,255)))
    end
    e.Brightness=(k==2 and 4.2 or 3.5)*.62*power
    e.Rate=8*r.density
    e.TimeScale=math.min(1,r.speed)
    e.FlipbookFramerate=NumberRange.new(math.min(30,(k==2 and 23 or 17)*math.max(1,r.speed)))
    e.Size=NumberSequence.new(size*(k==2 and .93 or 1.08))
    if enabled~=e.Enabled then
     e.Enabled=enabled
     if enabled then e:Emit(2) else e:Clear() end
    end
   end
  end
  lastHue=r.hue
 end
end
local function plane(r,name,texture,brightness)
 local part=new("Part",r.root,{Name=name,Anchored=true,CanCollide=false,CanTouch=false,CanQuery=false,CastShadow=false,Transparency=1})
 local gui=new("SurfaceGui",part,{Face=Enum.NormalId.Top,LightInfluence=0,Brightness=brightness,CanvasSize=Vector2.new(512,512),ClipsDescendants=false})
 local img=new("ImageLabel",gui,{Size=UDim2.fromScale(1,1),AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),BackgroundTransparency=1,ImageContent=mask(texture)})
 return {part=part,gui=gui,img=img}
end

local function layer(r,kind,j)
 local g=new("BillboardGui",r.root,{Name=kind,Adornee=r.root,LightInfluence=0,Brightness=1.36,ClipsDescendants=false})
 local alternate=(kind=="umbra" or kind=="wisp") and j%4<2
 local im=new("ImageLabel",g,{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,ImageContent=mask(kind=="breeze" and "coldFog" or alternate and kind.."2" or kind)})
 table.insert(r.layers,{g,im,kind,j})
end
for i,r in rigs do
 if i==1 then
  layer(r,"eclipse",1)
  for j=1,10 do layer(r,"umbra",j) end
  for j=1,6 do layer(r,"wisp",j) end
 elseif i==2 then
  for j=1,3 do layer(r,"dial",j+1) end
 end
 if i<=2 then
  r.glints={}
  for k=1,16 do
   local gui=new("BillboardGui",r.root,{Name=i==1 and "EclipseGlint" or "TimeGlint",LightInfluence=0,Brightness=3,Enabled=false})
   local img=new("ImageLabel",gui,{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,ImageContent=mask("timeGlint")})
   table.insert(r.glints,{gui,img})
  end
 elseif i==5 then
  for j=1,11 do layer(r,"rime",j) end
  for j=1,13 do layer(r,"coldFog",j) end
  for j=1,10 do layer(r,"frost",j) end
  r.seal=plane(r,"FrostFloor","iceSeal",3.1)
  r.rays={}
  for j=1,6 do
   r.rays[j]=new("ImageLabel",r.seal.gui,{Name="OutwardRay",ZIndex=2,AnchorPoint=Vector2.new(.5,.5),BackgroundTransparency=1,ImageContent=mask("iceRay")})
  end
  r.wake=plane(r,"FrostCrest","iceWake",2.7)
 elseif i==6 then
  r.crossfire=crossfire(r)
  r.skids={}
  for k=1,2 do
   local foot=plane(r,"ToeFlash","StormCircuit",3.7)
   foot.strokes={}
   for n=1,6 do
    local b=beam(r.root,.06)
    b.Name="Slipstream" b.Segments=18
    table.insert(foot.strokes,b)
   end
   table.insert(r.skids,foot)
  end
  -- Eye overlay omitted on arbitrary species.
  for j=1,20 do
   if j%4~=0 then layer(r,"AshVeil"..(1+j%3),j) end
  end
 elseif i==7 then
  for j=1,26 do layer(r,"Cinder",j) end
  layer(r,"SolarDisc",1) layer(r,"SolarEdge",1)
  r.flames={}
  for j,spec in solarMix do
   layer(r,j==1 and "SunPlume" or j<=4 and "SunCurl" or "SunWisp",j)
   local img=r.layers[#r.layers][2]
   local mirror=j>1 and spec[4]<0
   local column=j==1 and 0 or j<=4 and 1 or 2
   r.flames[j]={img,112*(column+(mirror and 1 or 0))}
   img.ImageRectSize=Vector2.new(mirror and -112 or 112,128)
  end
  for j=1,8 do layer(r,"arcflash",j) end
 elseif i==10 then
  for j=1,16 do
   layer(r,"AshVeil"..(1+j%3),j)
   r.layers[#r.layers].isVeil=true
  end
 elseif i==9 then
  -- The arch and flower are built together after the beam helpers.
 elseif i==8 then
  for j=1,2 do layer(r,"Refraction",j) end
  for j=1,7 do layer(r,"Sunshaft",j) end
  for j=1,13 do layer(r,"Bubble",j) end
  for j=13,20 do
   layer(r,"AshVeil"..(1+j%3),j)
   r.layers[#r.layers].isVeil=true
  end
 else
  if i==3 then
   for j=1,24 do
    layer(r,"AshVeil"..(1+j%3),j)
    r.layers[#r.layers].isVeil=true
   end
   -- E shares A2's textures but rises behind the silhouette independently.
   for j=1,16 do
    layer(r,"AshVeil"..(1+j%3),j)
    r.layers[#r.layers].backMist=true
   end

   layer(r,"mantle",1)
   r.layers[#r.layers][2].ImageRectSize=Vector2.new(360,216)
   for j=1,8 do layer(r,"quill",j) end
   -- Eye overlay omitted on arbitrary species.
  else
   r.band={} r.silk={} r.fabric={}
   -- Four cubic quarters share endpoints on the crown ellipse.
   local anchors={}
   for j=1,4 do anchors[j]=new("Attachment",r.root) end
   for j=1,4 do r.band[j]=beam(r.root,.04,anchors[j],anchors[j%4+1]) end
   for j=1,8 do layer(r,"spire",j) end
   layer(r,"crownGem",1)
   for j=1,12 do layer(r,"petal",j) end
   for j=1,8 do layer(r,"breeze",j) end
   r.folds={}
   for j=1,6 do
    local gui=new("BillboardGui",r.root,{Name="WindSilk",Adornee=r.root,LightInfluence=0,Brightness=1.53,ClipsDescendants=false})
    local img=new("ImageLabel",gui,{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,ImageContent=mask(j%2==1 and "Swell" or "Curl")})
    r.folds[j]={gui,img}
   end
   for j=13,16 do
    local b=beam(r.root,1)
    b.Segments=24
    b.LightEmission=.81
    local layers={b}
    for l=2,5 do
     local strip=b:Clone()
     strip.Attachment0=b.Attachment0 strip.Attachment1=b.Attachment1 strip.Parent=r.root
     layers[l]=strip
    end
    r.fabric[j]=layers
    r.silk[j]=b
   end
  end
 end
 local style=floorStyle[i]
 if style then
  local mark=plane(r,style[1].."Floor",style[1],i==4 and 2.45 or 2.65)
  if i==7 then mark.gui.Brightness=2.76 end
  if i==6 then mark.gui.CanvasSize=Vector2.new(640,640) mark.gui.Brightness=3.35 end
  if i==3 or i==4 or i==7 then mark.gui.CanvasSize=Vector2.new(768,768) end
  if i==8 then
   mark.gui.CanvasSize=Vector2.new(640,640)
   mark.gui.Brightness=1.57
   mark.inner=mark.img:Clone()
   mark.inner.Name="Undertow"
   atlas.apply(mark.inner,mask("Undertow"))
   mark.inner.Parent=mark.gui
  end
  mark.speed=style[2]
  mark.rays={}
  for k=1,style[3] do
   mark.rays[k]=new("ImageLabel",mark.gui,{Name="Pulse",ZIndex=2,AnchorPoint=Vector2.new(.5,.5),BackgroundTransparency=1,ImageContent=i==3 and mask("NullSlash") or i==4 and mask("LeafLight") or i==7 and mask("SunStar") or mask("iceRay")})
  end
  if i==3 then
   mark.flares={}
   for k,ray in mark.rays do
    local flare=ray:Clone()
    flare.Name="CrimsonBloom"
    atlas.apply(flare,mask("NullFlare"))
    flare.Parent=mark.gui
    mark.flares[k]=flare
    ray.ZIndex=3
   end
  end
  r.mark=mark
 end
 if i==6 then
  -- Core and fringe share a polyline. Each limb uses one shared chain.
  r.paths={}
  for limb=1,4 do
   local path={}
   r.paths[limb]=path
   for n=0,arcSteps do
    path[n]=new("Attachment",r.root)
    if n>0 then
     local j=(limb-1)*arcSteps+n
     r.lines[j]=beam(r.root,.04,path[n-1],path[n])
     r.lines[j+coreCount]=beam(r.root,.04,path[n-1],path[n])
    end
   end
  end
 else
  for j=1,({0,0,17,0,0,0,20,0,0,0})[i] do r.lines[j]=beam(r.root,.04) end
 end
end
local function tuneGround(r)
 if not r.groundSmoke then return end
 for _,p in r.groundSmoke do
  local e=p.emitter
  e.Parent.Position=p.offset*r.size
  e.Size=NumberSequence.new(.8*p.scale*r.size,2.2*p.scale*r.size)
  e.Rate=4*r.density
  e.Brightness=(p.brightness or 2)*r.power
  e.TimeScale=math.min(1,r.speed)
  if r==rigs[6] then
   e.Size=NumberSequence.new(1.35*p.scale*r.size,3.35*p.scale*r.size)
   e.Rate=6*r.density
   e.Color=ColorSequence.new(r.color:Lerp(white,.23),r.color:Lerp(C(1,8,35),.42))
   e.LightEmission=.62
  elseif r==rigs[8] then
   e.Size=NumberSequence.new(1.3*p.scale*r.size,3.12*p.scale*r.size)
   e.Rate=6*r.density
   e.Color=ColorSequence.new(r.color:Lerp(white,.26),r.color:Lerp(C(2,31,66),.65))
   e.LightEmission=.38
  elseif r==rigs[3] then
   e.Color=ColorSequence.new(r.color:Lerp(white,.025),r.color:Lerp(C(5,2,7),.65))
   e.LightEmission=.45
   e.Parent.Position=p.offset*r.size*1.12
  elseif r.hue==0 then e.Color=p.color else e.Color=ColorSequence.new(r.color:Lerp(white,.27),r.color) end
 end
end
local function refresh(i)
 local r=rigs[i]
 local h,s=colors[i]:ToHSV()
 local c=Color3.fromHSV((h+r.hue/360)%1,s,1)
 r.color=c
 tuneGround(r)
 if r.mark then
  r.mark.img.ImageColor3=i==3 and c or i==4 and c:Lerp(C(255,255,140),.59) or c:Lerp(white,.13)
  for _,ray in r.mark.rays do ray.ImageColor3=i==3 and c:Lerp(white,.45) or i==7 and c:Lerp(C(255,244,146),.59) or c:Lerp(white,.45) end
 end
 r.edge.FillColor=i==3 and C(20,3,23) or i==4 and C(13,42,38) or i==2 and C(91,48,22) or i==1 and C(51,22,91) or i==5 and C(5,3,18) or c:Lerp(C(4,3,16),.78)
 r.edge.OutlineColor=i==3 and c:Lerp(white,.063) or i==7 and c:Lerp(C(255,219,104),.63) or c:Lerp(white,i==2 and .38 or .45)
 r.light.Color=c
 if r.glints then for _,p in r.glints do p[2].ImageColor3=c:Lerp(white,.42) end end
 if r.backlight then r.backlight.Color=c:Lerp(white,i==3 and .055 or .24) end
 for _,p in r.cards do
  p[2].ImageColor3=c
  p[2].ImageTransparency=1-math.min(1,r.power*(compact and 1.24 or 1)*(i==9 and .175 or i==8 and .315 or i==6 and .205 or i==3 and .081 or i==7 and .215 or i==5 and .32 or .39))
 end
 for _,p in r.particles do
  local e,rate,z,_,a=table.unpack(p)
  e.Rate=rate*r.density
  e.TimeScale=math.min(1,r.speed)
  z*=r.size*r.magnification
  e.Size=e==r.ring and NumberSequence.new(2*r.size*r.magnification,8*r.size*r.magnification) or seq(z*.55,z,z*.71,0)
  local t=math.clamp(1-(1-a)*r.power,0,1)
  e.Transparency=seq(1,t,t+.35*(1-t),1)
  e.Color=i==9 and p[6]=="F" and ColorSequence.new(C(255,231,143),C(255,131,64)) or ColorSequence.new(c:Lerp(white,i==3 and .035 or i==1 and .11 or .24),c)
 end
 for _,p in r.layers do
  if i>4 then p[1].Brightness=1.84 end
  p[2].ImageColor3=p[3]=="umbra" and c:Lerp(C(4,1,16),.9) or p[3]=="wisp" and c:Lerp(white,.31) or p[3]=="wheel" and C(128,255,242) or p[3]=="glint" and white or i==4 and c:Lerp(white,.38) or i==5 and c:Lerp(white,.52) or i==6 and c:Lerp(white,.74) or i==7 and (p[4]%2==0 and Color3.fromHSV((h+r.hue/360-.065)%1,1,1) or c:Lerp(white,.36)) or i==8 and c:Lerp(white,.35) or c
 end
 if i==5 then
  r.seal.img.ImageColor3=c
  for _,ray in r.rays do ray.ImageColor3=c:Lerp(white,.38) end
  r.wake.img.ImageColor3=c:Lerp(white,.22)
  for _,p in r.layers do
   if p[3]=="coldFog" then
    p[1].Brightness=1.23
    p[2].ImageColor3=p[4]%3==0 and c:Lerp(C(14,47,114),.63) or c
   elseif p[3]=="frost" then p[2].ImageColor3=c end
  end
 end
 if i==4 then
  local gold=C(255,217,84)
  for _,p in r.layers do
   local g,img,kind=p[1],p[2],p[3]
   if kind=="spire" or kind=="crownGem" then
    img.ImageColor3=gold g.Brightness=1.39
   elseif kind=="petal" then img.ImageColor3=c:Lerp(C(246,255,124),.52) g.Brightness=1.84
   else img.ImageColor3=c g.Brightness=1.07 end
  end
  for _,b in r.band do
   b.Color=ColorSequence.new(gold) b.Brightness=2.2
   b.Transparency=NumberSequence.new(1-math.min(1,.83*r.power*r.detail))
  end
  for j,b in r.silk do
   -- Low currents retain the original beam falloff.
   for l,strip in r.fabric[j] do
    strip.Color=ColorSequence.new(c:Lerp(white,.08),c:Lerp(C(255,255,164),.46))
    strip.Brightness=1.38
    local alpha=({.049,.067,.095,.15,.57})[l]*.79
    local power=math.min(1,alpha*r.power*r.detail)
    strip.Transparency=seq(1,1-power*.46,1-power,1)
   end
  end
 end
 for index,b in r.lines do
  b.Color=ColorSequence.new(c,c:Lerp(white,.82))
  b.Transparency=NumberSequence.new(1-math.min(1,r.power*(i==1 and .45 or .78)))
  if i==6 then
   local core=index<=coreCount
   b.Segments=1
   b.Color=ColorSequence.new(core and c:Lerp(white,.81) or c)
   b.Transparency=NumberSequence.new(1-math.min(1,r.power*(core and .89 or .15)))
  elseif i==8 then
   b.Segments=1
   b.Color=ColorSequence.new(c:Lerp(white,.4))
   b.Transparency=NumberSequence.new(1-math.min(1,r.power*.53))
  end
 end
end
refresh(slot)
local function sat(x) return math.clamp(x,0,1) end
local parts={
 {"Eclipse",[5]="Rising arc"},
 {"Clock dial","Orbit ribbon","Mini clocks","Cast pillar"},
 {"Ink wing","Tendrils","Eye slash","Cinders"},
 {"Sun crown","Wind ribbons","Low currents","Light shafts"},
 {"Snowflakes","Ice bloom"},
 {"Crest","Spine wake","Limb arcs","Eye tracer"},
 {"Solar eclipse","Eruptions","Ember glints","Heat sparks"},
 {"Breakers","Sea spray"},
 {"Branch","Blossoms","Falling petals","Flower wind"},
 {"Rolling mist","Binary rain","Impacts"}
}
local cardPart={SolarDisc=1,SolarEdge=1,eclipse=1,dial=3,wheel=3,mantle=1,quill=2,glint=3,spire=1,crownGem=1,rime=1,frost=2,arcflash=3,SunPlume=2,SunCurl=2,SunWisp=2,spray=2}
local layerKeys={"D","G","H","I","J"}
for i,r in rigs do
 r.layerNames={A="Floor",B="Back glow",C="Body light",E=i==8 and "Water light" or i==4 and "Wind mist" or i==5 and "Frost fog" or "Smoke",F=i==9 and "Pollen" or i==4 and "Leaves" or i==1 and "Violet glints" or i==2 and "Gold glints" or "Sparks"}
 r.layerNames.A2="Floor smoke"
 r.show.A2=true
 for j,n in parts[i] do
  local key=layerKeys[j]
  r.layerNames[key]=n
  r.show[key]=not (i==2 and key=="H")
 end
 for _,p in r.layers do
  local kind,j=p[3],p[4]
  if i==6 then
   p[5]=kind=="glint" and 4 or nil
  else p[5]=cardPart[kind] end
 end
 r.beamParts={}
 for j in r.lines do
  r.beamParts[j]=i==3 and 4 or i==4 and 3 or i==6 and 3 or i==7 and 4 or 1
 end
end
-- Cubic Bezier spans. Adjacent spans share tangents and width at each join.
local function windSpan(b,p,a,z,q,w0,w1)
 local function handle(pos,dir)
  local normal=dir.Unit
  local up=abs(normal.Y)>.98 and Vector3.zAxis or Vector3.yAxis
  return CFrame.fromMatrix(pos,normal,up:Cross(normal).Unit)
 end
 b.Attachment0.CFrame=handle(p,a-p)
 b.Attachment1.CFrame=handle(q,q-z)
 b.CurveSize0=(a-p).Magnitude b.CurveSize1=(q-z).Magnitude
 b.Width0=w0 b.Width1=w1
end
local crownAngles={-pi/2,-pi/6,0,pi/6,pi/2,5*pi/6,pi,7*pi/6}
local function gale(r,t,hit,charge,crown)
 -- Integrated bell speed 30u²(1-u)². Zero speed and acceleration at both stops.
 local cycle=t/6
 local u=math.clamp((cycle%1)*6/1.35,0,1)
 r.turn=pi*(math.floor(cycle)%2+u^3*(10+u*(-15+6*u)))
 local scale=r.size
 for j,b in r.band do
  b.Enabled=r.show.D and r.power*r.detail>0
  if b.Enabled then
   local a=(j-1)*pi/2
   local p=crown+V(.74*cos(a),.04*cos(a),.65*sin(a))*scale
   local tangent=V(-.74*sin(a),-.04*sin(a),.65*cos(a))*scale
   b.Attachment0.CFrame=CFrame.fromMatrix(p,tangent.Unit,Vector3.yAxis:Cross(tangent).Unit)
   b.CurveSize0=.552285*tangent.Magnitude
   b.CurveSize1=.552285*scale*(j%2==1 and .74108 or .65)
   b.Width0=.042*scale b.Width1=b.Width0
  end
 end
 for j,strips in r.fabric do
  for _,strip in strips do strip.Enabled=r.show.H and r.power*r.detail>0 end
 end
 local cam=workspace.CurrentCamera.CFrame
 for j,fold in r.folds do
  local gui,img=fold[1],fold[2]
  gui.Enabled=r.show.G and r.power*r.detail>0
  if gui.Enabled then
   local side=j%2==1 and -1 or 1
   local l=math.floor((j-1)/2)
   local f=t*1.52+.61*side+l*1.73
   local origin=V(.08,2.68+.13*sin(f),-.72-.18*l)
   local delta=V(side*((side<0 and 7.38 or 7.07)-.47*l+.28*sin(f)+.53*hit),(side<0 and 3.64 or 2.34)-.48*l+.36*cos(f)+.33*hit,-.48+side*1.36+.53*sin(f))
   local x,y=delta:Dot(cam.RightVector),delta:Dot(cam.UpVector)
   local wide=math.sqrt(x*x+y*y)
   local direction=x>0 and 1 or -1
   gui.StudsOffsetWorldSpace=(origin+delta*.5)*scale
   gui.Size=UDim2.fromScale(math.max(wide,.12)*scale,(4.6-.41*l+.37*sin(f+.6))*scale)
   img.Rotation=-math.deg(math.atan2(y*direction,x*direction))
   img.ImageRectOffset=mask(j%2==1 and "Swell" or "Curl").offset+Vector2.new(direction<0 and 640 or 0,0)
   img.ImageRectSize=Vector2.new(direction*640,384)
   img.ImageTransparency=1-math.min(1,r.power*r.detail*(l==0 and .94 or l==1 and .51 or .21)*math.min(1,wide*.42))
   img.ImageColor3=r.color:Lerp(white,l==0 and .42 or .12)
  end
 end
 if r.show.H then
  for k=0,3 do
   local a=t*1.26+k*pi/2
   local function orbit(phi,y) return V(3.86*cos(phi),y+.38*sin(phi*2+t),3.16*sin(phi))*scale end
   local h=.68+.33*k
   windSpan(r.silk[13+k],orbit(a,h),orbit(a+.55,h+.14),orbit(a+1.07,h+.48),orbit(a+1.51,h+.74),.54*scale,.001)
  end
 end
 local widths={1.24,.9,.61,.32,.044}
 for j,strips in r.fabric do
  local base=strips[1]
  if base.Enabled then
   local x,y=base.Width0,base.Width1
   for l,strip in strips do
    strip.CurveSize0=base.CurveSize0 strip.CurveSize1=base.CurveSize1
    strip.Width0=x*widths[l] strip.Width1=y*widths[l]
   end
  end
 end
end
-- Each breaker has an independent phase. Tangents join the base, face and curling lip.
-- Sakura Reverie. Separate petal and stamen masks let gold stay warm when the hue changes.
local function sakura(r)
 local P=Vector2.new
 local paths={
  {1,{{-.6,-1.62},{-2.28,-1.24},{-3.82,-.47},{-5.06,.08},{-5.47,1.08},{-4.91,2.46},{-3.78,3.33},{-2.04,3.7},{-.25,3.63},{1.37,3.95},{2.92,3.61},{4.32,3.55},{5.45,3.89}}},
  {.29,{{-5.13,.1},{-5.9,.45},{-6.1,1.23},{-5.98,1.73}}},
  {.32,{{-5.02,2.28},{-4.97,3.35},{-4.34,4.14},{-3.6,4.47}}},
  {.3,{{-4.06,3.2},{-3.32,2.79},{-2.53,2.88},{-1.79,2.62}}},
  {.25,{{-3.35,3.48},{-2.47,4.19},{-1.67,4.19},{-.85,4.64}}},
  {.24,{{-2.38,3.64},{-1.31,3.32},{-.77,2.99},{.15,3.03}}},
  {.21,{{-.36,3.61},{.43,4.16},{1.37,4.32},{1.86,4.63}}},
  {.19,{{1.11,3.92},{1.94,3.35},{2.8,3.17},{3.29,2.94}}},
  {.18,{{2.55,3.7},{3.35,4.02},{4.33,4.28}}},
  {.13,{{3.76,3.53},{4.38,3.05},{5.04,3.13}}}
 }

 local buds={}
 for h,path in paths do
  local nodes=path[2]
  for k=1,#nodes-1 do
   if h~=1 or k>=5 then
    local q=nodes[k+1]
    table.insert(buds,{P(q[1],q[2]),h==1 and 1.1+.26*sin(k*4) or k==#nodes-1 and .39 or .76+.19*sin(h*2+k)})
   end
  end
 end
 local U=UDim2.fromScale
 local function label(parent,key,x,y,w,h,z)
  return new("ImageLabel",parent,{Name=key,ImageContent=mask(key),AnchorPoint=P(.5,.5),Position=U(x,y),Size=U(w,h),ZIndex=z or 1,BackgroundTransparency=1})
 end
 local floor=plane(r,"SakuraFloor","SakuraSeal",2.45)
 floor.gui.CanvasSize=Vector2.new(640,640)
 local gold=label(floor.gui,"SakuraGold",.5,.5,1,1,2)
 local function board(name,brightness)
  return new("BillboardGui",r.root,{Name=name,Adornee=r.root,LightInfluence=0,Brightness=brightness,ClipsDescendants=false})
 end
 local tree=board("CherryArch",1.61)
 local wood=label(tree,"SakuraWood",.5,.5,1,1)
 local flowers={}
 for j,b in buds do
  local q=b[1]
  local petal=b[2]<.45
  local flower=label(tree,petal and "SakuraPetal" or "SakuraBloom",.5+q.X/14,(5.5-q.Y)/9,.01,.01,3)
  local heart=not petal and label(flower,"SakuraGold",.5,.5,.75,.75,4)
  table.insert(flowers,{flower,heart,b[2],q.X})
  if j%2==0 then
   local leaf=label(tree,"SakuraPetal",.5+(q.X+.29)/14,(5.5-q.Y+.22)/9,.029,.035,2)
   table.insert(flowers,{leaf,false,.37,q.X})
  end
 end
 local drift={}
 for j=1,22 do
  local g=board("DriftingPetal",2.15)
  drift[j]={g,label(g,"SakuraPetal",.5,.5,1,1)}
 end
 -- A separate slipstream behind the body. Advect blossoms along the same curve as the silk.
 local gust=board("FlowerWind",2.84)
 local function path(u)
  if u<.61 then
   local f=u/.61
   return -5.23+9.37*f,1.44-1.34*sin(f*pi*.76)^2-.68*f
  end
  local h=(u-.61)/.39
  local a=h*4.86
  local rad=1-.56*h*h
  local y=1.44-1.34*sin(pi*.76)^2-.68
  return 4.14+1.67*rad*sin(a),y+1.07*(1-rad*cos(a))+.28*h
 end
 local wisps={}
 for k=1,3 do
  local key="PetalCurrent"..k
  wisps[k]=label(gust,key,.5,.5,1,1,1)
 end
 local stream={}
 for j=1,30 do
  local full=j%8==0
  local f=label(gust,full and "SakuraBloom" or "SakuraPetal",.5,.5,.01,.01,2)
  if full then label(f,"SakuraGold",.5,.5,.69,.69,3).ImageColor3=C(255,182,72) end
  stream[j]=f
 end
 local function blow(t,at,place,hit,tint,power)
  gust.Enabled=r.show.I and power>.001 and r.density>0
  if not gust.Enabled then return end
  local wave=.18*sin(t*1.98)+.24*hit
  place(gust,at(0,.9+wave),12.8,4.8,2.1)
  local speed=t*.207+.02*sin(3*t)
  for k,o in wisps do
   o.Rotation=(k-2)*3.4*sin(t*2.15+k)
   o.ImageColor3=tint:Lerp(white,.08*k)
   o.ImageTransparency=1-sat((.79+.14*sin(2*t+k)+.21*hit)*power*r.density)
  end
  for j,o in stream do
   local u=(speed+j*.618034+.024*sin(t*2+j*3))%1
   local x,y=path(u)
   local a=6*pi*u+j*2.14+t*.97
   local spread=(.12+.31*(.5+.5*cos(j*37)))*(1+hit*.45)
   local bloom=j%8==0
   local d=(bloom and .57 or .135+.23*(.5+.5*sin(j*12.23)))*(.82+.24*sin(a)+hit*.16)
   local alpha=sat(math.min(1,u*7,(1-u)*7)*power*r.density)
   o.Position=U(.5+(x+spread*cos(a))/12.8,(3.3-y-spread*sin(a))/4.8)
   o.Size=U(d/12.8,d*(bloom and .94 or .19+.59*abs(cos(a*1.31)))/4.8)
   o.ImageColor3=tint:Lerp(white,.22+.18*sin(a))
   o.ImageTransparency=1-alpha
   o.Visible=alpha>.02
   if bloom then o.SakuraGold.ImageTransparency=1-alpha end
   o.Rotation=(u*560+j*39+35*sin(a))%360
  end
 end
 local threads={}
 for i=1,4 do
  local b=beam(r.root,.03)
  b.Name="BlossomWind" b.Segments=24 b.Texture="rbxassetid://84468257631033"
  b.TextureMode=Enum.TextureMode.Stretch b.Brightness=2.1
  threads[i]=b
 end
 return function(t,unit,hit,charge,view,place)
  local scale=unit*r.size
  local tint=r.color
  local pink=tint:Lerp(white,.32)
  local honey=C(255,154,53)
  local power=r.power
  local detail=power*r.detail
  floor.gui.Enabled=r.show.A and power>.001
  if floor.gui.Enabled then
   local span=11.46*scale*(1+.024*sin(t*2)+.087*hit)
   floor.part.Size=V(span,.025,span)
   floor.part.CFrame=cf3(r.pos+V(0,.084,0))*CFrame.Angles(0,t*.16,0)
   floor.img.ImageColor3=tint:Lerp(white,.2)
   floor.img.ImageTransparency=1-sat(power*(.74+.12*hit))
   gold.ImageColor3=honey
   gold.ImageTransparency=1-sat(power*(.78+.14*sin(3*t)+.18*hit))
  end
  local center=r.pos+V(0,2.95,0)*unit
  local function at(x,y) return center+(x*view.RightVector+y*view.UpVector)*scale end
  blow(t,at,place,hit,tint,detail)
  local sway=.11*sin(t*1.35)+.14*hit
  tree.Enabled=(r.show.D or r.show.G) and detail>.001
  if tree.Enabled then
   place(tree,at(.09*sin(t),1+sway),14,9,2.55)
   wood.Visible=r.show.D
   wood.ImageColor3=tint
   wood.ImageTransparency=1-sat(detail*.42)
   for j,p in flowers do
    local f,heart,size,x=p[1],p[2],p[3],p[4]
    f.Visible=r.show.G
    if not f.Visible then continue end
    local open=sin(t*2.35-x*.72+j*.45)
    local wave=math.max(0,cos(t*2.32-x*.67))^6
    local d=size*(.87+.09*open+.17*wave+.2*hit-.2*charge)
    f.Size=U(d/14,d/9*(heart and .92 or .66))
    f.Rotation=(j*137)%360+10*sin(t*1.4+j)+wave*8
    f.ImageColor3=tint:Lerp(white,.22+.095*open+.097*wave)
    f.ImageTransparency=1-sat(detail*(.95+.05*open))
    if heart then heart.ImageColor3=honey end
   end
  end
  for j,p in drift do
   local g,img=p[1],p[2]
   local f=(t*(.139+.038*sin(j*7))+j*.618)%1
   local alpha=sat(detail*r.density*sin(pi*f)^.65)
   g.Enabled=r.show.H and alpha>.006
   if not g.Enabled then continue end
   local loc
   if j<=12 then
    local x=4.97*sin(j*5.2)+.92*sin(j+f*6)+1.55*f
    loc=at(x+.86*hit*sin(j),3.93-6.57*f+.25*sin(t*2+j))
   else
    local a=t*(.72+.1*sin(j))+j*2.399
    local radius=4.55+.83*sin(j)+.72*hit
    loc=r.pos+V(radius*cos(a),.34+1.94*f+.4*sin(2*a),radius*sin(a))*scale
   end
   local d=(.31+.25*(.5+.5*sin(j*17)))*(.85+.26*hit)
   place(g,loc,d,d*(.15+.62*abs(sin(t*2.8+j))),j<=12 and 1.4 or .07)
   img.Rotation=(t*81+j*139+42*sin(2*t+j))%360
   img.ImageColor3=pink
   img.ImageTransparency=1-alpha
  end
  for j,b in threads do
   b.Enabled=r.show.H and detail>.001
   if not b.Enabled then continue end
   local a=t*.73+j*pi*.5
   local function orbit(u)
    local dist=4.74+.42*sin(u*2)+.42*hit
    return V(cos(u)*dist,.34+(.56+.48*sin(u+t*.37))*(j%2==0 and 1.7 or .62),sin(u)*dist)*scale
   end
   windSpan(b,orbit(a),orbit(a+.56),orbit(a+1.33),orbit(a+1.93),.135*scale,.003)
   b.Color=ColorSequence.new(pink,tint)
   b.Transparency=seq(1,1-sat(.55*detail),1-sat(.29*detail),1)
  end
 end
end
if slot==9 then rigs[9].sakura=sakura(rigs[9]) end
if slot==10 then
 local r=rigs[10]
 local seal=plane(r,"BinaryCircuit","StormRing",3)
 -- Eight chip traces on the shared luminous perimeter.
 local function trace(a,x,y,w,h,angle)
  new("Frame",seal.gui,{AnchorPoint=Vector2.new(.5,.5),BorderSizePixel=0,BackgroundColor3=r.color,
   Position=UDim2.fromScale(.5+x*cos(a)-y*sin(a),.5+x*sin(a)+y*cos(a)),
   Size=UDim2.fromScale(w,h),Rotation=math.deg(a)+angle,ZIndex=2})
 end
 for j=0,7 do
  local a=j*pi/4
  trace(a,.224,0,.248,.007,0)
  trace(a,.35,0,.028,.028,0)
  if j%2==0 then trace(a,.093,0,.009,.194,0) end
  if j%2==1 then continue end
  for _,side in {-1,1} do
   trace(a,.16,.026*side,.12,.005,0)
   trace(a,.244,.05*side,.07,.005,45*side)
   trace(a,.309,.074*side,.084,.005,0)
  end
 end
 local fog,streams={},{}
 local function board(name,b)
  return new("BillboardGui",r.root,{Name=name,Adornee=r.root,LightInfluence=0,Brightness=b,ClipsDescendants=false})
 end
 for j=1,9 do
  local g=board("BinaryMist",1.65)
  local im=new("ImageLabel",g,{ImageContent=mask("umbra"),Size=UDim2.fromScale(1,1),BackgroundTransparency=1})
  fog[j]={g,im}
 end
 -- One nine-line label per stream. Cache the fades and digit changes rather
 -- than updating each glyph on every heartbeat.
 local count=16
 local frames={}
 for tick=0,31 do
  local rows={}
  for k=9,1,-1 do
   local bit=sin(k*57+tick*2.15)>0 and "1" or "0"
   local fade=math.max(0,(k-1)*.105)
   rows[#rows+1]=string.format('<font transparency="%.3f">%s</font>',fade,bit)
  end
  frames[tick]=table.concat(rows,"\n")
 end
 for j=1,count do
  local g=board("BinaryStream",2.3)
  local trail=new("ImageLabel",g,{Name="Trail",ImageContent=mask("AshVeil"..(1+j%3)),BackgroundTransparency=1,
   AnchorPoint=Vector2.new(.5,1),Position=UDim2.fromScale(.5,1),Size=UDim2.fromScale(3.2,1.16)})
  local digits=new("TextLabel",g,{ZIndex=2,Font=Enum.Font.Code,TextScaled=true,RichText=true,
   BackgroundTransparency=1,Text="",TextColor3=r.color:Lerp(white,.16),Size=UDim2.fromScale(1,1)})
  local h=.43+.18*(j*.754%1)
  g.Size=UDim2.fromScale(h*r.magnification,9*h*r.magnification)
  streams[j]={gui=g,digits=digits,trail=trail,height=h}
 end
 -- Six simultaneous impacts cover 37% of a cycle at 16 evenly spaced phases.
 local impacts={}
 local duration=.37
 for j=1,math.ceil(count*duration) do
  local puff=board("ImpactMist",2.35)
  local cloud=new("ImageLabel",puff,{ImageContent=mask("AshVeil"..(1+j%3)),Size=UDim2.fromScale(1,1),BackgroundTransparency=1})
  impacts[j]={plane(r,"BinaryRipple","Undertow",3),puff,cloud}
 end
 r.binary=function(t,unit,hit,charge,view,place)
  local scale=unit*r.size
  local c,power=r.color,r.power
  local bright=c:Lerp(white,.38)
  local strength=power*r.detail
  local span=9.6*scale
  seal.gui.Enabled=r.show.A and power>0
  seal.part.Size=V(span,.025,span)
  seal.part.CFrame=cf3(r.pos+V(0,.086,0))*CFrame.Angles(0,t*.085,0)
  seal.img.ImageColor3=c:Lerp(white,.13)
  seal.img.ImageTransparency=1-sat(power*(.81+.08*sin(3*t)+.21*hit))
  local right=view.RightVector
  local back=Vector3.yAxis:Cross(right)
  for j,p in fog do
   local g,im=p[1],p[2]
   g.Enabled=r.show.D and strength>0
   if not g.Enabled then continue end
   local f=(t*.18+j*.38197)%1
   local x=sin(j*2.37)*(3.85+.53*sin(t+j)+hit)
   local y=2.1+4.1*f+.42*sin(j*4)+.48*hit
   local w=5.8+1.4*f+.69*hit
   place(g,r.pos+(right*x+V(0,y,0))*scale,w,w*.96,2.7+j*.07)
   im.Rotation=j*73+t*(j%2==0 and 11 or -13)
   im.ImageColor3=j%3==0 and c:Lerp(C(0,5,2),.78) or c
   im.ImageTransparency=1-sat(strength*(.82+.2*charge)*sin(pi*f)^.65)
  end
  local cycle=t*.49
  for j,p in streams do
   local g,digits,trail=p.gui,p.digits,p.trail
   local phase=cycle+j*7/count
   local f=phase%1
   local x=(j%2==0 and 1 or -1)*(.46+.77*((math.ceil(j/2)*5)%8))
   local z=abs(x)>3.4 and -2.4 or .72+1.2*(j*.71%1)
   if abs(x)>5 then z=-.6 end
   local origin=r.pos+(right*x*(1+z*.055)+back*z)*scale
   local h=p.height
   local y=(.76-f)*11.5
   -- Fade the column at contact without letting the label sink under the grass.
   g.Enabled=r.show.G and strength>0 and y> -1.35
   if g.Enabled then
    local bottom=math.max(y,0)
    g.StudsOffsetWorldSpace=origin-r.pos+V(0,(bottom+4.5*h)*scale,0)
    trail.ImageColor3=c:Lerp(C(0,40,18),.24)
    trail.Rotation=3*sin(t*3+j)
    trail.ImageTransparency=1-sat(strength*(.68+.065*hit)*sat((y+1.2)/1.4)*sat((8.8-y)/3.3))
    local tick=math.floor(phase*12)%32
    if tick~=p.tick then digits.Text=frames[tick] p.tick=tick end
    digits.TextTransparency=1-sat(strength*(1+.18*hit)*sat((y+1.35)/1.55)*sat((8.8-y)/3.2))
   end
   local age=(f-.76)%1
   if r.show.H and age<duration and strength>0 then
    -- Assign by impact number so the same puff follows its ripple to expiry.
    local index=(math.floor(phase-.76)*count-j*7)%#impacts+1
    local pool=impacts[index]
    pool.last=t
    local ripple,puff,cloud=table.unpack(pool)
    ripple.gui.Enabled=true
    puff.Enabled=true
    local life=age/duration
    place(puff,origin+V(0,.15+.58*life,0)*scale,1.15+1.8*life,1.05+life,0)
    cloud.ImageColor3=c
    cloud.Rotation=j*71+life*47
    cloud.ImageTransparency=1-sat(strength*(1-life^1.6))
    local w=(.69+age*4.4)*scale
    ripple.part.Size=V(w,.018,w)
    ripple.part.CFrame=cf3(origin+V(0,.113,0))
    ripple.img.ImageColor3=bright
    ripple.img.ImageTransparency=1-sat(strength*1.6*(1-life))
   end
  end
  for _,pool in impacts do
   if pool.last~=t then
    pool[1].gui.Enabled=false
    pool[2].Enabled=false
   end
  end
 end
end

local function makeBreakers(r)
 -- Foam stock: create.roblox.com/store/asset/85447548589768 and /16375320960.
 local maps={WaterGlass="rbxassetid://82524747954151",FoamLace="rbxassetid://16375320922",
  WaterThread="rbxassetid://84468257631033",Wash="rbxasset://textures/particles/smoke_main.dds"}
 local function strip(name,texture,previous)
  local b=beam(r.root,.01,previous and previous.Attachment1)
  b.Name=name b.Segments=24 b.Texture=maps[texture]
  b.TextureMode=Enum.TextureMode.Wrap
  b.LightEmission=.76 b.LightInfluence=0
  b.TextureSpeed=0
  return b
 end
 local waves={}
 for side=1,2 do
  local w={strips={},spray={},froth={}}
  for j,tex in {"Wash","WaterGlass","WaterThread","WaterThread","FoamLace","WaterGlass","WaterGlass","FoamLace"} do
   -- Preserve wash, glass, filaments and both foam edges. Adjacent spans
   -- have identical endpoint tangents, so share their attachments.
   if j==4 or j==6 then continue end
   local lane={}
   for k=1,3 do lane[k]=strip("Breaker"..side.."_"..j.."_"..k,tex,lane[k-1]) end
   w.strips[j]=lane
  end
  for k=1,3 do
   local a=new("Attachment",r.root,{Name="SprayPoint"})
   local p=new("ParticleEmitter",a,{Name="SeaSpray",Texture="rbxasset://textures/particles/sparkles_main.dds",Enabled=false,
    LightEmission=.8,LightInfluence=0,SpreadAngle=Vector2.new(39,34),Lifetime=NumberRange.new(.44,.94),
    Rotation=NumberRange.new(-45,45),RotSpeed=NumberRange.new(-80,80)})
   w.spray[k]=p
   local drift=new("Attachment",r.root,{Name="FoamPoint"})
   w.froth[k]=new("ParticleEmitter",drift,{Name="Spindrift",Texture=maps.FoamLace,
    Enabled=false,LightInfluence=0,LightEmission=.77,Lifetime=NumberRange.new(.26,.55),
    Transparency=seq(.69,.45,.77,1),Rotation=NumberRange.new(-36,36),RotSpeed=NumberRange.new(-85,85),
    SpreadAngle=Vector2.new(45,28)})
  end
  waves[side]=w
 end
 local eddy={}
 local configured=false
 local offsets={0,.23,-.52,.62,.56,-.39,.02,.31}
 local spreads={2.3,1.37,.19,.16,.71,.65,1.21,.85}
 local alphas={.94,.76,.62,.65,.59,.77,.71,.45}
 local turns=4
 for n=1,turns do eddy[n]=strip("AnkleCurrent","WaterGlass",eddy[n-1]) end
 local hue,deep,foam,aqua
 return function(t,unit,hit,charge,view)
  local scale=unit*r.size
  local power=r.power*r.detail
  if hue~=r.hue then
   hue=r.hue
   deep=Color3.fromHSV((.56+hue/360)%1,.97,.94)
   aqua=Color3.fromHSV((.515+hue/360)%1,.92,1)
   foam=aqua:Lerp(white,.72)
  end
  local function localDir(v) return r.root.CFrame:VectorToObjectSpace(v) end
  local right=localDir(view.RightVector)
  local up=localDir(view.UpVector)
  local away=localDir(view.LookVector)
  local active=r.show.D and power>.005
  for i,w in waves do
   local big=i==1
   local sign=big and -1 or 1
   local phase=t*(big and 2.45 or 2.94)+i*2.7
   local swell=.5+.5*sin(phase)
   local curl=.5+.5*sin(phase-1.42)
   local surge=hit*.69-.33*charge
   local height=(big and 6.19 or 3.63)+swell*(big and 1.02 or .82)+surge
   local width=(big and 5.46 or 5.6)+.44*sin(phase-.65)+surge
   local function point(x,y,z)
    return (right*(x*sign)+up*y+away*z)*scale
   end
   local lip=width-(big and 3.55 or 1.65)-.87*curl
   local crown=height+.43*curl
   for j,lane in w.strips do
    if not configured then for _,b in lane do b.Enabled=active end end
    if not active then continue end
    local offset=offsets[j]
    local spread=spreads[j]*(big and 1 or .73)
    local wave=phase+j*.81
    local drift=offset+.17*sin(wave)
    local a=point(-.32,1.25+.29*sin(wave),1.39)
    local b=point(width+drift,2.52+.34*sin(wave-1),1.02+.55*sin(phase))
    local c=point(width-(big and 1.92 or 1.25)+drift,crown+offset+.16*sin(wave-2),1.27+.32*cos(wave))
    local d=point(lip+.44*offset+.21*sin(wave-3),height-.15-curl*.78+offset*.47,1.43+.64*sin(phase-2))
    local tb=point(.49,1.35+.24*sin(wave),-.36)
    local tc=point(big and -1.13 or -.62,.12+.12*sin(wave-2),.12)
    local wb=spread*(.79+.22*sin(wave-1))*scale
    local wc=spread*(.84+.25*sin(wave-2)+.16*hit)*scale
    if j==5 or j==8 then wb*=.32 wc*=1.42 end
    windSpan(lane[1],a,point(1.76,.81+offset,.92),b-tb,b,.001,wb)
    windSpan(lane[2],b,b+tb,c-tc,c,wb,wc)
    windSpan(lane[3],c,c+tc,d+point(.19,.62+.35*curl,.1),d,wc,.002)
    local tint=(j==1 or j==7) and deep or (j==5 or j==8) and foam or aqua:Lerp(white,.24)
    local alpha=alphas[j]
    local scroll=t*(.45+.063*j+.07*i)+.065*sin(phase)
    for k,line in lane do
     line:SetTextureOffset((scroll-(k-1)*.34)%1)
     if configured then continue end
     line.TextureLength=(j==5 and 2.47 or j==8 and 3.79 or 3.91+.22*j)*scale
     line.Color=ColorSequence.new(tint)
     line.Brightness=j==5 and 1.52 or j==1 and 2.45 or 1.93
     local opacity=sat(power*alpha*(j==5 and k==1 and .18 or 1))
     line.Transparency=seq(k==1 and 1 or 1-opacity*.76,1-opacity,1-opacity,k==3 and 1 or 1-opacity*.76)
    end
    if j==1 then
     w.spray[1].Parent.Position=b
     w.spray[2].Parent.Position=c
     w.spray[3].Parent.Position=d
     for k,e in w.froth do
      local u=(t*.84+k/3)%1
      local v=1-u
      e.Parent.Position=c*v^3+(c+tc)*(3*v*v*u)+(d+point(.19,.62+.35*curl,.1))*(3*v*u*u)+d*u^3
     end
    end
   end
   if not active then
    w.spray[1].Parent.Position=point(width,2.52,1)
    w.spray[2].Parent.Position=point(width-1.5,crown,1.27)
    w.spray[3].Parent.Position=point(lip,height-.18-curl*.98,1.43)
   end
   for k,p in w.spray do
    local e=w.froth[k]
    local breaking=active and r.density>0
    if e.Enabled~=breaking then e.Enabled=breaking if not breaking then e:Clear() end end
    if breaking then
     e.Rate=(big and 9 or 6)*r.density*(.67+curl)
     e.Acceleration=(-view.RightVector*sign*2.9-Vector3.yAxis*6)*scale
     if not configured then
      e.Color=ColorSequence.new(foam,aqua)
      e.TimeScale=math.min(1,r.speed)
      e.Speed=NumberRange.new(.46*scale,1.66*scale)
      e.Brightness=1.17*power
      e.Size=NumberSequence.new((big and .98 or .72)*scale,.21*scale)
     end
    end
    local show=r.show.G and power>.005 and r.density>0
    if p.Enabled~=show then p.Enabled=show if not show then p:Clear() end end
    if show then
     p.Rate=(big and 15 or 10)*r.density*(.5+1.34*(k==3 and curl or swell)+hit*2)
     p.Acceleration=(view.RightVector*((k==1 and 1 or -1)*sign*2.76)-Vector3.yAxis*9.6)*scale
     if not configured then
      p.Color=ColorSequence.new(foam,aqua)
      p.TimeScale=math.min(1,r.speed)
      p.Brightness=2.36*power
      p.Speed=NumberRange.new(1.48*scale,3.83*scale)
      p.Size=seq(.028*scale,(k==2 and .29 or .19)*scale,.155*scale,0)
      p.Transparency=seq(.4,.055,.23,1)
     end
    end
   end
  end
  local function spiral(f)
   local a=f*3.1*pi-t*1.81
   local rad=3.12+.6*sin(pi*f)+.44*hit
   return (right*(rad*cos(a))+away*(rad*.67*sin(a))+up*(.29+1.65*f+.18*sin(a*2+t)))*scale
  end
  for j,b in eddy do
   b.Enabled=active
   if not active then continue end
   local a,q=(j-1)/turns,j/turns
   local function breadth(f) return .001+.89*scale*math.max(0,sin(pi*f))^.72 end
   local function tangent(f) return (spiral(f+.001)-spiral(f-.001))/(.006*turns) end
   windSpan(b,spiral(a),spiral(a)+tangent(a),spiral(q)-tangent(q),spiral(q),breadth(a),breadth(q))
   b:SetTextureOffset((t*1.08)%1)
   if configured then continue end
   b.Color=ColorSequence.new(aqua:Lerp(white,.33))
   b.Brightness=1.85 b.TextureLength=2.7*scale
   b.Transparency=NumberSequence.new(1-sat(.76*power))
  end
  -- Palette, size and visibility are fixed for the lifetime of this rig.
  configured=true
 end
end
local function stormFloor(r,t,hit,unit)
 local basis=r.basis
 local front,side=basis.RightVector,-basis.LookVector
 for k,foot in r.skids do
  local ankle=r.skins[1].bones[k==1 and 18 or 21].TransformedWorldCFrame.Position
  local toe=ankle-r.pos+front*(1.08*unit)
  toe=V(toe.X,.084,toe.Z)
  local active=r.show.A and r.power>0
  local scale=unit*r.size
  foot.gui.Enabled=active
  foot.part.Size=V(2.36*scale,.025,1.68*scale)
  foot.part.CFrame=cf3(r.pos+toe)*basis.Rotation
  foot.img.ImageColor3=r.color:Lerp(white,.38)
  foot.img.ImageTransparency=1-sat((.78+.12*sin(7*t+k)+.17*hit)*r.power)
  for n,b in foot.strokes do
   b.Enabled=active
   if not active then continue end
   local j=(n-1)%3
   local glow=n>3
   local f=(t*1.1+j*.31+.5*k)%1
   local reach=(j==0 and 3.86 or j==1 and 3.14 or 2.45)+hit*.78
   local bend=(k==1 and -1 or 1)*(1.16+j*.84+.31*sin(t*4+j))
   local p=toe+side*((j-1)*.29*scale)
   local q=p+(side*bend-front*reach+V(0,j==1 and 1.12 or .11,0))*scale
   local width=(glow and .32 or .118)*(j==0 and 1 or .72)*scale
   windSpan(b,p,p+(side*(k==1 and -1 or 1)*1.21-front*reach*.33)*scale,q+(front*1.52-side*bend*.9-V(0,j==1 and .94 or 0,0))*scale,q,width,.003)
   b.Brightness=glow and 1.58 or 2.24
   local alpha=sat((glow and .3 or .96)*(j==0 and 1 or .31+.66*sin(pi*f)^2)*r.power)
   b.Transparency=seq(1-alpha,1-alpha*.98,1-alpha*.72,1)
   b.Color=ColorSequence.new(glow and r.color or r.color:Lerp(white,.73),r.color)
  end
 end
end
local function motion(i,r,dt)
 local unit=r.magnification
 local step=dt*r.speed
 r.cast+=step
 if cycling and r.cast>4.15 then r.cast=0 end
 local age=r.cast
 if age>=.76 and age-step<.76 and r.power>0 then
  if r.show.A and i<=2 then r.ring:Emit(2) end
  if i==2 and r.show.I and r.burst then r.burst() end
 end
 local freeze=i==2 and age>.76 and age<1.53
 if not freeze then r.time+=step end
 if r.frozen~=freeze then
  r.frozen=freeze
  for _,p in r.particles do p[1].TimeScale=freeze and 0 or math.min(1,r.speed) end
 end
 local t=r.time
 local charge=sat(age/.76)*sat((1-age)/.24)
 local hit=sat((age-.76)/.1)*sat((1.68-age)/.67)
 local wave=sat((age-.76)/.83)
 local energy=charge+.9*hit
 if freeze then hit=.64 charge=0 energy=.5 end
  -- G1 (owner refs 2026-12-17): the motif is the aura's identity, so it stays visible at idle
  if r.heroIdle and not freeze then hit=math.max(hit,r.heroIdle) energy=math.max(energy,r.heroIdle*.5) end

 r.light.Brightness=(.46+energy*.92)*r.power*r.bodyLight*(i==9 and .19 or i==8 and .15 or i==6 and .31 or i==3 and .24 or i==7 and .34 or i==4 and .62 or 1)
 r.edge.OutlineTransparency=1-sat(((i==2 and .88 or i==5 and .94 or .92)+.08*sin(t*4))*r.power*r.bodyLight)
 r.edge.FillTransparency=1-sat((i==3 and .21 or .11)*r.power)
 local view=camera.CFrame
 if r.backlight then
  local back=r.backlight
  back.Parent.Position=(V(0,4.55,0)-view.RightVector*.8+view.LookVector*1.25)*unit
  local level=i==3 and 3.8 or i==7 and 4.2 or i==4 and 4.65 or 5.65
  back.Brightness=(level+.9*energy+.18*sin(t*2))*r.power*r.bodyLight
 end
 local function place(g,loc,w,h,depth)
  local z=math.max(1,(loc-view.Position):Dot(view.LookVector))
  local f=1+depth*unit/z
  g.StudsOffsetWorldSpace=loc-r.pos+(loc-view.Position)*(depth*unit/z)
  g.Size=UDim2.fromScale(w*f*(r.size*unit),h*f*(r.size*unit))
 end
 if r.glints and r.floor then
  local dial=r.dial or r.floor.part:FindFirstChild("GoldDial")
  r.dial=dial
  if i==1 or dial then
   for k,p in r.glints do
    local g,img=p[1],p[2]
    local phase=t*(.54+.05*(k%4))+k*.618
    local f=phase%1
    local pulse=math.sin(pi*f)^4
    local level=pulse*r.power*sat(r.density*(k%2==0 and 1 or .74))
    g.Enabled=r.show.F and level>.02
    if g.Enabled then
     local a=2*pi*((k*.382+math.floor(phase)*.137)%1)+math.rad(18*t)
     local world
     if i==1 then
      local radius=(6.17+.28*sin(t*2)-charge*1.87+hit*1.2)*.46
      local x=-1.22+.33*sin(t*.71)+radius*cos(a)
      local y=-.06+.22*sin(t*.9)+radius*sin(a)
      world=r.pos+V(0,2.95,0)+(view.RightVector*x+view.UpVector*y)*r.size+view.LookVector*1.9
     else
      local d=dial.Size.X*.25*(.97+.19*f+.05*(k%3))
      world=dial.CFrame*V(d*cos(a),d*sin(a),.04)
     end
     local size=(.32+.54*pulse)*r.size
     g.StudsOffsetWorldSpace=world-r.pos
     g.Size=UDim2.fromScale(size,size)
     img.ImageTransparency=1-sat(level)
    end
   end
  end
 end
 local head=r.skins[1].bones[6]
 for _,p in r.cards do
  local gui,img,bone,off,phase,x,y=table.unpack(p)
  if r.anime then x*=r.animeCard y*=r.animeCard img.ImageTransparency=1-r.animeCardAlpha*r.power end
  local k=math.floor(t*13+phase)%16
  img.ImageRectOffset=Vector2.new(k%4*N,math.floor(k/4)*N)
  local loc=bone.TransformedWorldCFrame*(p.localOffset or Vector3.zero)+off*unit
  local f=1.075+.06*sin(t*3+phase)+.12*energy
  if i==8 then f*=1.38 end
  place(gui,loc,x*f,y*f,i==7 and 3.22 or .57)
 end
 if i==6 then stormFloor(r,t,hit,unit) end
 if r.mark then
  local m=r.mark
  m.gui.Enabled=r.show.A and r.power>0
  if m.gui.Enabled then
   local span=(i==7 and 12.35 or i==3 and 11.6 or i==6 and 11.85 or i==8 and 12.1 or 10.5)*unit*r.size
   m.part.CFrame=cf3(r.pos+V(0,.086,0))
   m.part.Size=V(span,.025,span)
   m.img.Rotation=(m.speed*t)%360
   m.img.ImageTransparency=1-sat((.68+.06*sin(t*2.7)+.21*energy)*r.power*(i==4 and .76 or 1))
   if i==8 then
    m.inner.Rotation=(t*14)%360
    m.inner.ImageColor3=r.color:Lerp(white,.31)
    m.inner.ImageTransparency=1-sat((.39+.08*sin(t*3)+.21*hit)*r.power)
   end
   for k,ray in m.rays do
    if i==8 then
     local angle=m.img.Rotation+120*k
     local a=math.rad(angle)
     ray.Position=UDim2.fromScale(.5+.373*cos(a),.5+.373*sin(a))
     ray.Rotation=angle+90
     ray.Size=UDim2.fromScale(.25+.08*hit,.11)
     ray.ImageTransparency=1-sat((.65+.21*sin(t*3+k*2)+.18*hit)*r.power)
     continue
    end
    local f=(t*(i==6 and 1.45 or .71)+k*.38)%1
    local radial=i==6 or i==7
    local angle=m.img.Rotation+360*k/#m.rays
    if i==3 then
     local a=math.rad(angle)
     ray.Position=UDim2.fromScale(.5+.373*cos(a),.5+.373*sin(a))
     ray.Rotation=angle+39
     local s=.25+.024*sin(t*3+k*2)+.09*hit
     ray.Size=UDim2.fromScale(s,s*.43)
     local flare=m.flares[k]
     flare.Position=ray.Position flare.Rotation=ray.Rotation
     flare.Size=UDim2.fromScale(s*1.08,s*.64)
     flare.ImageColor3=r.color
     flare.ImageTransparency=1-sat((.78+.12*sin(t*3+k*2))*r.power)
     ray.ImageTransparency=1-sat((.87+.12*sin(t*3+k*2))*r.power)
     continue
    end
    if i==4 then angle+=45 elseif not radial then angle+=f*58 end
    local radius=i==7 and .365 or i==4 and .345 or radial and (.14+.26*f) or (.36+.027*sin(t*2+k))
    ray.Rotation=angle+(radial and 0 or 90)
    ray.Position=UDim2.fromScale(.5+radius*cos(math.rad(angle)),.5+radius*sin(math.rad(angle)))
    ray.Size=i==4 and UDim2.fromScale(.151,.151) or UDim2.fromScale(radial and .26 or .21,i==7 and .19 or .115)
    if i==7 then
     local pulse=.5+.5*cos(t*3.1+k*2.4)
     local size=(k%2==0 and .34 or .21)+.09*pulse+.09*hit
     ray.Size=UDim2.fromScale(size,size*.68)
     ray.Rotation=angle+12*sin(k*2.7)
     ray.ImageTransparency=1-sat((.45+.23*pulse+.14*hit)*r.power)
     continue
    end
    ray.ImageTransparency=i==4 and 1-sat((.31+.08*sin(4*t+k)+.08*hit)*r.power) or 1-sat(sin(pi*f)^1.6*(.61+.2*cos(k+t)+.28*hit)*r.power)
   end
  end
 end
 local sweep=t*1.18
 if i==5 then
  local span=10.4*unit*r.size
  local seal,wake=r.seal,r.wake
  seal.part.CFrame=cf3(r.pos+V(0,.05,0))
  seal.part.Size=V(span,.04,span)
  seal.gui.Enabled=r.show.A and r.power>0
  seal.img.Rotation=(-16.8*t)%360
  seal.img.ImageTransparency=1-sat((.72+.04*sin(2*t)+.07*hit)*r.power)
  -- Alternate two triads. The bright heads reach the tips before fading out.
  if seal.gui.Enabled then
   for j,ray in r.rays do
    local f=(t*.84+(j%2)*.5)%1
    local angle=seal.img.Rotation+60*(j-1)
    local reach=.12+.92*f
    local length=math.min(reach,.62)
    local radius=(reach-length*.5)*.5
    ray.Rotation=angle
    ray.Position=UDim2.fromScale(.5+radius*cos(math.rad(angle)),.5+radius*sin(math.rad(angle)))
    ray.Size=UDim2.fromScale(length*.5,.17+.035*hit)
    -- Pass the brightest pulse between arms. Keep the trailing triad translucent.
    local emphasis=.5+.5*cos((j-1)*pi/3-t*1.12)
    local peak=(j%2==0 and .36 or .22)+.46*emphasis^2
    local envelope=math.min(1,f*5,(1-f)*5)*(.6+.4*sin(f*pi))
    ray.ImageTransparency=1-sat(envelope*peak*r.power*(1+.14*hit))
   end
  end
  wake.part.Size=V(span*1.09,.04,span*1.09)
  wake.part.CFrame=cf3(r.pos+V(0,span*(.145+.035*hit),0))*CFrame.Angles(.21,0,-.12)
  wake.gui.Enabled=r.show.G and r.power>0
  wake.img.Rotation=math.deg(sweep)%360
  wake.img.ImageTransparency=1-sat((.78+.21*hit)*r.power*r.detail)
  wake.gui.Brightness=2.7+.44*sin(2.5*t)+hit
 end
 local center=r.pos+V(0,2.95,0)*unit
 local function point(x,y) return center+(view.RightVector*x+view.UpVector*y)*(r.size*unit) end
 if r.binary then r.binary(t,unit,hit,charge,view,place) end
 if i==9 then r.sakura(t,unit,hit,charge,view,place) end
 if i==8 then
  if not r.breakers then r.breakers=makeBreakers(r) end
  r.breakers(t,unit,hit,charge,view)
 end
 if i==6 then r.crossfire(view,unit,t,hit,charge) end
 if r.flames then
  local frame=math.floor(t*22)%24
  if frame~=r.fireFrame then
   r.fireFrame=frame
   for _,strip in r.flames do
    strip[1].ImageRectOffset=Vector2.new(frame%3*336+strip[2],math.floor(frame/3)*128)
   end
  end
 end
 local solarLift=i==7 and math.max(0,-view.LookVector.Y-.28)*1.95 or 0
 local crown
 if i==4 then
  crown=head.TransformedWorldCFrame.Position-r.pos+V(.23,1.16+.059*sin(t*2),.16)
  gale(r,t,hit,charge,crown)
 end
 for _,p in r.layers do
  local g,img,kind,j=table.unpack(p)
  local x,y,w,h,rot,depth,opacity=0,0,6,6,0,2.35,1
  if kind=="rime" and j==1 then
   x=-.76+.18*sin(t*.71) y=.25+.18*sin(t*.82)
   w=6.9+.3*sin(t*1.7)+.75*hit-.74*charge h=w rot=t*19
   opacity=.53+.13*sin(t*2)+.18*hit
  elseif kind=="rime" then
   local f=(t*.15+j*.381)%1
   local a=j*1.72+t*.36
   x=(3.47+hit*.72)*cos(a)+.32*sin(f*6+j)
   y=3.98-f*6.43+hit*.72
   w=(.38+.17*(j%4)+hit*.25)*(1-.32*charge) h=w rot=t*(j%2==0 and 30 or -24)+j*63
   depth=1.1+.63*sin(a)
   opacity=sin(pi*f)^.75*(.67+hit*.31)
  elseif kind=="coldFog" then
   local low=j<=6
   local f=(t*(low and .19 or .135)+j*.382)%1
   local side=j%2==0 and 1 or -1
   x=side*((low and 2.45 or 2.05)+.75*sin(t*.93+j*3)+.48*hit)+.54*cos(j*2.7)
   y=low and -2.54+f*.79 or -2.4+5.68*f
   w=(low and 5.45 or 4.1)*(.78+.46*f+.12*sin(j*7))
   h=w*(low and .42 or 1.15)
   rot=side*(low and 8*sin(t+j) or 83*f-42)
   depth=low and -.67 or 1.35+.03*j
   opacity=sin(pi*f)^.9*(low and .65 or .72)*r.density
  elseif kind=="frost" then
   local side=j%2==0 and 1 or -1
   local k=math.floor((j-1)/2)
   local a=side*(.29+k*.21+.08*sin(j*5))
   local shimmer=(.5+.5*cos(sweep+side*1.57+k*.42))^5
   local length=(1.74+.84*cos(j*2.42)+.74*shimmer+1.12*hit)
   x=side*(1.3+.49*k+.23*sin(j*4))+.28*sin(a)*length
   y=-2.51+.41*length+.17*cos(j*3)
   w=.85+.53*(1+sin(j*3.86)) h=length*1.4
   rot=math.deg(a)*.75 depth=.5+.09*k
   opacity=.38+.49*shimmer+.22*hit
   g.Brightness=1.54+1.9*shimmer+.65*hit
  elseif kind=="arcflash" and i==7 then
   local f=(t*.36+j*.618)%1
   x=4.35*sin(2.4*j+.24*t) y=-1.24+5.73*f
   w=.128+.19*sin(pi*f)^8 h=w rot=t*22+j*53
   opacity=sin(pi*f)^4*.87 depth=1.64
   img.ImageColor3=r.color:Lerp(white,.38) g.Brightness=3
  elseif i==6 and kind~="glint" then
   local f=(t*.46+j*.618)%1
   local lane=j>12 and 0 or j%3
   x=(.75-5.67*f)*(r.basis.RightVector:Dot(view.RightVector)>=0 and 1 or -1) y=-2.43+lane*1.69+f*(.86+.25*lane)+.26*sin(j+f*5)
   w=4.72+1.14*f h=3.24+1.34*f rot=16+14*sin(j*4+f*4)
   img.ImageColor3=r.color:Lerp(white,.10) g.Brightness=3.15 opacity=sin(pi*f)^.75*.95*r.density
   if j>12 then
    local basis=r.basis
    local side=j%2==0 and 1 or -1
    local radius=1.53+f*1.15
    p.world=r.pos+(basis.RightVector*(1.71-6*f)+basis.LookVector*radius*side+V(0,.15+.58*f,0))*unit*r.size
    w=4.52 h=2.06+f*.74
    rot=side*12+sin(j*3+t)*8
   end
   depth=j>12 and 0 or 1.72
  elseif kind=="Cinder" then
   local f=(t*(.22+.055*sin(j))+j*.618)%1
   local side=j%2==0 and 1 or -1
   x=side*(1.46+2.9*(.5+.5*cos(j*2.7))+.37*sin(5*f+j)+.44*hit)
   y=-2.54+f*(6.6+1.26*sin(j*.91))
   depth=1.28+.47*cos(j)
   w=(.086+.12*(j%4)/3)*(1+.4*hit) h=w*1.1 rot=side*18
   img.ImageColor3=r.color:Lerp(C(255,235,139),.33+.36*f)
   g.Brightness=3.65
   opacity=sat(sin(pi*f)*2)*(.73+.24*sin(j+t*6))*r.density
  elseif kind=="SolarDisc" or kind=="SolarEdge" then
   local edge=kind=="SolarEdge"
   x=-.23 y=.55+solarLift+.045*sin(t*1.4)
   w=6.16+.09*sin(t*1.86)+.36*hit-.22*charge h=w
   rot=edge and t*14 or -t*4
   depth=edge and 1.94 or 2.06
   opacity=edge and .83+.11*sin(t*3) or 1
   img.ImageColor3=edge and r.color:Lerp(C(255,244,149),.73) or r.color
   g.Brightness=edge and 2.85 or 2.04
  elseif kind=="SunPlume" or kind=="SunCurl" or kind=="SunWisp" then
   local m=solarMix[j]
   local foot=j>=5
   h=m[3] w=h*(foot and 1.08 or .78)
   rot=m[4]*(j==1 and 1 or .48)
   local angle=math.rad(rot)
   local offset=(j==1 and 0 or foot and .26 or .21)*(m[4]<0 and -1 or 1)
   local dx=sin(angle)*h*.446+cos(angle)*w*offset
   local dy=cos(angle)*h*.446-sin(angle)*w*offset
   local root=point(m[1],m[2]+(foot and 0 or solarLift))
   if foot then
    local away=V(view.RightVector.Z,0,-view.RightVector.X)
    root=r.pos+(view.RightVector*m[1]+away*(j==7 and 3.17 or .68)+V(0,.15,0))*(r.size*unit)
   end
   p.world=root+view.LookVector*(foot and .12 or 2.45)*unit+(view.RightVector*dx+view.UpVector*dy)*(r.size*unit)
   depth=0 opacity=foot and .71 or .87
   img.ImageColor3=white g.Brightness=1.86
  elseif kind=="Refraction" then
   local phase=t*.69+j*pi
   x=1.48*cos(phase) y=.14+.85*sin(phase*.83)
   w=10.63+sin(phase) h=7.6+cos(phase*1.6)
   depth=2.66 rot=13*sin(phase)+j*69
   img.ImageColor3=r.color:Lerp(white,.18)
   g.Brightness=1.8 opacity=(.31+.12*sin(phase))*r.density
  elseif kind=="Sunshaft" then
   local a=t*.72+j*2.39
   x=(j-4)*1.13+.42*sin(a)
   y=.73+.52*cos(a)
   w=.55+1.6*(.5+.5*sin(j*4.2)) h=8.6+1.24*sin(a)
   rot=14+4*sin(a*.77) depth=3.12
   img.ImageColor3=r.color:Lerp(white,.19)
   g.Brightness=1.65 opacity=(.12+.14*(.5+.5*sin(a)))*r.density
  elseif kind=="Bubble" then
   local f=(t*(.19+.055*sin(j*7))+.618*j)%1
   local side=j%2==0 and 1 or -1
   x=side*(1.9+2.55*(.5+.5*cos(j*3.93))+.39*sin(f*7+j))
   y=-2.37+f*(5.65+1.77*sin(j*2.8))
   w=(.09+.21*(.5+.5*sin(j*2.4))^3)*(.72+.5*f)
   h=w*(1+.1*cos(t*4+j))
   rot=sin(t+j)*19 depth=1.63+.59*sin(j)
   g.Brightness=2.45 img.ImageColor3=r.color:Lerp(white,.56)
   opacity=sin(pi*f)^.65*.92*r.density
  elseif i==8 then
   local f=(t*.32+j*.618)%1
   local a=j*2.4+t*1.23+f*1.65
   local rad=(3.62+.76*f)*unit*r.size
   p.world=r.pos+V(rad*cos(a),(.15+.65*f)*unit*r.size,rad*sin(a))
   w=3.78 h=1.36+.56*f depth=0
   rot=14*sin(a)-24*f
   g.Brightness=1.12 img.ImageColor3=r.color:Lerp(C(4,29,79),j%3==0 and .54 or .20)
   opacity=sin(pi*f)^.85*.72*r.density
  elseif kind=="umbra" or kind=="wisp" then
   local thin=kind=="wisp"
   local side=j%2==0 and 1 or -1
   local f=(t*(thin and .37 or .225)+j*.317+(thin and .17 or 0))%1
   local lift=sin(pi*f)
   local gust=sin(t*1.15+j*2.3)
   local burst=sat((age-.76)/.15)*sat((1.68-age)/.77)
   x=side*(2.14+.93*lift+.5*burst-.65*f+.47*cos(j*2.7))+.52*gust-.32
   y=-1.98+5.88*f+.37*sin(j*4.3)+.45*burst
   w=(thin and 2.34 or 4.12)*(.72+.48*f+.1*gust+.14*sin(j*4))
   h=w*(thin and 1.57 or 1.08)
   rot=side*(f*(thin and 62 or 113)-36)+13*gust
   depth=(thin and 1.14 or 1.47)+.02*j
   opacity=lift^1.3*(thin and .41 or .83)*r.density
  elseif kind=="eclipse" then
   x,y=-1.22+.33*sin(t*.71),-.06+.22*sin(t*.9)
   w=6.17+.28*sin(t*2)-charge*1.87+hit*1.2 h=w rot=t*32 opacity=.57+.34*energy
  elseif i==2 then
   opacity=.32+.49*energy
   local a=t*.49+j*2*pi/3
   x=3.88*cos(a) y=2.06*sin(a)
   w=1.28+.46*hit h=w rot=-t*77+j*39
  elseif kind=="spire" or kind=="crownGem" then
   local gem=kind=="crownGem"
   local a=crownAngles[j]+r.turn
   local u,z=.74*sin(a),.65*cos(a)
   local front=sat((z+.36)/.36)
   local right=view.RightVector
   local axis=V(-right.Z,0,right.X)
   local tall=j==3 or j==7
   local peak=tall and 1.24 or (j==1 or j==5) and .74 or .86
   h=gem and .43 or peak*(.78+.22*front)+.045*sin(t*2+j)+.08*hit
   w=gem and .45 or tall and .47 or .39
   local loc=crown+(gem and V(0,1.34+.055*sin(t*3),0) or right*(u*1.14)+V(0,h*.38+.04*u,0)+axis*z)*r.size
   p.world=r.pos+loc
   depth=0
   rot=gem and 0 or 34*u
   opacity=gem and .99 or .21+.63*front+.06*sin(j+t*2)
  elseif kind=="petal" then
   local a=t*(.96+.09*(j%3))+j*2.4
   local f=(t*.19+j*.618)%1
   local loc=V((3.5+.66*sin(a*2))*cos(a),-2+f*5.25+.28*cos(a*3),2.57*sin(a))
   x=loc:Dot(view.RightVector) y=loc:Dot(view.UpVector)
   depth=loc:Dot(view.LookVector)*r.size
   w=.34+.22*(j%3)/2 h=w*(.28+.57*abs(sin(t*3+j)))
   rot=-52+68*sin(a+j) opacity=sin(pi*f)^.75*.95*r.density
  elseif kind=="breeze" then
   local f=(t*.14+j*.382)%1
   x=(j%2==0 and 1 or -1)*(1.75+1.32*f)+.46*sin(j+t)
   y=-1.98+5.88*f w=3.45 h=5.1 rot=x*7
   opacity=.41*sin(pi*f)*r.density
  elseif p.backMist then
   local f=(t*(.22+.031*(j%4))+j*.618034)%1
   local lane=(j-1)%4
   local drift=sin(j*3.4+f*4.2+t*.56)
   -- The broad left current bridges the tail and wing. Keep the neck side low.
   x=-1.38+lane*1.08-(.6+lane*.22)*f+.39*drift
   if lane==0 then x=-3.05-1.74*f+.43*drift
   elseif lane==1 then x=-1.85-1.53*f+.48*drift end
   y=-2.38+f*(lane==3 and 3.32 or lane==0 and 4.12 or 5.26)+.22*cos(j+t*.71)
   depth=1.84+.19*lane
   w=2.86+.92*f+.36*sin(j*4)
   h=2.48+f*1.22
   rot=19*sin(j*8)+47*(f-.5)*(j%2==0 and 1 or -1)
   g.Brightness=1.48
   img.ImageColor3=r.color:Lerp(C(15,1,6),j%5==0 and .84 or .09)
   opacity=sin(pi*f)^.84*((lane<=1 and .71 or .54)+.12*drift+.09*hit)*r.density
  elseif p.isVeil then
   -- Keep roots on the grass in world space, including during camera orbit.
   local f=(t*(.33+.045*(j%4))+j*.618034)%1
   local a=2*pi*j/(i==10 and 16 or 24)+.072*sin(j*6.92+t*.53)+.105*f
   local radius=4.35+.23*cos(j*3.1)+.36*f
   if i==10 then radius+=.33+1.05*f end
   local lift=i==10 and (.32+.4*(j%3)) or j%3==0 and 1.26 or .49
   local high=.13+f*lift
   p.world=r.pos+V(cos(a)*radius,high,sin(a)*radius)*unit*r.size
   depth=0
   w=3.08+.68*f+.34*sin(j*4)
   h=1.44+lift*.57+.88*f
   rot=14*sin(j*8)+22*(f-.5)*(j%2==0 and 1 or -1)
   g.Brightness=i==10 and 2.85 or 1.58
   img.ImageColor3=r.color:Lerp(C(15,1,6),j%4==0 and .85 or .07)
   opacity=sin(pi*f)^.82*(.58+.17*sin(j*4+t*.84)+.13*hit)*r.density
   if i==10 then
    w*=1.24
    opacity*=1.65
   end
  elseif kind=="mantle" then
   -- Ping-pong preserves continuity at both ends of the wing flutter.
   local frame=7-abs(7-math.floor(t*12)%14)
   if frame~=r.wingFrame then
    img.ImageRectOffset=Vector2.new(frame%2*360,math.floor(frame/2)*216)
    r.wingFrame=frame
   end
   w=7.95+hit*.9-charge*.44 h=w*.60
   local shoulder=r.skins[1].bones[4].TransformedWorldCFrame.Position+V(0,.49,0)*unit
   p.world=shoulder+(view.UpVector*(h*.347)-view.RightVector*(w*.425))*unit*r.size
   depth=.78 g.Brightness=1.45
  else
   local f=(t*.33+j*.382)%1
   local side=j<=3 and 1 or -1
   x=side*(1.55+f*2.7) y=.16+f*1.35+.47*sin(j*4+f*4)
   if side==1 then
    x=2.4+f*1.55
    y=-.91+f*.79+.16*sin(j*4+f*4)
   end
   w=(1.24+.65*sin(j*8)+hit)*(.7+f) h=w*.48
   rot=-side*(22+19*sin(f*5+j))
   if side==1 then w*=.84 y-=.13 end
   depth=1.36 opacity=.93*sin(pi*f)^1.55*r.density
  end
  if (r.anime or r.motifCast) and kind~="glint" then opacity*=hit end
  local key=(p.isVeil or (i==6 and j>12)) and "A2" or (kind=="Cinder" or kind=="petal") and "F" or kind=="coldFog" and j<=6 and "A2" or layerKeys[p[5]] or "E"
  g.Enabled=r.show[key] and w>.01 and opacity*r.power>.005
  img.Rotation=rot%360
  img.ImageTransparency=1-sat(opacity*r.power*r.detail)
  if g.Enabled then place(g,p.world or point(x,y),w,h,depth) end
 end
 if i==6 then
  local enabled=r.show[layerKeys[r.beamParts[1]]] and not r.anime
  if enabled~=r.pathsEnabled then
   for _,line in r.lines do line.Enabled=enabled end
   r.pathsEnabled=enabled
  end
  if not enabled then return end
  for limb,path in r.paths do
   local hind=limb<=2
   local bones=r.skins[1].bones
   local joint=bones[({17,20,9,11})[limb]].TransformedWorldCFrame.Position
   local tip=hind and bones[limb==1 and 18 or 21].TransformedWorldCFrame.Position or joint-V(0,.61,0)*unit
   local tick=math.floor(t*10+limb*.32)
   local function arc(m)
    local f=m/arcSteps
    local angle=8.75*f+limb*2.7+t*4.85+.24*sin(m*4+tick)
    local radius=((hind and .64 or .40)+.12*sin(tick*3+m*11)+hit*.1)*unit*r.size
    return joint:Lerp(tip,f)+V(cos(angle)*radius,unit*(.46-.69*f+.12*sin(tick+m*4)),sin(angle)*radius)
   end
   local pulse=.63+.52*sin(limb*1.7+t*7)^2+hit*.72
   local base=pulse*unit*r.size*r.detail
   local previous
   for n=0,arcSteps do
    path[n].Position=arc(n)-r.pos
    local width=1+.5*sin(n*3+tick)
    if n>0 then
     local j=(limb-1)*arcSteps+n
     local core,fringe=r.lines[j],r.lines[j+coreCount]
     core.Width0=.041*base*previous core.Width1=.041*base*width
     fringe.Width0=.15*base*previous fringe.Width1=.15*base*width
    end
    previous=width
   end
  end
  return
 end
 for j,b in r.lines do
  b.Enabled=r.show[layerKeys[r.beamParts[j]]] and not (r.anime or (r.motifCast and (i==2 or i==3) and hit<.05))
  if not b.Enabled then continue end
  local a=j*2.4+t
  local u,v,w,q=point(0,0),point(0,0),.05,0
  if i==7 then
   local f=(t*.88+j*.618)%1
   local phi=j*2.4+t*.16
   local d=2.27+f*(1.55+hit*1.42)-charge*.81
   u=point(cos(phi)*d,sin(phi)*d*.92)
   v=point(cos(phi)*(d+.74+hit),sin(phi)*(d+.74+hit)*.92)
   v=u+V(.041*sin(phi),.076+.065*hit,0)*unit
   w=.067*sin(f*pi)^2
  elseif i==4 then
   local f=(t*.37+j*.313)%1
   local x=4.75*sin(j*13.53)+.22*cos(t+j)
   u=point(x,3.8-f*7.7) v=u+V(0,.58+(j%5)*.24+hit*2.35,0)*(r.size*unit) w=.023*sin(f*pi)
  else
   local f=(t*.24+j*.618)%1
   local x=-1.38+4.9*sin(j*12.98)-.75*f
   u=point(x,-1.7+5.9*f+.5*cos(j))
   v=u+V(.03,.055+.09*hit,0)*unit*r.size
   w=(.068+hit*.05)*sin(pi*f)^2
  end
  b.Width0=w*(r.size*unit)*r.detail*(.42+.59*hit) b.Width1=q
  b.Attachment0.Position=u-r.pos+view.LookVector*1.68*unit
  b.Attachment1.Position=v-r.pos+view.LookVector*1.68*unit
 end
end

-- ANIME PASS (2026-12-17): layered flame-tongue envelope per the owner's Anime Aura VFX Guide.
-- 1 base glow (old cards, smaller and fainter), 2 rising flame tongues around the body, 3 tendrils/streaks, 4 sparks.
local ANIME=require(script.Parent.AnimePass)
local animeStep=ANIME.setup({rigs=rigs,new=new,C=C,V=V,masks=masks,white=white})
do
 local i,r=slot,rigs[slot]
  r.groundSmoke={}
  if i==4 and r.floor then
   local floor=r.floor.part
   floor.SurfaceGui.Enabled=false
   for _,o in floor:GetChildren() do
    if o:IsA("Beam") then
     o.Width0=.16 o.Width1=.036 o.Brightness=.65
     o.Transparency=seq(1,.72,.91,1)
    elseif o:IsA("BillboardGui") then o.Brightness=.92 end
   end
  end
  local scale=r.magnification
  local anchors={}
  if i==1 then
   for _,at in r.floor.part:GetChildren() do
    if at:IsA("Attachment") and at:FindFirstChildOfClass("ParticleEmitter") then table.insert(anchors,at) end
   end
  else
   anchors=require(script.Parent.FloorV2).mist(r.root,scale,new,masks,function(t)
    return r.color:Lerp(white,t)
   end)
  end
  for _,at in anchors do
    local e=at:FindFirstChildOfClass("ParticleEmitter")
    e.Name="FloorSmoke"
    if i~=1 then
     at.Position=at.Position*(i==7 and 1.16 or 1)+V(0,.05,0)
     e.Color=ColorSequence.new(r.color:Lerp(white,.27),r.color)
     e.Acceleration*=scale
     e.Speed=NumberRange.new(.5*scale,1.2*scale)
    end
    if (i==3 or i==6) and #r.groundSmoke%2==0 then
     e.TextureContent=#r.groundSmoke%4==0 and atlas.Fog or atlas.FogB
     e.RotSpeed=NumberRange.new(-38,38)
    end
    if i==4 or i==8 then e.LightEmission=i==4 and .57 or .53 end
    table.insert(r.groundSmoke,{emitter=e,brightness=i==10 and .48 or i==6 and 1.65 or i==3 and .74 or i==7 and 1.25 or i==4 and .96 or i==9 and 1.15 or i==8 and .84 or 2,offset=at.Position,scale=scale,color=e.Color})
  end
  tuneGround(r)
end

local r=rigs[slot]
r.cast=0
return function(dt,feet,forward)
 camera=workspace.CurrentCamera
 r.pos=feet
 root.Position=feet
 r.basis=CFrame.lookAt(feet,feet+forward)*CFrame.Angles(0,math.pi/2,0)
 if not r.facing or r.facing:Dot(forward)<.99999 then
  r.facing=forward
  for k,b in bones do b.CFrame=r.basis.Rotation*cf3(V(table.unpack(pose[k]))*scale) end
 end
 motion(slot,r,dt)
 if r.soft then animeStep(slot,r,dt) end
end
end
return build
