local atlas=require(script.Parent.Textures)
local M={}
local noise,sqrt,exp,sin,cos,atan2,abs,clamp,pi,max,min,floor=math.noise,math.sqrt,math.exp,math.sin,math.cos,math.atan2,math.abs,math.clamp,math.pi,math.max,math.min,math.floor
local NAMES={"purple","gold","red","green"}
local RAMP={
 purple={{0,{40,8,70}},{.3,{120,30,200}},{.6,{200,80,255}},{.85,{240,170,255}},{1,{255,240,255}}},
 gold={{0,{120,55,0}},{.3,{235,140,10}},{.6,{255,200,40}},{.85,{255,235,140}},{1,{255,252,235}}},
 red={{0,{70,0,4}},{.35,{190,10,16}},{.7,{255,40,30}},{1,{255,140,90}}},
 green={{0,{10,70,10}},{.3,{50,180,20}},{.6,{120,255,40}},{.85,{200,255,140}},{1,{245,255,235}}},
}
M.RAMP=RAMP
local function ramp(st,t)
 for k=2,#st do
  if t<=st[k][1] then
   local a,b=st[k-1],st[k] local u=(t-a[1])/(b[1]-a[1])
   return a[2][1]+(b[2][1]-a[2][1])*u,a[2][2]+(b[2][2]-a[2][2])*u,a[2][3]+(b[2][3]-a[2][3])*u
  end
 end
 local c=st[#st][2] return c[1],c[2],c[3]
end
function M.image() return atlas.Violet end
function M.rising(i,part,s,new,masks)
 local name=NAMES[i]
 local V,C=Vector3.new,Color3.fromRGB
 local NS,KP=NumberSequence.new,NumberSequenceKeypoint.new
 local R=4.2*s
 local rng=Random.new(i*17)
 local st=RAMP[name]
 local function col(t) local r,g2,b=ramp(st,t) return C(r,g2,b) end
 local upd={}
 local function beam(p0,p1,w0,w1,c0,c1,tr,curve0,curve1)
  local a0=new("Attachment",part,{Position=p0}) local a1=new("Attachment",part,{Position=p1})
  return new("Beam",part,{Attachment0=a0,Attachment1=a1,FaceCamera=true,LightEmission=1,LightInfluence=0,Brightness=3,Segments=curve0 and 24 or 2,
   Width0=w0,Width1=w1,Color=ColorSequence.new(c0,c1),Transparency=tr,CurveSize0=curve0 or 0,CurveSize1=curve1 or 0})
 end
 if name=="gold" then
  -- fan of light rays bursting up from the centre
  for k=1,22 do
   local t=math.rad(rng:NextNumber(-1,1)*rng:NextNumber(0,1)*55)
   local len=rng:NextNumber(1.6,6.5)*s
   local b=beam(V(0,.05,0),V(math.sin(t)*len,math.cos(t)*len,rng:NextNumber(-.3,.3)),rng:NextNumber(.04,.11)*s,.01,col(.75),col(.35),
    NS({KP(0,.2),KP(.5,.6),KP(1,1)}))
   table.insert(upd,function(tm) b.Brightness=1.4+.8*sin(tm*3+k) end)
  end
 elseif name=="green" then
  -- thin vertical light pillars with bright tips that travel up
  for k=1,11 do
   local a=(k+rng:NextNumber(-.28,.28))*2*pi/11
   local rr=({R*.8/.8,R*.73/.8,rng:NextNumber(.3,1.05)*R})[rng:NextInteger(1,3)]
   local h=rng:NextNumber(1.5,7)*s
   local p=V(math.cos(a)*rr,0,math.sin(a)*rr)
   beam(p,p+V(0,h,0),.1*s,.06*s,col(.8),col(.6),NS({KP(0,.6),KP(.08,.1),KP(.6,.5),KP(1,1)}))
   local tip=new("BillboardGui",part,{Size=UDim2.fromScale(.55*s,.55*s),LightInfluence=0,Brightness=4,AlwaysOnTop=false,StudsOffset=p})
   new("ImageLabel",tip,{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,ImageContent=masks.star,ImageColor3=col(.9)})
   local ph=rng:NextNumber()
   table.insert(upd,function(tm) local f=(tm*.25+ph)%1 tip.StudsOffset=p+V(0,h*(.15+.75*f),0) end)
  end
 elseif name=="red" then
  -- flames licking up along the ring, streaking diagonally
  for k=1,12 do
   local a=k/12*2*pi
   local at=new("Attachment",part,{Position=V(math.cos(a)*R,.1,math.sin(a)*R)})
   new("ParticleEmitter",at,{TextureContent=masks.fire,LightEmission=1,LightInfluence=0,Brightness=3,Rate=9,Squash=NS(1.6),
    Lifetime=NumberRange.new(.35,.65),Speed=NumberRange.new(1.5,3),EmissionDirection=Enum.NormalId.Top,SpreadAngle=Vector2.new(15,15),
    Acceleration=V(-4,3,0),Drag=.5,Size=NS({KP(0,.3*s),KP(.4,.6*s),KP(1,.1*s)}),Transparency=NS({KP(0,.5),KP(.3,.25),KP(1,1)}),
    Color=ColorSequence.new(col(.85),col(.3)),Rotation=NumberRange.new(0,360),RotSpeed=NumberRange.new(-60,60)})
  end
 elseif name=="purple" then
  -- bright arc sweeping up out of the ring + purple smoke drifting off the ring sides
  beam(V(-R,.1,0),V(R*.95,R*.9,-R*.2),.12*s,.02*s,col(1),col(.8),NS({KP(0,.6),KP(.15,0),KP(.85,0),KP(1,1)}),-R*.9,-R*.5)
  beam(V(-R,.1,0),V(R*.95,R*.9,-R*.2),.7*s,.15*s,col(.6),col(.5),NS({KP(0,.9),KP(.2,.7),KP(.85,.7),KP(1,1)}),-R*.9,-R*.5)
  M.mist(part,s,new,masks,col)
 end
 return function(tm) for _,f in upd do f(tm) end end
end

-- Build the shared ground mist directly on the destination rig.
function M.mist(part,s,new,masks,col)
 local V,NS,KP=Vector3.new,NumberSequence.new,NumberSequenceKeypoint.new
 local R=4.2*s
 local anchors={}
  for k=1,8 do
   local a=k/8*2*pi
   local at=new("Attachment",part,{Position=V(math.cos(a)*R,.1,math.sin(a)*R)})
   anchors[k]=at
   new("ParticleEmitter",at,{TextureContent=masks.mist,LightEmission=.8,LightInfluence=0,Brightness=2,Rate=4,
    Lifetime=NumberRange.new(1,1.6),Speed=NumberRange.new(.5,1.2),EmissionDirection=Enum.NormalId.Top,SpreadAngle=Vector2.new(60,60),
    Acceleration=V(math.sin(a)*1.5,.8,-math.cos(a)*1.5),Drag=.6,Size=NS({KP(0,.8*s),KP(1,2.2*s)}),Transparency=NS({KP(0,1),KP(.25,.45),KP(1,1)}),
    Color=ColorSequence.new(col(.6),col(.3)),Rotation=NumberRange.new(0,360),RotSpeed=NumberRange.new(-30,30)})
  end
 return anchors
end

return M
