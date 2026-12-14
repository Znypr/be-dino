#!/usr/bin/env python3
"""BD-1535 (owner 2026-12-14, "REAL bonuses"): the amplifiers, behind Config.AmplifiersEnabled.

Runs the REAL Shared/AmplifierRules, Shared/ShopV2Rules (the bundle catalog), server/ProfileAmplifiers (the repository part, with an in-memory
store whose UpdateAsync calls the transform like Roblox) and server/AmplifierService in the pinned Luau runtime and checks:
  * rules: the percents of owned parts add up per kind and are CAPPED (growth 20, speed 30, food 40) even when the catalog says more; unknown,
    repeated, stale, non-string and oversized stored entries are dropped; a stored value of another shape reads as none; factor() never lowers
    below 1 and never passes 1 + cap; NaN / negative / unknown kinds are 1; the HUD rows list only kinds above 0;
  * the Studio-only grant: it works ONLY with all of Studio, an unpublished place, the local in-memory profile and the Studio test wallet
    (every one of them is switched off in turn: refused, nothing read or written); a lease lost writes nothing; a bad bundle id is refused
    before any read; owning twice is "unchanged" with no write; the stored field is additive (nothing else changes, the revision moves once);
    an old profile without the field shows 0 and a stored value of another shape is replaced only by a grant;
  * flag off: amplifierTotals nil, grant disabled, factors exactly (1, 1, 1), start() returns at once, no store request, no profile read;
  * the service: factors come from the cached profile only, a failing read is no bonus, the whole percents are published as player attributes,
    the Studio start grants both packs once (the repository gate decides);
  * source guards: the flag ships false once and is pinned off in the default release profile; ProgressionService multiplies the factors in
    after the weather / potion caps and only behind the flag; Bootstrap requires the service only with the flag; ProfileRepository loads the
    part; every repository function tests the flag first; there is NO remote and no Robux / purchase call in any new file; the field is
    written only by ProfileAmplifiers; AmplifierRules requires nothing.
The mutants put each defect back and a check must fail. NOT Studio evidence.
Usage: python tools/verify_amplifiers.py --runner luau.exe [--no-mutants]"""
from pathlib import Path
import argparse
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
FILES = {
    'rules': 'src/shared/AmplifierRules.luau', 'shop': 'src/shared/ShopV2Rules.luau', 'part': 'src/server/ProfileAmplifiers.luau',
    'service': 'src/server/AmplifierService.luau', 'repo': 'src/server/ProfileRepository.luau', 'config': 'src/shared/Config.luau',
    'progression': 'src/server/ProgressionService.luau', 'boot': 'src/server/Bootstrap.server.luau', 'profiles': 'tools/release_profiles.py',
    'rows': 'src/client/AmplifierRows.luau', 'fx': 'src/shared/FxRecipes.luau', 'assets': 'src/shared/EffectAssets.luau', 'core': 'src/shared/PrivateStateCore.luau',
}

LUAU = r'''
local fails = {}
local function check(ok, what) if not ok then table.insert(fails, what) end end
local A = require("AmplifierRules")
local Shop = require("ShopV2Rules")
local B = Shop.Bundles
local function same(a, b) if #a ~= #b then return false end for i = 1, #a do if a[i] ~= b[i] then return false end end return true end

-- the catalog the numbers come from (PROVISIONAL, owner 2026-12-13): written here independently of ShopV2Rules
local perks = Shop.perkFor("fire")
check(#perks == 3 and perks[1].kind == "growth" and perks[1].percent == 10 and perks[2].kind == "speed" and perks[2].percent == 15 and perks[3].kind == "food" and perks[3].percent == 20, "fire perks 10 / 15 / 20")
check(A.CapPercent.growth == 20 and A.CapPercent.speed == 30 and A.CapPercent.food == 40, "caps = the two bundles together")

-- totals
local t = A.totals(nil, B)
check(t.growth == 0 and t.speed == 0 and t.food == 0, "nothing owned = 0")
t = A.totals({"fire:effect"}, B)
check(t.growth == 10 and t.speed == 0 and t.food == 0, "Effect = +10 growth")
t = A.totals({"fire:trail", "electric:steps"}, B)
check(t.growth == 0 and t.speed == 15 and t.food == 20, "Trail +15 speed, Footsteps +20 food")
local all = {}
for _, key in A.packKeys("fire", B) do table.insert(all, key) end
for _, key in A.packKeys("electric", B) do table.insert(all, key) end
check(#all == 10, "two packs x five parts")
t = A.totals(all, B)
check(t.growth == 20 and t.speed == 30 and t.food == 40, "both packs = the cap exactly")
-- a catalog that says 500 can never pass the cap
local huge = {{id = "x", parts = {{id = "a", perk = {kind = "growth", percent = 500}}, {id = "b", perk = {kind = "growth", percent = 500}}, {id = "c", perk = {kind = "speed", percent = 0 / 0}},
    {id = "d", perk = {kind = "speed", percent = -50}}, {id = "e", perk = {kind = "magic", percent = 10}}, {id = "f", perk = {kind = "food", percent = math.huge}}}}}
t = A.totals({"x:a", "x:b", "x:c", "x:d", "x:e", "x:f"}, huge)
check(t.growth == 20, "growth capped at 20 even for 1000")
check(t.speed == 0, "NaN / negative perks add nothing")
check(t.food == 40, "an infinite perk is capped, not infinite")
local function near(a, b) return math.abs(a - b) < 1e-9 end
check(near(select(1, A.factors({"x:a"}, huge)), 1.2), "factor of a capped sum")
-- junk stored values
check(#A.clean("fire:effect", B) == 0 and #A.clean(5, B) == 0 and #A.clean(nil, B) == 0 and #A.clean(true, B) == 0, "another shape = none")
local junk = A.clean({"fire:effect", "fire:effect", "nope:effect", "fire:nope", 5, {}, "fire:Effect", "fire", ":", string.rep("a", 80), "fire:trail"}, B)
check(same(junk, {"fire:effect", "fire:trail"}), "unknown, repeated, odd entries are dropped")
local many = {}
for i = 1, 100 do table.insert(many, "fire:effect") end
check(#A.clean(many, B) == 1, "100 repeats = 1")
check(same(A.clean({"fire:trail", "electric:effect", "fire:effect"}, B), {"electric:effect", "fire:effect", "fire:trail"}), "sorted")
local merged, changed = A.merge({"fire:effect"}, {"fire:effect"}, B)
check(changed == false and #merged == 1, "merge of an owned part = unchanged")
merged, changed = A.merge({"junk"}, {"fire:effect"}, B)
check(changed == true and same(merged, {"fire:effect"}), "merge replaces junk")
merged, changed = A.merge(nil, A.packKeys("fire", B), B)
check(changed == true and #merged == 5, "merge of a pack = 5 parts")
check(#A.packKeys("nope", B) == 0 and #A.packKeys(nil, B) == 0 and #A.packKeys(5, B) == 0 and #A.packKeys({}, B) == 0, "bad pack ids give no keys")
-- factor
check(near(A.factor("growth", 10), 1.1) and near(A.factor("speed", 15), 1.15) and near(A.factor("food", 20), 1.2), "factors")
check(near(A.factor("growth", 1e9), 1.2) and A.factor("growth", -5) == 1 and A.factor("growth", 0 / 0) == 1 and A.factor("growth", "x") == 1 and A.factor("magic", 10) == 1, "factor clamps")
local g, s, f = A.factors(nil, B)
check(g == 1 and s == 1 and f == 1, "no parts = exactly 1, 1, 1")
-- rows
local rows = A.rows({growth = 10, speed = 0, food = 20.7})
check(#rows == 2 and rows[1].text == "+10% Growth" and rows[2].text == "+20% Food", "rows: only kinds above 0, whole percents")
check(#A.rows(nil) == 0 and #A.rows({growth = 0 / 0, speed = -1}) == 0 and A.rows({growth = 999})[1].percent == 20, "rows: junk = none, capped")
-- the Studio gate truth table
local flags = {true, false}
for _, a in flags do for _, b in {0, 5} do for _, c in flags do for _, d in flags do
    local want = a and b == 0 and c and d
    check(A.grantAllowed(a, b, c, d) == want, "gate " .. tostring(a) .. tostring(b) .. tostring(c) .. tostring(d))
end end end end
check(A.grantAllowed(nil, 0, true, true) == false and A.grantAllowed(true, nil, true, true) == false and A.grantAllowed(true, 0, "yes", true) == false, "gate: odd values refuse")

-- ----------------------------------------------------------------------------------------------------- the repository part
local cfg = require("Config")
local function copy(t0) if type(t0) ~= "table" then return t0 end local o = {} for k, v in t0 do o[k] = copy(v) end return o end
local store = {reads = 0, writes = 0, data = nil}
function store:UpdateAsync(_, fn)
    self.reads += 1
    local out = fn(copy(self.data))
    if out ~= nil then self.writes += 1 self.data = out end
    return out
end
local attrs = {}
local player = {UserId = 7, SetAttribute = function(_, k, v) attrs[k] = v end, GetAttribute = function(_, k) return attrs[k] end}
local profiles = {}
local LEASE, LOCAL = true, true
local Repo = {isLoaded = function() return true end}
local shared = {Config = cfg, ReplicatedStorage = services.ReplicatedStorage, localPreview = false,
    adopt = function(pl, prof) profiles[pl] = prof end, handleLeaseLost = function() end,
    isValidProfile = function(x) return type(x) == "table" end, keyFor = function() return "k" end, ownSession = function() return LEASE end,
    profiles = profiles, retry = function(_, fn) return true, fn() end, store = store, syncAttributes = function() end}
require("ProfileAmplifiers")(Repo, shared)
local function fresh()
    store.data = {revision = 1, session = {expiresAt = 0}, progression = {crystals = 5}, other = "keep", collection = {compy = {base = 3}}}
    profiles[player] = store.data
    store.reads, store.writes = 0, 0
end
local function setStudio(on) STUDIO = on end
-- flag off: nothing read or written
cfg.AmplifiersEnabled = false
shared.localPreview = true
setStudio(true)
fresh()
local ok, st = Repo.grantAmplifierPack(player, "fire")
check(ok == false and st == "disabled" and Repo.amplifierTotals(player) == nil and store.reads == 0 and store.writes == 0 and store.data.amplifiers == nil, "flag off: disabled, nothing read or written")
-- flag on, but not the Studio test setup: refused before any read, one gate at a time
cfg.AmplifiersEnabled = true
local function refused(label)
    fresh()
    local ok2, st2 = Repo.grantAmplifierPack(player, "fire")
    check(ok2 == false and st2 == "studio_only" and store.reads == 0 and store.writes == 0 and store.data.amplifiers == nil, "refused (" .. label .. ")")
end
setStudio(false) refused("not Studio") setStudio(true)
game.GameId = 123 refused("a published place") game.GameId = 0
shared.localPreview = false refused("no local profile") shared.localPreview = true
cfg.StudioLocalProfilesEnabled = false refused("local profiles off") cfg.StudioLocalProfilesEnabled = true
cfg.StudioTestWalletEnabled = false refused("test wallet off") cfg.StudioTestWalletEnabled = true
-- old profile: shows 0
fresh()
local tot = Repo.amplifierTotals(player)
check(tot ~= nil and tot.growth == 0 and tot.speed == 0 and tot.food == 0 and store.reads == 0, "old profile: zeros from the cache, no store request")
-- bad ids: refused before any read
for _, bad in {5, true, {}, "nope", "", "Fire", string.rep("f", 200)} do
    fresh()
    ok, st = Repo.grantAmplifierPack(player, bad)
    check(ok == false and st == "bad_request" and store.reads == 0, "bad bundle id refused: " .. tostring(bad))
end
ok, st = Repo.grantAmplifierPack(player, nil)
check(ok == false and st == "bad_request", "nil bundle id refused")
-- the grant
fresh()
ok, st = Repo.grantAmplifierPack(player, "fire")
check(ok and st == "granted" and store.writes == 1, "fire granted in one write")
check(same(store.data.amplifiers, {"fire:effect", "fire:finisher", "fire:steps", "fire:teleport", "fire:trail"}), "five fire parts stored, sorted")
check(store.data.revision == 2 and store.data.other == "keep" and store.data.collection.compy.base == 3 and store.data.progression.crystals == 5, "additive: only amplifiers and the revision move")
tot = Repo.amplifierTotals(player)
check(tot.growth == 10 and tot.speed == 15 and tot.food == 20, "fire totals from the adopted profile")
local writes = store.writes
ok, st = Repo.grantAmplifierPack(player, "fire")
check(ok and st == "unchanged" and store.writes == writes and store.data.revision == 2, "owning twice: unchanged, no write")
ok, st = Repo.grantAmplifierPack(player, "electric")
tot = Repo.amplifierTotals(player)
check(ok and st == "granted" and #store.data.amplifiers == 10 and tot.growth == 20 and tot.speed == 30 and tot.food == 40, "both packs = the caps")
-- a stored value of another shape is replaced only by a grant
fresh()
store.data.amplifiers = "v2"
profiles[player] = store.data
tot = Repo.amplifierTotals(player)
check(tot.growth == 0, "odd stored value reads as none")
ok, st = Repo.grantAmplifierPack(player, "electric")
check(ok and st == "granted" and #store.data.amplifiers == 5, "odd stored value replaced by the grant")
-- a doctored cache never sets what is stored
fresh()
local doctored = copy(store.data)
doctored.amplifiers = A.packKeys("fire", B)
profiles[player] = doctored
check(Repo.amplifierTotals(player).growth == 10, "the cache is only read for display / factors")
ok, st = Repo.grantAmplifierPack(player, "fire")
check(ok and st == "granted" and #store.data.amplifiers == 5, "the stored profile decides the grant, not the cache")
-- lease lost
fresh()
LEASE = false
ok, st = Repo.grantAmplifierPack(player, "fire")
check(ok == false and st == "lease_lost" and store.writes == 0 and store.data.amplifiers == nil, "lease lost: nothing written")
LEASE = true
-- not loaded
Repo.isLoaded = function() return false end
fresh()
ok, st = Repo.grantAmplifierPack(player, "fire")
check(ok == false and st == "profile_not_loaded" and store.reads == 0 and Repo.amplifierTotals(player) == nil, "not loaded: nothing")
Repo.isLoaded = function() return true end

-- ----------------------------------------------------------------------------------------------------- the service
local Service = require("AmplifierService")
local repoCalls = 0
local repoTotals = {growth = 10, speed = 15, food = 20}
local repoStub = {amplifierTotals = function() repoCalls += 1 return repoTotals end}
cfg.AmplifiersEnabled = false
attrs = {}
STATE = {}
g, s, f = Service.factors(repoStub, player)
check(g == 1 and s == 1 and f == 1 and repoCalls == 0 and next(STATE) == nil, "service flag off: exactly 1, 1, 1, no read, nothing published")
check(Service.start(repoStub) == nil, "service start returns at once with the flag off")
cfg.AmplifiersEnabled = true
g, s, f = Service.factors(repoStub, player)
check(math.abs(g - 1.10) < 1e-9 and math.abs(s - 1.15) < 1e-9 and math.abs(f - 1.20) < 1e-9, "service factors 1.10 / 1.15 / 1.20")
check(STATE.AmpGrowthPct == 10 and STATE.AmpSpeedPct == 15 and STATE.AmpFoodPct == 20, "whole percents published to the owner for the rows")
check(next(attrs) == nil, "nothing rides a public player attribute")
repoTotals = {growth = 9999, speed = 9999, food = 9999}
g, s, f = Service.factors(repoStub, player)
check(math.abs(g - 1.2) < 1e-9 and math.abs(s - 1.3) < 1e-9 and math.abs(f - 1.4) < 1e-9, "service factors are capped even for a doctored read")
repoTotals = nil
g, s, f = Service.factors(repoStub, player)
check(g == 1 and s == 1 and f == 1 and STATE.AmpGrowthPct == 0, "no totals (not loaded) = no bonus, rows cleared")
local boom = {amplifierTotals = function() error("boom") end}
g, s, f = Service.factors(boom, player)
check(g == 1 and s == 1 and f == 1, "a failing read is no bonus")
-- the Studio start grants both packs once
local granted = {}
local grantRepo = {grantAmplifierPack = function(_, id) table.insert(granted, id) return true, "granted" end}
attrs = {ProfileState = "Loaded"}
PLAYERS = {player}
check(Service.start(grantRepo) == true, "service start runs with the flag on")
check(same(granted, {"fire", "electric"}), "start grants both packs once through the repository gate")
attrs.ProfileState = "Loaded"
Service.start(grantRepo)
check(#granted == 2, "a player is asked once, never again in the same session")

-- ----------------------------------------------------------------------------------------------------- the Electro FX recipe (pure data)
local Fx = require("FxRecipes")
local E = Fx.Electro
check(#Fx.electroLayers(nil) == 0 and #Fx.electroLayers({}) == 0 and #Fx.electroLayers("x") == 0, "electro: nothing owned = no layers")
check(#Fx.electroLayers({effect = true}) == #E.aura and #Fx.electroLayers({trail = true}) == #E.trail and #Fx.electroLayers({steps = true}) == #E.steps, "electro: each part adds its own layers")
check(#Fx.electroLayers({effect = true, trail = true, steps = true, finisher = true}) == #E.aura + #E.trail + #E.steps, "electro: look-only parts add nothing here")
for _, list in {E.aura, E.trail, E.steps} do
    for _, layer in list do
        check(layer.life == nil or layer.life <= Fx.Timing.maxLife, "electro: " .. layer.id .. " life within the calm limit")
        check(layer.alpha == nil or (layer.alpha > 0 and layer.alpha <= 1), "electro: " .. layer.id .. " alpha")
        check(layer.kind == "glow" or layer.kind == "emitter" or layer.kind == "ring" or layer.kind == "spiral" or layer.kind == "trail" or layer.kind == "burst", "electro: " .. layer.id .. " uses a known layer kind")
        for _, name in layer.grad or {} do check(E.palette[name] ~= nil, "electro: " .. layer.id .. " palette name " .. name) end
        check(layer.tex == nil or type(layer.tex) == "string", "electro: texture KEYS only, never an id")
    end
end
check(Fx.electroTextures(nil) == nil and Fx.electroTextures(function() return false end) == nil, "electro: no lab texture unless it loads")
check(Fx.electroTextures(function(id) return id ~= 12414458390 end) == nil, "electro: one missing texture = none of them (keep the existing trail)")
local lab = Fx.electroTextures(function() return true end)
check(lab ~= nil and lab.glow == 13712011229 and #lab.core == 3, "electro: all four lab textures when all load")
local did, nextAt = Fx.electroStep(2, 10, 0)
check(did == false and nextAt == 0, "electro: standing still = no crackle")
did, nextAt = Fx.electroStep(8, 10, 0)
check(did == true and math.abs(nextAt - 10.28) < 1e-9, "electro: a step crackles and waits 0.28 s")
did, nextAt = Fx.electroStep(8, 10.1, nextAt)
check(did == false, "electro: never faster than one crackle per step")

if #fails > 0 then print("FAIL " .. table.concat(fails, "; ")) else print("OK") end
'''


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


def run(runner, texts):
    mods = {'AmplifierRules': texts['rules'], 'ShopV2Rules': texts['shop'], 'FxRecipes': texts['fx'], 'ProfileAmplifiers': texts['part'], 'AmplifierService': texts['service'],
            'PrivateState': 'return {set = function(_, name, value) STATE[name] = value end}',
            'Config': 'return {AmplifiersEnabled = false, StudioLocalProfilesEnabled = true, StudioTestWalletEnabled = true, ProfileLeaseSeconds = 300}'}
    shim = [
        'local loaders, cache = {}, {}',
        'local function require(name) if cache[name] == nil then cache[name] = loaders[name]() end return cache[name] end',
        'STUDIO = true',
        'PLAYERS = {}',
        'local signal = {Connect = function() return {Disconnect = function() end} end}',
        'local services = {',
        '  ReplicatedStorage = {Shared = {Config = "Config", AmplifierRules = "AmplifierRules", ShopV2Rules = "ShopV2Rules"}},',
        '  RunService = {IsStudio = function() return STUDIO end},',
        '  Players = {PlayerAdded = signal, GetPlayers = function() return PLAYERS end}}',
        'local game = {GameId = 0, GetService = function(_, name) return services[name] end}',
        'STATE = {}',
        'local script = {Parent = {PrivateState = "PrivateState"}}',
        'NOW = 50000',
        'local os = {time = function() return NOW end, clock = function() return 0 end}',
        'local task = {spawn = function(f, ...) f(...) end}',
        'local function warn() end',
    ]
    for name, text in mods.items():
        shim.append('loaders["%s"] = function()\n%s\nend' % (name, text.replace('--!strict', '')))
    # the player mock needs GetAttributeChangedSignal for the service start
    source = '\n'.join(shim) + '\n' + LUAU.replace('SetAttribute = function(_, k, v) attrs[k] = v end,',
                                                  'SetAttribute = function(_, k, v) attrs[k] = v end, GetAttributeChangedSignal = function() return signal end,')
    with tempfile.NamedTemporaryFile('w', suffix='.luau', delete=False, encoding='utf-8') as handle:
        handle.write(source)
        path = handle.name
    result = subprocess.run([runner, path], capture_output=True, text=True, timeout=60)
    Path(path).unlink(missing_ok=True)
    out = (result.stdout + result.stderr).strip()
    return out.splitlines()[-1] if out else 'FAIL no output'


def code_only(text):
    return '\n'.join(line.split('--', 1)[0] for line in text.splitlines())


def guards(t):
    problems = []
    if len(re.findall(r'^    AmplifiersEnabled = false,', t['config'], re.M)) != 1:
        problems.append('Config.AmplifiersEnabled must ship false exactly once')
    if '_flag_off("AmplifiersEnabled",' not in t['profiles']:
        problems.append('release_profiles.py must pin AmplifiersEnabled off in the default profile')
    if '_flag_off("StudioTestWalletEnabled"' not in t['profiles'] and 'STUDIO_LOCAL_FLAGS = ["StudioLocalProfilesEnabled", "StudioTestWalletEnabled"' not in t['profiles']:
        problems.append('release_profiles.py must keep the Studio test wallet pinned for release builds')
    if '"AmpGrowthPct", "AmpSpeedPct", "AmpFoodPct",' not in t['core']:
        problems.append('PrivateStateCore: the three percents are PRIVATE names (owner only, never a public attribute)')
    if 'SetAttribute' in code_only(t['service']):
        problems.append('AmplifierService publishes nothing as a public Player attribute')
    if 'require(script.Parent.ProfileAmplifiers)(ProfileRepository, shared)' not in t['repo']:
        problems.append('the repository part must be loaded')
    prog = code_only(t['progression'])
    flag_line = [line for line in prog.splitlines() if 'AmplifierService' in line]
    if len(flag_line) != 1 or 'GameConfig.AmplifiersEnabled==true then' not in flag_line[0] or 'growth*=ampGrowth speed*=ampSpeed loot*=ampFood' not in flag_line[0]:
        problems.append('ProgressionService: the factors are multiplied in by ONE line, only behind the flag')
    elif prog.find('Rules.multipliers(') > prog.find('AmplifierService'):
        problems.append('ProgressionService: the factors come AFTER the weather / potion multipliers and their caps')
    if 'AmplifiersEnabled == true then require(script.Parent.AmplifierService).start(ProfileRepository) end' not in t['boot']:
        problems.append('AmplifierService is required only with the flag')
    if 'if Config.AmplifiersEnabled ~= true then return nil end' not in t['service']:
        problems.append('AmplifierService.start returns at once with the flag off')
    if 'if Config.AmplifiersEnabled ~= true then return 1, 1, 1 end' not in t['service']:
        problems.append('AmplifierService.factors is exactly 1, 1, 1 with the flag off')
    part = t['part']
    for fn in ('function ProfileRepository.amplifierTotals', 'function ProfileRepository.grantAmplifierPack'):
        if 'if Config.AmplifiersEnabled ~= true then' not in part.split(fn, 1)[-1].split('\n')[1]:
            problems.append(fn + ' must test the flag first')
    code_part = code_only(part)
    if 'local localPreview = shared.localPreview' not in code_part or 'localPreview ~= true or not A.grantAllowed(game:GetService("RunService"):IsStudio(), game.GameId, Config.StudioLocalProfilesEnabled and localPreview, Config.StudioTestWalletEnabled and localPreview)' not in code_part:
        problems.append('the grant is gated on Studio + GameId 0 + local profiles + the test wallet')
    if code_part.index('studio_only') > code_part.index('store:UpdateAsync'):
        problems.append('the Studio gate comes before the store request')
    if 'if not ownSession(profile) then leaseLost = true return nil end' not in part:
        problems.append('the grant checks the lease')
    for name in ('rules', 'part', 'service', 'rows'):
        code = code_only(t[name])
        for banned in ('RemoteEvent', 'RemoteFunction', 'OnServerEvent', 'OnServerInvoke', 'MarketplaceService', 'PromptProductPurchase', 'PromptPurchase', 'Robux'):
            if banned in code and not (name == 'rows' and banned == 'Robux'):
                problems.append('%s: no remote, purchase or Robux: %s' % (FILES[name], banned))
    fx = t['fx'].split('R.Electro = {', 1)[-1]
    for key in sorted(set(re.findall(r'tex = "([A-Za-z]+)"', fx.split('return R', 1)[0]))):
        if '%s =' % key not in t['assets'] and '"%s"' % key not in t['assets']:
            problems.append('FxRecipes.Electro uses a texture key that EffectAssets does not have: ' + key)
    if re.search(r'\brequire\s*\(', code_only(t['rules'])):
        problems.append('AmplifierRules requires nothing (pure)')
    for path in sorted((ROOT / 'src').rglob('*.luau')):
        rel = path.relative_to(ROOT).as_posix()
        if rel == FILES['part']:
            continue
        if re.search(r'\.amplifiers\s*=[^=]', code_only(path.read_text(encoding='utf-8'))):
            problems.append('amplifiers is written only by ProfileAmplifiers: ' + rel)
    return problems


def evaluate(runner, texts):
    return run(runner, texts), guards(texts)


MUTANTS = [
    ('Studio gate dropped to Studio only', 'rules', 'return isStudio == true and gameId == 0 and localProfiles == true and testWallet == true', 'return isStudio == true'),
    ('GameId gate removed', 'rules', 'return isStudio == true and gameId == 0 and', 'return isStudio == true and'),
    ('repository ignores the local preview', 'part', 'if localPreview ~= true or not A.grantAllowed(game:GetService("RunService"):IsStudio(), game.GameId, Config.StudioLocalProfilesEnabled and localPreview, Config.StudioTestWalletEnabled and localPreview) then',
     'if not A.grantAllowed(game:GetService("RunService"):IsStudio(), game.GameId, Config.StudioLocalProfilesEnabled, Config.StudioTestWalletEnabled) then'),
    ('cap removed', 'rules', 'for _, kind in M.Kinds do sums[kind] = math.min(sums[kind], M.CapPercent[kind]) end', ''),
    ('factor clamp removed', 'rules', 'return 1 + math.clamp(percent, 0, cap) / 100', 'return 1 + percent / 100'),
    ('repeats counted', 'rules', 'not seen[key] and #out < M.MaxStored', '#out < M.MaxStored'),
    ('stale keys kept', 'rules', 'and knownPart(key, bundles) then', 'then'),
    ('totals flag-off bypass', 'part', 'if Config.AmplifiersEnabled ~= true then return nil end', ''),
    ('grant flag-off bypass', 'part', 'if Config.AmplifiersEnabled ~= true then return false, "disabled" end', ''),
    ('lease check removed', 'part', 'if not ownSession(profile) then leaseLost = true return nil end', ''),
    ('bad bundle id accepted', 'part', 'if #add == 0 then return false, "bad_request" end', ''),
    ('service ignores the flag', 'service', 'if Config.AmplifiersEnabled ~= true then return 1, 1, 1 end', ''),
    ('service read not guarded', 'service', 'local ok, totals = pcall(repository.amplifierTotals, player)', 'local ok, totals = true, repository.amplifierTotals(player)'),
    ('progression applies without the flag', 'progression', 'if GameConfig.AmplifiersEnabled==true then local ampGrowth', 'if true then local ampGrowth'),
    ('flag ships on', 'config', '    AmplifiersEnabled = false,', '    AmplifiersEnabled = true,'),
    ('electro: lab texture used unverified', 'fx', 'if loaded == nil then return nil end', 'if loaded == nil then loaded = function() return true end end'),
    ('electro: one missing texture tolerated', 'fx', 'for _, id in c.core do if not loaded(id) then return nil end end', ''),
    ('electro: unknown texture key', 'fx', 'tex = "glowPlate", count = 2', 'tex = "labBoltSheet", count = 2'),
    ('electro: step cadence removed', 'fx', 'if speed < R.Electro.stepMinSpeed or now < nextAt then return false, nextAt end', 'if speed < R.Electro.stepMinSpeed then return false, nextAt end'),
    ('percents published as public attributes', 'service', 'PrivateState.set(player, "AmpGrowthPct", percent("growth"))', 'player:SetAttribute("AmpGrowthPct", percent("growth"))'),
    ('a remote appears', 'service', 'local AmplifierService = {}', 'local AmplifierService = {}\nlocal r = Instance.new("RemoteFunction")'),
]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--runner', required=True)
    parser.add_argument('--no-mutants', action='store_true')
    args = parser.parse_args()
    texts = {key: read(path) for key, path in FILES.items()}
    texts['profiles'] = read(FILES['profiles'])
    result, problems = evaluate(args.runner, texts)
    failed = False
    if result != 'OK':
        print('FAIL luau: ' + result)
        failed = True
    for p in problems:
        print('FAIL guard: ' + p)
        failed = True
    if failed:
        return 1
    print('amplifiers: rules, repository part, service and source guards OK')
    if not args.no_mutants:
        for name, key, old, new in MUTANTS:
            if old not in texts[key]:
                print('FAIL mutant text not found: ' + name)
                return 1
            mutated = dict(texts)
            mutated[key] = texts[key].replace(old, new, 1)
            m_result, m_problems = evaluate(args.runner, mutated)
            if m_result == 'OK' and not m_problems:
                print('FAIL mutant survived: ' + name)
                return 1
        print('amplifiers: %d mutants all caught' % len(MUTANTS))
    return 0


if __name__ == '__main__':
    sys.exit(main())
