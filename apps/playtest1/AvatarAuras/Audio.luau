-- One local cast at a time. Layers are {sample, delay, trim, pitch, gain, duration, attack}.
local SoundService=game:GetService("SoundService")
local TweenService=game:GetService("TweenService")
local samples={
 [1]=9125645227, -- Magic Whooshes Growly Magic Whooshes Airy Gu (SFX)
 [2]=9125648149, -- Magic Zoom Up Sharp Tubular Whoosh Fast Hiss (SFX)
 [3]=118760340244907, -- Clock Tick [ Reverb ]
 [6]=9117985933, -- Pyro Fire Ball Burst 7 (SFX)
 [7]=9119447936, -- Sparkle Bell Tree Wind Chimes 1 (SFX)
 [10]=9114858761, -- Ice Cracks 2 (SFX)
 [11]=9120610532, -- Wave Crash 3 (SFX)
 [12]=9116258071, -- Leaves Rustle Wind Blowing Through Trees 1 (SFX)
 [13]=9125409840, -- Bubbles Small Underwater Above Water Quality (SFX)
 [14]=9125516674, -- Electrical Zap Room Constant Sparking Arcing (SFX)
 [15]=9125636371, -- Magic Glow Constant Arcing Zaps Electrical H (SFX)
 [16]=9116395089, -- Magic Glows Soft Clusters Of Chiming Hits 4 (SFX)
 [17]=9126229255, -- Whoosh By Fast Airy Swooshing Whipping Thuds (SFX)
 [18]=9119228137, -- Slow Whoosh Beefy Airy Pass By 6 (SFX)
 [19]=9116394876, -- Magic Glows Soft Clusters Of Chiming Hits 2 (SFX)
 [20]=9120751110, -- Wind Chimes 3 (SFX)
}
local scores={
 {{1,0,.42,.78,.115,1.9,.26},{16,.71,0,.69,.21,2.1,.04}},
 {{3,0,0,.92,.35,.42},{3,.39,0,1.12,.29,.32},{19,.76,0,1.12,.21,1.68}},
 {{18,0,0,.76,.14,.95},{17,.68,0,.68,.032,.8},{1,.76,1.82,.65,.075,1.38,.05}},
 {{12,0,.5,1.16,.41,2.55,.29},{18,.56,0,1.22,.084,.65},{7,.42,.22,1.15,.135,1.87,.15}},
 {{10,.03,.05,1.16,.095,1.38},{16,.75,0,1.42,.26,1.65}},
 {{15,0,.18,1.16,.052,.77,.13},{14,.75,0,1.05,.14,.91},{6,.76,.21,.56,.052,1.85}},
 {{18,0,0,.87,.112,.8},{6,.54,0,.97,.113,1.83},{1,.79,.78,.65,.057,1.82,.15}},
 {{13,0,0,.92,.24,1.36},{11,.32,0,.94,.068,2.64,.34}},
 {{12,0,.33,.93,.36,2.35,.35},{20,.38,.26,1.2,.116,1.89,.12},{19,1.12,0,1.48,.085,1.2}},
 {{15,0,.18,.84,.055,2.4,.28},{16,.76,0,1.38,.13,1.65}},
}
local M={}
local current
function M.stop()
 if current then current:Destroy() current=nil end
end
function M.play(slot,enabled,mixer)
 M.stop()
 if not scores[slot] or not enabled() then return end
 local group=Instance.new("Folder")
 group.Name="AuraCast"
 group.Parent=SoundService
 current=group
 game:GetService("Debris"):AddItem(group,4)
 for _,cue in scores[slot] do
  local index,delay,trim,pitch,gain,length,attack=table.unpack(cue)
  local s=Instance.new("Sound")
  s.Name="Layer"..index
  s.SoundId="rbxassetid://"..samples[index]
  s.Volume=0
  s.PlaybackSpeed=pitch
  if mixer then mixer.attach(s,"sfx") end
  s.Parent=group
  task.delay(delay,function()
   if not s.Parent or not enabled() then return end
   local started=os.clock()
   while s.Parent and not s.IsLoaded and os.clock()-started<.55 do task.wait() end
   if not s.Parent or not s.IsLoaded or not enabled() then return end
   s.TimePosition=trim
   s:Play()
   TweenService:Create(s,TweenInfo.new(attack or .012),{Volume=gain}):Play()
   local fade=length*.38
   task.delay(length-fade,function()
    if s.Parent then TweenService:Create(s,TweenInfo.new(fade),{Volume=0}):Play() end
   end)
   game:GetService("Debris"):AddItem(s,length+.03)
  end)
 end
end
return M
