-- BD-1330 growth-never-reverts drill body. tools/verify_growth_never_reverts.py appends it to the rollback drill header
-- (mocked DataStore, frozen Build 020 reader OldRepo, current NewRepo, default Repository, `rich` profile, check/put/fresh/newUser/key).
-- "Grown" = permanent progress stored in the profile: owned dinos per stage (base < gold < emerald < diamond), the rarest tier caught and
-- the discovery log. The per-run size (GrowthScore) is NOT stored: it resets every run by design (checked statically by the Python side).

local STAGES={"base","gold","emerald","diamond"}
local function sum(t) local n=0 if type(t)=="table" then for _,v in t do n+=(if type(v)=="table" then (v.count or 0) else v) end end return n end
local function counts(p)
 local c={}
 for id,e in p.collection do
  c[id]={base=e.base or 0,gold=e.gold or 0,emerald=e.emerald or 0,diamond=e.diamond or 0,variants=sum(e.variants),events=sum(e.events)}
 end
 return c
end
local function rankOf(e)
 local r=0
 for i,s in STAGES do if (e[s] or 0)>0 then r=i end end
 return r
end
-- peak stage per species, rarest tier, discovery log: none may go down, ever (fusion and Gold/Diamond mutation spend donors, never the peak).
local function noRevert(before,after,label)
 for id,e in before.collection do
  local a=after.collection[id]
  check(a~=nil,label..": species kept: "..id)
  check(rankOf(a)>=rankOf(e),label..": peak stage of "..id.." went "..rankOf(e).." -> "..rankOf(a))
 end
 check(after.metrics.rarest>=before.metrics.rarest,label..": rarest tier went down")
 local b,a=before.progression.discovered,after.progression.discovered
 if b then
  check(a~=nil,label..": discovery log kept")
  for _,kind in {"colours","patterns","mutations"} do for id in b[kind] do check(a[kind][id]==true,label..": discovery kept: "..kind.."/"..id) end end
 end
end
-- Nothing at all is spent: every stage count, variant count and event count only grows (hatches, settlements, outages, replays, rollbacks).
local function noLoss(before,after,label)
 noRevert(before,after,label)
 local cb,ca=counts(before),counts(after)
 for id,c in cb do for k,v in c do check(ca[id][k]>=v,label..": "..id.."."..k.." went "..v.." -> "..ca[id][k]) end end
end
local function stored(id) return copy(data[key(id)]) end
local SP=GameConfig.SpeciesOrder[1]
local SP2=GameConfig.SpeciesOrder[2]
local function seeded(id,mutate)
 local p=copy(rich) mutate(p)
 p.dinosaurIdentity=nil -- the sidecar is bound to the original owner key; the first persistent load rebuilds it from the collection
 return fresh(p,id)
end
local function fuseSix(repo,u,id,species,token)
 local ids={}
 for instId,inst in data[key(id)].dinosaurIdentity.instances do
  if inst.speciesId==species and inst.stage=="base" and inst.traitsKnown and #ids<6 then table.insert(ids,instId) end
 end
 if #ids<6 then return nil,"no donors: "..#ids.." of species "..species..", sidecar suspended="..tostring(data[key(id)].dinosaurIdentity.suspendedReason) end
 local quote=repo.quoteFusion(u,"gold",ids)
 if not quote then return nil,"no quote" end
 return {token=token,targetStage="gold",donorIds=ids,quoteDigest=quote.quoteDigest,consentDigest=quote.consentDigest}
end

------------------------------------------------------------------ (G1) grow -> save -> rejoin (also: crash without release, then lease expiry)
do
 local id=8001
 local u=seeded(id,function(p) p.collection[SP].base+=200 p.collection[SP2].gold+=60 end)
 check(NewRepo.load(u) and u.attrs.ProfileState=="Loaded","G1: loads")
 local s0=stored(id)
 local okG,outG,stG=NewRepo.mutateSpecies(u,SP,"gold","g1-gold")
 check(okG and stG=="mutated","G1: Gold mutation commits")
 local okD,_,stD=NewRepo.mutateSpecies(u,SP2,"diamond","g1-diamond")
 check(okD and stD=="mutated","G1: Diamond mutation commits")
 local s1=stored(id)
 check(s1.collection[SP].gold==s0.collection[SP].gold+1 and s1.collection[SP].base==s0.collection[SP].base-GameConfig.GoldMutationCost,"G1: the grown Gold is stored, the donors are spent")
 check(s1.collection[SP2].diamond==s0.collection[SP2].diamond+1,"G1: the grown Diamond is stored")
 noRevert(s0,s1,"G1 mutate")
 for r=1,3 do
  check(NewRepo.commitRunSettlement(u,"g1-run-"..r,10,nil,300),"G1: run "..r.." settles")
  claimAll(NewRepo,u)
 end
 local s2=stored(id)
 noLoss(s1,s2,"G1 settle + hatch")
 check(s2.collection[SP].gold>=1 and s2.collection[SP2].diamond>=1,"G1: hatching never removes the grown stages")
 -- the lease renew tick and a clean release are saves too
 check(NewRepo.renew(u),"G1: renew")
 NewRepo.release(u)
 local s3=stored(id)
 noLoss(s2,s3,"G1 release")
 -- rejoin on the same build, then on the flags-off build
 local u2=newUser(id)
 check(NewRepo.load(u2) and u2.attrs.ProfileState=="Loaded","G1: rejoin loads")
 local s4=stored(id)
 noLoss(s3,s4,"G1 rejoin (current build)")
 check(same(s3.collection,s4.collection),"G1: rejoin leaves the collection byte-identical")
 NewRepo.release(u2)
 local u3=newUser(id)
 check(Repository.load(u3),"G1: flags-off build loads it")
 Repository.release(u3)
 noLoss(s4,stored(id),"G1 rejoin (flags off)")
 -- server crash: no release. A live lease blocks the rejoin without touching data; once it expires the grown profile loads unchanged.
 local u4=newUser(id)
 check(NewRepo.load(u4),"G1: crash session loads")
 check(NewRepo.mutateSpecies(u4,SP,"gold","g1-gold-2"),"G1: second Gold before the crash")
 local sCrash=stored(id)
 local u5=newUser(id)
 check(not Repository.load(u5) and u5.attrs.ProfileState=="SessionBusy","G1: a live lease (the crashed server's) blocks the rejoin on another server")
 check(same(sCrash,data[key(id)]),"G1: the blocked rejoin wrote nothing")
 data[key(id)].session.expiresAt=os.time()-1
 local u6=newUser(id)
 check(NewRepo.load(u6),"G1: rejoin after the crashed server's lease expired")
 noLoss(sCrash,stored(id),"G1 after crash")
 NewRepo.release(u6)
 -- lost acknowledgement: the write committed but the caller saw an error; the retry must not undo or double it
 local u7=newUser(id)
 check(NewRepo.load(u7),"G1: load for ack-lost")
 local sBefore=stored(id)
 failMode="ack_lost"
 local okA,_,stA=NewRepo.mutateSpecies(u7,SP,"gold","g1-gold-ack")
 failMode=nil
 local sAfter=stored(id)
 noRevert(sBefore,sAfter,"G1 ack lost")
 check(sAfter.collection[SP].gold==sBefore.collection[SP].gold+1,"G1: a lost acknowledgement still yields exactly one Gold (status "..tostring(stA)..")")
 NewRepo.release(u7)
end
print("G1 grow -> save -> rejoin / crash / lost ack asserted")

------------------------------------------------------------------ (G2) run end and death: nothing permanent is spent
do
 local id=8002
 local u=seeded(id,function(p) p.collection[SP].gold+=3 p.collection[SP2].diamond+=1 end)
 check(NewRepo.load(u),"G2: loads")
 local s0=stored(id)
 -- an empty run (the dino died at once), a run with catches, an exact replay, a bad run id, a settle during a DataStore outage
 check(NewRepo.commitRunSettlement(u,"g2-empty",0,nil,5),"G2: an empty run settles")
 noLoss(s0,stored(id),"G2 empty run")
 check(NewRepo.commitRunSettlement(u,"g2-run",12,nil,200),"G2: a run with catches settles")
 claimAll(NewRepo,u)
 local s1=stored(id)
 noLoss(s0,s1,"G2 run + hatch")
 local okDup,_,stDup=NewRepo.commitRunSettlement(u,"g2-run",12,nil,200)
 check(okDup and stDup=="duplicate" and same(s1,data[key(id)]),"G2: a replayed run is a duplicate and writes nothing")
 local okBad=NewRepo.commitRunSettlement(u,"",12,nil,200)
 check(not okBad and same(s1,data[key(id)]),"G2: a bad run id writes nothing")
 failMode="all"
 NewRepo.commitRunSettlement(u,"g2-outage",20,nil,300)
 failMode=nil
 noLoss(s1,stored(id),"G2 settle during outage")
 -- the pending settlement is retried by the next renew; the state is still never lower
 NewRepo.renew(u)
 noLoss(s1,stored(id),"G2 settlement recovery")
 NewRepo.release(u)
 -- the player leaves mid-run (release with no settlement at all) and returns
 local u2=newUser(id)
 check(NewRepo.load(u2),"G2: rejoin")
 noLoss(s1,stored(id),"G2 rejoin after leaving mid-run")
 NewRepo.release(u2)
end
print("G2 run end / death / outage asserted")

------------------------------------------------------------------ (G3) fusion: donors are spent, the peak stage only goes up; replays, stale quotes and outages change nothing
do
 local id=8003
 -- donors must be real hatches (they carry genes); play a new profile until one species has twelve of them
 local u=newUser(id)
 check(NewRepo.load(u),"G3: loads")
 local SPF
 for r=1,40 do
  check(NewRepo.commitRunSettlement(u,"g3-grow-"..r,10,nil,300),"G3: grow run")
  claimAll(NewRepo,u)
  local per={}
  for _,inst in data[key(id)].dinosaurIdentity.instances do
   if inst.stage=="base" and inst.traitsKnown then per[inst.speciesId]=(per[inst.speciesId] or 0)+1 if per[inst.speciesId]>=12 then SPF=inst.speciesId end end
  end
  if SPF then break end
 end
 check(SPF~=nil,"G3: a species with twelve hatched donors")
 SP2=SPF
 local s0=stored(id)
 local req,why=fuseSix(NewRepo,u,id,SP2,"g3-fuse")
 check(req~=nil,"G3: six donors and a quote ("..tostring(why)..")")
 local ok,_,status=NewRepo.fuseDinosaurs(u,req)
 check(ok and status=="fused","G3: fusion commits ("..tostring(status)..")")
 local s1=stored(id)
 noRevert(s0,s1,"G3 fusion")
 check(s1.collection[SP2].gold==s0.collection[SP2].gold+1,"G3: the fused Gold is stored")
 local function ungrown(e) return (e.base or 0)+sum(e.variants)+sum(e.events) end
 check(ungrown(s1.collection[SP2])==ungrown(s0.collection[SP2])-6,"G3: exactly the six donors are spent")
 local okR,_,stR=NewRepo.fuseDinosaurs(u,req)
 check(okR and stR=="duplicate" and same(s1.collection,data[key(id)].collection),"G3: replaying the same token is a duplicate and changes nothing")
 local okS,_,stS=NewRepo.fuseDinosaurs(u,{token="g3-stale",targetStage="gold",donorIds=req.donorIds,quoteDigest=req.quoteDigest,consentDigest=req.consentDigest})
 check(not okS and same(s1.collection,data[key(id)].collection),"G3: the donors are gone, a second fusion with them is refused ("..tostring(stS)..")")
 local req2=fuseSix(NewRepo,u,id,SP2,"g3-outage")
 if req2 then
  local pre=stored(id)
  failMode="all"
  local okO=NewRepo.fuseDinosaurs(u,req2)
  failMode=nil
  check(not okO and same(pre.collection,data[key(id)].collection),"G3: a fusion during a DataStore outage changes nothing")
 end
 check(NewRepo.commitRunSettlement(u,"g3-run",10,nil,300),"G3: settles after the fusion")
 claimAll(NewRepo,u)
 noRevert(s1,stored(id),"G3 settle after fusion")
 check(stored(id).collection[SP2].gold>=s1.collection[SP2].gold,"G3: the fused Gold survives later runs")
 NewRepo.release(u)
 -- rejoin, flags-off build, Build 020: the fused stage is kept by all of them
 local s2=stored(id)
 local un=newUser(id) check(NewRepo.load(un),"G3: rejoin") NewRepo.release(un)
 noLoss(s2,stored(id),"G3 rejoin")
 local uf=newUser(id) check(Repository.load(uf),"G3: flags-off load") Repository.renew(uf) Repository.release(uf)
 noLoss(s2,stored(id),"G3 flags-off build")
 local uo=newUser(id)
 check(OldRepo.load(uo) and uo.attrs.ProfileState=="Loaded","G3: Build 020 loads the fused profile")
 OldRepo.renew(uo) OldRepo.release(uo)
 noLoss(s2,stored(id),"G3 Build 020 session")
end
print("G3 fusion asserted")

------------------------------------------------------------------ (G4) stale server: an older cache never writes over a newer save
do
 local id=8004
 local uA=seeded(id,function(p) p.collection[SP].base+=80 end)
 check(Repository.load(uA),"G4: server A loads")
 local revA=data[key(id)].revision
 -- A hangs (its lease expires), B takes the profile over and grows the dino
 data[key(id)].session.expiresAt=os.time()-1
 local uB=newUser(id)
 check(NewRepo.load(uB),"G4: server B takes over the expired lease")
 check(NewRepo.mutateSpecies(uB,SP,"gold","g4-gold"),"G4: B grows a Gold")
 check(NewRepo.commitRunSettlement(uB,"g4-run",10,nil,300),"G4: B settles a run")
 local sB=stored(id)
 check(sB.revision>revA,"G4: B's save is newer")
 -- A wakes up with its older cache: every write is refused and the stored profile stays exactly B's
 local okM,_,stM=Repository.mutateSpecies(uA,SP,"gold","g4-a-gold")
 check(not okM and stM=="lease_lost" and same(sB,data[key(id)]),"G4: A's stale mutation is refused ("..tostring(stM)..")")
 local okS,_,stS=Repository.commitRunSettlement(uA,"g4-a-run",50,nil,300)
 check(not okS and same(sB,data[key(id)]),"G4: A's stale settlement is refused ("..tostring(stS)..")")
 check(not Repository.renew(uA) and same(sB,data[key(id)]),"G4: A's lease renew is refused")
 Repository.release(uA)
 check(same(sB,data[key(id)]),"G4: A's release (older cache) writes nothing")
 noRevert(sB,stored(id),"G4 after stale A")
 check(stored(id).collection[SP].gold>=1,"G4: B's grown Gold is still there")
 NewRepo.release(uB)
end
print("G4 stale save asserted")

------------------------------------------------------------------ (G5) an unreadable save is never replaced by a fresh profile
do
 local id=8005
 local good=copy(rich) good.session=nil good.collection[SP].gold+=5
 for label,mutate in {
  ["schema"]=function(p) p.schemaVersion=2 end,
  ["partial write: collection missing"]=function(p) p.collection=nil end,
  ["eggs is a string"]=function(p) p.eggs="{trunc" end,
 } do
  local p=copy(good) mutate(p)
  put(id,p)
  local snapshot=copy(data[key(id)])
  local u=newUser(id)
  check(not NewRepo.load(u),"G5: unreadable save is not loaded: "..label)
  NewRepo.commitRunSettlement(u,"g5-"..label,10,nil,300) NewRepo.renew(u) NewRepo.release(u)
  check(same(snapshot,data[key(id)]),"G5: unreadable save is left exactly as stored (never reset to a fresh juvenile profile): "..label)
  id+=1
 end
 failMode="all"
 local snapshot=copy(data[key(id)] or good)
 put(id,good)
 snapshot=copy(data[key(id)])
 local u=newUser(id)
 check(not NewRepo.load(u) and same(snapshot,data[key(id)]),"G5: a DataStore outage on load writes nothing")
 failMode=nil
end
print("G5 unreadable save asserted")

------------------------------------------------------------------ (G6) Build 020 rollback fixture reads, plays and writes a grown profile
do
 local id=8006
 local u=seeded(id,function(p) p.collection[SP].gold+=2 p.collection[SP2].diamond+=1 p.collection[SP].base+=60 end)
 local s0=stored(id)
 check(OldRepo.load(u) and u.attrs.ProfileState=="Loaded","G6: Build 020 loads the grown profile")
 noLoss(s0,stored(id),"G6 old load")
 check(OldRepo.commitRunSettlement(u,"g6-old-run",20,nil,300),"G6: Build 020 settles a run")
 for _,chest in u.attrs.ChestQueueJson or {} do OldRepo.claimChest(u,chest.id) end
 local okM=OldRepo.mutateSpecies(u,SP,"gold","g6-old-gold")
 check(okM,"G6: Build 020 mutates Gold")
 OldRepo.renew(u) OldRepo.release(u)
 local s1=stored(id)
 noRevert(s0,s1,"G6 old session")
 check(s1.collection[SP].gold>=s0.collection[SP].gold+1 and s1.collection[SP2].diamond>=s0.collection[SP2].diamond,"G6: Build 020 keeps the grown stages and adds its own")
 -- roll forward again
 local un=newUser(id)
 check(NewRepo.load(un),"G6: current build loads after the rollback session")
 noLoss(s1,stored(id),"G6 roll forward")
 NewRepo.release(un)
 -- a profile Build 020 cannot validate fails closed and is never written (so a grown dino is not reset by the rollback either)
 local p=copy(rich) p.metrics.rarest=5 p.collection[SP].gold+=2
 local id2=8007
 local u2=fresh(p,id2)
 local before=copy(data[key(id2)])
 check(not OldRepo.load(u2) and u2.attrs.ProfileState=="SchemaError","G6: Build 020 fails closed on rarest 5")
 OldRepo.renew(u2) OldRepo.release(u2) OldRepo.commitRunSettlement(u2,"g6-x",10)
 check(same(before,data[key(id2)]),"G6: the fail-closed Build 020 wrote nothing")
end
print("G6 Build 020 rollback asserted")

print(string.format("Growth never reverts verified (offline Luau, mocked DataStore): %d checks.",checks))
