#!/usr/bin/env python3
"""BD-1528: Sell Dinos (OWNER 2026-12-14 menu 5), behind Config.SellDinosEnabled (off by default).

Runs the REAL Shared/SellRules, server/ProfileSell (the repository part, with an in-memory store whose UpdateAsync calls the transform like
Roblox, on the real DinosaurIdentity sidecar) and server/SellService in the pinned Luau runtime and checks:
  * price = PenRules income x 5 (PROVISIONAL), per rarity / size / Shiny / stage;
  * every refusal, each with NO write: the ridden dino (the exact look, at least one copy of it stays), a dino in a pen, a locked dino, a dino
    that is not yours / an unknown key, duplicates, NaN / non-string / too many / hole-y lists, the last dino, rate limit, a lost lease;
  * a sale removes the dinos from the identity sidecar AND the grouped collection counter in lockstep (plain, Gold, variant buckets), adds the
    crystals (capped), changes nothing else (revision +1 only), and a replay pays nothing twice;
  * flag off: no store request, no profile read; SellService answers "disabled" and never calls the repository; bad shapes are refused
    before any profile read; one request per second per player;
  * source guards: the flag ships false once, Bootstrap requires SellService only with the flag, the part is loaded, the part writes only the
    collection, the identity sidecar and the crystals, the window / button / Effects tab are behind their flags.
The mutants put each defect back and a check must fail. NOT Studio, phone or live-save evidence.
Usage: python tools/verify_sell_dinos.py --runner luau.exe [--no-mutants]"""
from pathlib import Path
import argparse
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
FILES = {
    'rules': 'src/shared/SellRules.luau', 'part': 'src/server/ProfileSell.luau', 'service': 'src/server/SellService.luau',
    'pen': 'src/shared/PenRules.luau', 'identity': 'src/server/DinosaurIdentity.luau', 'repo': 'src/server/ProfileRepository.luau',
    'boot': 'src/server/Bootstrap.server.luau', 'config': 'src/shared/Config.luau', 'inventory': 'src/client/DinosInventory.luau',
    'window': 'src/client/SellWindow.luau',
}

LUAU = r'''
local fails = {}
local function check(ok, what) if not ok then table.insert(fails, what) end end
local function copy(t) if type(t) ~= "table" then return t end local o = {} for k, v in t do o[k] = copy(v) end return o end
local R = require("SellRules")
local Pen = require("PenRules")
local Identity = require("DinosaurIdentity")

-- price = pen income x 5
check(R.PriceFactor == 5 and R.MaxPerSale >= 1, "factor 5")
check(R.price({rarity = 1}) == 5 and R.price({rarity = 3}) == 25 and R.price({rarity = 3, shiny = true}) == 50 and R.price({rarity = 7, sizeTag = "jurassic"}) == 150 * 2 * 5, "price table")
check(R.price({rarity = 3, stage = "gold"}) == 35 and R.price({rarity = 1, sizeTag = "tiny"}) == 5 and R.price({rarity = 0 / 0}) == 5, "price stage / floor / NaN rank")
for rank = 1, 7 do for _, w in {"tiny", "small", "normal", "big", "gigantic", "jurassic"} do
    check(R.price({rarity = rank, sizeTag = w}) == Pen.income({rarity = rank, sizeTag = w}) * 5, "price follows PenRules")
end end
check(R.pickedText(0) == "Tap dinos to sell" and R.pickedText(3) == "3 picked" and R.soldText(2, 10) == "Sold 2 for 10 crystals!", "kid words")
check(R.statusText("last_dino") == "Keep at least one dino!" and R.statusText("nope") == "Could not sell. Try again.", "status words")
check(R.blocked({instanceId = "a", inPen = true}, nil) == "In pen" and R.blocked({instanceId = "a"}, "a") == "Riding" and R.blocked({instanceId = "a", locked = true}, nil) == "Locked"
    and R.blocked({instanceId = "a", auraCount = 1}, nil) == "Locked" and R.blocked({instanceId = "a"}, "b") == nil, "blocked words")

-- the pure check
local function ctx(extra)
    local c = {owned = {a = {rarity = 1}, b = {rarity = 3}, c = {rarity = 1}, d = {rarity = 2}}, ownedCount = 4, penned = {}, marked = {}, equipped = {}, keepOne = {}}
    for k, v in extra or {} do c[k] = v end
    return c
end
local ok, st, total, list = R.check({"b", "a"}, ctx())
check(ok and st == "ok" and total == 30 and #list == 2 and list[1] == "a", "a sale: total 30, sorted ids")
local function refused(ids, c, status, what) local o, s, t = R.check(ids, c) check(o == false and s == status and t == 0, what .. " (" .. tostring(s) .. ")") end
refused({"a", "a"}, ctx(), "duplicate", "duplicates")
refused({"zzz"}, ctx(), "not_owned", "unknown key")
refused({"a", "zzz"}, ctx(), "not_owned", "one unknown key refuses all")
refused({"a"}, ctx({penned = {a = true}}), "in_pen", "in a pen")
refused({"a"}, ctx({equipped = {a = true}}), "equipped", "the ridden copy")
refused({"a"}, ctx({marked = {a = true}}), "locked", "locked")
refused({"a", "c"}, ctx({keepOne = {{"a", "c"}}}), "equipped", "every copy of the ridden look")
refused({"a", "b", "c", "d"}, ctx(), "last_dino", "the last dino")
refused({"a", "b", "c"}, ctx({ownedCount = 3}), "last_dino", "the last dino (count)")
refused({}, ctx(), "bad_request", "empty list")
refused("a", ctx(), "bad_request", "a string")
refused(nil, ctx(), "bad_request", "nil")
refused({1}, ctx(), "bad_request", "a number id")
refused({0 / 0}, ctx(), "bad_request", "a NaN id")
refused({""}, ctx(), "bad_request", "an empty id")
refused({string.rep("x", R.MaxIdLength + 1)}, ctx(), "bad_request", "a long id")
refused({a = "a"}, ctx(), "bad_request", "a map")
refused({[1] = "a", [3] = "c"}, ctx(), "bad_request", "a list with a hole")
refused({{}}, ctx(), "bad_request", "a table id")
refused({"a"}, ctx({ownedCount = 0 / 0}), "bad_request", "NaN owned count")
refused({"a"}, nil, "bad_request", "no context")
local many, owned = {}, {}
for i = 1, R.MaxPerSale + 1 do many[i] = "i" .. i owned["i" .. i] = {rarity = 1} end
refused(many, ctx({owned = owned, ownedCount = 500}), "bad_request", "too many")
table.remove(many)
ok = R.check(many, ctx({owned = owned, ownedCount = 500}))
check(ok, "exactly MaxPerSale is fine")
ok = R.check({"a", "b"}, ctx({keepOne = {{"a", "b", "c"}}}))
check(ok, "one copy of the ridden look stays: fine")

-- the repository part, on the real identity sidecar
local cfg = require("Config")
local store = {reads = 0, writes = 0, data = nil}
function store:UpdateAsync(_, fn)
    self.reads += 1
    local out = fn(copy(self.data))
    if out ~= nil then self.writes += 1 self.data = out end
    return out
end
local player = {UserId = 7, SetAttribute = function() end}
local profiles = {}
local LEASE = true
local Repo = {isLoaded = function() return true end}
local shared = {Config = cfg, ReplicatedStorage = services.ReplicatedStorage, DinosaurIdentity = Identity,
    ProgressionRules = {upgrade = function(p) p.progression = p.progression or {crystals = 0} return p.progression end},
    ProgressionConfig = {MaxCrystals = 2000000000},
    admit = function() return ADMIT end, adopt = function(pl, prof) profiles[pl] = prof end, handleLeaseLost = function() end,
    equippedOf = function(p) return p.equippedSpeciesId, p.equippedVariantKey end,
    identityAvailable = function(s) return type(s) == "table" end,
    isValidProfile = function(x) return type(x) == "table" end, keyFor = function() return "k" end, ownSession = function() return LEASE end,
    profiles = profiles, retry = function(_, fn) return true, fn() end, store = store, syncAttributes = function() end}
require("ProfileSell")(Repo, shared)
local function fresh(extra, collection)
    collection = collection or {compy = {base = 3, gold = 0, diamond = 0}, raptor = {base = 1, gold = 0, diamond = 0}, triceratops = {base = 1, gold = 1, diamond = 0}}
    local state = Identity.reconcile(collection, nil, "k")
    store.data = {revision = 1, session = {expiresAt = 0}, progression = {crystals = 5}, other = "keep", collection = collection, dinosaurIdentity = state,
        equippedSpeciesId = "raptor"}
    for k, v in extra or {} do store.data[k] = v end
    profiles[player] = copy(store.data)
    store.reads, store.writes = 0, 0
    ADMIT, LEASE = true, true
end
local function count(t) local n = 0 for _ in t do n += 1 end return n end
local function noWrite(what) check(store.writes == 0 and store.data.progression.crystals == 5 and count(store.data.dinosaurIdentity.instances) == 6, what .. ": nothing written") end
-- ids by the sorted bucket order: compy/base d:1-3, raptor/base d:4, triceratops/base d:5, triceratops/gold d:6
fresh()
check(store.data.dinosaurIdentity.instances["k/d:6"].stage == "gold" and store.data.dinosaurIdentity.instances["k/d:4"].speciesId == "raptor", "fixture ids")

-- flag off: nothing read or written
cfg.SellDinosEnabled = false
local ok2, st2, t2, n2 = Repo.sellDinos(player, {"k/d:1"})
check(ok2 == false and st2 == "disabled" and t2 == 0 and n2 == 0 and store.reads == 0 and store.writes == 0, "flag off: disabled, no store request")
cfg.SellDinosEnabled = true
-- a sale
local okS, stS, totalS, soldS = Repo.sellDinos(player, {"k/d:2", "k/d:1"})
local data = store.data
check(okS and stS == "sold" and totalS == 10 and soldS == 2 and store.writes == 1, "sale: 2 Common compies = 10 crystals, one write")
check(data.progression.crystals == 15 and data.collection.compy.base == 1 and data.collection.raptor.base == 1 and data.collection.triceratops.gold == 1, "sale: crystals and the grouped counter move together")
check(data.dinosaurIdentity.instances["k/d:1"] == nil and data.dinosaurIdentity.instances["k/d:2"] == nil and data.dinosaurIdentity.instances["k/d:3"] ~= nil and count(data.dinosaurIdentity.instances) == 4, "sale: exactly the picked ids left the sidecar")
check(data.other == "keep" and data.revision == 2 and data.equippedSpeciesId == "raptor", "sale: nothing else changes, revision + 1")
check(profiles[player] == data, "sale: the cache adopts the stored profile")
local c1 = data.progression.crystals
local okR, stR = Repo.sellDinos(player, {"k/d:2", "k/d:1"})
check(okR == false and stR == "not_owned" and store.data.progression.crystals == c1 and store.writes == 1, "replay: nothing paid twice")
-- the Gold copy sells from the gold counter
fresh()
okS, stS, totalS = Repo.sellDinos(player, {"k/d:6"})
check(okS and totalS == 35 and store.data.collection.triceratops.gold == 0 and store.data.collection.triceratops.base == 1, "Gold triceratops = 35 from the gold counter")
-- refusals write nothing
fresh()
local function refusedSale(ids, status, what)
    fresh()
    local o, s = Repo.sellDinos(player, ids)
    check(o == false and s == status, what .. " (" .. tostring(s) .. ")")
    noWrite(what)
end
refusedSale({"k/d:4"}, "equipped", "the ridden raptor")
refusedSale({"k/d:999"}, "not_owned", "an unknown key")
refusedSale({"k/d:1", "k/d:1"}, "duplicate", "duplicates")
refusedSale({}, "bad_request", "an empty list")
refusedSale({0 / 0}, "bad_request", "NaN")
fresh({pens = {"k/d:6"}})
check(select(2, Repo.sellDinos(player, {"k/d:6"})) == "in_pen", "a dino in a pen stays")
fresh({penPicks = {"k/d:5"}})
check(select(2, Repo.sellDinos(player, {"k/d:5"})) == "in_pen", "a picked dino stays")
fresh({equippedSpeciesId = "compy", equippedPlain = true})
check(select(2, Repo.sellDinos(player, {"k/d:1", "k/d:2", "k/d:3"})) == "equipped" and store.writes == 0, "every copy of the ridden plain look cannot go")
check(select(1, Repo.sellDinos(player, {"k/d:1", "k/d:2"})) == true and store.data.collection.compy.base == 1, "one copy of it stays: fine")
fresh({equippedSpeciesId = "triceratops"})
check(select(2, Repo.sellDinos(player, {"k/d:6"})) == "equipped", "no exact look: every copy of the ridden species stays")
fresh({equippedSpeciesId = "compy", equippedWildInstance = "k/d:3", equippedPlain = true})
check(select(2, Repo.sellDinos(player, {"k/d:3"})) == "equipped", "the equipped caught copy stays")
fresh({equippedSpeciesId = "none"})
check(select(2, Repo.sellDinos(player, {"k/d:1", "k/d:2", "k/d:3", "k/d:4", "k/d:5", "k/d:6"})) == "last_dino" and store.writes == 0, "never the last dino")
check(select(1, Repo.sellDinos(player, {"k/d:1", "k/d:2", "k/d:3", "k/d:4", "k/d:5"})) == true and count(store.data.dinosaurIdentity.instances) == 1, "all but one is fine")
fresh({equippedSpeciesId = "none"})
store.data.dinosaurIdentity.instances["k/d:1"].locked = true
profiles[player] = copy(store.data)
check(select(2, Repo.sellDinos(player, {"k/d:1"})) == "locked", "a locked dino stays")
fresh({equippedSpeciesId = "none"})
store.data.dinosaurIdentity.instances["k/d:2"].cosmetics.ownedAuraIds = {gold = true}
profiles[player] = copy(store.data)
check(select(2, Repo.sellDinos(player, {"k/d:2"})) == "locked", "a dino with a bought aura stays")
fresh()
ADMIT = false
check(select(2, Repo.sellDinos(player, {"k/d:1"})) == "rate_limited", "rate limit") noWrite("rate limit")
ADMIT, LEASE = true, false
check(select(2, Repo.sellDinos(player, {"k/d:1"})) == "lease_lost", "a lost lease") noWrite("lost lease")
LEASE = true
-- a stale cache that still shows a sold dino is refused by the STORED profile (the real check)
fresh({equippedSpeciesId = "none"})
local stale = copy(store.data)
Repo.sellDinos(player, {"k/d:1"})
profiles[player] = stale
local oo, ss = Repo.sellDinos(player, {"k/d:1"})
check(oo == false and ss == "not_owned" and store.data.progression.crystals == 10, "stale cache: the stored profile decides")
-- a variant bucket and the crystal cap
fresh({equippedSpeciesId = "none"}, {compy = {base = 1, gold = 0, diamond = 0, variants = {v1 = {count = 2, shiny = true}}}, raptor = {base = 1, gold = 0, diamond = 0}})
local vid
for id, d in store.data.dinosaurIdentity.instances do if d.bucketKey == "compy/variant/v1" then vid = id break end end
store.data.progression.crystals = 2000000000 - 3
profiles[player] = copy(store.data)
okS, stS, totalS = Repo.sellDinos(player, {vid})
check(okS and totalS == 10 and store.data.collection.compy.variants.v1.count == 1 and store.data.progression.crystals == 2000000000, "variant sells from its own counter; crystals capped")
local rest
for id, d in store.data.dinosaurIdentity.instances do if d.bucketKey == "compy/variant/v1" then rest = id end end
okS = Repo.sellDinos(player, {rest})
check(okS and store.data.collection.compy.variants.v1 == nil, "the last copy of a variant removes the variant row")
-- grouped list and sidecar disagree: sell nothing
fresh({equippedSpeciesId = "none"})
store.data.collection.compy.base = 0
profiles[player] = copy(store.data)
local before = store.writes
check(select(2, Repo.sellDinos(player, {"k/d:1"})) == "save_failed" and store.writes == before, "a counter that is already 0: sell nothing")

-- the service
local Service = require("SellService")
local calls = 0
local fake = {sellDinos = function(_, ids) calls += 1 return true, "sold", 10, #ids end}
local now = 100
Service.setClock(function() return now end)
Service.setRepository(fake)
cfg.SellDinosEnabled = false
check(Service.handle(player, {"a"}).status == "disabled" and calls == 0, "service: flag off = disabled")
cfg.SellDinosEnabled = true
local function bad(args, what)
    now += 5
    local before = calls
    local r = Service.handle(player, table.unpack(args, 1, args.n))
    check(r.ok == false and r.status == "bad_request" and calls == before, "service: " .. what)
end
bad({n = 1, nil}, "nil")
bad({n = 1, "a"}, "a string")
bad({n = 1, {}}, "an empty list")
bad({n = 1, {1}}, "a number id")
bad({n = 1, {{}}}, "a table id")
bad({n = 1, {a = "x"}}, "a map")
bad({n = 2, {"a"}, "extra"}, "an extra argument")
bad({n = 1, {string.rep("x", 200)}}, "a long id")
local big = {}
for i = 1, R.MaxPerSale + 1 do big[i] = "i" .. i end
bad({n = 1, big}, "too many")
now += 5
local r = Service.handle(player, {"a", "b"})
check(r.ok == true and r.total == 10 and r.sold == 2 and r.text == "Sold 2 for 10 crystals!" and calls == 1, "service: a good request reaches the repository")
local r2 = Service.handle(player, {"a", "b"})
check(r2.ok == false and r2.status == "rate_limited" and calls == 1, "service: one request per second")
now += 1.5
local failing = {sellDinos = function() return false, "in_pen", 0, 0 end}
Service.setRepository(failing)
local r3 = Service.handle(player, {"a"})
check(r3.ok == false and r3.status == "in_pen" and r3.text == "A dino in your pen stays.", "service: a refusal carries the kid line")
now += 2
Service.setRepository({sellDinos = function() error("boom") end})
local r4 = Service.handle(player, {"a"})
check(r4.ok == false and r4.status == "save_failed", "service: a throwing repository never reaches the client")
cfg.SellDinosEnabled = false
if #fails > 0 then print("FAIL " .. table.concat(fails, "; ")) else print("OK") end
'''


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


def run(runner, texts):
    mods = {'PenRules': texts['pen'], 'SellRules': texts['rules'], 'ProfileSell': texts['part'], 'SellService': texts['service'],
            'DinosaurIdentity': texts['identity'],
            'SecretSpeciesConfig': 'return {isSecret = function(id) return id == "pigeon" end}',
            'Config': 'return {SellDinosEnabled = false, ProfileLeaseSeconds = 300, SpeciesRarities = {compy = 1, raptor = 1, triceratops = 3}}'}
    names = {n: n for n in ('Config', 'PenRules', 'SellRules', 'SecretSpeciesConfig')}
    shim = [
        'local loaders, cache = {}, {}',
        'local function require(name) if cache[name] == nil then cache[name] = loaders[name]() end return cache[name] end',
        'local services = {ReplicatedStorage = {Shared = {%s}}}' % ', '.join('%s = "%s"' % kv for kv in names.items()),
        'local script = {Parent = {PenRules = "PenRules"}}',
        'local game = {GetService = function(_, name) return services[name] end}',
        'ADMIT = true',
        'warn = function() end',
        'local os = {time = function() return 50000 end, clock = function() return 0 end}',
    ]
    for name, text in mods.items():
        shim.append('loaders["%s"] = function()\n%s\nend' % (name, text.replace('--!strict', '')))
    source = '\n'.join(shim) + '\n' + LUAU
    with tempfile.NamedTemporaryFile('w', suffix='.luau', delete=False, encoding='utf-8') as handle:
        handle.write(source)
        path = handle.name
    result = subprocess.run([runner, path], capture_output=True, text=True, timeout=60)
    Path(path).unlink(missing_ok=True)
    out = (result.stdout + result.stderr).strip()
    lines = out.splitlines()
    if not lines:
        return 'FAIL no output'
    return lines[-1] if lines[-1] == 'OK' else ' | '.join(lines[:6])


def code_only(text):
    return '\n'.join(line.split('--', 1)[0] for line in text.splitlines())


def guards(t):
    problems = []
    if len(re.findall(r'^    SellDinosEnabled = false,$', t['config'], re.M)) != 1:
        problems.append('Config.SellDinosEnabled must ship false exactly once')
    boot = t['boot']
    if 'SellDinosEnabled == true then require(script.Parent.SellService).start(ProfileRepository) end' not in boot:
        problems.append('Bootstrap requires SellService only with the flag')
    if 'require(script.Parent.ProfileSell)(ProfileRepository, shared)' not in t['repo']:
        problems.append('the repository part must be loaded')
    part = code_only(t['part'])
    first = part.find('if Config.SellDinosEnabled ~= true then return false, "disabled", 0, 0 end')
    if first < 0 or first > part.find('ProfileRepository.isLoaded(player)'):
        problems.append('ProfileSell: the flag test comes before any profile read')
    if 'ownSession(profile)' not in part or 'shared.admit(player, "sell")' not in part:
        problems.append('ProfileSell: lease check and write budget')
    if 'Rules.check(ids, sellContext(profile))' not in part:
        problems.append('ProfileSell: the transaction re-checks the stored profile')
    writes = sorted(set(re.findall(r'\bprofile\.(\w+)\s*(?:=|\+=)(?!=)', part)))
    if writes != ['collection', 'dinosaurIdentity', 'revision']:
        problems.append('ProfileSell writes only collection, dinosaurIdentity, revision (+ session lease, progression via upgrade): got %s' % writes)
    service = code_only(t['service'])
    if 'if Config.SellDinosEnabled ~= true then return nil end' not in service:
        problems.append('SellService.start returns at once with the flag off')
    if 'select("#", ...) ~= 0' not in service or 'MinSeconds' not in service:
        problems.append('SellService: extra arguments refused, one request per second')
    inv = code_only(t['inventory'])
    # (QA 2026-12-14: the rules place the button, R.panel(..., sell) with the flag; no flag = no p.sell = no button)
    if 'room, (Config :: any).SellDinosEnabled == true)' not in inv or 'FindFirstChild("SellWindow")' not in inv:
        problems.append('DinosInventory: the Sell button only with the flag, opening SellWindow')
    if '(Config :: any).KitMenusV2Enabled == true then' not in inv or 'script.Parent:FindFirstChild("EffectsWindow") if m then require(m).open() end' not in inv:
        problems.append('DinosInventory: the Effects tab only with KitMenusV2Enabled, opening EffectsWindow.open()')
    win = code_only(t['window'])
    if '(Config :: any).SellDinosEnabled ~= true' not in win or 'InvokeServer(ids)' not in win:
        problems.append('SellWindow: flag-gated, one SellDinos request')
    if 'Sell.Words.Sure' not in win:
        problems.append('SellWindow: the Sure? step')
    return problems


# (key, old, new): each defect must make the run or a guard fail
MUTANTS = [
    ('rules', 'if type(ctx.penned) == "table" and ctx.penned[id] == true then return false, "in_pen", 0, {} end', ''),
    ('rules', 'if ctx.ownedCount - #list < 1 then return false, "last_dino", 0, {} end', ''),
    ('rules', 'if seen[id] then return false, "duplicate", 0, {} end', ''),
    ('rules', 'if type(ctx.equipped) == "table" and ctx.equipped[id] == true then return false, "equipped", 0, {} end', ''),
    ('rules', 'if type(ctx.marked) == "table" and ctx.marked[id] == true then return false, "locked", 0, {} end', ''),
    ('rules', 'if left < 1 and #group > 0 then return false, "equipped", 0, {} end', ''),
    ('rules', 'if n < 1 or n > R.MaxPerSale then return false end', 'if n < 1 then return false end'),
    ('rules', 'if type(dino) ~= "table" then return false, "not_owned", 0, {} end', ''),
    ('rules', 'R.PriceFactor = 5', 'R.PriceFactor = 50'),
    ('part', 'if not ownSession(profile) then leaseLost = true return nil end', ''),
    ('part', 'set(current - 1)', 'set(current)'),
    ('part', 'state.instances[id] = nil', ''),
    ('part', 'progress.crystals = math.min(shared.ProgressionConfig.MaxCrystals, progress.crystals + price)', ''),
    ('part', 'progress.crystals + price', 'progress.crystals + price * 2'),
    ('part', 'if Config.SellDinosEnabled ~= true then return false, "disabled", 0, 0 end', ''),
    ('part', 'if not shared.admit(player, "sell") then return false, "rate_limited", 0, 0 end', ''),
    ('part', 'local good, why, price, list = Rules.check(ids, sellContext(profile))', 'local good, why, price, list = true, "ok", 5, ids'),
    ('part', 'for _, id in Pen.storedIds(profile.pens) do penned[id] = true end', ''),
    ('part', 'profile.dinosaurIdentity = reconciled', ''),
    ('service', 'if select("#", ...) ~= 0 then', 'if false then'),
    ('service', 'if now < (last[key] or -math.huge) + SellService.MinSeconds then', 'if false then'),
    ('service', 'if type(ids) ~= "table" then', 'if false then'),
    ('service', 'or #list >= Rules.MaxPerSale then', 'then'),
    ('service', 'if Config.SellDinosEnabled ~= true or repository == nil then', 'if repository == nil then'),
    ('boot', 'SellDinosEnabled == true then require(script.Parent.SellService)', 'SellDinosEnabled ~= nil then require(script.Parent.SellService)'),
    ('config', '    SellDinosEnabled = false,', '    SellDinosEnabled = true,'),
    ('repo', 'require(script.Parent.ProfileSell)(ProfileRepository, shared)', ''),
    ('inventory', 'room, (Config :: any).SellDinosEnabled == true)', 'room, true)'),
    ('inventory', '(Config :: any).KitMenusV2Enabled == true then', 'true then'),
]
RUN_SIDES = {'rules', 'part', 'service'}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--runner', required=True)
    parser.add_argument('--no-mutants', action='store_true')
    args = parser.parse_args()
    texts = {k: read(v) for k, v in FILES.items()}
    out = run(args.runner, texts)
    problems = guards(texts)
    if out != 'OK':
        problems.append('luau: ' + out)
    for p in problems:
        print('FAIL: ' + p)
    if problems:
        sys.exit(1)
    if not args.no_mutants:
        survived = []
        for where, old, new in MUTANTS:
            if old not in texts[where]:
                survived.append('mutant target missing in %s: %s' % (where, old[:60]))
                continue
            mutated = dict(texts)
            mutated[where] = texts[where].replace(old, new, 1)
            killed = bool(guards(mutated)) or (where in RUN_SIDES and run(args.runner, mutated) != 'OK')
            if not killed:
                survived.append('%s: %s -> %s' % (where, old[:70], new[:30]))
        for s in survived:
            print('FAIL: mutant survived: ' + s)
        if survived:
            sys.exit(1)
    print('Sell Dinos passed: rules, the stored sale on the real sidecar, the service and the flag gates; %d mutants caught' % (0 if args.no_mutants else len(MUTANTS)))


if __name__ == '__main__':
    main()
