"""BD-1477 catch loop slice 6 (docs/261): proof of the run summary, the catch tutorial goals and the catch boards
(Config.CatchLoopSlice6Enabled) in the pinned Luau runner, plus wiring.

    python tools/verify_catch_slice6.py --runner <luau.exe> [--quick]

1. Rules, the real src/shared/WildCatchRules.luau:
   - the summary "You kept 4 dinos!" / "You kept 1 dino!", nothing at 0 (or junk);
   - the kept names fitted to one line by a measure: every name when it fits, then fewer names ("+N more" grows), then the first name
     without its size word, else nothing; the result always fits and never cuts a word ("Tiny Pachycephalosaur" on a narrow line);
   - Rare-and-up: the spawn rarity decides when there is one, else the species tier (Rare = 3);
   - the board: best = the highest banked number of the UTC day (a new day starts at 0), rare = Rare-and-up count ever, forged numbers
     and rare marks dropped, nothing to add = the same value (nil stays nil);
   - settlementList: without the board switch exactly the old fields; with it the checked number and rare mark only.
2. Goals, the real ObjectiveConfig + ObjectiveRules: flag off = the 23 rows exactly (no catch goal); on = "Catch a dino" then
   "Bring 3 dinos home" FIRST in the tutorial, crystals only, rewards the size of their neighbours (T1 10 / T2 20); driven through the real
   event path: the rail shows T13, one wild_caught finishes it, then T14 needs 3 wild_kept (a replayed run id counts once), pays once.
3. Board writes, the real LeaderboardWrites (BD-362 gate): 12 players x 2 h of runs (5 catches each, ~10 % Rare) publishing every 60 s
   and after every settlement: a board value is written only when it rose, today's board starts again on a new day, the peak minute
   stays far inside the OrderedDataStore budget (60 + 10 x players per minute), and the catch boards add at most one write per board
   per settlement.
4. Settlement, the real ProfileRepository + ProfileEggs in the rewards harness: flag off = no catchBoard field (even when the carried
   list holds number / rare fields); on = catchBoard {day, best, rare} credited exactly once (HOME twice, reload), best is the max of
   the day, rare adds up.
5. Mutants: each broken copy of the rules / goals / settlement must fail.
6. Wiring: flag off by default and ON in the playtest profile, every glue file gated, CI runs this check.
"""
import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(Path(__file__).resolve().parent))
RULES = 'src/shared/WildCatchRules.luau'
OBJ_CONFIG = 'src/shared/ObjectiveConfig.luau'
OBJ_RULES = 'src/shared/ObjectiveRules.luau'
WRITES = 'src/shared/LeaderboardWrites.luau'
EGGS = 'src/server/ProfileEggs.luau'
FLAG = 'CatchLoopSlice6Enabled'
CI_LINE = 'python tools/verify_catch_slice6.py --runner /tmp/luau/luau'


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8').replace('\r\n', '\n')


def wrapped(text):
    return '(function()\n' + text + '\nend)()'


HEAD = r'''
local W = @@RULES@@
local OC = @@OBJ_CONFIG@@
local script = {Parent = {ObjectiveConfig = "OC"}}
local require = function(_) return OC end
local ObjRules = @@OBJ_RULES@@
local Writes = @@WRITES@@
local function eq(a, b, what) assert(a == b, what .. ": got " .. tostring(a) .. ", want " .. tostring(b)) end
'''

RULES_BODY = r'''
------------------------------------------------------------------ 1. summary line
eq(W.keptText(0), nil, "0 kept = nothing")
eq(W.keptText(-2), nil, "negative = nothing")
eq(W.keptText(0 / 0), nil, "NaN = nothing")
eq(W.keptText("4"), nil, "a string = nothing")
eq(W.keptText(1), "You kept 1 dino!", "one dino")
eq(W.keptText(4), "You kept 4 dinos!", "four dinos")
eq(W.keptText(5.9), "You kept 5 dinos!", "whole number")
eq(W.keptText(2), "You kept 2 dinos!", "two dinos")

------------------------------------------------------------------ fitted names
local function measure(px) return function(s) return #s * 8 <= px end end -- 8 px a character: the 14 px floor, roughly
local names = {raptor = "Raptor", compy = "Compy", pachycephalosaurus = "Pachycephalosaur", tyrannosaurus = "T-Rex"}
local long = W.runNames({{speciesId = "pachycephalosaurus", sizeTag = "tiny"}, {speciesId = "compy", sizeTag = "small"},
    {speciesId = "raptor", sizeTag = "big"}, {speciesId = "compy", sizeTag = "normal"}, {speciesId = "raptor", sizeTag = "tiny"}}, names)
eq(long, "Tiny Pachycephalosaur, Small Compy, Big Raptor +2 more", "runNames as today")
local parts, more = W.splitRunNames(long)
assert(#parts == 3 and parts[1] == "Tiny Pachycephalosaur" and parts[3] == "Big Raptor" and more == 2, "split back into names + more")
eq(W.fitRunNames(long, measure(1000)), long, "a wide line keeps every name")
eq(W.fitRunNames(long, measure(8 * 42)),"Tiny Pachycephalosaur, Small Compy +3 more", "fewer names, the count grows")
eq(W.fitRunNames(long, measure(8 * 30)), "Tiny Pachycephalosaur +4 more", "one name")
eq(W.fitRunNames(long, measure(8 * 24)), "Pachycephalosaur +4 more", "the first name without its size word")
eq(W.fitRunNames(long, measure(8 * 10)), "", "nothing fits = nothing (the summary stands alone)")
eq(W.fitRunNames("Tiny Pachycephalosaur", measure(8 * 21)), "Tiny Pachycephalosaur", "one long name that just fits")
eq(W.fitRunNames("Tiny Pachycephalosaur", measure(8 * 20)), "Pachycephalosaur", "one long name: the word goes first, never a cut word")
eq(W.fitRunNames("", measure(1000)), "", "no names")
eq(W.fitRunNames(nil, measure(1000)), "", "junk")
eq(W.fitRunNames("Small Compy", nil), "", "no measure = nothing")
for px = 40, 600, 4 do -- whatever the width: the result fits and is made of whole names
    local s = W.fitRunNames(long, measure(px))
    assert(s == "" or #s * 8 <= px, "fits at " .. px)
    for piece in string.gmatch(string.gsub(s, " %+%d+ more$", ""), "[^,]+") do
        local p = string.match(piece, "^%s*(.-)%s*$")
        assert(string.find(long, p, 1, true), "a whole name, never cut: " .. p)
    end
end

------------------------------------------------------------------ Rare and up
assert(W.isRareCatch("rare", 1) and W.isRareCatch("epic", 1) and W.isRareCatch("legendary", 1) and W.isRareCatch("mythic", 1) and W.isRareCatch("secret", nil), "rarity Rare and up")
assert(not W.isRareCatch("common", 5) and not W.isRareCatch("uncommon", 5), "the spawn's own rarity decides")
assert(W.isRareCatch(nil, 3) and W.isRareCatch(nil, 5) and not W.isRareCatch(nil, 2) and not W.isRareCatch(nil, nil), "no rarity roll: species tier >= 3")
eq(W.RareTier, 3, "Rare = tier 3 (docs/82, = ObjectiveService.RareTier)")
eq(W.boardDay(86400 * 20000 + 5), 20000, "UTC day")
eq(W.boardDay(86400 * 20000 - 1), 19999, "midnight")

------------------------------------------------------------------ board credit
local D = 20000
local b1 = W.creditBoard(nil, {{number = 46}, {number = 96, rare = true}, {number = 33}}, D)
assert(b1 and b1.day == D and b1.best == 96 and b1.rare == 1, "first credit")
local b2 = W.creditBoard(b1, {{number = 50, rare = true}, {number = 70, rare = true}}, D)
assert(b2.best == 96 and b2.rare == 3 and b2.day == D, "same day: best keeps the max, rare adds up")
local b3 = W.creditBoard(b2, {{number = 41}}, D + 1)
assert(b3.best == 41 and b3.rare == 3 and b3.day == D + 1, "a new day starts best again, rare stays")
local b4 = W.creditBoard(b3, {{number = 120}}, D + 1)
eq(b4.best, 120, "a higher catch the same day")
eq(W.creditBoard(nil, {{speciesId = "compy"}}, D), nil, "nothing to add: nil stays nil (no field written)")
eq(W.creditBoard(b2, {}, D), b2, "nothing to add: the same value")
eq(W.creditBoard(b2, {{number = 1.5}, {number = -3}, {number = 1e9}, {number = "87"}, {number = 0 / 0}, {rare = "yes"}, {rare = 1}}, D), b2, "forged numbers and rare marks add nothing")
eq(W.creditBoard(b2, {{number = 99}}, nil), b2, "no day = no credit")
local bf = W.creditBoard({day = D, best = "999", rare = -4}, {{number = 10}}, D)
assert(bf.best == 10 and bf.rare == 0, "a corrupt stored board is read as empty")
local vb, vr = W.boardView(b2, D) assert(vb == 96 and vr == 3, "view today")
vb, vr = W.boardView(b2, D + 1) assert(vb == 0 and vr == 3, "view tomorrow: best 0")
vb, vr = W.boardView(nil, D) assert(vb == 0 and vr == 0, "no board")

------------------------------------------------------------------ settlementList board fields
local carried = {{speciesId = "raptor", sizeTag = "small", n = 1, number = 46, rare = true},
    {speciesId = "compy", sizeTag = "tiny", n = 2, number = 33.5, rare = "yes"}}
local off = W.settlementList(carried, "ManualExit", nil, nil)
for _, k in off do
    local keys = {} for key in k do table.insert(keys, key) end table.sort(keys)
    eq(table.concat(keys, ","), "n,sizeTag,speciesId", "switch off: exactly the slice 1 fields")
end
local on = W.settlementList(carried, "ManualExit", nil, true)
assert(on[1].number == 46 and on[1].rare == true, "switch on: the checked number and rare mark")
assert(on[2].number == nil and on[2].rare == nil, "forged number / rare mark dropped")
eq(#W.settlementList(carried, "Defeat", nil, true), 0, "a defeat keeps nothing")

------------------------------------------------------------------ 2. goals
eq(#OC.Catalogue, 23, "no script Instance (flag off): the 23 rows exactly")
assert(OC.ById.T13 == nil and OC.ById.T14 == nil, "flag off: no catch goal")
assert(OC.CatchLoopOn({WildCatchEnabled = true, CatchLoopSlice6Enabled = true}), "both flags = on")
assert(not OC.CatchLoopOn({WildCatchEnabled = false, CatchLoopSlice6Enabled = true}) and not OC.CatchLoopOn({WildCatchEnabled = true, CatchLoopSlice6Enabled = false}) and not OC.CatchLoopOn(nil), "either flag off = off")
local offCfg = OC.For(false)
eq(#offCfg.Catalogue, 23, "For(false) = 23")
for i, e in offCfg.Catalogue do eq(e, OC.Catalogue[i], "flag off row " .. i .. " unchanged") end
local onCfg = OC.For(true)
eq(#onCfg.Catalogue, 25, "For(true) = 25")
local R = ObjRules.with(onCfg)
eq(R.TutorialOrder[1], "T13", "Catch a dino first")
eq(R.TutorialOrder[2], "T14", "Bring 3 dinos home second")
eq(R.TutorialOrder[3], "T1", "then the old tutorial in its order")
eq(onCfg.ById.T13.name, "Catch a dino", "T13 copy")
eq(onCfg.ById.T14.name, "Bring 3 dinos home", "T14 copy")
eq(onCfg.ById.T13.event, "wild_caught", "T13 event") eq(onCfg.ById.T14.event, "wild_kept", "T14 event")
eq(onCfg.ById.T13.goal, 1, "T13 goal") eq(onCfg.ById.T14.goal, 3, "T14 goal")
assert(onCfg.EventKinds.wild_caught and onCfg.EventKinds.wild_kept, "event kinds")
for _, id in {"T13", "T14"} do
    local e = onCfg.ById[id]
    for k in e.reward do eq(k, "crystals", id .. " pays crystals only (no new currency)") end
end
eq(onCfg.ById.T13.reward.crystals, onCfg.ById.T1.reward.crystals, "T13 pays like T1 (10)")
eq(onCfg.ById.T14.reward.crystals, onCfg.ById.T2.reward.crystals, "T14 pays like T2 (20)")
local NOW = 20833 * 86400 + 100
local s = R.fresh()
local view = R.view(s, NOW)
eq(view.tutorial.id, "T13", "the rail shows Catch a dino first")
R.applyEvents(s, {{kind = "wild_kept", amount = 2, id = "kept:r0"}}, NOW) -- kept before the first goal is claimed still counts toward T14
local wallet = {crystals = 0}
local ok, status = R.claim(s, "T13", NOW, wallet)
assert(not ok and status == "not_done", "T13 not done yet")
R.applyEvents(s, {{kind = "wild_caught", amount = 1}}, NOW)
ok, status = R.claim(s, "T13", NOW, wallet)
assert(ok and status == "claimed" and wallet.crystals == 10, "T13 pays 10 once")
ok, status = R.claim(s, "T13", NOW, wallet)
assert(not ok and status == "already_claimed" and wallet.crystals == 10, "T13 once")
view = R.view(s, NOW)
assert(view.tutorial.id == "T14" and view.tutorial.progress == 2 and view.tutorial.goal == 3, "then Bring 3 dinos home, 2 of 3")
R.applyEvents(s, {{kind = "wild_kept", amount = 2, id = "kept:r0"}}, NOW) -- the same run replayed
eq(s.tutorial.progress.T14, 2, "a replayed run counts once")
R.applyEvents(s, {{kind = "wild_kept", amount = 1, id = "kept:r1"}}, NOW)
ok = R.claim(s, "T14", NOW, wallet)
assert(ok and wallet.crystals == 30, "T14 pays 20 once")
eq(R.view(s, NOW).tutorial.id, "T1", "the old tutorial goes on")
-- a stored state from the flag-on build loads in a flag-off build without an error (the catch rows are simply not listed)
local Roff = ObjRules.with(offCfg)
local loaded = Roff.load(s)
assert(loaded and loaded.tutorial.claimed.T13 == nil, "flag off ignores the catch rows")
print("slice6 rules ok")
'''

BUDGET_BODY = r'''
------------------------------------------------------------------ 3. board writes (BD-362 gate)
local state = Writes.new()
local seed = 1477
local rng = {} -- a seeded LCG (the plain runner has no Random)
function rng:NextNumber() seed = (seed * 1103515245 + 12345) % 2147483648 return seed / 2147483648 end
function rng:NextInteger(lo, hi) return lo + math.floor(self:NextNumber() * (hi - lo + 1)) end
local PLAYERS, MINUTES = 12, 120
local boards = {}
local writes, perMinute, rises = 0, {}, 0
local function publish(uid, minute, day)
    local b = boards[uid]
    local best, rare = W.boardView(b, day)
    for _, row in {{"bestCatch:" .. day, best}, {"rareCatches", rare}} do
        if Writes.shouldWrite(state, row[1], uid, row[2], minute * 60, false) then
            Writes.begin(state, row[1], uid, minute * 60)
            Writes.succeeded(state, row[1], uid, row[2])
            writes += 1
            perMinute[minute] = (perMinute[minute] or 0) + 1
        end
    end
end
local DAY = 20000
local settlements = 0
for minute = 1, MINUTES do
    local day = DAY + (if minute > 90 then 1 else 0) -- a UTC midnight inside the test
    for uid = 1, PLAYERS do
        if minute % 2 == uid % 2 then -- a run settles every 2 minutes
            local list = {}
            for n = 1, 5 do table.insert(list, {number = rng:NextInteger(20, 120), rare = rng:NextNumber() < 0.1}) end
            local before = boards[uid]
            local bb, br = W.boardView(before, day)
            boards[uid] = W.creditBoard(before, list, day)
            local ab, ar = W.boardView(boards[uid], day)
            if ab > bb then rises += 1 end
            if ar > br then rises += 1 end
            settlements += 1
            publish(uid, minute, day) -- Leaderboards.catchBoard: one gated publish after the settlement
        end
        publish(uid, minute, day) -- the 60 s loop
    end
end
local peak = 0
for _, n in perMinute do peak = math.max(peak, n) end
local budget = 60 + 10 * PLAYERS
assert(writes <= rises, "a write only when a board value rose: " .. writes .. " writes, " .. rises .. " rises")
assert(writes <= 2 * settlements, "at most one write per board per settlement")
assert(peak <= budget / 4, "peak minute " .. peak .. " stays far inside the OrderedDataStore budget " .. budget)
local _, rareNow = W.boardView(boards[1], DAY + 1)
assert(rareNow > 0 and not Writes.shouldWrite(state, "rareCatches", 1, rareNow, 0, false), "an unchanged value is never written again")
assert(Writes.shouldWrite(state, "bestCatch:" .. (DAY + 2), 1, 30, 0, false), "a new day is a new board")
print(string.format("slice6 budget ok: %d players x %d min, %d settlements, %d catch-board writes, peak %d / min (budget %d)", PLAYERS, MINUTES, settlements, writes, peak, budget))
'''

E2E = r'''
local function settle(u, id, list) return Repository.commitRunSettlement(u, id, 0, nil, 60, nil, nil, list) end
local function P(u) return data[key(u)] end
local W = WildCatchRulesReal
local bag = {{speciesId = "raptor", sizeTag = "small", n = 1, number = 46, rare = false},
    {speciesId = "compy", sizeTag = "tiny", n = 2, number = 33},
    {speciesId = "raptor", sizeTag = "big", n = 3, number = 96, rare = true}}
GameConfig.WildCatchEnabled = true
-- flag off: no field, even when the carried list holds board fields
GameConfig.CatchLoopSlice6Enabled = false
local a = user(97001)
assert(Repository.load(a))
local rarestBefore = P(a).metrics.rarest
local okA, outA = settle(a, "s6-off", bag)
assert(okA and outA.wildCatches == 3, "flag off: the catches are banked as before")
assert(P(a).catchBoard == nil, "flag off: no catchBoard field")
assert(P(a).metrics.rarest == rarestBefore, "flag off: RAREST DINOS untouched by catches (BD-1494)")
-- flag on
GameConfig.CatchLoopSlice6Enabled = true
local u = user(97002)
assert(Repository.load(u))
local today = W.boardDay(os.time())
local ok, out, status = settle(u, "s6-1", W.settlementList(bag, "ManualExit", nil, true))
assert(ok and status == "committed" and out.wildCatches == 3, "committed (" .. tostring(status) .. ")")
local b = P(u).catchBoard
assert(b and b.day == today and b.best == 96 and b.rare == 1, "catchBoard {day, best 96, rare 1}")
-- BD-1494: a kept catch raises RAREST DINOS to its species tier, like a hatch
local tierRaptor, tierCompy = GameConfig.SpeciesRarities.raptor or 0, GameConfig.SpeciesRarities.compy or 0
assert(math.max(tierRaptor, tierCompy) > 0, "harness: the caught species carry a tier")
assert(P(u).metrics.rarest == math.max(tierRaptor, tierCompy), "RAREST DINOS = the best caught tier (" .. tostring(P(u).metrics.rarest) .. ")")
local ok2, _, status2 = settle(u, "s6-1", W.settlementList(bag, "ManualExit", nil, true))
assert(ok2 and status2 == "duplicate" and P(u).catchBoard.rare == 1 and P(u).catchBoard.best == 96, "HOME twice: exactly once")
assert(Repository.load(u))
local ok3, _, status3 = settle(u, "s6-1", bag)
assert(ok3 and status3 == "duplicate" and P(u).catchBoard.rare == 1, "after a reload: still exactly once")
assert(settle(u, "s6-2", {{speciesId = "compy", sizeTag = "small", n = 1, number = 50, rare = true}, {speciesId = "compy", sizeTag = "small", n = 2, number = "999", rare = "yes"}}))
assert(P(u).catchBoard.best == 96 and P(u).catchBoard.rare == 2, "a lower catch keeps the best; forged fields add nothing")
-- BD-1494: a Rare-tier catch raises RAREST DINOS; a later Common catch never lowers it
local tierTrike = GameConfig.SpeciesRarities.triceratops
assert(tierTrike and tierTrike > math.max(tierRaptor, tierCompy), "harness: triceratops is a higher tier")
assert(settle(u, "s6-3", {{speciesId = "triceratops", sizeTag = "tiny", n = 1, number = 20}}))
assert(P(u).metrics.rarest == tierTrike, "a Rare catch raises RAREST DINOS (" .. tostring(P(u).metrics.rarest) .. ")")
assert(settle(u, "s6-4", {{speciesId = "compy", sizeTag = "tiny", n = 1, number = 20}}))
assert(P(u).metrics.rarest == tierTrike, "a later Common catch keeps RAREST DINOS")
GameConfig.CatchLoopSlice6Enabled = false
GameConfig.WildCatchEnabled = false
print("slice6 settlement ok")
'''


def script(rules_text=None, config_text=None, body=RULES_BODY):
    s = HEAD
    for token, text in [('@@RULES@@', wrapped(rules_text if rules_text is not None else read(RULES))),
                        ('@@OBJ_CONFIG@@', wrapped(config_text if config_text is not None else read(OBJ_CONFIG))),
                        ('@@OBJ_RULES@@', wrapped(read(OBJ_RULES))),
                        ('@@WRITES@@', wrapped(read(WRITES)))]:
        s = s.replace(token, text)
    return s + body


def e2e_script(eggs_old=None, eggs_new=None, rules_text=None):
    import verify_rewards
    s = verify_rewards.script()
    h = s[:s.index('------------------------------------------------------------------ RewardMath')]
    needle = 'require(game:GetService("ReplicatedStorage").Shared.WildCatchRules)'
    assert h.count(needle) == 1, 'the harness copy of ProfileEggs must carry the WildCatchRules require once'
    h = h.replace(needle, 'WildCatchRulesReal')
    if eggs_old is not None:
        assert h.count(eggs_old) == 1, 'mutant target missing in the harness copy: %s' % eggs_old
        h = h.replace(eggs_old, eggs_new)
    rules = rules_text if rules_text is not None else read(RULES)
    return 'WildCatchRulesReal = ' + wrapped(rules) + '\n' + h + E2E


def luau(runner, text, marker):
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'slice6.luau'
        path.write_text(text, encoding='utf-8')
        out = subprocess.run([runner, str(path)], capture_output=True, text=True, encoding='utf-8')
    return out.returncode == 0 and marker in out.stdout, (out.stdout + out.stderr).strip()


RULES_MUTANTS = [
    ('singular "dinos"', 'return if n == 1 then "You kept 1 dino!" else', 'return if n == 0 then "You kept 1 dino!" else'),
    ('a line at 0', '    if n <= 0 then return nil end\n    return if n == 1', '    if n < 0 then return nil end\n    return if n == 1'),
    ('no fewer names', '    for k = #parts, 1, -1 do', '    for k = #parts, #parts, -1 do'),
    ('cut text instead of "+N more"', 'if rest > 0 then s ..= " +" .. tostring(rest) .. " more" end', ''),
    ('word never dropped', 'local species = string.match(parts[1], "^%S+%s+(.+)$")', 'local species = nil'),
    ('unfitted fallback', '    return ""\nend\n\n-- "Rare catches"', '    return line(1, nil)\nend\n\n-- "Rare catches"'),
    ('Uncommon counts as Rare', 'R.RareRarities = {rare = true,', 'R.RareRarities = {uncommon = true, rare = true,'),
    ('tier 2 counts', 'R.RareTier = 3', 'R.RareTier = 2'),
    ('best never resets', 'local oldBest = if old.day == day then', 'local oldBest = if true then'),
    ('best adds up', 'best = math.max(oldBest, best)', 'best = oldBest + best'),
    ('rare counts every catch', 'if c.rare == true then rare += 1 end', 'rare += 1'),
    ('forged number kept', '    if v % 1 ~= 0 or v < 1 or v > R.BoardMaxNumber then return nil end', ''),
    ('empty write', '    if best == 0 and rare == 0 then return board end', ''),
    ('view ignores the day', 'local best = if board.day == day then (boardNumber(board.best) or 0) else 0', 'local best = boardNumber(board.best) or 0'),
    ('board fields always kept', '            if board == true then\n                kept.number', '            if true then\n                kept.number'),
    ('rare mark not checked', 'kept.rare = if c.rare == true then true else nil', 'kept.rare = c.rare'),
]

CONFIG_MUTANTS = [
    ('catch goals always on', 'return make(catchLoopOn(GameConfig))', 'return make(true)'),
    ('one flag is enough', 'gameConfig.WildCatchEnabled == true and gameConfig.CatchLoopSlice6Enabled == true', 'gameConfig.CatchLoopSlice6Enabled == true'),
    ('catch goals last', 'if withCatchGoals then for _, entry in CatchGoals do table.insert(rows, entry) end end\n    for _, entry in Catalogue do table.insert(rows, entry) end',
     'for _, entry in Catalogue do table.insert(rows, entry) end\n    if withCatchGoals then for _, entry in CatchGoals do table.insert(rows, entry) end end'),
    ('T14 needs 5', 'event = "wild_kept", goal = 3,', 'event = "wild_kept", goal = 5,'),
    ('T13 pays 50', 'event = "wild_caught", goal = 1, reward = {crystals = 10}', 'event = "wild_caught", goal = 1, reward = {crystals = 50}'),
]

E2E_MUTANTS = [
    ('board credited with the flag off', 'local slice6On = (Config :: any).CatchLoopSlice6Enabled == true\n    local creditBoard', 'local slice6On = true\n    local creditBoard'),
    ('board not credited', 'if creditBoard and credited > 0 then profileValue.catchBoard = creditBoard(profileValue.catchBoard) end', ''),
    ('catches never raise RAREST DINOS', 'if slice6On then profileValue.metrics.rarest = math.max(', 'if false then profileValue.metrics.rarest = math.max('),
    ('RAREST raised with the flag off', 'if slice6On then profileValue.metrics.rarest = math.max(', 'if true then profileValue.metrics.rarest = math.max('),
    ('RAREST takes the last catch', 'profileValue.metrics.rarest = math.max(profileValue.metrics.rarest, Config.SpeciesRarities[c.speciesId] or 0)',
     'profileValue.metrics.rarest = Config.SpeciesRarities[c.speciesId] or 0'),
    ('board fields not kept', 'if traitsOn then {genesValid = EggGenetics.valid} else nil, if slice6On then true else nil)', 'if traitsOn then {genesValid = EggGenetics.valid} else nil, nil)'),
]


def run(runner, full=True):
    errors = []
    ok, text = luau(runner, script(), 'slice6 rules ok')
    if not ok:
        return ['Luau rules + goals: ' + text[-1500:]]
    ok, text = luau(runner, script(body=BUDGET_BODY), 'slice6 budget ok')
    if not ok:
        errors.append('Luau board writes: ' + text[-1500:])
    else:
        print(next(line for line in text.splitlines() if 'slice6 budget ok' in line))
    ok, text = luau(runner, e2e_script(), 'slice6 settlement ok')
    if not ok:
        errors.append('Luau settlement: ' + text[-1500:])
    if errors or not full:
        return errors
    rules, config, eggs = read(RULES), read(OBJ_CONFIG), read(EGGS)
    for name, old, new in RULES_MUTANTS:
        if rules.count(old) != 1:
            errors.append('mutant "%s": its target is not found exactly once in %s' % (name, RULES))
        elif luau(runner, script(rules.replace(old, new)), 'slice6 rules ok')[0] and luau(runner, e2e_script(rules_text=rules.replace(old, new)), 'slice6 settlement ok')[0]:
            errors.append('mutant "%s" survived: the checks do not catch it' % name)
    for name, old, new in CONFIG_MUTANTS:
        if config.count(old) != 1:
            errors.append('mutant "%s": its target is not found exactly once in %s' % (name, OBJ_CONFIG))
        else:
            if luau(runner, script(None, config.replace(old, new)), 'slice6 rules ok')[0]:
                errors.append('mutant "%s" survived' % name)
    for name, old, new in E2E_MUTANTS:
        if eggs.count(old) != 1:
            errors.append('mutant "%s": its target is not found exactly once in %s' % (name, EGGS))
        elif luau(runner, e2e_script(old, new), 'slice6 settlement ok')[0]:
            errors.append('mutant "%s" survived' % name)
    return errors


def mutant_count():
    return len(RULES_MUTANTS) + len(CONFIG_MUTANTS) + len(E2E_MUTANTS)


def static_checks():
    errors = []
    config, profiles = read('src/shared/Config.luau'), read('tools/release_profiles.py')
    if len(re.findall(r'^    %s = false,$' % FLAG, config, re.M)) != 1:
        errors.append('Config.%s must ship false exactly once' % FLAG)
    for needle in ('_flag_off("%s",' % FLAG, 'Rule("%s", "set", True,' % FLAG, '("%s", "BD-1477' % FLAG):
        if needle not in profiles:
            errors.append('release_profiles.py is missing ' + needle)
    if '"%s"' % FLAG not in read('tools/release_playtest.py'):
        errors.append('release_playtest.py FLAG_KEYS is missing ' + FLAG)
    for test in ('tests/test_rehearsal.py', 'tests/test_release.py'):
        if '"%s"' % FLAG not in read(test):
            errors.append(test + ' is missing ' + FLAG)
    rules = read(RULES)
    for bad in ('Instance.new', 'workspace', 'game:', 'require('):
        if bad in rules:
            errors.append('WildCatchRules must stay pure (found %s)' % bad)
    wiring = {
        'src/server/WildCatchService.luau': [
            'local slice6On = (Config :: any).%s == true' % FLAG,
            'if slice6On then -- BD-1477',
            'kept.number, kept.rare = w.number, Rules.isRareCatch(w.rarity, (Config.SpeciesRarities :: any)[w.species])',
            'if slice6On and Config.ObjectivesEnabled == true then require(script.Parent.ObjectiveService).record(p.player, "wild_caught", 1) end',
            'return Rules.settlementList(list, reason, traits, if (Config :: any).%s == true then true else nil)' % FLAG],
        EGGS: [
            'local slice6On = (Config :: any).%s == true' % FLAG,
            'if creditBoard and credited > 0 then profileValue.catchBoard = creditBoard(profileValue.catchBoard) end',
            'if committedOutcome then committedOutcome.wildCatches else nil'],
        'src/server/ObjectiveService.luau': [
            'if (Config :: any).%s == true and type(wildKept) == "number"' % FLAG,
            'ObjectiveService.record(player, "wild_kept", wildKept, "kept:" .. runId)'],
        'src/server/ProfileRepository.luau': [
            'if (Config :: any).%s == true and (Config :: any).WildCatchEnabled == true then -- BD-1477' % FLAG,
            'pcall(function() require(script.Parent.Leaderboards).catchBoard(player, profile.catchBoard) end)'],
        'src/server/Leaderboards.luau': [
            'local catchBoardsOn=(Config::any).%s==true and (Config::any).WildCatchEnabled==true' % FLAG,
            'if not catchBoardsOn then return end',
            'local writeId=if definition.daily then definition.id..":"..day else definition.id',
            'Writes.shouldWrite(writeState,writeId,userId,value,now,force)',
            'local spotOrder=if catchBoardsOn then {1,2,3} else {1,3}',
            'folder.Name="leaderstats"',
            'if changed and (best>0 or rare>0) then task.spawn(Leaderboards.publish,player,nil) end'],
        'src/client/ScreensCohesion.luau': [
            'local Wild = if Config.%s == true then require(Shared.WildCatchRules) :: any else nil' % FLAG,
            'two = Rects.tipTwo(lay.left,',
            'TextService:GetTextSize(s, Kit.MinText, Enum.Font.FredokaOne, Vector2.new(10000, 100)).X <= two.sub.w',
            'Layout.text(facts, names, size(two.sub), pos(two.sub), Kit.Type.body, "label", Enum.TextXAlignment.Center).Name = "KeptNames"',
            'if kept and not two and not Rects.tip(lay.left,', 'elseif not keptRow then'],
        'src/shared/PrivateStateCore.luau': ['"CatchBestToday", "CatchBestDay", "RareCatches"'],
    }
    for rel, needles in wiring.items():
        text = read(rel)
        for needle in needles:
            if needle not in text:
                errors.append('%s is missing %s' % (rel, needle))
    if 'Kit.MinText = 14' not in read('src/shared/ToyboxKit.luau'):
        errors.append('the names line measures at the kit floor, which must stay 14 px')
    if CI_LINE not in read('.github/workflows/build-generated-place.yml'):
        errors.append('CI does not run verify_catch_slice6.py')
    if CI_LINE not in read('tools/ci_shard_times.json'):
        errors.append('ci_shard_times.json has no entry for verify_catch_slice6.py')
    for rel in (RULES, 'src/server/Leaderboards.luau', OBJ_CONFIG):
        text = read(rel)
        part = text[text.find('BD-1477'):]
        for word in ('MarketplaceService', 'ProductId', 'Robux'):
            if word in part:
                errors.append('no Robux in slice 6 (found %s in %s)' % (word, rel))
    return errors


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('--runner', required=True)
    ap.add_argument('--quick', action='store_true', help='skip the mutants')
    args = ap.parse_args()
    errors = static_checks() + run(args.runner, not args.quick)
    for e in errors:
        print('FAIL:', e)
    if errors:
        sys.exit(1)
    print('Catch slice 6 checks passed: summary text, names fitted at every width (whole names only), Rare-and-up, board credit / day '
          'reset / forged fields, settlementList board fields (off = slice 1 fields), goals T13 + T14 first (flag off = 23 rows), '
          'driven claims pay once, board writes through the BD-362 gate within budget, settlement catchBoard exactly once '
          '(HOME twice, reload), flag off = no field; %d mutants caught; wiring' % mutant_count())


if __name__ == '__main__':
    main()
