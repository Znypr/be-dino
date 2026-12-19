-- RaptorMagic v76. Build only the local mutation, in a detached folder until ready.
local Assets=game:GetService("AssetService")
local sheets={}
local static={}
local function build(slot,container,visual,scale)
local camera=workspace.CurrentCamera

local V,C,cf3=Vector3.new,Color3.fromRGB,CFrame.new
local sin,cos,pi=math.sin,math.cos,math.pi
local L=game.Lighting
local function new(kind,parent,props)
 local o=Instance.new(kind)
 for k,v in props or {} do o[k]=v end
 o.Parent=parent
 return o
end
local function anchor(pos,size)
 return new("Part",container,{Anchored=true,CanCollide=false,CanTouch=false,CanQuery=false,Transparency=1,Position=pos,Size=size or Vector3.one,Name="Emitter"})
end
local white=C(255,255,255)
local colors={C(177,70,251),C(255,195,63),C(234,18,40),C(128,244,105),C(135,226,255),C(46,102,255),C(255,123,14),C(0,193,241),C(255,61,134)}
local names={"Eventide","Still Hour","Null Plume","Gale Crown","Rime Bloom","Stormbreak","Solar Eruption","Tidal Spiral","Sakura Reverie"}
local function seq(a,b,c,d)
 return NumberSequence.new({NumberSequenceKeypoint.new(0,a),NumberSequenceKeypoint.new(.18,b),NumberSequenceKeypoint.new(.65,c),NumberSequenceKeypoint.new(1,d)})
end
local masks={}
for k,id in {fire="fire_main.dds",mist="smoke_main.dds",star="sparkles_main.dds",shard="SquareParticle.png",line="fire_sparks_main.dds",arc="forcefield_vortex_main.dds",halo="explosion01_shockwave_main.dds"} do
 masks[k]=Content.fromUri("rbxasset://textures/particles/"..id)
end
-- Periodic noise sampled around a circle gives a seamless 16-frame cycle.
local N=144
for _,style in {5} do
 if sheets[style] then continue end
 local side=N*4
 local im=assert(Assets:CreateEditableImage({Size=Vector2.new(side,side)}))
 local pixels=buffer.create(side*side*4)
 for f=0,15 do
  local a=f*pi/8
  local dx,dz=.51*cos(a),.51*sin(a)
  for y=0,N-1 do
   local h=y/N
   local v=h*2-1
   for x=0,N-1 do
    local u=x/N*2-1
    local n=math.noise(u*3+dx,v*2+dz,1.3)+.46*math.noise(u*9,v*7+dx,dz)
    local fleck=math.noise(u*27,v*27+dx,dz)
    local d=math.sqrt(u*u+(v-.15)^2)
    local alpha,light=0,1
    if style==1 then
     local r=d+.22*n+.1*fleck
     alpha=math.clamp((.88-r)*3,0,1)*math.clamp(1.1-d,0,1)
     light=math.clamp((.76-r)*3,.08,1)
     if fleck>.405 and r>.48 and r<.86 then alpha=.72 light=.032 end
    elseif style==2 then
     local w=(1-v*v)*(.3+.23*v)
     local px=u+.16*sin(7*h+a)+.08*sin(15*h-a)+n*.16
     local r=w-math.abs(px)+.12*n
     alpha=math.clamp(55*r,0,1)
     light=math.clamp(.56+r*2,0,1)
    elseif style==4 then
     local warp=v+.18*sin(5*u+a)+.09*sin(9*u-a)+.06*n
     local width=math.max(.02,1-u*u)
     alpha=math.exp(-5*warp*warp/width)*width^.56
     light=.68+.28*cos(7*warp+u*3+a)
    elseif style==5 then
     local r=d+.046*n+.025*sin(8*u+a)
     alpha=math.clamp(1.05-r,0,1)^1.42
     light=math.clamp(1.14-r*.52,.24,1)
    else
     alpha=math.exp(-5*d*d)+math.exp(-100*(u*u+v*v))*.82
    end
    alpha=math.clamp(alpha,0,1)*math.clamp((1-math.max(math.abs(u),math.abs(v)))*8,0,1)
    local ix=(f%4)*N+x+side*(math.floor(f/4)*N+y)
    buffer.writeu32(pixels,ix*4,65793*math.floor(light*255)+16777216*math.floor(255*alpha))
   end
  end
  if f%4==3 then task.wait() end
 end
 im:WritePixelsBuffer(Vector2.zero,Vector2.new(side,side),pixels)
 sheets[style]=Content.fromObject(im)
end
local function sprite(r,bone,style,width,height,offset,phase)
 local gui=new("BillboardGui",r.root,{Adornee=r.root,Size=UDim2.fromScale(width,height),LightInfluence=0,Brightness=1.85,ClipsDescendants=false})
 local img=new("ImageLabel",gui,{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,ImageContent=sheets[style],ImageRectSize=Vector2.new(N,N)})
 table.insert(r.cards,{gui,img,bone,offset,phase,width,height,style})
end
local rigs={}
local function beam(root,width)
 local a,b=new("Attachment",root),new("Attachment",root)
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
for k,v in pose do bones[k]=new("Bone",root,{CFrame=cf3(V(table.unpack(v))*scale)}) end
do
 local i=slot
 local r={magnification=scale,basis=CFrame.identity,skins={{bones=bones}},root=root,pos=pos,bodyLight=1,particles={},show={A=true,B=true,C=true,D=true,E=true,F=true},lines={},power=1,speed=1,size=1,density=1,hue=0,time=0}
 rigs[i]=r
 r.cards={} r.alt=i~=2 r.bits={}
 local head=bones[6]
 for j,k in {2,3,4,5,6,12,13,14,15,17,20,18,21} do
  local w=k==6 and 4.35 or k>=14 and 2.45 or 3.4
  sprite(r,bones[k],5,w,w*1.25,V(0,.27,0),j*7)
 end
 for j,point in {V(2.94,3.83,0),V(2.05,4.04,0),V(2.72,3.42,0)} do
  sprite(r,head,5,2.64,2.54,Vector3.zero,11*j)
  r.cards[#r.cards].localOffset=head.WorldCFrame:PointToObjectSpace(r.basis* (point*scale))
 end
 for _,k in {9,11,18,21} do
  sprite(r,bones[k],5,2.15,2.26,V(.19,.04,0),k*3)
 end
 r.edge=new("Highlight",root,{Adornee=visual,DepthMode=Enum.HighlightDepthMode.Occluded})
 r.light=new("PointLight",new("Attachment",root,{Position=V(0,1.45,0)*scale}),{Range=8*scale})
 local back=new("Attachment",root,{Name=i==5 and "RimeBacklight" or i==2 and "StillHourBacklight" or i==1 and "EventideBacklight" or names[i].."Backlight"})
 r.backlight=new("PointLight",back,{Name="C",Range=5.65*scale,Shadows=false,Brightness=0})
 local ring=emit(r,root,"halo",2,7,.01,.23,0)
 ring.Orientation=Enum.ParticleOrientation.VelocityPerpendicular
 ring.Size=NumberSequence.new(2,8)
 ring.ZOffset=.04
 r.ring=ring
 if i>=3 then ring.Enabled=false end
 for _,k in {2,3,5,6,12,13,14,15,17,20,18,21} do
  local node=bones[k]
  if i==1 then
   local curl=emit(r,node,"arc",i==1 and 2 or 1,2.22,1.56,i==1 and .57 or .74,30)
   curl.ZOffset=-.48 curl.LightEmission=.53 curl.RotSpeed=NumberRange.new(-95,95)
  end
  if i~=8 then
  local brightMist=i==2 or i==5 or i==7
  local mist=emit(r,node,"mist",i==1 and 7 or 5,i==1 and 3.67 or brightMist and 4.2 or 3.36,1.46,i==1 and .77 or i==7 and .86 or .89,26)
  mist.ZOffset=-.49 mist.LightEmission=.32
  if brightMist then mist.Brightness=1.45 end
  if k==18 or k==21 then mist.Enabled=false end
  end
  if i==7 then
   local ember=emit(r,node,"fire",2,1.26,2.52,.83,19)
   ember.ZOffset=-.65 ember.Acceleration=V(0,2,0)
  end
  if i>2 then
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
local painters={}
local masks2={}
local function mask(key)
 if masks2[key] then return masks2[key] end
 if not painters[key] then return nil end
 if not static[key] then static[key]=painters[key]() end
 return static[key]
end
local function art(name,n,fn)
 painters[name]=function()
 n=math.min(n,384)
 local im=assert(Assets:CreateEditableImage({Size=Vector2.new(n,n)}))
 local buf=buffer.create(n*n*4)
 for y=0,n-1 do
  if y%24==0 then task.wait() end
  for x=0,n-1 do
  local u,v=x*2/n-1,y*2/n-1
  local d=math.sqrt(u*u+v*v)
  local alpha,light=fn(u,v,d,math.atan2(v,u))
  buffer.writeu32(buf,4*(x+y*n),65793*math.floor(math.clamp(light or 1,0,1)*255)+16777216*math.floor(math.clamp(alpha,0,1)*255))
 end end
 im:WritePixelsBuffer(Vector2.zero,Vector2.new(n,n),buf)
 return Content.fromObject(im)
 end
end
-- Break up each mark at two scales and feather the core into a wider halo.
local exp,abs=math.exp,math.abs
local function silk(q,w)
 return .68*exp(-(q/w)^2)+.32*exp(-abs(q)/(w*4))
end
local function grain(x,y)
 return math.noise(4*x,4*y,.8)+.38*math.noise(13*x,13*y,1.9)+.16*math.noise(x*38,y*38,4)
end
art("timeGlint",96,function(x,y,d)
 local light=exp(-d*d*13)*.45+exp(-d*d*105)
 local ray=exp(-abs(x)*33-abs(y)*3)+exp(-abs(y)*36-abs(x)*4)
 return (light+ray)*math.clamp((1-d)*4,0,1)
end)
art("dial",512,function(x,y,d,a)
 local n=grain(x,y)
 local k=a*30/pi
 local major=math.floor(k+.5)%5==0
 local tick=abs(k-math.floor(k+.5))
 local arc=silk(d-.867,.006)+.56*silk(d-.805,.004)
 local marks=silk(tick,major and .097 or .045)*exp(-((d-.759)/(major and .067 or .024))^4)
 return (arc+marks+.14*exp(-((d-.81)/.09)^2))*math.clamp(.58+n*.57+.29*cos(a*3),.12,1)
end)
art("wheel",384,function(x,y,d,a)
 local n=grain(x,y)
 local k=abs(sin(a*4))
 return (silk(d-.79,.009)+.63*silk(d-.67+.21*k,.007)+.63*silk(d-.9,.011)*k^7)*math.clamp(.58+n,.1,1)
end)
-- Smoke is layered behind the silhouette. Warp the noise around an off-axis curl.
do
 local function cloud(thin,k)
  return function(x,y,d)
   if d>=1 then return 0 end
   local radius=(x-.16)^2+(y+.2)^2
   local a=k*exp(-radius*3.1)
   local u=(x-.16)*cos(a)-(y+.2)*sin(a)
   local v=(x-.16)*sin(a)+(y+.2)*cos(a)
   local q=math.noise(u*2.7,v*2.5,4.7)
   u+=.26*q v+=.2*math.noise(v*3,u*3,2.1)
   local n=math.noise(4*u,3*v,.37)+.44*math.noise(9*u,8*v,1.42)+.21*math.noise(19*u,16*v,5.6)+.09*math.noise(41*u,34*v,3.8)
   local fade=math.clamp((1-d)*2.1,0,1)^1.6
   if thin then
    local ridge=u+.17*n-.16*sin(5*v)
    return fade*(silk(ridge,.04)+.47*silk(ridge-.12,.022)+.18*silk(ridge,.19))
   end
   return fade*math.clamp(.56+n*1.35,0,1),.6+.34*n
  end
 end
 art("umbra",256,cloud(false,2.4))
 art("umbra2",256,cloud(false,-1.45))
 art("wisp",256,cloud(true,2.65))
 art("wisp2",256,cloud(true,-1.3))
end
art("eclipse",384,function(x,y,d,a)
 local n=grain(x,y)
 local r=d+.042*n+.04*sin(a*3)
 local cloud=exp(-((r-.55)/.27)^2)
 local ridge=silk(r-.61,.024)*(.44+.37*sin(2*a+.7)+.33*n)
 local inner=silk(r-.53,.009)*(.22+.22*sin(3*a))
 return cloud*(.27+.38*n)+ridge+inner,math.clamp(.78+.46*n,.41,1)
end)
-- Null Plume. Sweep tapered brush strokes into a distance field once.
-- Advect the field from the shoulder to the hooks, keeping the root pinned.
local function makeInkWing()
 local W,H=360,216
 local size=Vector2.new(W,H)
 local im=assert(Assets:CreateEditableImage({Size=size}))
 masks2.mantle=Content.fromObject(im)
 local field=buffer.create(W*H*4)
 local pixels=buffer.create(W*H*4)
 local min,max,noise,clamp=math.min,math.max,math.noise,math.clamp
 for i=0,W*H-1 do buffer.writef32(field,i*4,50) end
 local function stroke(x0,y0,x1,y1,x2,y2,x3,y3,r)
  for j=0,120 do
   local f=j/120 local a=1-f
   local x=x0*a^3+3*x1*f*a*a+3*x2*f*f*a+x3*f^3
   local y=y0*a^3+3*y1*f*a*a+3*y2*f*f*a+y3*f^3
   local width=.87*r*sin(pi*f)^.84*(1.22-.48*f)
   local reach=math.ceil(width+29)
   for iy=max(0,math.floor(y-reach)),min(H-1,math.ceil(y+reach)) do
    local dy=(iy-y)^2
    for ix=max(0,math.floor(x-reach)),min(W-1,math.ceil(x+reach)) do
     local k=(iy*W+ix)*4
     buffer.writef32(field,k,min(buffer.readf32(field,k),math.sqrt((ix-x)^2+dy)-width))
    end
   end
  end
 end
 -- Four independent curves fold down at the ends. Narrow secondary hooks
 -- interrupt the underside without filling the open spaces between strokes.
 stroke(341,189,263,174,276,-27,87,38,21)
 stroke(340,189,224,132,89,-41,42,128,24)
 stroke(340,189,196,160,91,36,82,168,17)
 stroke(340,189,218,162,165,116,124,186,8)
 stroke(335,186,289,160,324,113,267,99,10)
 stroke(292,143,225,65,215,19,161,53,14)
 stroke(221,116,182,76,151,64,126,91,14)
 stroke(224,110,179,93,196,121,147,100,16)
 stroke(244,136,207,114,213,147,178,121,10)
 stroke(158,82,132,49,116,72,93,85,10)
 stroke(155,133,126,114,106,108,97,135,6)
 stroke(235,162,196,149,201,129,160,152,8)
 stroke(244,47,215,22,184,8,147,18,3)
 stroke(81,50,45,59,24,80,22,111,2.7)
 stroke(122,130,101,135,100,159,108,172,3)
 -- Hollow out the trailing edge so the barbs read separately at a distance.
 for _,cut in {{147,99,23,12},{177,110,27,11},{226,79,16,10},{167,157,16,9}} do
  local cx,cy,rx,ry=table.unpack(cut)
  for y=cy-ry-6,cy+ry+6 do
   for x=cx-rx-9,cx+rx+6 do
    local k=4*(y*W+x)
    local gap=ry*(1-math.sqrt(((x-cx)/rx)^2+((y-cy)/ry)^2))
    if x<cx then gap=math.max(gap,ry*.68-abs(y-cy)-.018*(x-cx)^2) end
    buffer.writef32(field,k,max(gap,buffer.readf32(field,k)))
   end
  end
 end
 local frame
 return function(t)
  local tick=math.floor(t*22)
  if frame==tick then return end
  frame=tick
  for x=0,W-1 do
   local f=clamp((331-x)/276,0,1)
   local u=x+t*45
   local shift=f*(7*sin(x*.029+t*2.7)+4*sin(.065*x+t*4))
   for y=0,H-1 do
    local n=noise(u*.033,y*.056,t*.27)
    local v=noise(u*.077,y*.147,t*.52)
    local sy=clamp(math.floor(y+shift+(4*n+1.15*v)*f+.5),0,H-1)
    local sx=clamp(math.floor(x+f*(5*n+1.2*v)+.5),0,W-1)
    local d=buffer.readf32(field,4*(sy*W+sx))+v*.85+n*.95
    if d>=29 then
     buffer.writeu32(pixels,4*(y*W+x),0)
     continue
    end
    local ink=clamp(.65-d,0,1)
    local halo=clamp(1-d/27,0,1)
    local rim=clamp(1-abs(d+.35)*.86,0,1)*clamp(.34+n*1.6+v,0,1)
    local seam=abs(sy-(184+(sx-334)*.49+4*n+1.7*v))
    local vein=clamp(1.05-seam,0,1)*clamp((sx-149)*.028,0,1)
    local light=ink*(.051+.048*abs(n)+rim*.83+vein+.14*exp(-abs(d+3+5*n)*1.6))+(1-ink)*(.78+.18*v)
    local alpha=ink+(1-ink)*halo^2*clamp(.54+n*.81+v*.24,0,1)
    alpha*=clamp(min(x,W-1-x,y,H-1-y)/14,0,1)
    buffer.writeu32(pixels,4*(y*W+x),65793*math.floor(min(1,light)*255)+16777216*math.floor(alpha*255))
   end
  end
  im:WritePixelsBuffer(Vector2.zero,size,pixels)
 end
end
art("quill",192,function(x,y)
 local f=(x+1)*.5
 local v=y-.43*sin(5*f)+.16*sin(8*f)+grain(x,y)*.065
 local d=abs(v)-.166*sin(pi*f)^1.5
 return sin(pi*f)^.6*(math.clamp(.55-d*38,0,1)+.46*silk(d,.055)),d<0 and .035 or .97
end)
art("glint",256,function(x,y)
 local d=y+.068*sin(x*9)+.085*grain(x,y)
 return (1-x*x)^1.4*silk(d,.048)+exp(-(x*x*195+y*y*9))
end)
-- Gale Crown: orbiting leaves and crown facets.
art("petal",128,function(x,y)
 local v=y-.18*(1-x*x)
 local w=.43*(1-x*x)
 local inside=math.clamp((w-abs(v))*30,0,1)
 return (inside*(.64+.23*sin(5*v))+.4*silk(v,.028)+.19*silk(v,.36))*(1-x^8)
end)
art("spire",160,function(x,y)
 local v=(.79-y)/1.59
 local w=math.max(.001,math.min(.115+1.94*v,.53*(1-v)+.086*exp(-((v-.24)/.11)^2)))
 local inside=math.clamp((w-abs(x))*48,0,1)
 local edge=silk(abs(x)-w,.021)
 local fade=math.clamp(v*24,0,1)*math.clamp((1-v)*42,0,1)
 local facet=.49+.24*math.tanh((x-.055*v)*23)+.22*v
 return fade*(inside*facet+.75*edge+.37*silk(x-.055*v,.022)+.17*silk(v-.24-.22*x,.026)*inside)+.17*exp(-4*x*x-3*y*y)
end)
art("crownGem",96,function(x,y)
 local q=abs(x)*1.8+abs(y)
 return math.clamp((.78-q)*20,0,1)+.52*silk(q-.73,.055)+.37*exp(-3*q*q)
end)
-- Feather the edge of each element into its surrounding mist.
art("rime",320,function(x,y,d,a)
 local w=(a+pi/6)%(pi/3)-pi/6
 local u,v=d*cos(w),abs(d*sin(w))
 local line=silk(v,.013)*math.clamp((.9-u)*14,0,1)
 for k=1,3 do
  local t=u-.17*k
  line+=silk(v-.83*t,.015)*math.clamp(t*40,0,1)*math.clamp((.23-t)*24,0,1)
 end
 return line+.28*exp(-5*d*d)+.64*exp(-110*d*d)
end)
-- Rime Bloom: a sixfold floor seal, a travelling crest, and banks of cold vapour.
art("iceSeal",512,function(x,y,d,a)
 local w=(a+pi/6)%(pi/3)-pi/6
 local u,v=d*cos(w),abs(d*sin(w))
 local edge=math.clamp((1-d)*16,0,1)
 local hot=(.5+.5*cos(6*a))^9
 local rings=silk(d-.827,.005)*(.59+.14*hot)+silk(d-.756,.003)*.29
 local ray=(silk(v,.009)+.38*silk(v,.043)+.14*silk(v,.105))*math.clamp((.92-u)*14,0,1)
 local branch=0
 for k=1,3 do
  local q=u-.22-.138*k
  branch+=silk(v-.94*q,.005)*math.clamp(q*40,0,1)*math.clamp((.17-q)*40,0,1)
 end
 local facet=silk(u-.63,.003)*(.4+.26*cos(a*12))
 local spark=silk(v,.008)*silk(d-.83,.092)+silk(d-.83,.012)*silk(v,.055)
 return edge*(rings+.46*facet+.25*branch+.38*ray+.14*exp(-65*d*d)+.32*spark+.085*silk(d-.81,.074))
end)
-- Single tapered streak with a broad diffusion skirt and a white-hot leading edge.
art("iceRay",192,function(x,y)
 local f=(x+1)*.5
 local head=exp(-((f-.78)/.108)^2)
 local fade=math.clamp((1-f)*6,0,1)*math.clamp((1-abs(y))*5,0,1)*f
 local core=silk(y,.035+.065*f+.06*head)
 return fade*((.72+.94*head)*core+.24*silk(y,.31)+.37*head*silk(y,.49))
end)
art("iceWake",384,function(x,y,d,a)
 local u=(a+.45)%(2*pi)
 local taper=math.max(0,sin(u*.81))^1.8
 local tip=exp(-((u-2.65)/.36)^2)
 local q=d-.81
 local core=silk(q,.002+.017*taper+.012*tip)
 return math.clamp((1-d)*12,0,1)*((.81*taper+1.6*tip)*core+.43*silk(q,.065)*(taper+tip)+.56*taper*silk(q+.057+.028*sin(3*u),.005))
end)
art("coldFog",224,function(x,y,d)
 local n=grain(x*.7,y*.86)
 local curl=grain(x+.26*n,y+.23*sin(x*4)+.11*n)
 return math.clamp((1-d)*2.1,0,1)^2*math.clamp(.43+.61*n+.47*curl,0,1),.82+.24*curl
end)
art("frost",256,function(x,y)
 local f=(1-y)*.5
 local v=x-.23*f*f+.06*grain(x,y)
 local w=math.max(.001,math.min(.36*(1-f),.62*f)*1.5)
 local edge=abs(v)-w
 local fade=math.clamp(f*6,0,1)*math.clamp((.95-f)*18,0,1)
 local facet=math.clamp(-edge*32,0,1)*(.33+.29*math.clamp(v*16,0,1))
 local light=.74*silk(edge,.012)+.67*silk(v+.4*w,.014)+.45*silk(v,.19)
 return fade*(facet+light+.55*exp(-40*(v*v+(f-.82)^2)))
end)
art("arcflash",128,function(x,y,d)
 return exp(-d*5)+.87*silk(x,.021)*(1-y*y)^3+.74*silk(y,.018)*(1-x*x)^3
end)
art("Cinder",64,function(x,y,d)
 return math.clamp((1-d)*5,0,1)*(.97*exp(-52*(x*x+y*y*.49))+.34*exp(-6*d*d))
end)
art("SolarDisc",512,function(x,y,d,a)
 local v=d-.63
 if v>.35 then return 0 end
 local n=grain(x*1.72,y*1.72)
 if v<0 then
  local photosphere=.069+.083*d+.085*n+.067*math.max(0,y+.24)
  return 1,photosphere+.33*exp(v*18)+.87*exp(v*134)
 end
 local jets=math.max(0,math.noise(cos(a+.47*v)*13,sin(a+.47*v)*13,v*6)+.42*n+.2)
 local flame=math.clamp((jets*.21-v)*12,0,1)
 return (1.38*exp(-v*56)+.6*exp(-v*11)+flame*.49+.11*n)*math.clamp((.35-v)*6,0,1),.59+.45*exp(-v*22)+.22*n
end)
art("SolarEdge",448,function(x,y,d,a)
 local n=grain(x*2,y*2)
 local v=d-.63
 return silk(v,.005)*1.25+.39*silk(v,.034)+.42*silk(v-.048-.061*n,.009)*math.clamp(n+.39,0,1)
end)
-- Solar mix from FireStudy. One texture update feeds all seven flame anchors.
local solarMix={
 {-1.32,2.1,3.38,-28,7},{1.57,-.48,3.76,51,8},{-1.87,.55,2.5,-64,8},
 {-1.78,-.46,2.14,-109,8},{-4.03,-2.75,1.94,-47,5},{4.03,-2.75,1.94,47,5},{2.84,-2.43,1.41,33,5}
}
local function makeSolarHeat()
 local im=assert(Assets:CreateEditableImage({Size=Vector2.new(336,128)}))
 local buf=buffer.create(336*128*4)
 for _,name in {"SunPlume","SunCurl","SunWisp"} do masks2[name]=Content.fromObject(im) end
 local noise,clamp=math.noise,math.clamp
 local palette,lastHue,lastFrame={},nil,nil
 return function(t,hue)
  local frame=math.floor(t*26)
  if frame==lastFrame and hue==lastHue then return end
  if hue~=lastHue then
   for i=0,255 do
    local h=i/255
    local col=C(math.floor(236+19*h),math.floor(26+216*h),math.floor(4+103*h^3))
    local H,S,B=col:ToHSV()
    col=Color3.fromHSV((H+hue/360)%1,S,B)
    palette[i]=math.round(255*col.R)+256*math.round(255*col.G)+65536*math.round(255*col.B)
   end
   lastHue=hue
  end
  lastFrame=frame
  for k=1,3 do
   local ground=k==3
   local time=t+(ground and 15.65 or 0)
   local drift=sin(time*2)
   local wobble=.28*sin(time*4)
   for y=2,122 do
    local h=(123-y)/122
    local u=h-time*.82
    local bend=k==1 and -.0416 or k==2 and (-.47+.9*h+.17*sin(5*h))*1.04 or -.52+1.24*h^.72-.23*sin(7*h)
    local dx=bend+(.035+.145*h)*sin(9*u+drift)+h*.086*sin(17*u-time)
    local w=(.28*(1-h)^.81+.022)*(ground and .72 or 1)
    local fade=clamp(h*11,0,1)*clamp((1-h)*9,0,1)
    local fork=.29*sin(3.9*h+wobble)
    local start=4*(336*y+(k-1)*112)
    for x=0,111 do
     local v=x/56-1-dx
     local n=noise(v*3.4,u*4,time*.54)+.45*noise(v*9,u*9,time*.85)+.17*noise(v*19,u*18,time)
     local q=v+(ground and .134 or .138)*n
     local branch=abs(abs(q)-fork-.06*sin(12*u+v*5))
     local fuel=math.max(w-abs(q),.48*w-branch)+n*(.13+.12*h)-.04*h
     if ground then fuel+=.057*sin(14*u+q*7)-.034 end
     local hot=ground and fuel*4.65+.27-.42*h+.13*sin(11*u+v*5) or fuel*4.4+.22-.41*h+.15*sin(11*u+v*5)
     local alpha=fade*clamp((1-abs(x/56-1))*10,0,1)*(clamp(.65+fuel*12,0,1)+.23*exp(-abs(fuel)*8))
     buffer.writeu32(buf,start+4*x,palette[math.floor(255*clamp(hot,0,1))]+16777216*math.floor(255*clamp(alpha,0,1)))
    end
   end
  end
  im:WritePixelsBuffer(Vector2.zero,im.Size,buf)
 end
end
art("spray",256,function(x,y,d)
 local n=grain(x,y)
 local v=y-.44*sin(3*x)-.12*n
 return (1-x*x)^1.55*(.57*silk(v,.18)+.71*silk(v+.18,.034)+.41*silk(v+.31,.014))
end)
-- Additional floor motifs use polar coordinates so the rings stay seamless in motion.
local floorStyle={
 [3]={"PlumeCuts",-23,3}, [4]={"WindLeaves",32,4},
 [6]={"StormRing",-29,6}, [7]={"SunWheel",18,8}, [8]={"TidePool",-22,3}
}
-- An ink wake around a fractured, still legible red hairline.
art("PlumeCuts",768,function(x,y,d,a)
 if d<.44 or d>.99 then return 0 end
 local n=grain(x*2,y*2)
 local q=d-.746
 local f=(a*3/(2*pi)+.5)%1-.5
 local stroke=q+.185*f+.009*n+.014*sin(11*a)
 local blade=math.clamp(1-abs(stroke)/(.049+.023*n+.018*sin(19*a)),0,1)
 local hair=silk(q+.0024*n,.0039)*(.65+.25*cos(a*3)+.19*sin(a*7))
 local shred=silk(stroke-.054+.029*sin(12*a),.008)*(.53+.33*n)
 local torn=abs(q-.18*f+.031*n+.011*sin(21*a))
 local shadow=math.clamp((.053+.033*n+.03*sin(a*12)-torn)*70,0,1)
 local wake=math.clamp((blade*1.92+shred+shadow)*(.91+.46*n),0,1)
 local glow=.15*exp(-abs(q)*54)
 local line=hair+glow+.065*silk(stroke,.004)
 return math.max(wake,line),math.clamp(.027+line*1.58,.025,1)
end)
-- A2: a turbulent boundary with a soft interior and fine, broken filaments.
-- Alternate curl direction around the rim so adjoining wisps never read as stamps.
for k=1,3 do
 art("AshVeil"..k,192,function(x,y,d)
  if d>=1 then return 0 end
  local noise=math.noise
  local u,v=x+.16*sin(y*4+k),y+.14*sin(x*5-k)
  local a=(k==2 and -1 or 1)*(1.12+.21*k)*exp(-3.1*(u*u+v*v))
  u,v=u*cos(a)-v*sin(a),u*sin(a)+v*cos(a)
  u+=.32*noise(2.6*u,2.1*v,k+.34)
  v+=.28*noise(3*u,2.8*v,k+.82)
  local n=noise(3*u,2.7*v,k+.7)+.39*noise(7*u,8*v,k)+.17*noise(17*u,19*v,k+.6)+.072*noise(41*u,36*v,k)
  local ridge=abs(n+.06)
  local edge=exp(-ridge*11)
  local body=math.clamp(.43+1.6*n,0,1)
  local fade=(1-d*d)^2
  return fade*(.14+.52*body+.32*edge),.45+.32*edge+.2*body
 end)
end
art("NullFlare",192,function(x,y)
 local f=math.max(0,1-abs(x))
 local cut=y+.038*sin(x*11)+.017*grain(x,y)
 return f^.65*(.8*silk(cut,.12)+.48*exp(-abs(cut)*2.65))+.32*exp(-x*x*10-y*y*2)
end)
art("NullSlash",192,function(x,y)
 local f=math.max(0,1-abs(x))
 local cut=y+.038*sin(x*11)+.017*grain(x,y)
 local blade=math.clamp((.066*f+.075*f^6-abs(cut))*40+.4,0,1)
 local barb=silk(cut+.16-.38*x,.038)*math.max(0,1-abs(x+.06)*3)
 return blade*math.clamp(2*f-.46,0,1)+.9*barb+.12*silk(cut,.11)*f
end)
art("WindLeaves",768,function(x,y,d,a)
 if d>.945 or d<.24 then return 0 end
 local f=abs((a*2/pi+.5)%1-.5)
 local v=d-.69
 local rings=.88*silk(d-.816,.0041)+.72*silk(v,.0038)
 local dx=.69*(.5-f)*pi*.5
 local r=math.sqrt(v*v+dx*dx)
 local node=math.clamp((.054-r)*290,0,1)+.34*exp(-(r/.10)^2)+.55*silk(r-.054,.004)
 local function leaf(u,q,w)
  if u<=0 or u>=1 then return 0 end
  local width=w*sin(pi*u)^.85
  return math.clamp((width-abs(q))*270,0,1)*(.87-.61*silk(q,.0037))
 end
 -- Sprigs straddle the inner hoop, with a central spear and short trailing leaves.
 local u=(f-.008)/.126
 local sprig=leaf(u,v+.103*u+.009*sin(u*pi),.038)
 sprig+=leaf(-v/.164,f*.96,.036)*.93
 sprig+=leaf(f/.089,v-.058*f/.089,.024)*.66
 local stem=.51*silk(v+.093*sin(f*2*pi),.0028)*math.max(0,1-f*3)
 local bud=leaf(v/.109,dx,.027)+leaf((dx-.042)/.117,v+.047*sin((dx-.042)*24),.023)
 local trail=0
 if d<.68 and d>.26 then
  local t=(.68-d)/.42
  local q=(.5-f)*d*pi*.5-.16*t-.037*sin(2*pi*t)
  trail=(.58*silk(q,.0035)+.19*silk(q,.015))*(1-t)^.57
  trail+=.57*leaf((t-.18)/.23,q+.024*sin((t-.18)*pi/.23),.017)
  trail+=.47*leaf((t-.48)/.25,q-.03*sin((t-.48)*pi/.25),.014)
 end
 local hook=math.sqrt((f-.161)^2+(v+.045)^2)
 local tendril=.39*silk(hook-.03-.008*sin(3*math.atan2(v+.045,f-.161)),.003)
 return rings+node+.84*sprig+stem+.72*bud+trail+tendril
end)
art("LeafLight",128,function(x,y,d)
 return .88*exp(-d*d*6)+.36*exp(-d*d*3)+.36*silk(d-.36,.025)
end)
-- Short contact flashes are projected onto the grass at each planted foot.
-- Six contact points, with a broken outer discharge and a thin inner conductor.
art("StormRing",640,function(x,y,d,a)
 if d<.24 or d>.965 then return 0 end
 local f=(a*3/pi+.5)%1-.5
 local q=d-.724
 local n=grain(x*3,y*3)
 local jitter=.047*n+.012*sin(41*a)+.006*sin(83*a)
 local fork=q-.073-jitter
 local surge=math.max(0,cos(a*6))^10
 local rim=.88*silk(q,.0055)+.2*silk(q,.031)
 local inner=.47*silk(q+.117+.018*sin(a*12),.004)*(.68+.32*cos(a*6))
 local wire=silk(fork,.006)*(.5+.41*cos(a*6+1.6)+.17*surge)
 local split=.45*silk(fork+.043+.069*n,.004)*math.max(0,sin(a*12))
 local spark=silk(f+.042*q+.033*n*abs(q),.008)*exp(-abs(q)*12)
 local flash=exp(-q*q*155-f*f*138)
 return rim+inner+wire+split+spark+.8*flash+.08*exp(-abs(q)*5)
end)
art("StormCircuit",192,function(x,y,d)
 return silk(y+.022*grain(x,y),.027)*math.max(0,1-abs(x))^1.25+.71*exp(-d*6)
end)
art("SunWheel",768,function(x,y,d,a)
 if d<.32 or d>.98 then return 0 end
 local f=(a*4/pi+.5)%1-.5
 local n=grain(x*2,y*2)
 local v=d-.73
 local flare=math.max(0,cos(a*8))^12
 local rim=.95*silk(v,.0046)+.17*silk(v,.027)
 local corona=.44*silk(v-.067-.062*n-.018*sin(19*a),.004)*math.clamp(.56+n,0,1)
 local hair=.38*silk(v+.058-.054*cos(a*8),.0035)
 local inner=.38*silk(d-.51,.004)*math.clamp(.55+n*2,0,1)
 local notch=.56*silk(f,.016)*silk(d-.51,.059)
 local haze=.17*silk(v,.097)*math.max(.15,.55+n)
 return rim+hair+inner+notch+corona+haze+.42*flare*silk(v,.023)
end)
art("SunStar",192,function(x,y,d)
 local spike=silk(y,.009+.035*(1-abs(x))^9)*(1-abs(x))^.8
 local cross=silk(x,.011+.021*(1-abs(y))^8)*(1-abs(y))^2
 return math.clamp((1-d)*7,0,1)*(1.56*spike+cross+.33*exp(-60*d*d)+.085*exp(-8*d*d))
end)
-- Three curling breakers and a finer, independent undertow.
-- Reflected light fading into deep water. The caustic nets drift at separate speeds.
art("Refraction",320,function(x,y,d)
 if d>=1 then return 0 end
 local u=x+.19*sin(4*y+x)+.05*sin(11*y-3*x)
 local v=y+.14*sin(5*x-3*y)+.034*sin(12*x+7*y)
 local n=math.noise(3*u,3*v,.61)
 local folds=abs(sin(10*u+3*v)+sin(11*v-2*u)+.62*cos(6*u-9*v)+n)
 return (1-d*d)^1.55*(.76*silk(folds,.072)+.2*silk(folds,.32))
end)
art("Sunshaft",128,function(x,y,d)
 if abs(y)>=1 then return 0 end
 local q=x/(.67+.27*y)
 return (1-y*y)^2*(.68*exp(-q*q*4)+.24*silk(q+.31,.055)+.14*silk(q-.54,.12))
end)
art("Bubble",80,function(x,y,d)
 if d>.97 then return 0 end
 local rim=silk(d-.68,.057)*(.31+.62*abs(y))
 return rim+.94*exp(-47*((x+.31)^2+(y+.41)^2))+.4*exp(-46*((x-.16)^2+(y-.53)^2))+.08*exp(-d*d*3)
end)
art("TidePool",640,function(x,y,d,a)
 if d<.3 or d>.965 then return 0 end
 local f=(a*1.5/pi+.5)%1-.5
 local n=grain(x*2,y*2)
 local q=d-.746
 local u=f*1.52
 local v=q+.06
 local dist=math.sqrt(u*u+v*v)
 local theta=(math.atan2(v,u)+pi)/(2*pi)
 local hook=dist-.026-.157*theta
 local cutoff=math.clamp((.23-dist)*12,0,1)
 local curl=(1.03*silk(hook,.009)+.35*silk(hook+.031,.021))*cutoff
 local crest=q+.093+.112*sin(3*a+.32)+.01*n
 local wave=(.87*silk(crest,.008)+.26*silk(crest+.041,.019)+.41*silk(crest+.08,.005))*(.62+.38*cos(3*a+1))
 local rim=.86*silk(q,.0048)+.22*silk(q,.029)
 local foam=silk(crest+.026*n,.025)*math.clamp(n*2+.18,0,1)
 local glint=exp(-q*q*550-f*f*850)
 return rim+curl+wave+foam+.86*glint+.37*silk(q-.055-.022*sin(9*a),.004)*(.5+.5*cos(a*3))
end)
art("Undertow",448,function(x,y,d,a)
 if d>.64 or d<.12 then return 0 end
 local f=((a-4.9*d)*1.5/pi+.5)%1-.5
 local m=sin(pi*(d-.12)/.52)^1.2
 return m*(.76*silk(f,.012)+.23*silk(f+.046,.025)+.45*silk(f-.085,.004))+.38*silk(d-.51,.006)
end)
-- Bake translucent wind folds once. The spine is expressed in the local
-- chord frame so the two ends can follow independent world-space anchors.
local function paintFold(name,left)
 local im=assert(Assets:CreateEditableImage({Size=Vector2.new(640,384)}))
 local buf=buffer.create(640*384*4)
 local taps={0,4,2560,2564}
 local function point(u)
  if left then return 7.66*u,.54*sin(2*pi*u-3.5)*sin(pi*u)^.68-.74*u^9 end
  -- Match the entry slope to the elliptical return at the bottom of the curl.
  if u<.6 then
   local h=u/.6
   return 5.21*h-.14*h*h*(1-h),-.28*sin(pi*h)^2-.22*h*(1-h)
  end
  local a=(u-.6)*3.94/.4
  local radius=1-.39*(u-.6)
  return 5.21+1.37*radius*sin(a),.92-.92*radius*cos(a)
 end
 for k=1,959 do
  local u=k/960
  local x,y=point(u)
  local X,Y=point(u+.0001)
  local dx,dy=X-x,Y-y
  local mag=math.sqrt(dx*dx+dy*dy)
  dx/=mag dy/=mag
  local width=(.42+.15*cos(13*u+.15)+.09*sin(24*u))*sin(pi*u)^.65
  if not left then width*=.64 end
  local fade=math.min(1,u*7,(1-u)*6)
  for h=-80,80 do
   local v=h/(80*width)
   local q=v-.62*sin(10*u+.8)
   local inside=math.clamp((1-abs(v))*12,0,1)
   local alpha=inside*(.089+.31*exp(-((v+.68)/.44)^2)+.18*exp(-(q/.36)^2))
   alpha+=.46*exp(-((abs(v)-.97)/.041)^2)+.23*exp(-(q/.066)^2)+.14*exp(-(v/1.26)^2)
   local X=math.floor(80*x-h*dy+13)
   local Y=math.floor(192-80*y-h*dx)
   if X>=0 and X<639 and Y>=0 and Y<383 then
    local strength=math.floor(math.min(1,alpha*fade)*255)
    local idx=4*(X+640*Y)
    for _,off in taps do
     if buffer.readu8(buf,idx+off+3)<strength then buffer.writeu32(buf,idx+off,16777215+strength*16777216) end
    end
   end
  end
 end
 im:WritePixelsBuffer(Vector2.zero,im.Size,buf)
 masks2[name]=Content.fromObject(im)
 task.wait()
end
if slot==8 then paintFold("Swell",true)
paintFold("Curl",false) end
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
  for j=1,20 do layer(r,"AshVeil"..(1+j%3),j) end
 elseif i==7 then
  for j=1,26 do layer(r,"Cinder",j) end
  layer(r,"SolarDisc",1) layer(r,"SolarEdge",1)
  r.updateHeat=makeSolarHeat()
  for j,spec in solarMix do
   layer(r,j==1 and "SunPlume" or j<=4 and "SunCurl" or "SunWisp",j)
   local img=r.layers[#r.layers][2]
   local mirror=j>1 and spec[4]<0
   local column=j==1 and 0 or j<=4 and 1 or 2
   img.ImageRectOffset=Vector2.new(112*(column+(mirror and 1 or 0)),0)
   img.ImageRectSize=Vector2.new(mirror and -112 or 112,128)
  end
  for j=1,8 do layer(r,"arcflash",j) end
 elseif i==9 then
  -- The arch and flower are built together after the beam helpers.
 elseif i==8 then
  for j=1,2 do layer(r,"Refraction",j) end
  for j=1,7 do layer(r,"Sunshaft",j) end
  for j=1,24 do layer(r,"Bubble",j) end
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
   r.flowInk=makeInkWing()
   layer(r,"mantle",1)
   for j=1,8 do layer(r,"quill",j) end
   -- Eye overlay omitted on arbitrary species.
  else
   r.band={} r.silk={} r.fabric={}
   for j=1,20 do r.band[j]=beam(r.root,.04) end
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
   mark.inner.ImageContent=mask("Undertow")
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
    flare.ImageContent=mask("NullFlare")
    flare.Parent=mark.gui
    mark.flares[k]=flare
    ray.ZIndex=3
   end
  end
  r.mark=mark
 end
 for j=1,({0,0,17,0,0,96,20,0,0})[i] do r.lines[j]=beam(r.root,.04) end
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
  p[2].ImageTransparency=1-math.min(1,r.power*(i==9 and .175 or i==8 and .315 or i==6 and .205 or i==3 and .081 or i==7 and .215 or i==5 and .32 or .39))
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
   local core=index<=48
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
 {"Branch","Blossoms","Falling petals","Flower wind"}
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
 local function ring(a) return crown+V(.74*cos(a),.04*cos(a),.65*sin(a))*scale end
 for j,b in r.band do
  b.Enabled=r.show.D and r.power*r.detail>0
  if b.Enabled then
   b.Attachment0.Position=ring((j-1)*pi/10)
   b.Attachment1.Position=ring(j*pi/10)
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
   img.ImageRectOffset=Vector2.new(direction<0 and 640 or 0,0)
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
 local function flower(x,y,d,a,floor)
  if d>.99 then return 0 end
  local u=abs(((a+pi*.5)*2.5/pi+.5)%1-.5)*2
  local edge=floor and .99-.112*exp(-u*24)-.35*u^1.36-.47*u^4 or .94-.108*exp(-u*15)-.12*u*u-.64*u^6
  local v=edge-d
  local rim=silk(v,floor and .006 or .022)
  local vein=silk(sin((u+.029*sin(d*7+u*5))*14),.12)
  local fill=sat(55*v)
  if floor then
   return rim+.34*silk(v,.032)+fill*(.057+.175*d+.24*vein+.14*silk(u,.05)+.27*exp(-d*7))
  end
  return rim*.7+fill*(.46+.48*d+.12*vein+.16*exp(-d*4))
 end
 art("SakuraSeal",640,function(x,y,d,a) return flower(x,y,d,a,true) end)
 art("SakuraBloom",128,function(x,y,d,a) return flower(x,y,d,a,false) end)
 art("SakuraGold",448,function(x,y,d,a)
  if d>.65 then return 0 end
  local f=(a+pi*.5)*2.5/pi
  local v=((f+.5)%1-.5)*10
  local n=math.floor(v+.5)
  local len=.56-.07*abs(n)+.058*cos(n*4.3)
  local q=(v-n)*d
  local point=math.sqrt((len-d)^2+q*q*.41)
  local ray=abs(n)<4 and d<len and silk(q,.005)*.66 or 0
  return ray+1.6*silk(point,.019)+.44*silk(point,.036)+1.4*exp(-d*16)
 end)
 art("SakuraPetal",80,function(x,y,d)
  local f=(x+.91)/1.82
  if f<=0 or f>=1 then return 0 end
  local w=sin(pi*f)^.81*(.24+.52*f)
  local q=abs(y+.25*sin(4*f))
  local v=w-q
  return .72*silk(v,.045)+sat(v*18)*(.42+.47*f+.27*silk(q,.035))
 end)
 -- Coordinates in the arch's local camera plane. The tips are joined to the same spline as the flowers.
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
 local W,H=896,576
 local image=assert(Assets:CreateEditableImage({Size=P(W,H)}))
 local pixels=buffer.create(W*H*4)
 local buds={}
 local function dot(x,y,rad,tone)
  local n=math.ceil(rad+1)
  for yy=math.max(0,math.floor(y)-n),math.min(H-1,math.floor(y)+n) do
   for xx=math.max(0,math.floor(x)-n),math.min(W-1,math.floor(x)+n) do
    local cov=sat(rad+.63-math.sqrt((xx-x)^2+(yy-y)^2))
    local idx=4*(xx+W*yy)
    if cov>0 and cov*tone>buffer.readu8(pixels,idx)/255*buffer.readu8(pixels,idx+3)/255 then
     buffer.writeu32(pixels,idx,65793*math.floor(255*tone)+16777216*math.floor(255*cov))
    end
   end
  end
 end
 for h,path in paths do
  local nodes={}
  for k,q in path[2] do nodes[k]=P(q[1],q[2]) end
  for k=1,#nodes-1 do
   local a,b=nodes[k],nodes[k+1]
   local da=(b-(nodes[k-1] or a))*.42
   local db=((nodes[k+2] or b)-a)*.42
   local n=math.ceil((a-b).Magnitude*95)
   for m=0,n do
    local u=m/n
    local q=a:Lerp(b,u*u*(3-2*u))+da*(u*(1-u)^2)-db*(u*u*(1-u))
    local f=(k-1+u)/(#nodes-1)
    local x,y=448+q.X*64,352-q.Y*64
    local w=path[1]*(1-f)^1.2*(h==1 and 21*sat(f*8) or 13)+.27
    w*=1+.14*sin(43*f)+.09*sin(71*f)
    dot(x,y,w,.23)
    local tangent=6*u*(1-u)*(b-a)+(1-u)*(1-3*u)*da+u*(3*u-2)*db
    local normal=P(tangent.Y,tangent.X).Unit
    for j=-2,2 do
     local shift=w*(j*.49+.21*sin(f*46+j)+.115*sin(f*78-j)+.046*sin(f*163+j))
     dot(x+normal.X*shift,y+normal.Y*shift,.36+w*(abs(j)==2 and .073 or .024),.34+.57*abs(j)*.5+.085*sin(f*33+j))
    end
    if m==n and (h~=1 or k>=5) then
     table.insert(buds,{q,h==1 and 1.1+.26*sin(k*4) or k==#nodes-1 and .39 or .76+.19*sin(h*2+k)})
    end
   end
  end
 end
 image:WritePixelsBuffer(Vector2.zero,P(W,H),pixels)
 masks2.SakuraWood=Content.fromObject(image)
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
 for j=1,36 do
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
  local w,h=768,288
  local im=assert(Assets:CreateEditableImage({Size=P(w,h)}))
  local buf=buffer.create(w*h*4)
  for n=1,1399 do
   local u=n/1400
   local x,y=path(u)
   local xx,yy=path(u+.0001)
   local dx,dy=xx-x,yy-y
   local length=math.sqrt(dx*dx+dy*dy)
   dx/=length dy/=length
   local lift=sin(pi*u)^.61
   local shift=(k-2)*.27*sin(u*10+k)*lift
   local width=(.29+.12*sin(14*u+k)+.065*sin(25*u+2*k))*lift*(k==2 and 1 or .59)
   for j=-32,32 do
    local q=j/60
    local z=q/width
    local X=math.floor(384+60*(x-(q+shift)*dy))
    local Y=math.floor(198-60*(y+(q+shift)*dx))
    if X>=0 and X<w and Y>=0 and Y<h then
     local a=(.26*exp(-z*z*1.25)+.53*silk(z-.64*sin(12*u+k),.08)+.19*silk(z+.73,.054))*lift
     local index=4*(X+Y*w)
     if a*255>buffer.readu8(buf,index+3) then buffer.writeu32(buf,index,16777215+16777216*math.floor(a*255)) end
    end
   end
  end
  im:WritePixelsBuffer(Vector2.zero,P(w,h),buf)
  local key="PetalCurrent"..k
  masks2[key]=Content.fromObject(im)
  wisps[k]=label(gust,key,.5,.5,1,1,1)
 end
 local stream={}
 for j=1,45 do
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
   if j<=20 then
    local x=4.97*sin(j*5.2)+.92*sin(j+f*6)+1.55*f
    loc=at(x+.86*hit*sin(j),3.93-6.57*f+.25*sin(t*2+j))
   else
    local a=t*(.72+.1*sin(j))+j*2.399
    local radius=4.55+.83*sin(j)+.72*hit
    loc=r.pos+V(radius*cos(a),.34+1.94*f+.4*sin(2*a),radius*sin(a))*scale
   end
   local d=(.31+.25*(.5+.5*sin(j*17)))*(.85+.26*hit)
   place(g,loc,d,d*(.15+.62*abs(sin(t*2.8+j))),j<=20 and 1.4 or .07)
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
local function makeBreakers(r)
 -- Foam stock: create.roblox.com/store/asset/85447548589768 and /16375320960.
 local maps={WaterGlass="rbxassetid://82524747954151",FoamLace="rbxassetid://16375320922",
  WaterThread="rbxassetid://84468257631033",Wash="rbxasset://textures/particles/smoke_main.dds"}
 local function strip(name,texture)
  local b=beam(r.root,.01)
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
   local lane={}
   for k=1,3 do lane[k]=strip("Breaker"..side.."_"..j.."_"..k,tex) end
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
 for n=1,6 do eddy[n]=strip("AnkleCurrent","WaterGlass") end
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
    for _,b in lane do b.Enabled=active end
    if not active then continue end
    local offset=({0,.23,-.52,.62,.56,-.39,.02,.31})[j]
    local spread=({2.3,1.37,.19,.16,.71,.65,1.21,.85})[j]*(big and 1 or .73)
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
    local alpha=({.94,.76,.62,.65,.59,.77,.71,.45})[j]
    local scroll=t*(.45+.063*j+.07*i)+.065*sin(phase)
    for k,line in lane do
     line.TextureLength=(j==5 and 2.47 or j==8 and 3.79 or 3.91+.22*j)*scale
     line:SetTextureOffset((scroll-(k-1)*.34)%1)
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
     e.Color=ColorSequence.new(foam,aqua)
     e.TimeScale=math.min(1,r.speed)
     e.Rate=(big and 9 or 6)*r.density*(.67+curl)
     e.Speed=NumberRange.new(.46*scale,1.66*scale)
     e.Acceleration=(-view.RightVector*sign*2.9-Vector3.yAxis*6)*scale
     e.Brightness=1.17*power
     e.Size=NumberSequence.new((big and .98 or .72)*scale,.21*scale)
    end
    local show=r.show.G and power>.005 and r.density>0
    if p.Enabled~=show then p.Enabled=show if not show then p:Clear() end end
    if show then
     p.Color=ColorSequence.new(foam,aqua)
     p.TimeScale=math.min(1,r.speed)
     p.Brightness=2.36*power
     p.Rate=(big and 15 or 10)*r.density*(.5+1.34*(k==3 and curl or swell)+hit*2)
     p.Speed=NumberRange.new(1.48*scale,3.83*scale)
     p.Acceleration=(view.RightVector*((k==1 and 1 or -1)*sign*2.76)-Vector3.yAxis*9.6)*scale
     p.Size=seq(.028*scale,(k==2 and .29 or .19)*scale,.155*scale,0)
     p.Transparency=seq(.4,.055,.23,1)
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
   local a,q=(j-1)/6,j/6
   local function breadth(f) return .001+.89*scale*math.max(0,sin(pi*f))^.72 end
   windSpan(b,spiral(a),spiral(a)+(spiral(a+.001)-spiral(a-.001))*28,spiral(q)-(spiral(q+.001)-spiral(q-.001))*28,spiral(q),breadth(a),breadth(q))
   b.Color=ColorSequence.new(aqua:Lerp(white,.33))
   b.Brightness=1.85 b.TextureLength=2.7*scale b:SetTextureOffset((t*1.08)%1)
   b.Transparency=NumberSequence.new(1-sat(.76*power))
  end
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
 if i==9 then r.sakura(t,unit,hit,charge,view,place) end
 if i==8 then
  if not r.breakers then r.breakers=makeBreakers(r) end
  r.breakers(t,unit,hit,charge,view)
 end
 if i==6 then r.crossfire(view,unit,t,hit,charge) end
 if i==7 and r.show.G and r.power*r.detail>0 then r.updateHeat(t,r.hue) end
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
   local a=2*pi*j/24+.072*sin(j*6.92+t*.53)+.105*f
   local radius=4.35+.23*cos(j*3.1)+.36*f
   local lift=j%3==0 and 1.26 or .49
   local high=.13+f*lift
   p.world=r.pos+V(cos(a)*radius,high,sin(a)*radius)*unit*r.size
   depth=0
   w=3.08+.68*f+.34*sin(j*4)
   h=1.44+lift*.57+.88*f
   rot=14*sin(j*8)+22*(f-.5)*(j%2==0 and 1 or -1)
   g.Brightness=1.58
   img.ImageColor3=r.color:Lerp(C(15,1,6),j%4==0 and .85 or .07)
   opacity=sin(pi*f)^.82*(.58+.17*sin(j*4+t*.84)+.13*hit)*r.density
  elseif kind=="mantle" then
   if r.show.D and r.power*r.detail>0 then r.flowInk(t) end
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
 for j,b in r.lines do
  b.Enabled=r.show[layerKeys[r.beamParts[j]]] and not (r.anime or (r.motifCast and (i==2 or i==3) and hit<.05))
  if not b.Enabled then continue end
  local a=j*2.4+t
  local u,v,w,q=point(0,0),point(0,0),.05,0
  if i==6 then
   -- Two coincident paths per limb, a white filament and a diffuse blue fringe.
   local k=(j-1)%48
   local limb=math.floor(k/12)+1
   local n=k%12
   local hind=limb<=2
   local bones=r.skins[1].bones
   local joint=bones[({17,20,9,11})[limb]].TransformedWorldCFrame.Position
   local tip=hind and bones[limb==1 and 18 or 21].TransformedWorldCFrame.Position or joint-V(0,.61,0)*unit
   local tick=math.floor(t*10+limb*.32)
   local function arc(m)
    local f=m/12
    local angle=8.75*f+limb*2.7+t*4.85+.24*sin(m*4+tick)
    local radius=((hind and .64 or .40)+.12*sin(tick*3+m*11)+hit*.1)*unit*r.size
    return joint:Lerp(tip,f)+V(cos(angle)*radius,unit*(.46-.69*f+.12*sin(tick+m*4)),sin(angle)*radius)
   end
   local pulse=.63+.52*sin(limb*1.7+t*7)^2+hit*.72
   local thick=(j>48 and .15 or .041)*pulse*unit*r.size*r.detail
   b.Width0=thick*(1+.5*sin(n*3+tick)) b.Width1=thick*(1+.5*sin((n+1)*3+tick))
   b.Attachment0.Position=arc(n)-r.pos b.Attachment1.Position=arc(n+1)-r.pos
   continue
  elseif i==7 then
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
-- Use Eventide’s shared emitter template for floor mist.
if slot~=1 then rigs[1]={root=new("Folder",container),color=colors[1],magnification=1} end
local animeStep=ANIME.setup({rigs=rigs,new=new,C=C,V=V,masks=masks,Assets=Assets,white=white})

if slot~=1 then
 rigs[slot].template=rigs[1]
 rigs[1]=nil
end
local purpleFloor=slot==1 and rigs[1].floor or rigs[slot].template.floor
if purpleFloor then
 for i,r in rigs do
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
  for _,source in purpleFloor.part:GetChildren() do
   local template=source:IsA("Attachment") and source:FindFirstChildOfClass("ParticleEmitter")
   if template then
    local at=source
    if i~=1 then
     at=source:Clone()
     at.Position=source.Position*scale*(i==7 and 1.16 or 1)+V(0,.05,0)
     at.Parent=r.root
    end
    local e=at:FindFirstChildOfClass("ParticleEmitter")
    e.Name="FloorSmoke"
    if i~=1 then
     e.Color=ColorSequence.new(r.color:Lerp(white,.27),r.color)
     e.Acceleration=template.Acceleration*scale
     e.Speed=NumberRange.new(.5*scale,1.2*scale)
    end
    if (i==3 or i==6) and #r.groundSmoke%2==0 then
     e.TextureContent=#r.groundSmoke%4==0 and mask("umbra") or mask("umbra2")
     e.RotSpeed=NumberRange.new(-38,38)
    end
    if i==4 or i==8 then e.LightEmission=i==4 and .57 or .53 end
    table.insert(r.groundSmoke,{emitter=e,brightness=i==6 and 1.65 or i==3 and .74 or i==7 and 1.25 or i==4 and .96 or i==9 and 1.15 or i==8 and .84 or 2,offset=at.Position,scale=scale,color=e.Color})
   end
  end
  tuneGround(r)
 end
end

local r=rigs[slot]
if r.template then r.template.root:Destroy() r.template=nil end
r.cast=0
return function(dt,feet,forward)
 camera=workspace.CurrentCamera
 r.pos=feet
 root.Position=feet
 r.basis=CFrame.lookAt(feet,feet+forward)*CFrame.Angles(0,math.pi/2,0)
 for k,b in bones do b.CFrame=r.basis.Rotation*cf3(V(table.unpack(pose[k]))*scale) end
 motion(slot,r,dt)
 if r.soft then animeStep(slot,r,dt) end
end
end
return build
