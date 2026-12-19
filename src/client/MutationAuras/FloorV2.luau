-- FloorV2: aura floors from the owner's floor reference sheet v2 (2026-12-17). ROBLOX APPROACH = drawn in code at runtime
-- (EditableImage) + engine beams/particles for the rising parts. Same recipes as Gauntlet2/blender/blender_floors_v4.py.
-- LOOK STUDY ONLY: runtime-drawn art is not shippable (repo rule: final art from Blender or the owner).
local M={}
local noise,sqrt,exp,sin,cos,atan2,abs,clamp,pi,max,min,floor=math.noise,math.sqrt,math.exp,math.sin,math.cos,math.atan2,math.abs,math.clamp,math.pi,math.max,math.min,math.floor
local NAMES={"purple","gold","red","green"}
local N=512

local function fbm(x,y,z,oct)
 local s,a,f=0,.5,1
 for _=1,oct do s+=a*noise(x*f,y*f,z*f) a*=.5 f*=2.03 end
 return s+.5
end
local function g(v,w) local d=v/w return exp(-d*d) end
local function stroke(v,core,glow,amt) return g(v,core)+amt*g(v,glow) end
local function mr(v,a,b,c,d) return c+(d-c)*clamp((v-a)/(b-a),0,1) end
-- seamless polar noise with domain warp (Blender noise 'distortion')
local function pnoise(ux,uy,r,k,kr,s,dist,seed,oct)
 local px,py,pz=ux*k*s,uy*k*s,r*kr*s
 local o=(fbm(px+5.2,py+1.3,pz+seed*3.7,3)-.5)*dist
 return fbm(px+o,py-o,pz+seed+o*.5,oct or 5)
end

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

local FIELD={}
FIELD.purple=function(x,y,r,a,ux,uy)
 local streak=pnoise(ux,uy,r,1.3,13,1,1.1,2)
 local curls=pnoise(ux,uy,r,2,8,1.6,1.5,9)
 local env=mr(sin(2*a+3*r),-.6,1,.25,1)
 local wisps=(mr(streak,.5,.7,0,1)+.6*mr(curls,.56,.74,0,1))*g(r-.72,.2)*env*1.3
 local function roff(cx,cy) local dx,dy=x-cx,y-cy return sqrt(dx*dx+dy*dy) end
 local lines=stroke(roff(.04,-.03)-.7,.006,.035,.5)+stroke(roff(-.05,.04)-.76,.005,.03,.4)*mr(sin(a+1),0,.6,0,1)
 return .75*wisps+1.5*lines,max(.75*wisps,min(lines,1))
end
FIELD.gold=function(x,y,r,a,ux,uy,at)
 local function roff(cx,cy) local dx,dy=x-cx,y-cy return sqrt(dx*dx+dy*dy) end
 local rings=stroke(r-.84,.005,.025,.45)+stroke(roff(.02,.04)-.68,.005,.025,.45)+.8*stroke(roff(-.02,0)-.5,.005,.02,.4)
 local ax,ay=abs(x),abs(y)
 local cross=g(y,.006)*exp(-1.6*ax)+g(x,.006)*exp(-1.6*ay)+.35*(g(y,.035)*exp(-3*ax)+g(x,.035)*exp(-3*ay))
 local rays=max(cos(8*a),0)^300*exp(-3.5*r)
 local centre=3*g(r,.025)+.7*g(r,.13)
 local dots=0
 for _,rr in {.84,.68,.5} do
  for _,p in {{rr,0},{-rr,0},{0,rr},{0,-rr}} do local dx,dy=x-p[1],y-p[2] dots+=1.6*g(sqrt(dx*dx+dy*dy),.014) end
 end
 local arcs=stroke(r-.95,.005,.02,.3)*mr(at,.27,.3,0,1)*mr(at,.4,.43,1,0)
 local smoke=mr(pnoise(ux,uy,r,2.5,5,1.2,.8,3),.45,.75,0,1)*g(r-.8,.22)*mr(at,.02,.08,0,1)*mr(at,.18,.26,1,0)
 local glow=.35*g(r,.45)
 local lines=rings+cross+rays+arcs
 return 1.4*lines+dots+centre+.9*smoke+glow,max(min(lines+dots+centre,1),.7*smoke,1.2*glow)
end
FIELD.red=function(x,y,r,a,ux,uy)
 local flame=pnoise(ux,uy,r,1.6,11,1,1.5,7)
 local env=mr(sin(2*a+.8),-.6,1,.3,1)
 local tongues=mr(flame,.5,.7,0,1)*g(r-.76,.2)*env*1.3
 local wob=(fbm(x*2,y*2,1.3,2)-.5)*.06
 local line=stroke(r+wob-.74,.005,.03,.45)*mr(fbm(x*3,y*3,4.1,2),.38,.55,.15,1)
 return 1.05*tongues+1.5*line,max(.8*tongues,min(line,1))
end
FIELD.green=function(x,y,r,a,ux,uy)
 local function roff(cx,cy) local dx,dy=x-cx,y-cy return sqrt(dx*dx+dy*dy) end
 local rings=stroke(r-.8,.005,.035,.5)+stroke(roff(.03,.03)-.73,.005,.03,.45)
 local pts=0
 for _,p in {{0,.8},{0,-.8},{.8,0},{-.8,0}} do
  local dx,dy=x-p[1],y-p[2]
  pts+=2*g(sqrt(dx*dx+dy*dy),.015)+g(dy,.005)*g(dx,.08)+g(dx,.005)*g(dy,.06)
 end
 local haze=mr(fbm(x*1.5,y*1.5,5.2,4),.4,.7,0,1)*g(r-.78,.18)
 return 1.3*rings+pts+.6*haze,max(min(rings+pts,1),.4*haze)
end

-- box-blur glow on a downsampled copy (bloom baked into the sprite, like the Blender version)
local function glowAdd(R,G,B,f,radius,w)
 local n=N//f
 local dr,dg,db={}, {}, {}
 for j=0,n-1 do for i=0,n-1 do
  local sr,sg,sb=0,0,0
  for yy=0,f-1 do local row=(j*f+yy)*N for xx=0,f-1 do local k=row+i*f+xx+1 sr+=R[k] sg+=G[k] sb+=B[k] end end
  local k=j*n+i+1 local q=f*f dr[k],dg[k],db[k]=sr/q,sg/q,sb/q
 end end
 for _=1,3 do
  for _,arr in {dr,dg,db} do
   local tmp={}
   for j=0,n-1 do for i=0,n-1 do local s,c=0,0 for d=-radius,radius do local ii=i+d if ii>=0 and ii<n then s+=arr[j*n+ii+1] c+=1 end end tmp[j*n+i+1]=s/c end end
   for j=0,n-1 do for i=0,n-1 do local s,c=0,0 for d=-radius,radius do local jj=j+d if jj>=0 and jj<n then s+=tmp[jj*n+i+1] c+=1 end end arr[j*n+i+1]=s/c end end
  end
  task.wait()
 end
 for y=0,N-1 do
  local fy=clamp((y+.5)/f-.5,0,n-1) local j0=floor(fy) local j1=min(j0+1,n-1) local ty=fy-j0
  for x=0,N-1 do
   local fx=clamp((x+.5)/f-.5,0,n-1) local i0=floor(fx) local i1=min(i0+1,n-1) local tx=fx-i0
   local a,b,c,d=j0*n+i0+1,j0*n+i1+1,j1*n+i0+1,j1*n+i1+1
   local k=y*N+x+1
   local function bl(arr) return (arr[a]*(1-tx)+arr[b]*tx)*(1-ty)+(arr[c]*(1-tx)+arr[d]*tx)*ty end
   R[k]+=bl(dr)*w G[k]+=bl(dg)*w B[k]+=bl(db)*w
  end
  if y%64==0 then task.wait() end
 end
end

function M.image(Assets,i)
 local name=NAMES[i]
 local field,st=FIELD[name],RAMP[name]
 local R,G,B,A={},{},{},{}
 for y=0,N-1 do
  local v=-((y+.5)/N*2-1)
  for x=0,N-1 do
   local u=(x+.5)/N*2-1
   local r=sqrt(u*u+v*v)
   local k=y*N+x+1
   if r>1 then R[k],G[k],B[k],A[k]=0,0,0,0 else
    local a=atan2(v,u)
    local rr=r+1e-4
    local I,al=field(u,v,r,a,u/rr,v/rr,(a/(2*pi))%1)
    al=clamp(al,0,1)*mr(r,.93,1,1,0)
    local cr,cg,cb=ramp(st,clamp(I*.5,0,1))
    R[k],G[k],B[k],A[k]=cr/255*al,cg/255*al,cb/255*al,al
   end
  end
  if y%16==0 then task.wait() end
 end
 glowAdd(R,G,B,4,3,.35)
 glowAdd(R,G,B,8,4,.3)
 local im=assert(Assets:CreateEditableImage({Size=Vector2.new(N,N)}))
 local buf=buffer.create(N*N*4)
 for k=1,N*N do
  -- round mask: glow must not fill the square corners (they showed as a dark plate)
  local px,py=((k-1)%N+.5)/N*2-1,((k-1)//N+.5)/N*2-1
  local edge=mr(sqrt(px*px+py*py),.9,1,1,0)
  R[k]*=edge G[k]*=edge B[k]*=edge A[k]*=edge
  local al=max(min(max(R[k],G[k],B[k]),1),A[k])
  if al<.02 then al=0 end
  local inv=al>1e-4 and 1/al or 0
  local cr,cg,cb=min(R[k]*inv,1),min(G[k]*inv,1),min(B[k]*inv,1)
  buffer.writeu32(buf,(k-1)*4,floor(cr*255)+256*floor(cg*255)+65536*floor(cb*255)+16777216*floor(al*255))
 end
 im:WritePixelsBuffer(Vector2.zero,Vector2.new(N,N),buf)
 return Content.fromObject(im)
end

-- rising parts with engine objects; returns an update(t) function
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
  for k=1,20 do
   local a=rng:NextNumber(0,2*pi)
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
  for k=1,8 do
   local a=k/8*2*pi
   local at=new("Attachment",part,{Position=V(math.cos(a)*R,.1,math.sin(a)*R)})
   new("ParticleEmitter",at,{TextureContent=masks.mist,LightEmission=.8,LightInfluence=0,Brightness=2,Rate=4,
    Lifetime=NumberRange.new(1,1.6),Speed=NumberRange.new(.5,1.2),EmissionDirection=Enum.NormalId.Top,SpreadAngle=Vector2.new(60,60),
    Acceleration=V(math.sin(a)*1.5,.8,-math.cos(a)*1.5),Drag=.6,Size=NS({KP(0,.8*s),KP(1,2.2*s)}),Transparency=NS({KP(0,1),KP(.25,.45),KP(1,1)}),
    Color=ColorSequence.new(col(.6),col(.3)),Rotation=NumberRange.new(0,360),RotSpeed=NumberRange.new(-30,30)})
  end
 end
 return function(tm) for _,f in upd do f(tm) end end
end

return M
