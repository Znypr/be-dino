#!/usr/bin/env python3
"""BD-1173: the gentle daily free egg with a free streak freeze, behind Config.DailyEggEnabled.

Runs the REAL Shared/DailyEggRules, server/ProfileDailyEgg (the repository claim, with an in-memory store whose UpdateAsync calls the transform
like Roblox, on a virtual server clock) and server/DailyEggService (the remote handler) in the pinned Luau runtime and checks:
  * the day rule: one UTC day = floor(os.time / 86400); 23:59:59 and 00:00:00 are two days, a second claim inside one day gives nothing;
  * the streak: the next day goes on (+1); exactly one missed day uses the ONE free freeze by itself (the streak goes on); one missed day with no
    freeze left, or two or more missed days, start again at day 1 with a fresh freeze; a used freeze refills after FreezeRefillDays claim days;
    the clock going backwards gives nothing and changes nothing; a broken or newer stored value is never touched ("invalid_state");
  * the claim: one egg per day (the common Crystal Shop egg: one-egg species odds, clear weather, source "daily"), a double claim in one session and
    across servers gives one egg, a full egg queue refuses without using the day, a lost lease writes nothing, the field is additive (created by
    the first claim only, nothing else in the profile changes);
  * the remote: only {action = "info"} or {action = "claim"} (extra keys, extra arguments, other actions: bad_request), rate limited, flag off =
    "disabled" with NO remote, NO store request and NO profile read or write;
  * the words and the client rule: kid words (short, one number), never offered during a run, at most MaxOffers per join;
  * source guards: the flag ships false once, pinned off in the default profile, ON in playtest, in the rehearsal list and the manifest; the
    service starts only with the flag; the field is written only by ProfileDailyEgg; the remote is on the remote-audit lists; no Robux, no paid
    line, no crystals spent, no time from the client.
The mutants put each defect back and a check must fail. NOT Studio or phone evidence (the toast card has not been seen on a screen yet).
Usage: python tools/verify_daily_egg.py --runner luau.exe [--no-mutants]"""
from pathlib import Path
import argparse
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
FILES = {
    'rules': 'src/shared/DailyEggRules.luau', 'part': 'src/server/ProfileDailyEgg.luau', 'service': 'src/server/DailyEggService.luau',
    'social': 'src/server/SocialServices.luau', 'repo': 'src/server/ProfileRepository.luau', 'config': 'src/shared/Config.luau',
    'profiles': 'tools/release_profiles.py', 'playtest': 'tools/release_playtest.py', 'cue': 'src/client/DailyEggCue.luau',
    'boot': 'src/client/Bootstrap.client.luau', 'welcome': 'src/client/WelcomeBackCue.luau', 'fuzz': 'tools/verify_remote_fuzz.py', 'audit': 'docs/151-remote-audit-2026-10-17.md',
}
DAY = 86400

LUAU = r'''
local fails = {}
local function check(ok, what) if not ok then table.insert(fails, what) end end
local R = require("DailyEggRules")
local D = 86400
local T0 = 20000 * D -- a Monday-ish day far from 1970, 00:00:00 UTC

-- the day rule
check(R.dayOf(T0) == 20000 and R.dayOf(T0 + D - 1) == 20000 and R.dayOf(T0 + D) == 20001, "UTC day boundary")
check(R.dayOf(nil) == nil and R.dayOf("1") == nil and R.dayOf(0 / 0) == nil and R.dayOf(-5) == nil and R.dayOf(math.huge) == nil, "unusable times")

-- first claim
local st, n, info = R.step(nil, T0 + 100)
check(st == "claim" and n.day == 20000 and n.streak == 1 and n.freezes == R.FreezeMax and n.refill == 0 and info.first == true, "first claim")
local s1 = n
-- double claim inside one day, at the last second of the day
st, n = R.step(s1, T0 + D - 1)
check(st == "already" and n == nil, "same day twice gives nothing")
-- 23:59:59 then 00:00:00 the next day: two days in a row
local late = select(2, R.step(nil, T0 + D - 1))
st, n, info = R.step(late, T0 + D)
check(st == "claim" and n.streak == 2 and info.usedFreeze == false and info.reset == false, "midnight is a new day")
-- next day goes on
local s = s1
for d = 1, 4 do
    st, s, info = R.step(s, T0 + d * D + 5)
    check(st == "claim", "day " .. d)
end
check(s.streak == 5 and s.freezes == 1, "five days in a row")
-- exactly one missed day: the freeze is used by itself
st, n, info = R.step(s, T0 + 6 * D + 5)
check(st == "claim" and n.streak == 6 and n.freezes == 0 and info.usedFreeze == true and info.reset == false, "one missed day uses the freeze")
local frozen = n
-- one more missed day right away (no freeze left): start again at 1, gently, with a fresh freeze
st, n, info = R.step(frozen, T0 + 8 * D + 5)
check(st == "claim" and n.streak == 1 and n.freezes == R.FreezeMax and info.reset == true and info.usedFreeze == false, "missed day with no freeze resets")
-- two missed days even with a freeze: reset
st, n, info = R.step(s, T0 + 7 * D + 5)
check(st == "claim" and n.streak == 1 and info.reset == true and info.usedFreeze == false and n.freezes == R.FreezeMax, "two missed days reset")
-- refill: FreezeRefillDays claim days after the freeze was used
local r = frozen
for d = 1, R.FreezeRefillDays - 1 do r = select(2, R.step(r, T0 + (6 + d) * D)) end
check(r.freezes == 0 and r.streak == 6 + R.FreezeRefillDays - 1, "no refill before FreezeRefillDays")
r = select(2, R.step(r, T0 + (6 + R.FreezeRefillDays) * D))
check(r.freezes == 1 and r.refill == 0, "the freeze refills after FreezeRefillDays claim days")
check(R.FreezeRefillDays >= 3 and R.FreezeRefillDays <= 14 and R.FreezeMax == 1, "one freeze, a sensible refill")
-- clock going backwards
st, n = R.step(s, T0 + 2 * D)
check(st == "later" and n == nil, "clock behind the last claim gives nothing")
check(R.step(s, nil) == "bad_time" and R.step(s, -1) == "bad_time", "bad server time gives nothing")
-- stored values that are not ours
for _, bad in {"v2", 7, true, {day = -1}, {day = 1.5}, {day = "20000"}, {day = 0 / 0}, {day = 10 ^ 9}} do
    check(R.step(bad, T0) == "invalid_state", "a broken or newer value is never touched")
end
-- odd numbers inside our shape are clamped
st, n = R.step({day = 19999, streak = 10 ^ 12, freezes = 9, refill = -3}, T0)
check(st == "claim" and n.streak == R.MaxStreak and n.freezes <= R.FreezeMax and n.refill >= 0, "clamped numbers")
-- preview
local p = R.preview(nil, T0)
check(p.ready == true and p.streak == 0, "preview: never claimed")
p = R.preview(s1, T0 + 10)
check(p.ready == false and p.streak == 1 and p.freezes == 1, "preview: claimed today")
check(R.preview("v2", T0).ready == false, "preview: not ours, not ready")
-- words
local c = R.resultCard({ok = true, status = "applied", streak = 3})
check(c.text == "You got a free egg!" and c.body == "Day 3 in a row!" and c.claimed, "day 3 words")
c = R.resultCard({ok = true, status = "applied", streak = 4, usedFreeze = true})
check(c.body == "Streak saved! Day 4", "freeze words")
c = R.resultCard({ok = true, status = "applied", streak = 1})
check(c.body == "Come back tomorrow!", "day 1 words")
check(R.resultCard({ok = true, status = "already"}).text == "You got today's egg!" and R.resultCard({ok = true, status = "later"}).claimed, "already words")
check(R.resultCard({ok = false, status = "full"}).text == "Your egg spots are full!", "full words")
check(R.resultCard(nil).text == "Try again soon!" and R.resultCard({ok = false, status = "save_failed"}).claimed == false, "busy words")
for key, w in R.Words do
    check(#w <= 26 and select(2, string.gsub(w, "%d", "")) == 0, "short kid words: " .. key)
end
check(R.offerCard(true).text == "Your daily egg is here!" and R.offerCard(false) == nil and R.offerCard(nil) == nil, "offer card")
-- the client rule
check(R.offerNow({ready = true, offers = 0, worldReady = true}), "offer at join")
check(not R.offerNow({ready = true, offers = 0, worldReady = true, runState = "Active"}) and not R.offerNow({ready = true, offers = 0, worldReady = true, runState = "Ending"}), "never in a run")
check(not R.offerNow({ready = true, offers = R.MaxOffers, worldReady = true}), "at most MaxOffers")
-- BD-1456: a run end re-asks, but the toast is offered once per UTC day (it stacked "x3" after 4 hub runs)
check(not R.offerNow({ready = true, offers = 1, worldReady = true, today = 20433, offeredDay = 20433}), "not again the same day")
check(R.offerNow({ready = true, offers = 1, worldReady = true, today = 20434, offeredDay = 20433}), "again on a new day")
check(R.offerNow({ready = true, offers = 0, worldReady = true, today = 20433, offeredDay = nil}), "first offer of the join")
check(not R.offerNow({ready = true, offers = 0, worldReady = false, waited = 1}) and R.offerNow({ready = true, offers = 0, worldReady = false, waited = R.WorldWaitSeconds}), "waits for the world")

-- the repository claim + the remote handler, with an in-memory store and a virtual server clock
local cfg = require("Config")
local function copy(t) if type(t) ~= "table" then return t end local o = {} for k, v in t do o[k] = copy(v) end return o end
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
local CAP = 5
local guid = 0
local Repo = {isLoaded = function() return true end, progression = function() return {conditionLevel = 2} end,
    prepareEgg = function(_, tag) return table.clone(tag) end}
local shared = {Config = cfg, HttpService = {GenerateGUID = function() guid += 1 return "egg" .. guid end}, ReplicatedStorage = services.ReplicatedStorage,
    RewardMath = {computeChestReward = function(_, n) return {speciesId = "compy", count = 1, eggs = n} end},
    admitAs = function() return function() return true end end, adopt = function(pl, prof) profiles[pl] = prof end, handleLeaseLost = function() end,
    availableChestCapacity = function(prof) return CAP - #prof.eggs end,
    enqueueChestIds = function(prof, ids, _, events) for i, id in ids do table.insert(prof.eggs, {eggId = id, source = events[i].source, reward = events[i].reward, eventId = events[i].eventId}) end end,
    isValidProfile = function(x) return type(x) == "table" end, keyFor = function() return "k" end, ownSession = function() return LEASE end,
    profiles = profiles, retry = function(_, fn) return true, fn() end, store = store, syncAttributes = function() end}
require("ProfileDailyEgg")(Repo, shared)
local Service = require("DailyEggService")
local function fresh()
    store.data = {revision = 1, session = {expiresAt = 0}, eggs = {}, progression = {crystals = 5}, other = "keep"}
    profiles[player] = store.data
    store.reads, store.writes = 0, 0
end
-- flag off: nothing read or written
cfg.DailyEggEnabled = false
fresh()
NOW = T0 + 60
check(Service.start(Repo) == nil, "flag off: no remote")
local a = Service.handle(player, {action = "claim"})
local ok, why = Repo.claimDailyEgg(player)
check(a.ok == false and a.status == "disabled" and ok == false and why == "disabled" and Repo.dailyEggInfo(player) == nil, "flag off: disabled")
check(store.reads == 0 and store.writes == 0 and store.data.dailyEgg == nil and #store.data.eggs == 0, "flag off: nothing read or written")
-- flag on
cfg.DailyEggEnabled = true
check(Service.start(Repo) ~= nil, "flag on: the remote exists")
Service.TryGap, Service.PerMinute = 0, 1000
fresh()
a = Service.handle(player, {action = "info"})
check(a.ok == true and a.status == "info" and a.ready == true and a.streak == 0 and store.reads == 0 and store.data.dailyEgg == nil, "info reads the cache, adds nothing")
a = Service.handle(player, {action = "claim"})
check(a.ok == true and a.status == "applied" and a.streak == 1 and #store.data.eggs == 1, "claim gives one egg")
local egg = store.data.eggs[1]
check(egg.source.kind == "daily" and egg.eventId == "clear" and egg.reward.eggs == 1 and egg.source.conditionLevel == 2, "the common shop egg, clear weather")
check(store.data.dailyEgg.day == 20000 and store.data.dailyEgg.streak == 1 and store.data.other == "keep" and store.data.progression.crystals == 5, "day stored, nothing else changes, no crystals spent")
local writes = store.writes
a = Service.handle(player, {action = "claim"})
check(a.ok == true and a.status == "already" and #store.data.eggs == 1 and store.writes == writes, "double claim: already, no egg, no write")
check(Service.handle(player, {action = "info"}).ready == false, "info: taken today")
profiles[player] = nil -- a second server (no cached day): the transform still guards
local ok2, st2 = Repo.claimDailyEgg(player)
check(ok2 == true and st2 == "already" and #store.data.eggs == 1, "double claim across servers gives one egg")
profiles[player] = store.data
NOW = T0 + D + 30
a = Service.handle(player, {action = "claim"})
check(a.ok == true and a.status == "applied" and a.streak == 2 and a.usedFreeze == false and #store.data.eggs == 2, "next day: day 2")
NOW = T0 + 3 * D + 30
a = Service.handle(player, {action = "claim"})
check(a.ok == true and a.status == "applied" and a.streak == 3 and a.usedFreeze == true and store.data.dailyEgg.freezes == 0, "one missed day: the freeze keeps the streak")
NOW = T0 + 2 * D
a = Service.handle(player, {action = "claim"})
check(a.ok == true and a.status == "later" and #store.data.eggs == 3 and store.data.dailyEgg.day == 20003, "clock backwards: nothing")
-- full egg queue: refused, the day is not used up
NOW = T0 + 4 * D + 1
CAP = 3
a = Service.handle(player, {action = "claim"})
check(a.ok == false and a.status == "full" and #store.data.eggs == 3 and store.data.dailyEgg.day == 20003, "full: no egg, day not used")
CAP = 5
a = Service.handle(player, {action = "claim"})
check(a.ok == true and a.status == "applied" and a.streak == 4 and #store.data.eggs == 4, "after making room the day's egg is there")
-- lease lost: nothing written
NOW = T0 + 5 * D + 1
LEASE = false
writes = store.writes
ok, why = Repo.claimDailyEgg(player)
check(ok == false and why == "lease_lost" and store.writes == writes and #store.data.eggs == 4, "lease lost: nothing written")
LEASE = true
-- a newer / broken stored value is never touched
store.data.dailyEgg = "v2"
profiles[player] = store.data
ok, why = Repo.claimDailyEgg(player)
check(ok == false and why == "invalid_state" and store.data.dailyEgg == "v2" and #store.data.eggs == 4, "newer field never touched")
-- bad requests
fresh()
for _, bad in {{action = "claim", day = 1}, {action = "give"}, {action = "claim", egg = "rare"}, {action = 3}, {}, "claim", nil} do
    local res = Service.handle(player, bad)
    check(res.ok == false and res.status == "bad_request", "bad request refused")
end
local res = Service.handle(player, {action = "claim"}, 500)
check(res.ok == false and res.status == "bad_request" and #store.data.eggs == 0, "an extra argument is refused")
-- rate limit
Service.TryGap, Service.PerMinute = 0, 3
local limited = false
for i = 1, 6 do if Service.handle({UserId = 99}, {action = "info"}).status == "rate_limited" then limited = true end end
check(limited, "rate limited")
Service.TryGap, Service.PerMinute = 1, 1000
CLOCK = 500
Service.handle({UserId = 98}, {action = "info"})
check(Service.handle({UserId = 98}, {action = "info"}).status == "rate_limited", "one request per TryGap")
if #fails > 0 then print("FAIL " .. table.concat(fails, "; ")) else print("OK") end
'''


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


def run(runner, texts):
    mods = {'DailyEggRules': texts['rules'], 'ProfileDailyEgg': texts['part'], 'DailyEggService': texts['service'],
            'Config': 'return {DailyEggEnabled = false, ProfileLeaseSeconds = 300}'}
    shim = [
        'local loaders, cache = {}, {}',
        'local function require(name) if cache[name] == nil then cache[name] = loaders[name]() end return cache[name] end',
        'local services = {ReplicatedStorage = {Shared = {Config = "Config", DailyEggRules = "DailyEggRules"}, FindFirstChild = function() return nil end}}',
        'local Instance = {new = function(kind) return {Name = "", kind = kind} end}',
        'local Random = {new = function() return {} end}',
        'local game = {GetService = function(_, name) return services[name] end}',
        'local script = {Parent = setmetatable({}, {__index = function(_, k) return k end})}',
        'NOW, CLOCK = 0, 0',
        'local os = {clock = function() return CLOCK end, time = function() return NOW end}',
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
    return out.splitlines()[-1] if out else 'FAIL no output'


def code_only(text):
    return '\n'.join(line.split('--', 1)[0] for line in text.splitlines())


def guards(t):
    problems = []
    if len(re.findall(r'^    DailyEggEnabled = false,$', t['config'], re.M)) != 1:
        problems.append('Config.DailyEggEnabled must ship false exactly once')
    for needle in ('_flag_off("DailyEggEnabled",', 'Rule("DailyEggEnabled", "set", True,', '("DailyEggEnabled", "BD-1173'):
        if needle not in t['profiles']:
            problems.append('release_profiles.py misses ' + needle)
    if '"DailyEggEnabled"' not in t['playtest']:
        problems.append('the playtest manifest must show DailyEggEnabled')
    if 'if Config.DailyEggEnabled == true then require(script.Parent.DailyEggService).start(' not in t['social']:
        problems.append('the service starts only with the flag on')
    if 'if Config.DailyEggEnabled ~= true or repository == nil then return answer(false, "disabled") end' not in t['service'].split('function Service.handle', 1)[-1].split('\n')[1]:
        problems.append('the remote handler must test the flag first')
    if 'if Config.DailyEggEnabled ~= true then return nil end' not in t['service']:
        problems.append('start() must return at once with the flag off')
    for fn, line in (('function ProfileRepository.claimDailyEgg', 'if Config.DailyEggEnabled ~= true then return false, "disabled", nil end'),
                     ('function ProfileRepository.dailyEggInfo', 'if Config.DailyEggEnabled ~= true then return nil end')):
        if line not in t['part'].split(fn, 1)[-1].split('\n')[1]:
            problems.append(fn + ' must test the flag first')
    if 'require(script.Parent.ProfileDailyEgg)(ProfileRepository, shared)' not in t['repo']:
        problems.append('the repository part must be loaded')
    if 'require(script.Parent.WelcomeBackCue).attach(notify,open)' not in t['boot'] or \
            'require(script.Parent.DailyEggCue).attach(notify)\n    if Config.WelcomeBackEnabled ~= true' not in t['welcome']:
        problems.append('the cue must be attached at join (WelcomeBackCue.attach, before its own flag test)')
    if 'if Config.DailyEggEnabled ~= true or attached then return end' not in t['cue'].split('function Cue.attach', 1)[-1].split('\n')[1]:
        problems.append('the client cue must test the flag first')
    if 'PROVISIONAL' not in next((line for line in t['rules'].splitlines() if line.startswith('R.FreezeRefillDays')), ''):
        problems.append('FreezeRefillDays must be marked PROVISIONAL')
    if 'RewardMath.computeChestReward(Random.new(), 1)' not in t['part'] or 'prepareEgg(player, {eventId = "clear", mutationId = ""})' not in t['part']:
        problems.append('the daily egg must be the common Crystal Shop egg (one-egg odds, clear weather)')
    if '("DailyEggService.luau", "invoke"): 1' not in t['fuzz'] or '"claimDailyEgg"' not in t['fuzz']:
        problems.append('the remote and the write must be on the remote-audit lists (verify_remote_fuzz.py)')
    if '`DailyEggAction`' not in t['audit']:
        problems.append('docs/151 needs a DailyEggAction row')
    for path in sorted((ROOT / 'src').rglob('*.luau')):
        rel = path.relative_to(ROOT).as_posix()
        if rel == FILES['part']:
            continue
        if re.search(r'\.dailyEgg\s*=[^=]', code_only(path.read_text(encoding='utf-8'))):
            problems.append('dailyEgg is written only by ProfileDailyEgg: ' + rel)
    if t['part'].count('profile.dailyEgg = nextState') != 1:
        problems.append('dailyEgg is created only by a claim that gives the egg')
    code = code_only(t['rules'] + t['part'] + t['service'] + t['cue'])
    for banned in ('Robux', 'MarketplaceService', 'ProductId', 'PromptPurchase', 'DeveloperProduct', '.crystals', 'Crystals'):
        if banned in code:
            problems.append('free: no paid line and no crystals spent: ' + banned)
    for banned in ('request.day', 'request.time', 'request.now', 'request.streak', 'request.egg', 'GetServerTimeNow', 'tick()'):
        if banned in code_only(t['service'] + t['part'] + t['rules']):
            problems.append('the day and the egg never come from the client: ' + banned)
    return problems


MUTANTS = {
    'same day twice': ('rules', '        if gap == 0 then return "already", nil, nil end\n', ''),
    'clock backwards gives an egg': ('rules', '        if gap < 0 then return "later", nil, nil end\n', ''),
    'no freeze': ('rules', 'elseif gap == 2 and s.freezes >= 1 then', 'elseif false then'),
    'freeze covers two missed days': ('rules', 'elseif gap == 2 and s.freezes >= 1 then', 'elseif gap <= 3 and s.freezes >= 1 then'),
    'freeze without stock': ('rules', 'elseif gap == 2 and s.freezes >= 1 then', 'elseif gap == 2 then'),
    'freeze never refills': ('rules', '            if n.refill >= R.FreezeRefillDays then n.freezes, n.refill = n.freezes + 1, 0 end\n', ''),
    'reset keeps the old streak': ('rules', 'n.streak, n.freezes, n.refill, info.reset = 1, R.FreezeMax, 0, true', 'n.streak, n.freezes, n.refill, info.reset = s.streak + 1, R.FreezeMax, 0, true'),
    'local day boundary': ('rules', 'return math.floor(now / R.DaySeconds)', 'return math.floor((now + 3600) / R.DaySeconds)'),
    'a newer field is overwritten': ('rules', '    if type(stored) ~= "table" then return nil end\n', ''),
    'offered during a run': ('rules', '    if s.runState == "Active" or s.runState == "Ending" then return false end\n', ''),
    'offered again the same day (BD-1456)': ('rules', '    if s.offeredDay ~= nil and s.offeredDay == s.today then return false end\n', ''),
    'flag ignored by the claim': ('part', '    if Config.DailyEggEnabled ~= true then return false, "disabled", nil end\n', ''),
    'no queue check': ('part', '            if availableChestCapacity(profile) < 1 then status = "full" return nil end\n', ''),
    'day not stored': ('part', '            profile.dailyEgg = nextState\n', ''),
    'no lease check': ('part', '            if not ownSession(profile) then leaseLost = true return nil end\n', ''),
    'the transform gives outside the guard': ('part', '            if result ~= "claim" then status = result return nil end\n',
                                              '            if result ~= "claim" then status = result enqueueChestIds(profile, {eggId}, now, {egg}) return profile end\n'),
    'flag ignored by the service': ('service', '    if Config.DailyEggEnabled ~= true or repository == nil then return answer(false, "disabled") end\n', '    if repository == nil then return answer(false, "disabled") end\n'),
    'extra keys accepted': ('service', '        if key ~= "action" then return false end\n', ''),
    'extra arguments accepted': ('service', 'if select("#", ...) ~= 0 or not validate(request)', 'if not validate(request)'),
    'no rate limit': ('service', '    if not allowed(player, os.clock()) then return answer(false, "rate_limited") end\n', ''),
    'the service always starts': ('social', 'if Config.DailyEggEnabled == true then require(script.Parent.DailyEggService)', 'if true then require(script.Parent.DailyEggService)'),
    'the cue is never attached': ('welcome', '    require(script.Parent.DailyEggCue).attach(notify)\n', ''),
    'the cue ignores the flag':('cue', '    if Config.DailyEggEnabled ~= true or attached then return end\n', '    if attached then return end\n'),
}
RUN_SIDES = ('rules', 'part', 'service', 'config')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--runner', required=True)
    parser.add_argument('--no-mutants', action='store_true')
    args = parser.parse_args()
    texts = {k: read(v) for k, v in FILES.items()}
    out = run(args.runner, texts)
    problems = guards(texts)
    if out != 'OK' or problems:
        print('verify_daily_egg FAILED:', out, problems)
        return 1
    if not args.no_mutants:
        survived = []
        for name, (where, old, new) in MUTANTS.items():
            assert old in texts[where], 'mutant target missing: ' + name
            mutated = dict(texts)
            mutated[where] = texts[where].replace(old, new, 1)
            killed = bool(guards(mutated)) or (where in RUN_SIDES and run(args.runner, mutated) != 'OK')
            if not killed:
                survived.append(name)
        if survived:
            print('verify_daily_egg FAILED: mutants survived:', survived)
            return 1
        print('verify_daily_egg: %d mutants killed' % len(MUTANTS))
    print('verify_daily_egg OK: UTC day rule, streak + free freeze, exactly-once claim, remote validation, flag off = nothing read or written, source guards')
    return 0


if __name__ == '__main__':
    sys.exit(main())
