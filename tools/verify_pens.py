#!/usr/bin/env python3
"""BD-1430 (docs/266 slice 1): the crystal pens, behind Config.CrystalPensEnabled.

Runs the REAL Shared/PenRules and server/ProfilePens (the repository part, with an in-memory store whose UpdateAsync calls the transform like
Roblox, on a virtual server clock) in the pinned Luau runtime and checks:
  * income = the docs/266 s5.1-5.3 table: every rarity (Common .. Secret) x every size word x Shiny x event mutation x fused stage equals the
    table computed here in Python with exact fractions (multiply, round down, at least 1);
  * accrual: floor(rate x seconds / 60), capped at 4 hours; collecting at any moments pays the same total as one collect at the end (never more,
    never more than one crystal less); the clock going backwards pays nothing and never moves penClaimAt back;
  * exactly-once: a second collect at the same second pays 0; a reconnect (fresh cache) and a second server read the moved clock and pay 0;
    a lost lease writes nothing;
  * the pens: the first transaction opens them (penClaimAt = now, the 4 best dinos by income, pays nothing); a better dino re-pens and keeps the
    heap already grown; an old profile without the fields loads and shows 0; with and without the identity sidecar;
  * flag off: no store request, no profile read or write, penView nil;
  * the settlement with the flag off is byte-identical: tools/verify_profile_golden.py (the real repository, every settlement step) must pass
    against its fixture recorded before this change (skip with --no-golden);
  * source guards: the flag ships false once and is pinned off in the default profile (not on in playtest); every new settlement line in
    ProfileEggs sits behind the flag (run, friend, streak, nest overflow crystals); the map crystals start only with the flag off; the fields
    are written only by ProfilePens; PenService is required only with the flag; Run Complete hides the crystal rows only with the flag.
  * BD-1431 slice 2 (put in / take out, LEAD 2026-12-13): PenRules.fill (a pick stays even if weaker, penOut never auto-filled, stale ids
    ignored, no picks = best); setPenDino keeps the heap, an emptied pen pays its heap once, replays / double presses / a second server's
    stale cache / a lost lease change nothing twice, pen_full refuses (no swap), not_owned, bad shapes and the rate limit refuse before any
    read, the out list keeps the newest 200, flag off = nothing read; the SetPenDino remote shape check and the My Dinos rows (flag only).
The mutants put each defect back and a check must fail. NOT Studio evidence (the pictures are docs/evidence/2026-12-10-crystal-pens).
Usage: python tools/verify_pens.py --runner luau.exe [--no-mutants] [--no-golden]"""
from fractions import Fraction
from pathlib import Path
import argparse
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
FILES = {
    'rules': 'src/shared/PenRules.luau', 'part': 'src/server/ProfilePens.luau', 'service': 'src/server/PenService.luau',
    'eggs': 'src/server/ProfileEggs.luau', 'repo': 'src/server/ProfileRepository.luau', 'config': 'src/shared/Config.luau',
    'progression': 'src/server/ProgressionService.luau', 'boot': 'src/server/Bootstrap.server.luau', 'profiles': 'tools/release_profiles.py',
    'copy': 'src/shared/FtueCopy.luau', 'runcomplete': 'src/client/RunComplete.luau', 'cohesion': 'src/client/ScreensCohesion.luau',
    'fx': 'src/client/PenIncomeFx.client.luau', 'hudboot': 'src/client/Bootstrap.client.luau', 'gain': 'src/client/CrystalGain.luau',
    'fusion': 'src/server/ProfileFusion.luau',
}

# docs/266 s5 (PROVISIONAL), written here independently of PenRules
BASE = [1, 2, 5, 12, 30, 75, 150]
SIZE = {'tiny': Fraction(1, 2), 'small': Fraction(3, 4), 'normal': Fraction(1), 'big': Fraction(5, 4), 'gigantic': Fraction(3, 2), 'jurassic': Fraction(2)}
STAGE = {'base': Fraction(1), 'gold': Fraction(3, 2), 'emerald': Fraction(2), 'diamond': Fraction(3)}


def expected_table():
    rows = []
    for rank, base in enumerate(BASE, 1):
        for word, size in SIZE.items():
            for shiny in (False, True):
                for mut in ('', 'storm'):
                    for stage, sm in STAGE.items():
                        v = base * size * (2 if shiny else 1) * (Fraction(3, 2) if mut else 1) * sm
                        rows.append('{%d,"%s",%s,"%s","%s",%d}' % (rank, word, 'true' if shiny else 'false', mut, stage, max(1, v.numerator // v.denominator)))
    return 'local TABLE = {' + ','.join(rows) + '}'


LUAU = r'''
local fails = {}
local function check(ok, what) if not ok then table.insert(fails, what) end end
local R = require("PenRules")

-- income = the table
for _, row in TABLE do
    local got = R.income({rarity = row[1], sizeTag = row[2], shiny = row[3], mutationId = row[4], stage = row[5]})
    if got ~= row[6] then check(false, string.format("income %d %s %s %s %s: %d ~= %d", row[1], row[2], tostring(row[3]), row[4], row[5], got, row[6])) break end
end
check(R.income({rarity = 1, big = true}) == 1 and R.income({rarity = 3, big = true}) == 6 and R.income({rarity = 3}) == 5, "BIG trait = Big word, plain = Normal")
check(R.income({rarity = 2, sizeTag = "huge"}) == 2 and R.income({rarity = 99}) == 150 and R.income({rarity = 0 / 0}) == 1 and R.income(nil) == 0, "bad input")
check(R.rate({{rarity = 1}, {rarity = 1}, {rarity = 1}, {rarity = 1}}) == 4, "feel check: 4 Common Normal = 4 / min")
check(R.rateText(5) == "+5 / min" and R.collectText(12) == "+12 crystals!", "kid words")
-- BD-1548: the Upgrade Pen sign and the owner label words (level = dinos the pen holds; short numbers, never "0.0")
check(R.levelText(4) == "Level 4 > Level 5" and R.levelText(R.MaxPens) == "Level " .. R.MaxPens, "level = spots")
check(R.shortNumber(0) == "0" and R.shortNumber(950) == "950" and R.shortNumber(1500) == "1.5K" and R.shortNumber(2000000) == "2M" and R.shortNumber(-3) == "0", "short numbers")
check(R.rateShortText(12) == "12/min" and R.signState(nil, 5) == "max" and R.signState(100, 99) == "locked" and R.signState(100, 100) == "buy", "sign states")

-- accrual
check(R.earned(4, 60) == 4 and R.earned(4, 59) == 3 and R.earned(150, 1) == 2 and R.earned(0, 1000) == 0, "earned")
check(R.elapsed(100, 50) == 0 and R.elapsed(nil, 50) == 0 and R.elapsed(0, 10 ^ 9) == R.MaxAccrueSeconds and R.elapsed(0 / 0, 5) == 0, "elapsed")
check(R.MaxAccrueSeconds == 14400, "4 hour cap")
for _, rate in {1, 4, 7, 13, 150, 397} do
    local claim, paid = 1000, 0
    local t = 1000
    local seed = rate
    for _ = 1, 200 do
        seed = (seed * 1103515245 + 12345) % 2147483648
        t += seed % 97
        local c, n = R.collect(claim, t, rate)
        check(n >= claim and n <= t, "the clock only moves forward, never past now")
        paid += c
        claim = n
    end
    local one = R.earned(rate, t - 1000)
    check(paid <= one and paid >= one - 200, string.format("many collects = one collect, less than one crystal lost per collect (rate %d: %d vs %d)", rate, paid, one))
end
local c, n = R.collect(1000, 1000 + 5 * 3600, 60)
check(c == 60 * 240 and n == 1000 + 5 * 3600, "over 4 hours pays 4 hours, clock to now")
c, n = R.collect(1000, 1061, 7)
check(c == 7 and n == 1060, "the second still growing is kept")
c, n = R.collect(2000, 1500, 60)
check(c == 0 and n == 2000, "clock backwards: nothing, penClaimAt kept")
c, n = R.collect(nil, 1500, 60)
check(c == 0 and n == 1500, "unset clock starts now")
-- rebase keeps the heap
for _, pair in {{4, 9}, {9, 4}, {1, 150}, {150, 1}, {30, 31}} do
    local old, new = pair[1], pair[2]
    local heap = R.earned(old, 777)
    local claim = R.rebase(1000, 1777, old, new)

    if claim ~= nil then local after = R.earned(new, 1777 - claim) check(after >= heap and after <= heap + math.ceil(new / 60), string.format("rebase keeps the heap (%d -> %d: %d vs %d)", old, new, heap, after)) else check(R.earned(old, 777) * 60 / new > R.MaxAccrueSeconds, "rebase refuses only a heap over 4 h") end
end
check(R.rebase(1000, 1777, 4, 0) == 1000, "no dinos left: clock kept")
-- best
local b = R.best({{id = "b", income = 5}, {id = "a", income = 5}, {id = "c", income = 30}, {id = "d", income = 1}, {id = "e", income = 2}}, 4)
check(#b == 4 and b[1] == "c" and b[2] == "a" and b[3] == "b" and b[4] == "e", "best: income first, ties by id")
check(#R.storedIds({"a", "a", 3, "b"}) == 2 and #R.storedIds("x") == 0, "stored ids cleaned")
check(R.StartPens == 4 and R.MaxPens == 12 and #R.PlotSpots >= 1 and #R.PenOffsets == R.MaxPens, "4 start pens, a place for each of 12")
-- OWNER 2026-12-10: "pens should not be on main island" (hub centre z = 580, guarded in the source checks)
check(R.offIsland(0, 30, 20, 15) == false and R.offIsland(300, -300, 20, 15) == false and R.offIsland(410, 0, 20, 15) == false, "an island pen box is refused")
check(R.offIsland(0, 750, 20, 15) == true and R.offIsland(-500, 0, 20, 15) == true, "a homes-room pen box is allowed")
for i, s in R.PlotSpots do check(R.offIsland(s.x, 580 + s.dz, 13, 13), "plot spot " .. i .. " is off the island") end

-- the repository part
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
local LEASE, IDENTITY = true, true
local Repo = {isLoaded = function() return true end}
local shared = {Config = cfg, ReplicatedStorage = services.ReplicatedStorage,
    ProgressionRules = {upgrade = function(p) p.progression = p.progression or {crystals = 0} return p.progression end},
    ProgressionConfig = {MaxCrystals = 2000000000},
    admit = function() return ADMIT end, adopt = function(pl, prof) profiles[pl] = prof end, handleLeaseLost = function() end,
    identityAvailable = function(s) return IDENTITY and type(s) == "table" end,
    isValidProfile = function(x) return type(x) == "table" end, keyFor = function() return "k" end, ownSession = function() return LEASE end,
    profiles = profiles, retry = function(_, fn) return true, fn() end, store = store, syncAttributes = function() end}
require("ProfilePens")(Repo, shared)
local function inst(species, extra)
    local d = {speciesId = species, stage = "base", shiny = false, big = false, mutationId = ""}
    for k, v in extra or {} do d[k] = v end
    return d
end
local function fresh()
    store.data = {revision = 1, session = {expiresAt = 0}, progression = {crystals = 5}, other = "keep",
        collection = {compy = {base = 3, gold = 0, diamond = 0}, raptor = {base = 1, gold = 0, diamond = 0}, triceratops = {base = 1, gold = 1, diamond = 0}},
        dinosaurIdentity = {instances = {
            ["k/d:1"] = inst("compy"), ["k/d:2"] = inst("compy"), ["k/d:3"] = inst("compy", {sizeTag = "tiny"}),
            ["k/d:4"] = inst("raptor"), ["k/d:5"] = inst("triceratops"), ["k/d:6"] = inst("triceratops", {stage = "gold"}),
        }}}
    profiles[player] = store.data
    store.reads, store.writes = 0, 0
end
-- flag off: nothing read or written
cfg.CrystalPensEnabled = false
fresh()
NOW = 50000
local ok, st, cr = Repo.collectPens(player)
check(ok == false and st == "disabled" and cr == 0 and Repo.refreshPens(player) == false and Repo.penView(player) == nil and Repo.pensStale(player) == false, "flag off: disabled")
check(store.reads == 0 and store.writes == 0 and store.data.pens == nil and store.data.penClaimAt == nil, "flag off: nothing read or written")
-- flag on: an old profile (no fields) loads and shows nothing earned
cfg.CrystalPensEnabled = true
fresh()
local v = Repo.penView(player)
check(v ~= nil and v.heap == 0 and #v.ids == 0 and v.claimAt == nil and store.reads == 0, "old profile: view works from the cache, no write")
check(Repo.pensStale(player) == true, "old profile: pens to open")
-- first transaction opens the pens and pays the one-time starter gift (docs/266 s6.1 A, LEAD 2026-12-11)
local GIFT = R.StarterGift
check(GIFT == 50, "starter gift = 50 (docs/266 s6.1 A)")
local gift
ok, st, gift = Repo.refreshPens(player)
check(ok and st == "applied" and store.data.penClaimAt == NOW, "open: penClaimAt = now")
check(gift == GIFT and store.data.penStarterPaid == true and store.data.progression.crystals == 5 + GIFT, "open: the starter gift is paid once, stored penStarterPaid")
check(#store.data.pens == 4 and store.data.pens[1] == "k/d:6" and store.data.pens[2] == "k/d:5", "open: the 4 best dinos, best first")
check(store.data.other == "keep" and store.data.collection.compy.base == 3, "open: nothing else changes")
local rate = 7 + 5 + 1 + 1 -- gold tri (5 x 1.5 = 7), tri 5, raptor 1, compy 1
v = Repo.penView(player)
check(v.rate == rate and v.incomes[1] == 7, "rate from the table")
local writes = store.writes
check(select(2, Repo.refreshPens(player)) == "unchanged" and select(3, Repo.refreshPens(player)) == 0 and store.writes == writes, "refresh with nothing new: no write, no second gift")
check(Repo.pensStale(player) == false, "gift paid: the pens are not stale")
-- one hour later: collect
NOW = 50000 + 3600
v = Repo.penView(player)
check(v.heap == rate * 60 and v.perPen[1] == 7 * 60, "heap after one hour")
ok, st, cr = Repo.collectPens(player)
check(ok and st == "applied" and cr == rate * 60 and store.data.progression.crystals == 5 + GIFT + rate * 60 and store.data.penClaimAt == NOW, "collect pays the heap")
-- exactly once
ok, st, cr = Repo.collectPens(player)
check(ok and cr == 0 and store.data.progression.crystals == 5 + GIFT + rate * 60, "second collect at the same second pays nothing")
profiles[player] = nil -- reconnect / second server: no cache, the stored clock rules
profiles[player] = copy(store.data)
ok, st, cr, gift = Repo.collectPens(player)
check(ok and cr == 0 and gift == 0 and store.data.progression.crystals == 5 + GIFT + rate * 60, "reconnect pays nothing twice (no second gift)")
profiles[player] = {pens = {}, penClaimAt = 0} -- a stale cache from another server (no penStarterPaid in it)
ok, st, cr, gift = Repo.collectPens(player)
check(ok and cr == 0 and gift == 0 and store.data.progression.crystals == 5 + GIFT + rate * 60, "a stale cache never pays: the transform reads the stored clock")
profiles[player] = store.data
-- a doctored cache (every dino a Secret) never changes what is paid: the stored pens and clock rule
NOW += 120
local doctored = copy(store.data)
for _, d in doctored.dinosaurIdentity.instances do d.speciesId = "pigeon" end
profiles[player] = doctored
local crystals0 = store.data.progression.crystals
ok, st, cr = Repo.collectPens(player)
check(ok and cr == rate * 2 and store.data.progression.crystals == crystals0 + rate * 2, "the cache never sets the pay")
profiles[player] = store.data
-- lease lost: nothing written
NOW += 600
LEASE = false
writes = store.writes
ok, st = Repo.collectPens(player)
check(ok == false and st == "lease_lost" and store.writes == writes, "lease lost: nothing written")
LEASE = true
-- clock backwards
local before = store.data.penClaimAt
NOW = before - 100
ok, st, cr = Repo.collectPens(player)
check(ok and cr == 0 and store.data.penClaimAt == before, "clock backwards: nothing paid, clock kept")
-- a better dino arrives: re-pen keeps the heap
NOW = before + 600
local heap = Repo.penView(player).heap
store.data.dinosaurIdentity.instances["k/d:7"] = inst("tyrannosaurus", {sizeTag = "big", shiny = true})
profiles[player] = store.data
check(Repo.pensStale(player) == true, "a better dino makes the pens stale")
ok, st = Repo.refreshPens(player)
check(ok and st == "applied" and store.data.pens[1] == "k/d:7" and #store.data.pens == 4, "the new best dino goes into a pen")
local newRate = Repo.penView(player).rate
check(newRate == 75 + 7 + 5 + 1, "new rate (T-Rex Big Shiny = 30 x 1.25 x 2 = 75)")
local kept = Repo.penView(player).heap
check(kept >= heap and kept <= heap + 2, "re-pen keeps the heap")
check(store.data.progression.crystals == crystals0 + rate * 2, "re-pen pays nothing")
-- 4 h cap
NOW += 10 * 3600
ok, st, cr = Repo.collectPens(player)
check(ok and cr == newRate * 240, "4 hour cap")
-- without the identity sidecar: grouped copies
IDENTITY = false
fresh()
NOW = 90000
ok, st = Repo.refreshPens(player)
check(ok and #store.data.pens == 4 and store.data.pens[1] == "c:triceratops/gold#1", "no sidecar: grouped copies fill the pens")
NOW += 60
ok, st, cr = Repo.collectPens(player)
check(ok and cr == 7 + 5 + 1 + 1, "no sidecar: one minute of income")
IDENTITY = true
-- a newer / broken stored value is read as no pens and replaced only by this part
fresh()
store.data.pens, store.data.penClaimAt = "v2", "soon"
profiles[player] = store.data
ok, st = Repo.refreshPens(player)
check(ok and type(store.data.pens) == "table" and store.data.penClaimAt == NOW and store.data.progression.crystals == 5 + GIFT, "odd stored values: reopened, only the gift")
-- the starter gift waits for the first dino: a save with no dinos opens the pens without it; the first catch brings it, once
fresh()
store.data.collection, store.data.dinosaurIdentity = {}, {instances = {}}
profiles[player] = store.data
ok, st, gift = Repo.refreshPens(player)
check(ok and gift == 0 and store.data.penStarterPaid == nil and store.data.progression.crystals == 5 and (store.data.pens == nil or #store.data.pens == 0), "no dinos: the pens open, no gift yet")
store.data.dinosaurIdentity.instances["k/d:9"] = inst("compy")
store.data.collection.compy = {base = 1, gold = 0, diamond = 0}
profiles[player] = store.data
check(Repo.pensStale(player) == true, "the first dino makes the pens stale")
ok, st, gift = Repo.refreshPens(player)
check(ok and gift == GIFT and store.data.progression.crystals == 5 + GIFT and store.data.penStarterPaid == true, "the first dino brings the gift")
NOW += 60
ok, st, cr, gift = Repo.collectPens(player)
check(ok and gift == 0 and cr == 1 and store.data.progression.crystals == 5 + GIFT + 1, "then only income")
-- an old pens save (opened before the gift existed) gets the gift once on its next transaction
fresh()
store.data.penClaimAt, store.data.pens = NOW, {"k/d:6", "k/d:5", "k/d:1", "k/d:2"} -- the 4 best already
profiles[player] = store.data
check(Repo.pensStale(player) == true, "an old pens save without the gift is stale")
ok, st, gift = Repo.refreshPens(player)
check(ok and gift == GIFT and store.data.penStarterPaid == true and store.data.progression.crystals == 5 + GIFT, "an old pens save gets the gift once")
ok, st, gift = Repo.refreshPens(player)
check(ok and gift == 0 and store.data.progression.crystals == 5 + GIFT, "and never again")
-- slice 3 (docs/266 s6 / s6.1 B, LEAD 2026-12-11): buy pen spots with crystals, exactly once, on the stored profile
check(R.SpotPrices[5] == 100 and R.SpotPrices[6] == 400 and R.SpotPrices[7] == 1200 and R.SpotPrices[12] == 25000 and R.nextSpotPrice(12) == nil, "spot prices 100 / 400 / 1,200 ... 25,000")
check(R.spots(nil) == 4 and R.spots("x") == 4 and R.spots(2) == 4 and R.spots(99) == 12 and R.spots(0 / 0) == 4 and R.spots(6) == 6, "stored spots cleaned")
check(#R.PenOffsets == R.MaxPens, "a place for every spot")
fresh()
NOW = 200000
Repo.refreshPens(player) -- opens, 4 pens, the gift
local spotRate = Repo.penView(player).rate
store.data.progression.crystals = 99
profiles[player] = store.data
v = Repo.penView(player)
check(v.spots == 4 and v.nextPrice == 100 and v.canBuy == false, "99 crystals: the 5th spot (100) is not affordable, no line")
writes = store.writes
ok, st = Repo.buyPenSpot(player, 5)
check(ok == false and st == "insufficient_crystals" and store.writes == writes and store.data.penSpots == nil, "too few crystals: nothing bought or written")
store.data.progression.crystals = 150
profiles[player] = store.data
check(Repo.penView(player).canBuy == true, "150 crystals: affordable")
NOW += 600
local heapBefore = Repo.penView(player).heap
ok, st = Repo.buyPenSpot(player, 6)
check(ok == false and st == "stale" and store.data.progression.crystals == 150, "a spot number the player did not see: nothing")
ok, st = Repo.buyPenSpot(player, 5)
check(ok and st == "bought" and store.data.progression.crystals == 50 and store.data.penSpots == 5 and #store.data.pens == 5, "buy: 100 taken, 5 spots, the 5th best dino goes in")
local after = Repo.penView(player)
check(after.rate == spotRate + 1 and after.heap >= heapBefore and after.heap <= heapBefore + 2, "buy keeps the heap, the rate grows")
ok, st = Repo.buyPenSpot(player, 5)
check(ok == false and st == "stale" and store.data.progression.crystals == 50 and store.data.penSpots == 5, "a double press buys nothing twice")
profiles[player] = copy(store.data) profiles[player].penSpots = 4 profiles[player].progression.crystals = 999999 -- a stale cache from another server
ok, st = Repo.buyPenSpot(player, 5)
check(ok == false and st == "stale" and store.data.progression.crystals == 50, "a stale cache never buys: the stored count and crystals rule")
profiles[player] = store.data
ok, st = Repo.buyPenSpot(player, 6)
check(ok == false and st == "insufficient_crystals" and Repo.penView(player).nextPrice == 400 and Repo.penView(player).canBuy == false, "6th spot costs 400")
LEASE = false
store.data.progression.crystals = 1000000
writes = store.writes
ok, st = Repo.buyPenSpot(player, 6)
check(ok == false and st == "lease_lost" and store.writes == writes, "lease lost: nothing bought")
LEASE = true
for n = 6, 12 do
    local c0 = store.data.progression.crystals
    ok, st = Repo.buyPenSpot(player, n)
    check(ok and store.data.penSpots == n and store.data.progression.crystals == c0 - R.SpotPrices[n], "spot " .. n)
end
check(#store.data.pens == 6, "12 spots, 6 dinos: every dino in a pen")
ok, st = Repo.buyPenSpot(player, 13)
check(ok == false and st == "max_spots" and Repo.penView(player).nextPrice == nil and Repo.penView(player).canBuy == false, "12 spots is the most")
store.data.penSpots = "lots"
profiles[player] = store.data
check(Repo.penView(player).spots == 4, "an odd stored count reads as 4")
cfg.CrystalPensEnabled = false
ok, st = Repo.buyPenSpot(player, 5)
check(ok == false and st == "disabled", "flag off: no buying")
cfg.CrystalPensEnabled = true

-- BD-1431 (docs/266 s8 slice 2, LEAD 2026-12-13): put in / take out. The pure fill rule first.
local cands = {{id = "a", income = 30}, {id = "b", income = 5}, {id = "c", income = 1}, {id = "d", income = 12}, {id = "e", income = 2}}
check(R.sameIds(R.fill(cands, 3, nil, nil), R.best(cands, 3)) and R.sameIds(R.fill(cands, 3, {}, {}), R.best(cands, 3)), "fill: no picks, nothing out = best")
check(R.sameIds(R.fill(cands, 3, {"c"}, nil), {"c", "a", "d"}), "fill: a pick stays even if weaker")
check(R.sameIds(R.fill(cands, 3, nil, {"a"}), {"d", "b", "e"}), "fill: taken out is never auto-filled")
check(R.sameIds(R.fill(cands, 3, {"gone", "c"}, {"gone2"}), {"c", "a", "d"}), "fill: stale ids ignored")
check(R.sameIds(R.fill(cands, 2, {"c", "e", "b"}, nil), {"c", "e"}), "fill: at most `count` picks")
check(R.PenFullText == "Pen is full! Take one out first." and R.MaxPenOut == 200, "pen_full kid line (LEAD 2026-12-13), out list cap 200")
fresh()
NOW = 390000
Repo.refreshPens(player)
store.data.dinosaurIdentity.instances["k/d:7"] = inst("tyrannosaurus")
for _, id in {"k/d:1", "k/d:2", "k/d:3", "k/d:4"} do Repo.setPenDino(player, id, true) end
local oldWrites = store.writes
local bestOk, bestStatus = Repo.setPenDino(player, R.EquipBestId, true)
check(bestOk and bestStatus == "applied" and store.writes == oldWrites + 1 and #store.data.pens == 4 and table.find(store.data.pens, "k/d:7") ~= nil, "atomic Equip Best replaces full pen using entire herd")
check(#store.data.penPicks == 0 and #store.data.penOut == 0, "atomic best clears manual picks and exclusions")
oldWrites = store.writes
bestOk, bestStatus = Repo.setPenDino(player, R.EquipBestId, true)
check(bestOk and bestStatus == "unchanged" and store.writes == oldWrites, "best replay does not write again")
check(R.income({rarity = 6, balanceV2 = true}) == 30720, "mythic V2 normal rate")
for rank = 1, 6 do
    local maxed = R.income({rarity = rank, sizeTag = "jurassic", shiny = true, mutationId = "bloodmoon", stage = "diamond", balanceV2 = true})
    local nextTiny = R.income({rarity = rank + 1, sizeTag = "tiny", balanceV2 = true})
    check(maxed < nextTiny, "even a maxed lower rarity earns less than the weakest higher rarity")
end
check(R.income({rarity = 1, sizeTag = "titan", shiny = true, balanceV2 = true}) < R.income({rarity = 5, sizeTag = "giant", balanceV2 = true}), "shiny titan common below legendary giant")
fresh()
NOW = 400000
Repo.refreshPens(player) -- opens: k/d:6, 5, 1, 2 (rate 14) and the gift
check(store.data.penPicks == nil and store.data.penOut == nil, "pick lists are lazy: an untouched save never gets them")
local rows = Repo.penRows(player)
check(rows ~= nil and rows.inPen["k/d:6"] == true and rows.inPen["k/d:3"] == nil and rows.income["k/d:6"] == 7 and rows.income["k/d:3"] == 1, "penRows: inPen + income per minute")
local reads0 = store.reads
ok, st = Repo.setPenDino(player, 5, true)
local ok2, st2 = Repo.setPenDino(player, "k/d:3", "yes")
local ok3, st3 = Repo.setPenDino(player, string.rep("x", 121), true)
check(ok == false and st == "bad_request" and ok2 == false and st2 == "bad_request" and st3 == "bad_request" and store.reads == reads0, "bad shapes: refused before any read")
ADMIT = false
ok, st = Repo.setPenDino(player, "k/d:3", true)
check(ok == false and st == "rate_limited" and store.reads == reads0, "rate limit (admit penPick): refused before any read")
ADMIT = true
writes = store.writes
ok, st = Repo.setPenDino(player, "k/d:99", true)
check(ok == false and st == "not_owned" and store.writes == writes, "not_owned: nothing written")
NOW += 600
local heap0 = Repo.penView(player).heap
local c0 = store.data.progression.crystals
ok, st = Repo.setPenDino(player, "k/d:3", true)
check(ok and st == "applied" and store.data.pens[1] == "k/d:3" and #store.data.pens == 4 and table.find(store.data.pens, "k/d:2") == nil, "put in: the pick takes the lowest auto spot")
check(store.data.penPicks[1] == "k/d:3" and #store.data.penOut == 0, "put in: stored pick")
local v1 = Repo.penView(player)
check(heap0 > 0 and v1.heap >= heap0 and v1.heap <= heap0 + 2 and store.data.progression.crystals == c0, "put in keeps the heap, pays nothing")
writes = store.writes
ok, st = Repo.setPenDino(player, "k/d:3", true)
check(ok and st == "unchanged" and store.writes == writes, "put in twice (replay / double press): nothing twice")
profiles[player] = copy(store.data) profiles[player].penPicks = nil -- a second server's stale cache
ok, st = Repo.setPenDino(player, "k/d:3", true)
check(ok and st == "unchanged" and store.writes == writes and #store.data.penPicks == 1, "a stale cache (second server) changes nothing twice: the stored lists rule")
profiles[player] = store.data
store.data.dinosaurIdentity.instances["k/d:7"] = inst("tyrannosaurus") -- a much better catch
Repo.refreshPens(player)
check(table.find(store.data.pens, "k/d:3") ~= nil and table.find(store.data.pens, "k/d:7") ~= nil and table.find(store.data.pens, "k/d:1") == nil, "a pick stays even if weaker; the new best takes an auto spot")
NOW += 600
local heap1 = Repo.penView(player).heap
c0 = store.data.progression.crystals
ok, st = Repo.setPenDino(player, "k/d:6", false)
check(ok and st == "applied" and table.find(store.data.pens, "k/d:6") == nil and #store.data.pens == 4 and store.data.penOut[1] == "k/d:6", "take out: the spot refills with the next best")
local v2 = Repo.penView(player)
check(heap1 > 0 and v2.heap >= heap1 and v2.heap <= heap1 + 2 and store.data.progression.crystals == c0, "take out keeps the heap, pays nothing")
writes = store.writes
ok, st = Repo.setPenDino(player, "k/d:6", false)
check(ok and st == "unchanged" and store.writes == writes, "take out twice: nothing twice")
Repo.refreshPens(player)
check(table.find(store.data.pens, "k/d:6") == nil and Repo.pensStale(player) == false, "taken out is never auto-filled")
ok, st = Repo.setPenDino(player, "k/d:6", true)
check(ok and st == "applied" and #store.data.penOut == 0 and table.find(store.data.penPicks, "k/d:6") ~= nil, "put back: it leaves the out list")
Repo.setPenDino(player, "k/d:1", true)
Repo.setPenDino(player, "k/d:2", true)
check(#store.data.penPicks == 4 and table.find(store.data.pens, "k/d:7") == nil, "4 picks fill the 4 spots")
writes = store.writes
ok, st = Repo.setPenDino(player, "k/d:7", true)
check(ok == false and st == "pen_full" and store.writes == writes and #store.data.penPicks == 4 and table.find(store.data.pens, "k/d:7") == nil, "a full pen of picks refuses (pen_full), never a swap")
LEASE = false
ok, st = Repo.setPenDino(player, "k/d:1", false)
check(ok == false and st == "lease_lost" and store.writes == writes and #store.data.penPicks == 4, "lease lost: nothing written")
LEASE = true
store.data.dinosaurIdentity.instances["k/d:2"] = nil -- a picked dino fused away / let go
profiles[player] = store.data
check(Repo.pensStale(player) == true, "a picked dino gone: the pens are stale")
Repo.refreshPens(player)
check(table.find(store.data.pens, "k/d:2") == nil and table.find(store.data.penPicks, "k/d:2") == nil and table.find(store.data.pens, "k/d:7") ~= nil, "a stale pick is ignored and dropped by the next write")
NOW += 600
local heap2 = Repo.penView(player).heap
c0 = store.data.progression.crystals
for _, id in {"k/d:3", "k/d:6", "k/d:1", "k/d:7", "k/d:5", "k/d:4"} do Repo.setPenDino(player, id, false) end
check(#store.data.pens == 0 and Repo.penView(player).rate == 0 and #store.data.penPicks == 0, "the last dino may go: an empty pen")
local paidOut = store.data.progression.crystals - c0
check(heap2 > 0 and paidOut >= heap2 and paidOut <= heap2 + 12, string.format("emptying the pen pays the grown heap, never loses it (%d vs %d)", paidOut, heap2))
check(Repo.pensStale(player) == false and select(2, Repo.refreshPens(player)) == "unchanged", "an empty pen by choice stays empty")
NOW += 600
ok, st, cr = Repo.collectPens(player)
check(ok and cr == 0, "an empty pen earns 0")
ok, st = Repo.setPenDino(player, "k/d:5", true)
check(ok and store.data.pens[1] == "k/d:5" and #store.data.pens == 1 and Repo.penView(player).rate == 5, "put one back: it earns again")
NOW += 600
c0 = store.data.progression.crystals
ok, st = Repo.setPenDino(player, "k/d:5", false)
check(ok and #store.data.pens == 0 and store.data.progression.crystals == c0 + 50, "taking the only dino out pays its grown heap (50), never strands it")
ok, st, cr = Repo.collectPens(player)
check(ok and cr == 0 and store.data.progression.crystals == c0 + 50, "and pays it only once")
-- LEAD 2026-12-13: the out list keeps the newest 200; the oldest drops (auto-fillable again), never an error
fresh()
NOW = 500000
for n = 100, 300 do store.data.dinosaurIdentity.instances["k/d:" .. n] = inst("compy") end
local outList = {}
for n = 100, 299 do table.insert(outList, "k/d:" .. n) end
store.data.penOut = outList
profiles[player] = store.data
ok, st = Repo.setPenDino(player, "k/d:300", false)
check(ok and st == "applied" and #store.data.penOut == 200 and store.data.penOut[200] == "k/d:300" and store.data.penOut[1] == "k/d:101" and table.find(store.data.penOut, "k/d:100") == nil, "out cap 200: the oldest drops, never an error")
cfg.CrystalPensEnabled = false
reads0 = store.reads
ok, st = Repo.setPenDino(player, "k/d:1", false)
check(ok == false and st == "disabled" and store.reads == reads0 and Repo.penRows(player) == nil, "flag off: no pick, nothing read, no rows")
cfg.CrystalPensEnabled = true
if #fails > 0 then print("FAIL " .. table.concat(fails, "; ")) else print("OK") end
'''


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


def run(runner, texts):
    mods = {'PenRules': texts['rules'], 'ProfilePens': texts['part'],
            'SecretSpeciesConfig': 'return {isSecret = function(id) return id == "pigeon" end}',
            'Config': 'return {CrystalPensEnabled = false, ProfileLeaseSeconds = 300, SpeciesRarities = {compy = 1, raptor = 1, triceratops = 3, tyrannosaurus = 5}}'}
    shim = [
        'local loaders, cache = {}, {}',
        'local function require(name) if cache[name] == nil then cache[name] = loaders[name]() end return cache[name] end',
        'local services = {ReplicatedStorage = {Shared = {Config = "Config", PenRules = "PenRules", SecretSpeciesConfig = "SecretSpeciesConfig"}}}',
        'local game = {GetService = function(_, name) return services[name] end}',
        'NOW = 0',
        'ADMIT = true',
        'local os = {time = function() return NOW end, clock = function() return 0 end}',
        expected_table(),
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
    if len(re.findall(r'^    CrystalPensEnabled = false,$', t['config'], re.M)) != 1:
        problems.append('Config.CrystalPensEnabled must ship false exactly once')
    if '_flag_off("CrystalPensEnabled",' not in t['profiles']:
        problems.append('release_profiles.py must pin CrystalPensEnabled off in the default profile')
    if not re.search(r'Rule\("CrystalPensEnabled", "set", True, reason="[^"]*OWNER 2026-12-11', t['profiles']):
        problems.append('the playtest profile turns the pens on (OWNER 2026-12-11), the default stays off')
    eggs = t['eggs']
    for needle, why in (
            ('    local pensEconomy = (Config :: any).CrystalPensEnabled == true\n    if pensEconomy then outcome.crystals = 0 end\n', 'run crystals off with the flag'),
            ('        outcome.crystals += streakBonus\n    end\n    if pensEconomy then outcome.crystals, friendBonus, streakBonus = 0, 0, 0 end', 'friend and streak crystals off with the flag'),
            ('outcome.nestCrystals = if pensEconomy then 0 else (nestsEarned - granted) * Config.NestOverflowCrystals', 'nest overflow crystals off with the flag')):
        if needle not in eggs:
            problems.append('ProfileEggs: ' + why)
    if code_only(eggs).count('pensEconomy') != 4:
        problems.append('ProfileEggs: pensEconomy used only by the three crystal lines')
    if 'if GameConfig.CrystalPensEnabled~=true then task.spawn(crystalSpawns,repository) end' not in t['progression']:
        problems.append('map crystals start only with the flag off')
    if 'CrystalPensEnabled == true then require(script.Parent.PenService).start(ProfileRepository) end' not in t['boot']:
        problems.append('PenService is required only with the flag')
    if 'if Config.CrystalPensEnabled ~= true or Config.CaveHub ~= true then return nil end' not in t['service']:
        problems.append('PenService.start returns at once with the flag off')
    service = code_only(t['service'])
    gate = service.find('if not R.offIsland(spot.x, Layout.CenterZ + spot.dz, reach, reach) then')
    if gate < 0 or gate > service.find('pcall(buildPlot, i, spot)'):
        problems.append('PenService skips any plot spot on the island before it builds (owner 2026-12-10)')
    if 'CaveHubLayout.CenterZ = 580' not in (ROOT / 'src/shared/CaveHubLayout.luau').read_text(encoding='utf-8'):
        problems.append('the off-island check above assumes the hub centre z = 580')
    if 'require(script.Parent.ProfilePens)(ProfileRepository, shared)' not in t['repo']:
        problems.append('the repository part must be loaded')
    for fn in ('function ProfileRepository.collectPens', 'function ProfileRepository.refreshPens', 'function ProfileRepository.penView',
               'function ProfileRepository.pensStale', 'local function penTransaction', 'function ProfileRepository.buyPenSpot',
               'function ProfileRepository.setPenDino', 'function ProfileRepository.penRows'):
        if 'if Config.CrystalPensEnabled ~= true then' not in t['part'].split(fn, 1)[-1].split('\n')[1]:
            problems.append(fn + ' must test the flag first')
    if t['copy'].count('if (s :: any).noCrystals ~= true then table.insert(rows') != 2:
        problems.append('Run Complete keeps the crystal rows unless noCrystals')
    if 'noCrystals = Config.CrystalPensEnabled == true' not in t['runcomplete'] or '.CrystalPensEnabled == true, -- BD-1430' not in t['cohesion']:
        problems.append('Run Complete hides crystals only with the flag')
    for path in sorted((ROOT / 'src').rglob('*.luau')):
        rel = path.relative_to(ROOT).as_posix()
        if rel == FILES['part']:
            continue
        if re.search(r'\.(pens|penClaimAt|penStarterPaid|penSpots|penPicks|penOut)\s*=[^=]', code_only(path.read_text(encoding='utf-8'))):
            problems.append('pens / penClaimAt / penStarterPaid / penSpots / penPicks / penOut are written only by ProfilePens: ' + rel)
    # BD-1431 (docs/266 s8 slice 2): one remote, shape-checked before any read, one repository path; My Dinos rows only with the flag
    service_code = code_only(t['service'])
    for need in ('if select("#", ...) ~= 0 or type(id) ~= "string" or #id < 1 or #id > 120 or type(inPen) ~= "boolean" then',
                 'text = if status == "pen_full" then R.PenFullText else nil', 'setPen.Name = "SetPenDino"'):
        if need not in service_code:
            problems.append('slice 2: SetPenDino remote: ' + need)
    if service_code.count('repository.setPenDino') != 1:
        problems.append('slice 2: one put / take path')
    if 'local pens = if Config.CrystalPensEnabled == true then ProfileRepository.penRows(player) else nil' not in t['fusion'] \
            or 'inPen = if pens and pens.inPen[d.instanceId] then true else nil, penIncome = if pens then pens.income[d.instanceId] else nil,' not in t['fusion']:
        problems.append('slice 2: listDinosaurs carries inPen / penIncome only with the flag')
    # BD-1442 (OWNER 2026-12-10 "income comes in by itself"): no collect pad, no heaps; the server pays through the one exactly-once
    # transaction (collectPens) on its own minute and on arrival, nothing else ever adds pen crystals
    for gone in ('CollectPad', 'Touched', 'heapShow', 'SharedCollectPad'):
        if gone in service:
            problems.append('BD-1442: no collect pad or heap in PenService: ' + gone)
    if service.count('repository.collectPens(player)') != 1 or 'PenService.CreditSeconds = 60' not in t['service']:
        problems.append('BD-1442: one credit path (collectPens) on a 60 s clock')
    if 'PrivateState.set(player, "PenWelcomeCrystals", paid)' not in service:
        problems.append('BD-1442: the time away is told privately on arrival')
    # docs/266 s6.1 (LEAD 2026-12-11): the starter gift is told privately from every pen transaction; no red "full" line
    if 'PrivateState.set(player, "PenStarterGift", gift)' not in service or service.count('gifted(') != 4:
        problems.append('s6.1 A: the starter gift from refresh, tick refresh and collect is told privately (PenStarterGift)')
    fx = t['fx']
    # BD-1475 (Studio 2026-12-11): the line never draws over a menu (it sat on the "Run Complete!" title); the crystal toast is the real gain only
    if 'if menuWatch.anyOpen() then quiet = 0 else quiet += 0.2 end' not in fx or fx.count('waitForNoMenu()') != 2:
        problems.append('BD-1474: the welcome / gift line waits while a menu is open')
    if 'MenuWatch.watch(' not in fx or 'show(amount, text)' not in fx:
        problems.append('BD-1474: welcome() shows through the menu wait')
    if 'if not baselined then' not in t['gain'] or 'local baselined = synced()' not in t['gain'] or 'state.get("ProfileRevision") ~= nil' not in t['gain'] \
            or 'crystalGain.observe(amount)' not in t['hudboot'] or 'if delta>0 then' not in t['hudboot']:
        problems.append('BD-1474: no crystal toast on the first sync after join')
    if '"+"..UIFormat.number(math.round(delta)).." Crystals"' not in t['hudboot']:
        problems.append('BD-1474: the crystal toast is the gain only, with the kid number format')
    # slice 3: only the owner buys, through the one transaction, for the spot they saw; the prompt only when affordable.
    # BD-1548: the Upgrade Pen sign always shows its state (buy lime / locked red / max gold); the "!" only for the owner.
    for need in ('if plot.owner ~= player or os.clock() < (lastBuy[player] or 0) + 1 then return end', 'repository.buyPenSpot(player, view.spots + 1)',
                 'plot.buy.Enabled = view.canBuy == true',
                 'setSign(plot, view.signState or (if view.canBuy then "buy" elseif view.nextPrice then "locked" else "max"), view.spots, view.nextPrice)',
                 's.bar.BackgroundColor3 = Look.bar[look] or Look.bar.locked', 'plot.model:SetAttribute("CanBuy", state == "buy")'):
        if need not in service:
            problems.append('slice 3: pen spot buying: ' + need)
    labels_src = (ROOT / 'src/client/PenLabels.client.luau').read_text(encoding='utf-8')
    if 'local mine = plot:GetAttribute("OwnerUserId") == player.UserId' not in labels_src \
            or 'cue.Enabled = mine and plot:GetAttribute("CanBuy") == true' not in labels_src:
        problems.append('BD-1548: the "!" over the pen sign shows for its owner only, while they can buy')
    if service.count('repository.buyPenSpot(') != 1:
        problems.append('slice 3: one buy path')
    if 'if prompt.Enabled and plot:GetAttribute("OwnerUserId") ~= player.UserId then prompt.Enabled = false end' not in fx:
        problems.append('slice 3: other players never see the owner\'s buy prompt')
    if 'pen is full' in service or 'view.full' in service:
        problems.append('s6.1 B: no red "Your pen is full!" line before pen spots can be bought')
    if 'while not nearOwnPen() do task.wait(0.5) end' not in fx or 'R.starterGiftText(amount)' not in fx:
        problems.append('s6.1 A: the client tells the gift at the player\'s own pen')
    if 'crystals' in code_only(t['service']).replace('PenWelcomeCrystals', ''):
        problems.append('BD-1442: PenService never touches crystals itself')
    # BD-1443 (docs/266 s4): real-size dinos welded to an anchored PenRoot (the client walks them), the size word sets the height, the
    # labels are the client's (they fade), and the client roam / labels are cosmetic and flag-gated
    for need in ('Ladder.dinoHeight(speciesId, 1) * (Wild.Multiplier[R.sizeWord(dino)] or 1)', 'weld.Name = "ResourceWeld"',
                 'model:SetAttribute("PenCenter", base)', 'holder:SetAttribute("PenRig", rigged)'):
        if need not in service:
            problems.append('BD-1443: PenService pen dino shape: ' + need)
    labels = (ROOT / 'src/client/PenLabels.client.luau').read_text(encoding='utf-8')
    if 'if (Config :: any).CrystalPensEnabled ~= true or (Config :: any).CaveHub ~= true then return end' not in labels:
        problems.append('BD-1443: PenLabels returns at once with the flag off')
    animator = code_only((ROOT / 'src/client/LowPolyAnimator.client.luau').read_text(encoding='utf-8'))
    if 'penRoam(rig, center, half, now, dt, amp > 0, mates)' not in animator or 'workspace:FindFirstChild("BeDinoPens")' not in animator:
        problems.append('BD-1443: the pen roam stops with Reduce Motion and runs only while the pens exist')
    code = code_only(t['rules'] + t['part'] + t['service'])
    for banned in ('Robux', 'MarketplaceService', 'ProductId', 'PromptPurchase', 'DeveloperProduct', 'GetServerTimeNow', 'tick()'):
        if banned in code:
            problems.append('free, server clock only: ' + banned)
    for word in re.findall(r'"([^"\n]*x\d[^"\n]*)"', t['rules']):
        problems.append('no multipliers on screen: ' + word)
    return problems


MUTANTS = {
    'rarity table off': ('rules', 'R.BaseIncome = {1, 2, 5, 12, 30, 75, 150}', 'R.BaseIncome = {1, 2, 5, 12, 30, 70, 150}'),
    'pens allowed on the island': ('rules', 'return math.abs(cx) - halfX > R.IslandHalf or math.abs(cz) - halfZ > R.IslandHalf', 'return true'),
    'size word off':('rules', 'small = 3,', 'small = 2,'),
    'shiny ignored': ('rules', 'if dino.shiny == true then num *= R.ShinyMul[1] den *= R.ShinyMul[2] end', ''),
    'mutation ignored': ('rules', 'if type(dino.mutationId) == "string" and dino.mutationId ~= "" then', 'if false then'),
    'diamond off': ('rules', 'diamond = {3, 1}', 'diamond = {2, 1}'),
    'rounds up': ('rules', 'return math.max(1, num // den)', 'return math.max(1, -((-num) // den))'),
    'no minimum 1': ('rules', 'return math.max(1, num // den)', 'return num // den'),
    'no cap': ('rules', 'return math.min(R.MaxAccrueSeconds, math.floor(now - claimAt))', 'return math.floor(now - claimAt)'),
    'pays the future': ('rules', 'or now <= claimAt then return 0 end', 'then return 0 end'),
    'clock to now loses the part': ('rules', 'return credit, now - kept', 'return credit, now'),
    'clock not moved': ('rules', 'return credit, now - kept', 'return credit, claimAt'),
    'rebase forgets the heap': ('rules', '    if heap <= 0 then return now end\n', '    do return now end\n'),
    'flag ignored': ('part', '    if Config.CrystalPensEnabled ~= true then return false, "disabled", 0, 0 end\n    if not ProfileRepository.isLoaded(player) then return false, "profile_not_loaded", 0, 0 end\n',
                     '    if not ProfileRepository.isLoaded(player) then return false, "profile_not_loaded", 0, 0 end\n'),
    'no lease check': ('part', '            if not ownSession(profile) then leaseLost = true return nil end\n', ''),
    'pays from the cache': ('part', '            local s = penState(profile)\n            local claimAt', '            local s = penState(profiles[player] or profile)\n            local claimAt'),
    'credit without clock': ('part', '                if nextClaim ~= claimAt then claimAt, changed = nextClaim, true end\n', '                changed = true\n'),
    'first open pays': ('part', '                claimAt = now\n                changed = true\n', '                claimAt = now\n                changed = true\n                shared.ProgressionRules.upgrade(profile).crystals += 100\n'),
    'gift every time': ('part', '            if profile.penStarterPaid ~= true and type(profile.pens) == "table"', '            if type(profile.pens) == "table"'),
    'gift not stored': ('part', '                profile.penStarterPaid = true\n', ''),
    'gift without dinos': ('part', ' and type(profile.pens) == "table" and #profile.pens > 0 then', ' then'),
    'gift from the cache': ('part', '            if profile.penStarterPaid ~= true and', '            if (profiles[player] or profile).penStarterPaid ~= true and'),
    'gift not paid': ('part', '                progress.crystals = math.min(shared.ProgressionConfig.MaxCrystals, progress.crystals + R.StarterGift)\n                profile.penStarterPaid', '                profile.penStarterPaid'),
    'gift size': ('rules', 'R.StarterGift = 50', 'R.StarterGift = 250'),
    'old save never stale for the gift': ('part', '    if profile.penStarterPaid ~= true and #penState(profile).best > 0 then return true end', ''),
    'gift untold': ('service', '        if type(gift) == "number" and gift > 0 then PrivateState.set(player, "PenStarterGift", gift) end', ''),
    'red full line back': ('service', '            setSign(plot, nil, R.StartPens, R.nextSpotPrice(R.StartPens))',
                           '            plot.label.name.Text = if plot.full then "Your pen is full!" else "Free pen"'),
    'spot 5 price': ('rules', '[5] = 100,', '[5] = 250,'),
    'spot 6 price': ('rules', '[6] = 400,', '[6] = 600,'),
    'buy without crystals check': ('part', '            if type(progress.crystals) ~= "number" or progress.crystals < price then status = "insufficient_crystals" return nil end\n', ''),
    'buy without stale check': ('part', '            if spot ~= spots + 1 then status = "stale" return nil end\n', ''),
    'buy for free': ('part', '            progress.crystals -= price\n', ''),
    'spots not stored': ('part', '            profile.penSpots = spots + 1\n', ''),
    'buy from the cache': ('part', '            local spots = R.spots(profile.penSpots)\n            local price', '            local spots = R.spots((profiles[player] or profile).penSpots)\n            local price'),
    'buy without lease': ('part', '            if not ownSession(profile) then leaseLost = true return nil end\n            local spots', '            local spots'),
    'buy forgets the heap': ('part', '                if rebased ~= nil then claimAt = rebased profile.pens', '                if rebased ~= nil then claimAt = now profile.pens'),
    'line when poor': ('part', 'canBuy = price ~= nil and crystals >= price,', 'canBuy = price ~= nil,'),
    'spots ignored': ('part', '    local best = R.fill(candidates, spots, picks, out)', '    local best = R.fill(candidates, R.StartPens, picks, out)'),
    'anyone buys': ('service', 'if plot.owner ~= player or os.clock()', 'if os.clock()'),
    'prompt always on': ('service', 'plot.buy.Enabled = view.canBuy == true', 'plot.buy.Enabled = true'),
    'run crystals kept': ('eggs', '    if pensEconomy then outcome.crystals = 0 end\n', ''),
    'streak kept': ('eggs', '    if pensEconomy then outcome.crystals, friendBonus, streakBonus = 0, 0, 0 end', '    if pensEconomy then outcome.crystals, friendBonus = 0, 0 end'),
    'overflow kept': ('eggs', 'outcome.nestCrystals = if pensEconomy then 0 else (nestsEarned - granted) * Config.NestOverflowCrystals', 'outcome.nestCrystals = (nestsEarned - granted) * Config.NestOverflowCrystals'),
    'map crystals kept': ('progression', 'if GameConfig.CrystalPensEnabled~=true then task.spawn(crystalSpawns,repository) end', 'task.spawn(crystalSpawns,repository)'),
    'line ignores open menus': ('fx', 'if menuWatch.anyOpen() then quiet = 0 else quiet += 0.2 end', 'quiet += 0.2'),
    'gift line skips the wait': ('fx', '        waitForNoMenu()\n        show(amount, text)', '        show(amount, text)'),
    'toast on the first sync': ('gain', '        if not baselined then\n            if synced() then baselined = true end\n            return 0\n        end\n', ''),
    'baseline before the profile': ('gain', 'return state.get("ProfileRevision") ~= nil end', 'return true end'),
    'toast for any rise': ('hudboot', '    if delta>0 then\n        Sfx.playAlias("crystal_reward")', '    if true then\n        Sfx.playAlias("crystal_reward")'),
    'toast shows the raw number': ('hudboot', '"+"..UIFormat.number(math.round(delta)).." Crystals"', '"+"..math.round(amount).." Crystals"'),
    'Run Complete still shows crystals': ('runcomplete', 'noCrystals = Config.CrystalPensEnabled == true', 'noCrystals = false'),
    # BD-1431 slice 2 (put in / take out)
    'pick dropped when weaker': ('rules', '    for _, id in picks or {} do\n', '    for _, id in {} do\n'),
    'penOut auto-filled': ('rules', '    for _, id in out or {} do used[id] = true end\n', ''),
    'stale pick kept': ('rules', '        if owned[id] and not used[id] then', '        if not used[id] then'),
    'pen_full swaps': ('part', '                if #picks >= before.spots then status = "pen_full" return nil end\n', ''),
    'pick forgets the heap': ('part', '                claimAt = rebased :: number\n', '                claimAt = now\n'),
    'emptied pen strands the heap': ('part', '    if newRate <= 0 and R.earned(oldRate, R.elapsed(claimAt, now)) > 0 then return nil end\n', ''),
    'pick from the cache': ('part', '            local before = penState(profile)\n            if before.owned[id]', '            local before = penState(profiles[player] or profile)\n            if before.owned[id]'),
    'pick without lease': ('part', '            if not ownSession(profile) then leaseLost = true return nil end\n            local before = penState(profile)', '            local before = penState(profile)'),
    'put in replays': ('part', '                if picked then status = "unchanged" return nil end\n', ''),
    'take out replays': ('part', '                if not picked and wasOut then status = "unchanged" return nil end\n', ''),
    'not_owned skipped': ('part', '            if before.owned[id] == nil then status = "not_owned" return nil end\n', ''),
    'pick with the flag off': ('part', '    if Config.CrystalPensEnabled ~= true then return false, "disabled" end\n    if not ProfileRepository.isLoaded(player) then return false, "profile_not_loaded" end\n    if type(id)',
                               '    if not ProfileRepository.isLoaded(player) then return false, "profile_not_loaded" end\n    if type(id)'),
    'pick not rate limited': ('part', 'if not shared.admit(player, "penPick") then', 'if false then'),
    'pick reads before the shape check': ('part', '    if type(id) ~= "string" or #id < 1 or #id > 120 or type(inPen) ~= "boolean" then return false, "bad_request" end\n', ''),
    'out cap drops the newest': ('part', 'while #out > R.MaxPenOut do table.remove(out, 1) end', 'while #out > R.MaxPenOut do table.remove(out) end'),
    'out list never capped': ('part', 'while #out > R.MaxPenOut do table.remove(out, 1) end', 'do end'),
    'stale ids never dropped': ('part', '    if profile.penPicks ~= nil then profile.penPicks = R.keepOwned(s.picks, s.owned) end\n', ''),
    'old saves get pick lists': ('part', '    if profile.penPicks ~= nil then profile.penPicks = R.keepOwned(s.picks, s.owned) end\n', '    profile.penPicks = R.keepOwned(s.picks, s.owned)\n'),
    'remote skips the shape check': ('service', 'if select("#", ...) ~= 0 or type(id) ~= "string" or #id < 1 or #id > 120 or type(inPen) ~= "boolean" then', 'if select("#", ...) ~= 0 then'),
    'listing ignores the flag': ('fusion', 'if Config.CrystalPensEnabled == true then ProfileRepository.penRows(player)', 'if true then ProfileRepository.penRows(player)'),
    'pen_full text': ('rules', 'R.PenFullText = "Pen is full! Take one out first."', 'R.PenFullText = "Pen full"'),
}
RUN_SIDES = ('rules', 'part')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--runner', required=True)
    parser.add_argument('--no-mutants', action='store_true')
    parser.add_argument('--no-golden', action='store_true')
    args = parser.parse_args()
    texts = {k: read(v) for k, v in FILES.items()}
    out = run(args.runner, texts)
    problems = guards(texts)
    if out != 'OK' or problems:
        print('verify_pens FAILED:', out, problems)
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
            print('verify_pens FAILED: mutants survived:', survived)
            return 1
        print('verify_pens: %d mutants killed' % len(MUTANTS))
    if not args.no_golden:
        golden = subprocess.run([sys.executable, str(ROOT / 'tools' / 'verify_profile_golden.py'), '--runner', args.runner],
                                capture_output=True, text=True, timeout=600)
        if golden.returncode != 0:
            print('verify_pens FAILED: flag off settlement is not byte-identical (verify_profile_golden):', (golden.stdout + golden.stderr).strip()[-600:])
            return 1
        print('verify_pens: flag off = byte-identical stored profiles (verify_profile_golden passed)')
    print('verify_pens OK: income = the docs/266 table, accrual + 4 h cap, exactly-once collect across reconnects and servers, auto-fill keeps the heap, '
          'old profiles load, flag off = nothing read or written, source guards')
    return 0


if __name__ == '__main__':
    sys.exit(main())
