"""Offline mobile load estimate (BD-321, docs/107). No phone needed; NOT a measurement.

Runs the real placement grammar (IslandLayout + BiomeMap + BiomePlacement, same harness as verify_world_art.py) for the
default and playtest profiles (the OLD island, kept because verify_colossal_lod / verify_world_props / phone_forecast compare against it) and, with
estimate(runner, v3=True), for the 'v3' profile = the scene the playtest build ships (BD-1325): WorldV3 round island, ToonWorld bushes, VegetationV2
(thinned ground cover), WorldFill ground detail + set pieces + moved food, and the client-only IslandLife pools. Then does the arithmetic in Python: props/colliders/triangles per biome and kind, the
distance-culling effect (Config.WorldCulling, docs/89) at spawn and at the worst spot of the arena, peak dinos x parts per
dino (legacy vs low-poly), EditableImage MiB (docs/105), particle budgets and combat replication bytes (CombatConfig).
Every constant is tagged in a comment: measured (docs/evidence or a verifier), derived (placement output / source
constants) or ESTIMATE (a stated assumption). Usage: python tools/estimate_world_budget.py --runner luau.exe [--json out.json]
"""
from pathlib import Path
import argparse, json, math, re, subprocess, sys, tempfile
sys.path.insert(0, str(Path(__file__).resolve().parent))
import release_profiles, verify_world_art as vwa
ROOT = Path(__file__).resolve().parents[1]

# Rules of thumb for a low-end Android phone (NOT Roblox-published limits; tune after the BD-085 measurements).
GUIDANCE = {
    'attached_parts': (3000, 'parts parented and in range'),
    'triangles': (250_000, 'triangles in the scene'),
    'client_memory_mb': (1200, 'total client memory MB on a 3 GB phone'),
    'network_kbs': (30, 'sustained receive KB/s'),
    'particles_live': (300, 'live particles on screen'),
    'lights': (16, 'dynamic lights'),
}
GEN_LOW, GEN_HIGH = 500, 3000  # ESTIMATE: sensitivity range for the generated-mesh triangle count
import mesh_tris
SHIPPED = {k: v['tris'] for k, v in mesh_tris.load()['shipped'].items() if v.get('how') == 'studio'}  # BD-1349: measured published meshes override GEN_TRIS
GEN_TRIS = 1630      # ESTIMATE: a Roblox generate_mesh prop; CaveHubLayout's own provisional average (410,800 tris / 252 props)
WEDGE_TRIS = 8       # ESTIMATE: a WedgePart draws about 8 triangles; legacy dino models are wedge builds
LOWPOLY_PARTS = 7    # docs/105: one MeshPart per body part
LOWPOLY_FACES = 154_660 / 22  # measured, docs/105 s3: 22 species total 154,660 faces
IMG_MIB_PER_DINO = 0.8  # measured, docs/105 s3 (12 distinct dinos = 9.75 MiB)
PLAYERS, SPAWN, HALF = 12, (0, 30), 416  # HALF = Config.ArenaHalfWidth (260 x 1.6), asserted by verify_world_art
# BD-463/464 step 2: the harness hands WorldGeneratedMeshes.Props to BiomePlacement as options.props. PROPS_IDS picks which asset ids the run sees:
# 'shipped' = the ids in the source file (all empty today, so nothing new is placed and the world is exactly the pre-BD-463 grammar; after the owner
# pastes ids it measures the real thing), 'empty' = every id blanked (the legacy reference), 'fake' = every id filled with a made-up numeric id to preview
# the placement of the new Blender plants and ground props before the upload (tools/verify_world_props.py). Fake ids are never written to a file.
# 'all' = 'fake' PLUS fake ids for the V3 tree replacements (Generated.Replacements): the replaced kit ids then cost the V3 FBX triangles (726 / 462 / 700,
# measured in Blender) instead of the GEN_TRIS estimate of a Roblox-generated mesh. Used by tools/qa/phone_forecast.py ("everything uploaded", docs/146).
PROPS_IDS = 'shipped'
EMIT_VIS = False  # True: also dump the visual mesh key of every kit id (V lines), for the draw-call lower bound in tools/qa/phone_forecast.py
HP_UPDATE_BYTES = 24  # ESTIMATE: one SetAttribute("HpByte") replication (name + byte + instance ref + framing)


def num(text, key):
    return float(re.search(r'\b' + re.escape(key) + r'\s*=\s*([0-9.]+)', text).group(1))


DUMP = r'''
for _,p in a do print(string.format("P %s %s %.2f %.2f %s",p.layer,p.id,p.x,p.z,p.biome)) end
for id,d in Kit do
 local gen=(Generated.KitMap[id]~=nil or Generated.BareIds[id]~=nil)
 print(string.format("K %s %d %d %d",id,d.triangles,#d.colliders,if gen then 1 else 0))
end
'''

# 'all' mode (or EMIT_VIS): "R <kit id> <V3 key>" for the kit ids whose generated tree mesh is replaced by a V3 FBX (Arena.generatedProp: Generated.visualFor ->
# replacementFor), and "V <kit id> <visual mesh key>" for every kit id (the mesh it is drawn with: V3 key, else the generated key, else itself;
# tools/qa/phone_forecast.py counts the unique ones as the instanced draw-call lower bound). The triangles of a V3 key come from v3_tris().
# The colossal layer is excluded on the Python side (ancient meshes or stand-ins decide those, see COLOSSAL_DUMP).
REPL_DUMP = r'''
for id,_ in Kit do
 local key=Generated.KitMap[id]
 local v3=if key then Generated.replacementFor(key) else nil
 if v3 then print(string.format("R %s %s",id,v3)) end
 print(string.format("V %s %s",id,v3 or key or id))
end
'''


# BD-475 (docs/142): colossal ancient trees with FAKE ids, i.e. what the phone/tablet/desktop client would keep if every BD-474 mesh id were
# pasted. The SAME ColossalRules.assign the client runs decides LOD0/LOD1/off per grid spot, for the config radius (default = today's
# radius) and for the ceiling radius. Tris come from WorldGeneratedMeshes.Colossal (LOD0 about 4,000, LOD1 about 930). Stateless: every tree
# counts as "was shown" so the hysteresis radius applies, the same convention as culling() below.
COLOSSAL_DUMP = r"""
local ent0,ent1={},{}
for _,e in Generated.Colossal do if e.lod==0 then ent0[e.kit]=e else ent1[e.kit]=e end end
local cps={}
for _,p in a do if p.layer=="colossal" and ent0[p.id] then table.insert(cps,{x=p.x,z=p.z,e0=ent0[p.id],e1=ent1[p.id]}) end end -- dead colossal trees have no ancient mesh: they stay stand-ins in both worlds
local HYST,HALFW=Config.WorldCulling.Hysteresis,Config.ArenaHalfWidth
local spots={{0,30}}
for gx=-HALFW,HALFW,64 do for gz=-HALFW,HALFW,64 do table.insert(spots,{gx,gz}) end end
for _,cls in {"Phone","Tablet","Desktop"} do
 local s=Rules.settings(Config.WorldCulling,cls)
 local normal=Config.WorldCulling[cls].radius
 for _,mode in {"default","ceiling","bound"} do
  local set=table.clone(s)
  if mode=="ceiling" then set.radius=s.ceiling end
  if mode=="bound" then set.lod0=1e9 end -- default radius, but the LOD0 slots are always full (wherever the nearest trees are): the worst case of the cap
  for _,sp in spots do
   local items,today={},0
   for _,c in cps do
    local d=math.sqrt((c.x-sp[1])^2+(c.z-sp[2])^2)
    table.insert(items,{d=d,state="lod1",tris0=c.e0.tris,tris1=c.e1.tris})
    if d<=normal*HYST then today+=1 end
   end
   local _,st=Rules.assign(items,set,HYST,1e9)
   print(string.format("C %s %s %d %d %d %d %d %d %d %d",cls,mode,sp[1],sp[2],today,st.lod0,st.lod1,st.off,st.tris,#cps))
  end
 end
end
"""


# BD-1325: what Arena.build() adds on the V3 island after Biome.generate: Veg2.thin with Fill.CoverKeep (ground cover share), then WorldFill (set pieces
# first, then the ground detail around them, the same order as Arena.worldFill) and the moved food (count only: same foods as the map). One line per piece:
# "F <ground|set> <key> <x> <z> <colliders>" and "FOOD <n>". Each piece is ONE MeshPart (Arena.fillModel), a set piece adds one hidden collider box (none for the
# log bridge). Pieces without a loadable mesh are skipped like Arena does (Fill.ready).
V3_FILL = r"""
local Fill=@FILL@
local WLayer=@WL@
VegetationV2.CoverKeep=Fill.CoverKeep
a=VegetationV2.thin(a)
local blockers={}
for _,p in a do
 if p.layer~="groundcover" then local e=Kit[p.id].extent table.insert(blockers,{x=p.x,z=p.z,r=math.max(e[1],e[3])*.5*p.scale}) end
end
for _,site in WorldV3.Landmarks do
 local x,z=WorldV3.polar(site.angle,site.r)
 table.insert(blockers,{x=x,z=z,r=if site.id=="volcano" then 60 else 30})
end
local fills={}
for _,p in Fill.setPieceSites(WorldV3,blockers) do
 if Fill.ready(p.key) then
  table.insert(fills,string.format("F set %s %.2f %.2f %d",p.key,p.x,p.z,if p.key=="set_log_bridge" then 0 else 1))
  local s=Fill.Assets[p.key].size
  table.insert(blockers,{x=p.x,z=p.z,r=math.max(s[1],s[3])*.5})
 end
end
for _,p in Fill.groundDetail(WorldV3,blockers) do
 if Fill.ready(p.key) then table.insert(fills,string.format("F ground %s %.2f %.2f 0",p.key,p.x,p.z)) end
end
for _,l in fills do print(l) end
do local n=0 WLayer.forEachNonZero(WLayer.decode(@MAP@),function() n+=1 end) print("FOOD "..n) end
"""


def v3_fill_source():
    hosts = re.search(r'Map = \[==\[\n?(.*?)\]==\]', (ROOT / 'src/shared/FoodLayerDataV3HostsVeg2.luau').read_text(encoding='utf-8'), re.S).group(1)
    return (V3_FILL.replace('@FILL@', vwa.wrapped('src/shared/WorldFill.luau')).replace('@WL@', vwa.wrapped('src/shared/WorldLayer.luau'))
            .replace('@MAP@', '[==[' + hosts + ']==]'))


def luau_script(cfg_text, density_from_config, colossal=False, v3=False, jungle=False):
    head = vwa.script(False, cfg_text, False)
    pre = head[:head.index('local PLAYTEST=')]
    pre += 'local Generated=' + vwa.wrapped('src/shared/WorldGeneratedMeshes.luau') + '\n'
    pre += 'local Rules=' + vwa.wrapped('src/shared/ColossalRules.luau') + '\n'
    pre += 'local DENSITY=%s\n' % ('Config.WorldArtDensity' if density_from_config else '1')
    if PROPS_IDS in ('fake', 'all'):
        pre += 'do local n=0 for _,e in Generated.Props do n+=1 e.assetId=tostring(100000000+n) end end\n'
        if PROPS_IDS == 'all':
            pre += 'do local n=0 for _,e in Generated.Replacements do n+=1 e.assetId=tostring(200000000+n) end end\n'
    elif PROPS_IDS == 'empty':
        pre += 'for _,e in Generated.Props do e.assetId="" end\n'
    pre += 'Kit=Biome.withProps(Kit,Generated.Props)\nMeshes=Biome.propMeshes(Meshes,Generated.Props)\n'
    if v3:
        import world_colliders as wc  # lazy: world_colliders imports this module
        pre += ('local CaveHubLayout=' + vwa.wrapped('src/shared/CaveHubLayout.luau') + chr(10) + 'local caveHub=CaveHubLayout.hub(Config)' + chr(10) +
                'if caveHub.enabled then Biome.useHub(caveHub.biome) end' + chr(10) + wc.V3_SWAP + wc.TOON_SWAP + wc.VEG2_RULE + (wc.JUNGLE_RULE if jungle else ''))  # BD-1381: the budget counts the jungle-only layer (the worst biome); the layer verifiers do not
    pre += ('local a=Biome.generate({seed=Config.WorldArtSeed,density=DENSITY,extent=Config.ArenaHalfWidth,height=Layout.height,'
            'kit=Kit,meshes=Meshes,map=BiomeMap,layout=Layout,props=Generated.Props})\n')
    return pre + (v3_fill_source() if v3 else '') + DUMP + (REPL_DUMP if PROPS_IDS == 'all' or EMIT_VIS else '') + (COLOSSAL_DUMP if colossal else '')


def v3_tris():
    """V3 tree key -> triangles of its Blender FBX (the source table has no tris field, only the comment 'world_tree_x_v3.fbx, 726 tris')."""
    src = (ROOT / 'src/shared/WorldGeneratedMeshes.luau').read_text()
    pat = r'(tree_\w+_v3) = \{assetId = "\d*", placed = true, replaces = "\w+"\}, -- \S+, (\d+) tris'
    out = {m.group(1): int(m.group(2)) for m in re.finditer(pat, src)}
    assert len(out) == 3, 'three V3 tree replacements with a triangle count in their comment: %s' % sorted(out)
    return out


def run_profile(runner, name):
    return _run(runner, name)[:4]


def _run(runner, name):
    """(props, kit, cfg, colossal, extra). name 'v3' (BD-1325) = the playtest profile on the V3 island with WorldFill; extra = {'food': n} there."""
    text = (ROOT / 'src/shared/Config.luau').read_text()
    cfg = release_profiles.apply_profile(text, 'playtest')[0] if name in ('playtest', 'v3') else text
    with tempfile.TemporaryDirectory() as t:
        p = Path(t) / 'est.luau'
        p.write_text(luau_script(cfg, name in ('playtest', 'v3'), True, name == 'v3', name == 'v3'))
        out = subprocess.run([runner, str(p)], capture_output=True, text=True)
        if out.returncode:
            raise SystemExit(out.stdout[-1500:] + out.stderr)
    props, kit, colossal, repl, vis, extra = [], {}, {}, {}, {}, {}
    for l in out.stdout.splitlines():
        f = l.split()
        if not f:
            continue
        if f[0] == 'F':  # a WorldFill piece: one MeshPart, estimated like any generated mesh (GEN_TRIS), a set piece adds its collider box
            kit.setdefault('fill:' + f[2], dict(tris=GEN_TRIS, colliders=int(f[5]), gen=True))
            props.append(dict(layer='fill', id='fill:' + f[2], x=float(f[3]), z=float(f[4]), biome='fill-' + f[1]))
        elif f[0] == 'FOOD':
            extra['food'] = int(f[1])
        elif f[0] == 'C':
            colossal.setdefault((f[1], f[2]), {})[(int(f[3]), int(f[4]))] = dict(
                today=int(f[5]), lod0=int(f[6]), lod1=int(f[7]), off=int(f[8]), tris=int(f[9]), total=int(f[10]))
        elif f[0] == 'P':
            props.append(dict(layer=f[1], id=f[2], x=float(f[3]), z=float(f[4]), biome=f[5]))
        elif f[0] == 'K':
            kit[f[1]] = dict(tris=int(f[2]), colliders=int(f[3]), gen=f[4] == '1')
        elif f[0] == 'R':
            repl[f[1]] = f[2]
        elif f[0] == 'V':
            vis[f[1]] = f[2]
    for k, v in vis.items():
        kit[k]['vis'] = v
    if repl:
        tris = v3_tris()
        for k, v in repl.items():
            kit[k]['v3'] = tris[v]
    return props, kit, cfg, colossal, extra


def eff(p, kit):
    """(generated-mesh estimate?, measured triangles) of one placement. A V3 tree replacement ('all' mode only) is a measured FBX, not an estimate;
    the colossal layer is never replaced this way (ancient meshes or stand-ins decide it, COLOSSAL_DUMP)."""
    k = kit[p['id']]
    if 'v3' in k and p['layer'] != 'colossal':
        return False, k['v3']
    if k['gen'] and p['id'].split(':')[-1] in SHIPPED:
        return False, SHIPPED[p['id'].split(':')[-1]]
    return k['gen'], k['tris']


def tris_of(p, kit):
    gen, tris = eff(p, kit)
    return GEN_TRIS if gen else tris  # all kit ids are MeshParts now (verify_world_art asserts it)


def coverage(props, kit):
    """BD-1349: how many distinct ids (and placements) have a real triangle count (repo FBX via tools/mesh_tris.json, or a measured published mesh)
    and how many still use the flat GEN_TRIS estimate (a Roblox generate_mesh asset has no repo file)."""
    ids = {}
    for p in props:
        ids.setdefault(p['id'], [0, eff(p, kit)[0]])[0] += 1
    est = {i: n for i, (n, g) in ids.items() if g}
    return dict(ids=len(ids), measured_ids=len(ids) - len(est), estimated_ids=len(est),
                measured_placements=sum(n for n, g in ids.values() if not g), estimated_placements=sum(est.values()), estimated=sorted(est))


def culling(props, kit, radius, budget, hyst, centre):
    """(props in the keep radius, kept after the part budget, triangles at GEN_TRIS, generated-mesh props kept, non-generated tris)."""
    r2 = (radius * hyst) ** 2
    order = sorted((((p['x'] - centre[0]) ** 2 + (p['z'] - centre[1]) ** 2), i) for i, p in enumerate(props))
    inside = [i for d, i in order if d <= r2]
    within, kept = len(inside), inside[:budget]
    effs = [eff(props[i], kit) for i in kept]
    gen = sum(1 for g, _ in effs if g)
    fixed = sum(t for g, t in effs if not g)  # measured kit meshes
    return within, len(kept), fixed + gen * GEN_TRIS, gen, fixed


def estimate(runner, v3=False):
    ctext = (ROOT / 'src/shared/Config.luau').read_text()
    cull = {}
    for c in ('Phone', 'Tablet', 'Desktop'):
        seg = ctext[ctext.index(c + ' = {radius'):]
        cull[c] = dict(radius=int(num(seg, 'radius')), budget=int(num(seg, 'budget')))
    hyst, food_factor = num(ctext, 'Hysteresis'), num(ctext, 'FoodRadiusFactor')
    food_parts = int(num(ctext, 'FoodSectorCount')) ** 2 * int(num(ctext, 'FoodClusterItems'))
    area = (2 * HALF) ** 2
    res = dict(guidance={k: v[0] for k, v in GUIDANCE.items()}, cull=cull, hysteresis=hyst, food_parts=food_parts, profiles={})
    for name in ('default', 'playtest') + (('v3',) if v3 else ()):
        props, kit, cfg, colossal, extra = _run(runner, name)
        fp = extra.get('food', food_parts)  # v3: the real food map (WorldLayer cells), else the old sector formula
        P = dict(kit_on='WorldArtMode = "BiomeKit"' in cfg, placements=len(props), by_kind={}, by_biome={})
        for p in props:
            for key, d in (('by_kind', p['layer']), ('by_biome', p['biome'])):
                row = P[key].setdefault(d, dict(props=0, colliders=0, tris=0, gen=0))
                row['props'] += 1
                row['colliders'] += kit[p['id']]['colliders']
                row['tris'] += tris_of(p, kit)
                row['gen'] += eff(p, kit)[0]
        P['mesh_parts'] = len(props)
        P['coverage'] = coverage(props, kit)
        P['food_parts'] = fp
        if name == 'v3':
            fills = [p for p in props if p['layer'] == 'fill']
            P['fill'] = dict(pieces=len(fills), ground=sum(1 for p in fills if p['biome'] == 'fill-ground'), set_pieces=sum(1 for p in fills if p['biome'] == 'fill-set'),
                             colliders=sum(kit[p['id']]['colliders'] for p in fills))
        P['collider_parts'] = sum(r['colliders'] for r in P['by_kind'].values())
        P['tris_total'] = sum(r['tris'] for r in P['by_kind'].values())
        P['gen_props'] = sum(r['gen'] for r in P['by_kind'].values())
        P['kit_parts_total'] = P['mesh_parts'] + P['collider_parts']
        P['cull'] = {}
        P['colossal'] = {}
        for cls, c in cull.items():
            spawn = culling(props, kit, c['radius'], c['budget'], hyst, SPAWN)
            worst, wc = (0, 0, 0), SPAWN
            for gx in range(-HALF, HALF + 1, 64):
                for gz in range(-HALF, HALF + 1, 64):
                    r = culling(props, kit, c['radius'], c['budget'], hyst, (gx, gz))
                    if r[1] > worst[1]:
                        worst, wc = r, (gx, gz)
            food_in = min(fp, round(fp * math.pi * (c['radius'] * food_factor) ** 2 / area))
            P['cull'][cls] = dict(spawn=spawn, worst=worst, worst_at=wc, food_visible=food_in)
            # BD-475: colossal ancient trees with fake ids, same spots as the culling above (see COLOSSAL_DUMP)
            dflt, ceil_, bound = colossal[(cls, 'default')], colossal[(cls, 'ceiling')], colossal[(cls, 'bound')]
            at = dflt[wc]
            total = at['total']
            spot_delta = max(r['tris'] - r['today'] * GEN_TRIS for r in dflt.values())
            P['colossal'][cls] = dict(
                ancient_trees=total, standin_all_tris=total * GEN_TRIS, worst_at=wc,
                standin_n=at['today'], standin_tris=at['today'] * GEN_TRIS,
                default=dict(lod0=at['lod0'], lod1=at['lod1'], tris=at['tris'], max_tris=max(r['tris'] for r in dflt.values()),
                             max_lod0=max(r['lod0'] for r in dflt.values()), max_over_standin=spot_delta),
                bound=dict(lod0=bound[wc]['lod0'], lod1=bound[wc]['lod1'], tris=bound[wc]['tris'], max_tris=max(r['tris'] for r in bound.values()),
                           max_over_standin=max(r['tris'] - r['today'] * GEN_TRIS for r in bound.values())),
                ceiling=dict(lod0=ceil_[wc]['lod0'], lod1=ceil_[wc]['lod1'], tris=ceil_[wc]['tris'], max_tris=max(r['tris'] for r in ceil_.values()),
                             max_lod0=max(r['lod0'] for r in ceil_.values()),
                             max_parts=max(r['lod0'] + r['lod1'] for r in ceil_.values())))
        if not P['kit_on']:
            lw, lf, per = vwa.legacy_parts()
            P['legacy_props_parts'], P['legacy_food_parts'], P['legacy_per'] = lw, lf, per
        res['profiles'][name] = P
    legacy = {n: len(re.findall(r'<Item class="(?:Wedge|Mesh)?Part"', (ROOT / 'resources/roblox' / (n + '.rbxmx')).read_text(errors='ignore')))
              for n in ('compy', 'raptor', 'stegosaurus', 'ankylosaurus', 'triceratops', 'tyrannosaurus')}
    nt = (ROOT / 'src/shared/NpcPredatorRules.luau').read_text()
    npcs = min(int(num(nt, 'MaxNpcs')), int(num(nt, 'MinNpcs')) + (PLAYERS - 1) // int(num(nt, 'PlayersPerExtraNpc')))
    dinos = PLAYERS + npcs
    lt = (ROOT / 'src/shared/LowPolyTexture.luau').read_text()
    big, small = int(num(lt, 'Texture.BigCap')), int(num(lt, 'Texture.SmallCap'))
    distinct = min(big // 2, small // 5)
    res['dinos'] = dict(players=PLAYERS, npcs=npcs, dinos=dinos, legacy_parts_per=legacy,
                        legacy_parts_peak=[min(legacy.values()) * dinos, max(legacy.values()) * dinos],
                        legacy_tris_peak=[min(legacy.values()) * dinos * WEDGE_TRIS, max(legacy.values()) * dinos * WEDGE_TRIS],
                        low_parts_peak=LOWPOLY_PARTS * dinos, low_tris_peak=round(LOWPOLY_FACES * dinos),
                        distinct_cap=distinct, img_mib_cap=round(distinct * IMG_MIB_PER_DINO, 2), img_mib_12=round(12 * IMG_MIB_PER_DINO, 2))
    # per second: cave docs/104 (25 desktop / 10 phone); cosmetics = ESTIMATE (aura 8..12/s from CosmeticEffects, trail guessed 20/s)
    res['particles'] = dict(cave_desktop=25, cave_phone=10, aura_per_dino=12, trail_per_dino=20, cosmetics_peak=dinos * 32,
                            weather_concurrent_cap=6000, weather_phone_density=.5)
    # whole phone scene at the worst arena spot (Phone class): culled props + all colliders + visible food + dinos + the rest
    # BD-1325: IslandLife (client only, pooled, culled at 150 studs) at the PHONE caps: baby dinos x LOWPOLY_PARTS (ESTIMATE: one MeshPart per body part,
    # like the player dinos), butterflies (the two spawn-plaza flocks are BigFlock x bigger and one more), dragonflies and gulls (one MeshPart model each).
    il = (ROOT / 'src/shared/IslandLife.luau').read_text()
    cap = {k: int(v) for k, v in re.findall(r'(\w+) = (\d+)', re.search(r'Phone = \{([^}]*)\}', il).group(1))}
    big = num(il, 'IslandLife.BigFlock')
    life = cap['babies'] * LOWPOLY_PARTS + cap['flocks'] * (math.ceil(cap['perFlock'] * big) + 1) + cap['dragonflies'] + cap['gulls']
    res['island_life_phone_parts'] = life
    RESIDUAL = 600  # derived: verify_world_art RESIDUAL_PARTS (hub, boundary, arch, spring, rigs)
    for n, P in res['profiles'].items():
        w = P['cull']['Phone']
        cls_ = 'Phone'
        kit_parts = w['worst'][1] + P['collider_parts'] if P['kit_on'] else None
        P['join_parts'] = (P['kit_parts_total'] if P['kit_on'] else P['legacy_props_parts']) + (P['food_parts'] if P['kit_on'] else P['legacy_food_parts']) + RESIDUAL
        P['phone_scene'] = dict(
            world_parts_lowpoly=(w['worst'][1] + P['collider_parts'] + w['food_visible'] + RESIDUAL + res['dinos']['low_parts_peak'] + (life if n == 'v3' else 0)) if P['kit_on'] else None,
            world_tris_low=(w['worst'][4] + w['worst'][3] * GEN_LOW) if P['kit_on'] else None,
            world_tris_mid=w['worst'][2] if P['kit_on'] else None,
            # BD-475: the same scene with every colossal ancient tree mesh pasted (fake ids): the colossal share is swapped for the LOD0/LOD1 result
            world_tris_mid_fake_default=(w['worst'][2] - P['colossal'][cls_]['standin_tris'] + P['colossal'][cls_]['default']['tris']) if P['kit_on'] else None,
            world_tris_mid_fake_bound=(w['worst'][2] - P['colossal'][cls_]['standin_tris'] + P['colossal'][cls_]['bound']['tris']) if P['kit_on'] else None,
            world_tris_mid_fake_ceiling=(w['worst'][2] - P['colossal'][cls_]['standin_tris'] + P['colossal'][cls_]['ceiling']['tris']) if P['kit_on'] else None,
            world_tris_high=(w['worst'][4] + w['worst'][3] * GEN_HIGH) if P['kit_on'] else None)
    cc = (ROOT / 'src/shared/CombatConfig.luau').read_text()
    hz = num(cc, 'HpSendHz')
    res['combat'] = dict(hz=hz, tick=num(cc, 'TickHz'), bytes_per_update=HP_UPDATE_BYTES, combatants=dinos,
                         worst_kbs=round(dinos * hz * HP_UPDATE_BYTES / 1000, 2), typical_kbs=round(6 * hz * HP_UPDATE_BYTES / 1000, 2))
    return res


def table(res):
    L = ['| Profile / biome | props | colliders | tris (est) |', '|---|---:|---:|---:|']
    for prof, P in res['profiles'].items():
        for b, r in sorted(P['by_biome'].items()):
            L.append(f"| {prof} / {b} | {r['props']} | {r['colliders']} | {r['tris']:,} |")
    return '\n'.join(L)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--runner', required=True)
    ap.add_argument('--json')
    a = ap.parse_args()
    vwa.static_checks()
    res = estimate(a.runner, v3=True)
    print(table(res))
    for n, P in res['profiles'].items():
        print(f"\n[{n}] kit_on={P['kit_on']} mesh_parts={P['mesh_parts']} colliders={P['collider_parts']} tris~{P['tris_total']:,} generated-mesh props={P['gen_props']}")
        c = P['coverage']
        print(f"   triangle sources: {c['measured_ids']} of {c['ids']} ids measured ({c['measured_placements']} placements), {c['estimated_ids']} ids estimated at GEN_TRIS ({c['estimated_placements']} placements; no repo mesh file)")
        for k, r in sorted(P['by_kind'].items()):
            print(f"   {k:12s} props {r['props']:5d} colliders {r['colliders']:4d} tris {r['tris']:,}")
        for c, r in P['cull'].items():
            print(f"   cull {c:8s} spawn(within,kept,tris)={r['spawn']} worst={r['worst']} at {r['worst_at']} food visible ~{r['food_visible']}")
        for c, r in P['colossal'].items():
            d, k = r['default'], r['ceiling']
            print(f"   colossal fake ids {c:8s} {r['ancient_trees']} ancient trees (all as stand-ins {r['standin_all_tris']:,} tris); at {r['worst_at']}: stand-ins {r['standin_n']} = {r['standin_tris']:,} tris, "
                  f"default radius {d['lod0']} LOD0 + {d['lod1']} LOD1 = {d['tris']:,} (max any spot {d['max_tris']:,}, most LOD0 {d['max_lod0']}; LOD0 slots always full: {r['bound']['tris']:,}), "
                  f"ceiling radius {k['lod0']} + {k['lod1']} = {k['tris']:,} (max any spot {k['max_tris']:,}, most parts {k['max_parts']})")
        if not P['kit_on']:
            print(f"   legacy world props ~{P['legacy_props_parts']:,} parts, legacy food ~{P['legacy_food_parts']:,}")
    for n, P in res['profiles'].items():
        print(f"[{n}] parts loaded at join ~{P['join_parts']:,}; phone worst-spot scene {P['phone_scene']}")
    if 'island_life_phone_parts' in res:
        print('island life (client only, phone caps) parts:', res['island_life_phone_parts'], '| v3 fill:', res['profiles']['v3'].get('fill'))
    for k in ('dinos', 'particles', 'combat'):
        print(k, json.dumps(res[k]))
    if a.json:
        Path(a.json).write_text(json.dumps(res, indent=1))


if __name__ == '__main__':
    main()
