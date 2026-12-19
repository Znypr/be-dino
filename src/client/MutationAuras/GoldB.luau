-- GoldB G5 (2026-12-17): gold aura, rendering pass on top of the G4 shapes (G4 kept as GoldB_G4).
-- Code-drawn shapes (lab) + Blender texture layers (ReplicatedStorage.GoldTex, streamed for the lab; uploaded later).
local M={}
local noise,sqrt,exp,sin,cos,atan2,abs,clamp,pi,max,min,floor=math.noise,math.sqrt,math.exp,math.sin,math.cos,math.atan2,math.abs,math.clamp,math.pi,math.max,math.min,math.floor
local N=512
local function knob(_,d) return d end
local function layer() return false end

local function fbm(x,y,z,oct) local s,a,f=0,.5,1 for _=1,oct do s+=a*noise(x*f,y*f,z*f) a*=.5 f*=2.03 end return s+.5 end
local function g(v,w) local d=v/w return exp(-d*d) end
local function stroke(v,core,glow,amt) return g(v,core)+amt*g(v,glow) end
local function mr(v,a,b,c,d) return c+(d-c)*clamp((v-a)/(b-a),0,1) end
local function star(x,y,px,py,len,w)
 local dx,dy=x-px,y-py
 return g(dy,w)*exp(-abs(dx)/len)+g(dx,w)*exp(-abs(dy)/len)+1.6*g(sqrt(dx*dx+dy*dy),w*3)
end
-- localized hot spots along a ring (instead of uniformly bright rings)
local function hot(a,seed) return mr(fbm(cos(a)*1.8,sin(a)*1.8,seed,2),.36,.68,.4,1.45) end

local RAMP={{0,{110,50,0}},{.3,{230,135,10}},{.6,{255,195,45}},{.85,{255,232,140}},{1,{255,252,236}}}
local function ramp(t)
 for k=2,#RAMP do if t<=RAMP[k][1] then local a,b=RAMP[k-1],RAMP[k] local u=(t-a[1])/(b[1]-a[1])
  return a[2][1]+(b[2][1]-a[2][1])*u,a[2][2]+(b[2][2]-a[2][2])*u,a[2][3]+(b[2][3]-a[2][3])*u end end
 local c=RAMP[#RAMP][2] return c[1],c[2],c[3]
end

-- ===== BOTTOM: floor disc =====
local function floorField(x,y,r,a)
 local ticks=max(cos(72*a),0)^24*g(r-.775,.022)
 local rings=(.8*stroke(r-.6,.004,.02,.4))*hot(a,1.1)+(stroke(r-.74,.0045,.022,.45)+.9*ticks)*hot(a+2,2.3)+.8*stroke(r-.8,.0035,.016,.35)*hot(a,3.7)
  +.6*stroke(r-.9,.004,.02,.3)*mr(sin(4*a+.4),-.3,.25,0,1)
 local lines=(g(x,.004)*mr(abs(y),.55,.7,0,1)+g(y,.004)*mr(abs(x),.55,.7,0,1))*.8
 local lit=rings+lines
 return 1.35*lit,min(lit*1.1,1)
end

-- ===== TOP: upright dial =====
local function dialField(x,y,r,a)
 local h=hot(a,5.1)
 local ring=(1.3*stroke(r-.86,.006,.026,.5)+.9*stroke(r-.79,.004,.02,.4)+.9*max(cos(90*a),0)^20*g(r-.825,.022)+.12*g(r-.825,.04))*h
  +.5*stroke(r-.7,.003,.015,.3)*mr(sin(3*a),-.2,.4,0,1)
 local st=2.4*star(x,y,0,.88,.3,.007)+star(x,y,0,-.88,.1,.005)+star(x,y,.88,0,.12,.005)+star(x,y,-.88,0,.12,.005)
 local d=.88/sqrt(2)
 for _,p in {{d,d},{-d,d},{d,-d},{-d,-d}} do st+=.7*star(x,y,p[1],p[2],.07,.004) end
 local lit=ring+st
 return 1.3*lit,min(lit*.9,1)
end

-- ===== TOP: tapered ribbon: thin at both ends, a hot head near the front =====
local function ribbonField(x,y,r,a)
 local u=(a+.3)%(2*pi) -- visible arc u in (0, pi*1.25)
 local env=max(sin(u*.8),0)^1.4
 local head=g(u-2.6,.35)
 local w=.002+.016*env+.006*head
 local lit=stroke(r-.86,w,w*3.5,.45)*(env*.8+1.6*head)*mr(u,0,.3,0,1)*mr(u,3.6,3.9,1,0)
 return 1.5*lit,min(lit,1)
end

-- ===== TOP: light pillar card: G5 = much weaker, gold body, small white core =====
local function pillarField(u,v)
 local t=(v+1)/2
 local x=u/(1-.4*t)
 local fade=mr(t,.15,1,1,0)^1.6
 local core=g(x,.03)
 local body=g(x,.22)
 local streak=mr(fbm(x*30,t*.6,3.3,2),.5,.72,0,1)*g(x,.42)*mr(fbm(x*21,t*2.5,8.1,2),.3,.6,.25,1)
 local base=.9*g(t,.05)*g(u,.4)+.35*g(t,.14)*g(u,.25)
 local I=(.9*core*mr(t,0,.6,1,.3)+.5*body+.85*streak)*fade+base
 return I,min(I*.6,1)
end

local function glowAdd(R,G,B,f,radius,w)
 local n=N//f local dr,dg,db={},{},{}
 for j=0,n-1 do for i=0,n-1 do local sr,sg,sb=0,0,0
  for yy=0,f-1 do local row=(j*f+yy)*N for xx=0,f-1 do local k=row+i*f+xx+1 sr+=R[k] sg+=G[k] sb+=B[k] end end
  local k=j*n+i+1 local q=f*f dr[k],dg[k],db[k]=sr/q,sg/q,sb/q end end
 for _=1,3 do for _,arr in {dr,dg,db} do local tmp={}
  for j=0,n-1 do for i=0,n-1 do local s,c=0,0 for d=-radius,radius do local ii=i+d if ii>=0 and ii<n then s+=arr[j*n+ii+1] c+=1 end end tmp[j*n+i+1]=s/c end end
  for j=0,n-1 do for i=0,n-1 do local s,c=0,0 for d=-radius,radius do local jj=j+d if jj>=0 and jj<n then s+=tmp[jj*n+i+1] c+=1 end end arr[j*n+i+1]=s/c end end
 end task.wait() end
 for y=0,N-1 do
  local fy=clamp((y+.5)/f-.5,0,n-1) local j0=floor(fy) local j1=min(j0+1,n-1) local ty=fy-j0
  for x=0,N-1 do
   local fx=clamp((x+.5)/f-.5,0,n-1) local i0=floor(fx) local i1=min(i0+1,n-1) local tx=fx-i0
   local a,b,c,d=j0*n+i0+1,j0*n+i1+1,j1*n+i0+1,j1*n+i1+1 local k=y*N+x+1
   local function bl(arr) return (arr[a]*(1-tx)+arr[b]*tx)*(1-ty)+(arr[c]*(1-tx)+arr[d]*tx)*ty end
   R[k]+=bl(dr)*w G[k]+=bl(dg)*w B[k]+=bl(db)*w
  end
  if y%64==0 then task.wait() end
 end
end

local cache={}
local function render(Assets,key,field,rect)
 if cache[key] then return cache[key] end
 local R,G,B,A={},{},{},{}
 for y=0,N-1 do
  local v=-((y+.5)/N*2-1)
  for x=0,N-1 do
   local u=(x+.5)/N*2-1 local r=sqrt(u*u+v*v) local k=y*N+x+1
   if r>1 and not rect then R[k],G[k],B[k],A[k]=0,0,0,0 else
    local I,al
    if rect then I,al=field(u,v) else I,al=field(u,v,r,atan2(v,u)) end
    al=clamp(al,0,1)
    local cr,cg,cb=ramp(clamp(I*.5,0,1))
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
  local px,py=((k-1)%N+.5)/N*2-1,((k-1)//N+.5)/N*2-1
  local edge=rect and mr(abs(px),.9,1,1,0)*mr(abs(py),.94,1,1,0) or mr(sqrt(px*px+py*py),.92,1,1,0)
  R[k]*=edge G[k]*=edge B[k]*=edge A[k]*=edge
  local al=max(min(max(R[k],G[k],B[k]),1),A[k]) if al<.02 then al=0 end
  local inv=al>1e-4 and 1/al or 0
  buffer.writeu32(buf,(k-1)*4,floor(min(R[k]*inv,1)*255)+256*floor(min(G[k]*inv,1)*255)+65536*floor(min(B[k]*inv,1)*255)+16777216*floor(al*255))
 end
 im:WritePixelsBuffer(Vector2.zero,Vector2.new(N,N),buf)
 cache[key]=Content.fromObject(im)
 return cache[key]
end

-- Blender layer textures (lab: base64 RGBA in ReplicatedStorage.GoldTex; final game: uploaded asset ids)
local TINT={gold={{255,165,28},{255,250,228}},teal={{40,215,200},{215,255,250}},fill={{235,135,20},{255,190,60}}}
local function texture(Assets,name)
 if not name:find("^dial_") then return Content.fromUri("rbxasset://textures/particles/sparkles_main.dds") end
 local key="tex_"..name
 if cache[key] then return cache[key] end
 local w,h,ch=1024,1024,1
 local codec=game:GetService("EncodingService")
 local raw=codec:DecompressBuffer(codec:Base64Decode(buffer.fromstring(require(script.Parent[name]))),Enum.CompressionAlgorithm.Zstd)
 local buf=raw
 if ch==1 then
  -- intensity map -> RGBA: alpha = intensity, colour = tint ramp (body colour, white-hot at the top)
  local tint=TINT[name:find("teal") and "teal" or name:find("fill") and "fill" or "gold"]
  buf=buffer.create(w*h*4)
  for k=0,w*h-1 do
   local I=buffer.readu8(raw,k)/255
   local hh=clamp((I-.55)/.45,0,1)
   local cr=tint[1][1]+(tint[2][1]-tint[1][1])*hh
   local cg=tint[1][2]+(tint[2][2]-tint[1][2])*hh
   local cb=tint[1][3]+(tint[2][3]-tint[1][3])*hh
   buffer.writeu32(buf,k*4,floor(cr)+256*floor(cg)+65536*floor(cb)+16777216*floor(min(I*1.15,1)*255))
   if k%262144==0 then task.wait() end
  end
 end
 local im=assert(Assets:CreateEditableImage({Size=Vector2.new(w,h)}))
 im:WritePixelsBuffer(Vector2.zero,Vector2.new(w,h),buf)
 cache[key]=Content.fromObject(im)
 return cache[key]
end

M.texture=texture

function M.image(Assets,i)
 M.assets=Assets
 return render(Assets,"floor",floorField)
end

function M.rising(i,part,s,new,masks)
 local V,C=Vector3.new,Color3.fromRGB
 local NS,KP=NumberSequence.new,NumberSequenceKeypoint.new
 local S=part.Size.X
 local R=S*.45
 local rng=Random.new(29)
 local upd={}
 local Assets=M.assets
 local cam=workspace.CurrentCamera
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
 local pil,psg=card("GoldPillar",V(pw,top,.05),Enum.NormalId.Front,40,1.5,render(Assets,"pillar",pillarField,true))
 -- G6 celestial dial: 2048-master layers, each rotating on its own; card is 2x the ring radius so flares can reach out
 local dialR=R*.7875
 local dial,dsg,dimg=card("GoldDial",V(4*dialR,4*dialR,.05),Enum.NormalId.Front,30,2.4,texture(Assets,"dial_flares"))
 local function dlayer(name,z) return new("ImageLabel",dsg,{Name=name,AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromScale(.5,.5),BackgroundTransparency=1,ZIndex=z,ImageContent=texture(Assets,name)}) end

 local dInner=dlayer("dial_inner",2)
 local dOuter=dlayer("dial_outer",3)

 local ribR=R*1.25
 local rib,rsg,rimg=card("GoldRibbon",V(2*ribR,.05,2*ribR),Enum.NormalId.Top,50,2.2,render(Assets,"ribbon",ribbonField))
 -- ===== Blender layers =====
 local fsg=part:FindFirstChildWhichIsA("SurfaceGui")
 local fbright=fsg and fsg.Brightness or 4.5
 local vort=fsg and new("ImageLabel",fsg,{Name="Vortex",AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromScale(.78,.78),BackgroundTransparency=1,ZIndex=2,ImageContent=texture(Assets,"vortex")})
 local hazeF=fsg and new("ImageLabel",fsg,{Name="Haze",AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromScale(1,1),BackgroundTransparency=1,ZIndex=0,ImageTransparency=.15,ImageContent=texture(Assets,"haze")})
 local hz,hsg,himg=card("GoldHaze",V(2.8*R,2.6*R,.05),Enum.NormalId.Front,24,1.3,texture(Assets,"haze"))
 local starTex=texture(Assets,"star")
 local stars={}
 local function starBB(pos,size,ph,onDial)
  local bb=new("BillboardGui",onDial and dial or part,{Size=UDim2.fromScale(size,size),LightInfluence=0,Brightness=2.5,StudsOffset=pos})
  local il=new("ImageLabel",bb,{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,ImageContent=starTex})
  table.insert(stars,{bb=bb,il=il,size=size,ph=ph})
 end
 for k,p in {{0,.86},{0,-.86},{.86,0},{-.86,0}} do starBB(V(p[1]*S/2,.1,-p[2]*S/2),.34*R,k*1.7) end
 starBB(V(0,dialR*.94,0),.55*R,.4,true)
 starBB(V(0,.15,0),.3*R,2.2)
 -- energy dust (built-in sparkle texture, tiny, slow)
 local dust=new("ParticleEmitter",part,{Texture="rbxasset://textures/particles/sparkles_main.dds",LightEmission=1,LightInfluence=0,Brightness=4,Rate=30,
  Shape=Enum.ParticleEmitterShape.Disc,ShapeStyle=Enum.ParticleEmitterShapeStyle.Volume,ShapeInOut=Enum.ParticleEmitterShapeInOut.Outward,Lifetime=NumberRange.new(1.8,3.2),Speed=NumberRange.new(.8,2.2),
  EmissionDirection=Enum.NormalId.Top,Acceleration=V(0,.5,0),Drag=.5,Size=NS({KP(0,0),KP(.15,.06*R),KP(.8,.04*R),KP(1,0)}),
  Transparency=NS({KP(0,.1),KP(.7,.4),KP(1,1)}),Color=ColorSequence.new(C(255,236,160),C(255,175,45)),RotSpeed=NumberRange.new(-90,90)})
 -- golden rim + ground light: ONE light, behind and above the dino
 local rimAt=new("Attachment",part,{Position=V(0,R*.55,-R*.55)})
 local rim=new("PointLight",rimAt,{Color=C(255,190,70),Range=R*2.2,Brightness=2.2,Shadows=false})
 part.Destroying:Connect(function() dial:Destroy() rib:Destroy() pil:Destroy() hz:Destroy() end)



 local last=os.clock()
 table.insert(upd,function(t)
  local dt=math.min(os.clock()-last,.1) last=os.clock()
  burst=max(burst-dt/1.4,0)
  local b=burst>0 and (burst>.82 and (1-burst)/.18 or burst/.82)^1.5 or 0 -- fast rise, slower fall
  local K=knob("AuraK",.85)*(1+2.4*b)
  -- view: fade upright/orbit parts when looking down so they don't dominate the top view
  local pitch=-cam.CFrame.LookVector.Y
  local topFade=mr(pitch,.55,.85,0,1)
  -- layers
  if vort then vort.Visible=layer("Vortex") vort.Rotation=(t*9)%360 end
  if hazeF then hazeF.Visible=layer("Haze") hazeF.Rotation=(-t*3)%360 end
  hsg.Enabled=layer("Haze") himg.ImageTransparency=.25+.7*topFade himg.Rotation=(t*4)%360
  for k,st in stars do
   st.bb.Enabled=layer("Star")
   local tw=.75+.35*max(sin(t*1.7+st.ph),0)^3
   local sz=st.size*tw*(1+.8*b) st.bb.Size=UDim2.fromScale(sz,sz)
   st.bb.Brightness=2.5*tw*K
  end
  dust.Enabled=layer("Dust") dust.Rate=22*(1+3*b)
  rim.Enabled=layer("Rim") rim.Brightness=2.2*(1+1.5*b)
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
  local hp=(base*CFrame.new(0,1.1*R,-.6)).Position
  hz.CFrame=CFrame.lookAt(hp,hp+look.Unit)
  rib.CFrame=base*CFrame.new(0,.9*R,0)*CFrame.Angles(math.rad(13),0,math.rad(-6))*CFrame.Angles(0,t*.8,0)
 end)
 return function(t) for _,f in upd do f(t) end end, function() burst=1 end
end


return M
