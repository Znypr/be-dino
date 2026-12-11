"""Run actual character visual refresh logic; growth must retain mesh allocation.

BD-1451: a scale change must first put every welded part where its weld holds it (Part1.CFrame = Part0.CFrame * C0 * C1:Inverse())
before ScaleTo. Right after the run-start teleport the client can still hold the parts' hub CFrames; scaling those about the island
pivot left the body 330 studs behind the player. The harness marks the part CFrame stale before each resize and ScaleTo fails unless
the snap ran; a built-in mutant (the snap line removed) must fail."""
import argparse,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
SNAP='weld.Part1.CFrame=weld.Part0.CFrame*weld.C0*weld.C1:Inverse()'
def script(source=None):
    source=source or (ROOT/'src/client/ResourceVisuals.client.luau').read_text()
    refresh=source[source.index('local function hideShell('):source.index('local function watchCharacter(')]
    return '''
local clones,paints=0,0
local frame
frame=setmetatable({},{__mul=function()return frame end,__index={ToObjectSpace=function()return frame end,Inverse=function()return frame end}})
local stale={} -- BD-1451: the pre-teleport part CFrame the client may still hold
local CFrame={new=function()return frame end}
local Enum={HumanoidRigType={R6="R6"}}
local character={Parent=true,attrs={SpeciesId="brachiosaurus",VisualScale=1,MutationVisual="base",GenesJson="null"}}
local root={Parent=true,Size={Y=2},CFrame=frame,IsA=function(_,c)return c=="BasePart"end}
local humanoid={HipHeight=2,RigType="R15"}
function character:GetAttribute(key)return self.attrs[key]end
function character:FindFirstChild(name)return if name=="HumanoidRootPart" then root elseif name=="LocalMeshVisual" then self.visual else nil end
function character:FindFirstChildOfClass()return humanoid end
function character:GetChildren()return self.visual and {self.visual} or {} end
local ReplicatedStorage={FindFirstChild=function()return nil end}
local Http={JSONDecode=function(_,value)return if value=="null" then nil else {} end}
local Appearance={apply=function()paints+=1 end}
local MutationLook={apply=function()end}
local weld={Enabled=true,C1=frame,IsA=function(_,c)return c=="Weld"end}
local Instance={new=function()return weld end}
local part
local Resources={clone=function()
 clones+=1
 part={IsA=function(_,c)return c=="BasePart"end}
 local model={attrs={}}
 function model:GetAttribute(k)return self.attrs[k]end
 function model:SetAttribute(k,v)self.attrs[k]=v end
 function model:GetDescendants()return {part,weld}end
 part.CFrame=frame;weld.Part1=part
 function model:ScaleTo(s)
  self.scale=s;assert(not self.Parent or not weld.Enabled,"growth resized a live weld")
  assert(not self.Parent or part.CFrame~=stale,"BD-1451: growth scaled parts at a stale (pre-teleport) CFrame; snap them to their weld first")
 end
 function model:PivotTo()end
 function model:Destroy()self.destroyed=true end
 return setmetatable(model,{__newindex=function(t,k,v)rawset(t,k,v);if k=="Parent" then character.visual=t end end})
end}
'''+refresh+'''
characterVisual(character)
local first=character.visual
for i=1,100 do part.CFrame=stale;character.attrs.VisualScale=1+i/100;characterVisual(character);assert(character.visual==first) end
assert(clones==1 and first.scale==2 and weld.Enabled and part.CFrame==frame)
character.attrs.GenesJson="genes-a";characterVisual(character)
assert(character.visual==first and clones==1 and paints==1)
character.attrs.GenesJson="genes-b";characterVisual(character)
assert(character.visual==first and clones==1 and paints==2)
character.attrs.GenesJson="null";characterVisual(character)
assert(clones==2 and first.destroyed)
character.attrs.SpeciesId="mosasaurus";characterVisual(character)
assert(clones==3)
print("Visual growth passed: 100 size changes retain one mesh and snap parts to their welds first; genes repaint in place; null genes/species changes rebuild safely")
'''
def run(runner,text,folder,name,quiet=False):
    path=Path(folder)/name;path.write_text(text)
    return subprocess.run([runner,str(path)],capture_output=quiet).returncode
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--runner',required=True);args=p.parse_args()
    source=(ROOT/'src/client/ResourceVisuals.client.luau').read_text()
    if source.count(SNAP)!=1: raise SystemExit('BD-1451: the weld snap before ScaleTo is missing from ResourceVisuals.client.luau: '+SNAP)
    with tempfile.TemporaryDirectory() as folder:
        code=run(args.runner,script(source),folder,'growth.luau')
        if code: raise SystemExit(code)
        if run(args.runner,script(source.replace(SNAP,'')),folder,'mutant.luau',quiet=True)==0:
            raise SystemExit('BD-1451 mutant (snap removed) was NOT caught')
        print('BD-1451 mutant caught: 1/1 (snap removed)')
