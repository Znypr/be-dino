"""BD-1421 catch loop slice 2 (docs/261): proof of the wild rarity, announced rare spawn and starter-herd rules (src/shared/WildRareRules.luau)
in the pinned Luau runner, plus wiring.

    python tools/verify_wild_rare.py --runner <luau.exe> [--quick]

1. Rules, the real module run bare next to the real WildCatchRules, RareHatch and HubScaleRules:
   - rarity weights (70 / 20 / 7 / 2.3 / 0.6 / 0.08 / 0.02 %) exact over a stratified 1,000,000 rolls; Secret counts as Common without a ready secret;
   - the announce set is exactly Legendary, Mythic, Secret; one race at a time (an announced roll while one is alive becomes Epic);
   - first catch wins: claimedBy is set once, two players touching in the same step = exactly one owner, later claims refused;
   - despawn at exactly 180 s; spawn spot >= 90 studs from every player; the catcher's beam pause is 300 s; Epic beam only within 120 studs;
   - the number band: every tier base x every word choice at spawn scale 1 and 0.6 lands between half and 0.9 x the median player when a word
     can, and the median player can catch it;
   - the chat words for each announced rarity, the payload checks, the rarity tag line, the shared server-wide news cap (4 per 10 s);
   - the starter herd: 2-3 Small tier-1 dinos within 25 studs, green for a fresh Normal Compy at both spawn scales; arrow HOME after the first catch.
2. Mutants: each broken copy of the rules must fail.
3. Wiring: flag off by default, on in the playtest profile, every glue file gated, CI runs this check.
"""
import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RULES = 'src/shared/WildRareRules.luau'
SERVICE = 'src/server/WildCatchService.luau'
CLIENT = 'src/client/WildTagClient.client.luau'
CI_LINE = 'python tools/verify_wild_rare.py --runner /tmp/luau/luau'


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8').replace('\r\n', '\n')


def wrapped(text):
    return '(function()\n' + text + '\nend)()'


def config_block(name):
    config = read('src/shared/Config.luau')
    a = config.index('    ' + name + ' = {')
    b = config.index('}', a)
    return config[a + len('    ' + name + ' = '):b + 1]


def mythic_colour_names():
    text = read('src/shared/ProgressionConfig.luau')
    block = text[text.index('EggColors={'):]
    block = block[:block.index('\n    },')]
    return re.findall(r'\{id="\w+",name="(\w+)",rarity="Mythic"', block)


BODY = r'''
local R, W, Rare, C = Rules, Catch, RareHatch, Rules.Config
-- 1. weights and the roll
local want = {70, 20, 7, 2.3, 0.6, 0.08, 0.02}
local sum = 0
for i, w in R.Weights do assert(w == want[i], "weight " .. R.Rarities[i]) sum += w end
assert(math.abs(sum - 100) < 1e-9 and #R.Rarities == 7, "seven rarities, 100 %")
local N = 1000000
local counts = {}
for i = 1, N do local r = R.roll((i - 0.5) / N, true) counts[r] = (counts[r] or 0) + 1 end
for i, id in R.Rarities do
    local expect = want[i] / 100 * N
    assert(math.abs((counts[id] or 0) - expect) <= 1, id .. " odds: " .. tostring(counts[id]) .. " vs " .. expect)
end
local noSecret = {}
for i = 1, N, 7 do local r = R.roll((i - 0.5) / N, false) noSecret[r] = (noSecret[r] or 0) + 1 end
assert(noSecret.secret == nil, "no secret without a ready secret species")
assert(R.roll(0.99999, false) == "common" and R.roll(0.99999, true) == "secret", "the secret slot is Common when secrets are off")
assert(R.roll(nil, true) == "common" and R.roll(0 / 0, true) == "common", "junk = Common")
-- species tiers and colours
assert(R.SpeciesTier.common == 1 and R.SpeciesTier.uncommon == 2 and R.SpeciesTier.rare == 3 and R.SpeciesTier.epic == 4 and R.SpeciesTier.legendary == 5 and R.SpeciesTier.mythic == 5, "species tier per rarity")
for i, id in {"common", "uncommon", "rare", "epic", "legendary", "mythic"} do assert(R.ColourRank[id] == i, "colour rank " .. id) end
assert(R.ColourRank.secret == 5, "Secret = the tier-5 look (docs/149 SS3)")
assert(#R.MythicColours == #MYTHIC, "Mythic colours = ProgressionConfig Mythic rows")
for i, name in MYTHIC do assert(R.MythicColours[i] == name, "Mythic colour " .. name) end
assert(R.mythicColour(0) == MYTHIC[1] and R.mythicColour(0.99) == MYTHIC[#MYTHIC] and R.mythicColour(nil) == MYTHIC[1], "Mythic colour pick")
-- 2. the announce set
local announced = 0
for _, id in R.Rarities do if R.isAnnounced(id) then announced += 1 end end
assert(announced == 3 and R.isAnnounced("legendary") and R.isAnnounced("mythic") and R.isAnnounced("secret"), "announced: Legendary, Mythic, Secret")
assert(not R.isAnnounced("epic") and not R.isAnnounced("rare") and not R.isAnnounced("common") and not R.isAnnounced(nil), "Epic and below are not announced")
assert(C.MaxAnnouncedAlive == 1 and R.limitAlive("legendary", 1) == "epic" and R.limitAlive("legendary", 0) == "legendary" and R.limitAlive("rare", 5) == "rare", "one race at a time")
-- 3. first catch wins (claimedBy once)
local record = {}
assert(R.claim(record, 101) and record.claimedBy == 101, "the first claim wins")
assert(not R.claim(record, 202) and record.claimedBy == 101, "a second claim is refused and changes nothing")
assert(not R.claim(record, 101), "even the owner cannot claim twice")
local spawnRec = {}
local winner, refused = R.raceStep(spawnRec, {7, 8})
assert(winner == 7 and #refused == 1 and refused[1] == 8 and spawnRec.claimedBy == 7, "two players in the same step: exactly one owner")
local w2, r2 = R.raceStep(spawnRec, {8})
assert(w2 == nil and #r2 == 1 and spawnRec.claimedBy == 7, "the next step: still the first owner")
for trial = 1, 200 do
    local rec, list = {}, {}
    for k = 1, (trial % 6) + 1 do table.insert(list, trial * 10 + k) end
    local win, lost = R.raceStep(rec, list)
    assert(win == list[1] and #lost == #list - 1 and rec.claimedBy == list[1], "ties impossible")
end
assert(not R.claim(nil, 1) and not R.claim({}, nil), "junk never claims")
-- 4. lifetime, distance, cooldown, beams
assert(C.Lifetime == 180, "PROVISIONAL 3-minute life")
assert(not R.expired(1000, 1179.9) and R.expired(1000, 1180) and R.expired(nil, 5), "runs away at exactly 180 s")
assert(C.SpawnMinPlayerDistance == 90, "90 studs")
local players = {{x = 0, z = 0}, {x = 300, z = 0}}
assert(R.farFromAll(0, 90, players) and not R.farFromAll(0, 89.9, players) and not R.farFromAll(300, 50, players), ">= 90 from EVERY player")
assert(R.farFromAll(5, 5, {}), "no players: any spot")
assert(C.BeamCooldown == 300 and R.cooldownUntil(1000) == 1300, "5-minute pause for the catcher")
assert(not R.beamVisible("legendary", 9999, 1299.9, 1300) and R.beamVisible("legendary", 9999, 1300, 1300) and R.beamVisible("mythic", nil, 5, nil), "announced beam: everyone except the paused catcher, from anywhere")
assert(R.beamVisible("epic", 120, 0, nil) and not R.beamVisible("epic", 120.5, 0, nil) and not R.beamVisible("epic", nil, 0, nil), "Epic: within 120 studs")
assert(R.beamVisible("epic", 50, 0, 99999), "the pause is only for announced beams")
assert(not R.beamVisible("rare", 1, 0, nil) and not R.beamVisible("common", 1, 0, nil), "no beam below Epic")
-- 5. the number band (fairness)
assert(R.median({}) == nil and R.median({5}) == 5 and R.median({9, 1, 5}) == 5 and R.median({1, 2, 3, 10}) == 2.5, "median")
local bases = {65, 75, 80, 90, 95, 105}
local inBand, cases = 0, 0
for _, scale in {1, SMALL} do
    for _, base in bases do
        for median = 20, 400 do
            local word = R.bandWord(base * scale, median, W.Words, W.Multiplier)
            assert(W.validWord(word), "a real word")
            local n = W.display(W.sizeNumber(base, word, scale))
            local possible = false
            for _, wd in W.Words do
                local x = base * scale * W.Multiplier[wd]
                if x >= median * C.BandLow - 1e-9 and x <= median * C.BandHigh + 1e-9 then possible = true end
            end
            cases += 1
            if possible then
                inBand += 1
                local raw = base * scale * W.Multiplier[word]
                assert(raw >= median * 0.5 - 1e-9 and raw <= median * 0.9 + 1e-9, "band " .. base .. "/" .. median)
                assert(W.canCatch(median, raw), "the median player can catch it (" .. median .. " vs " .. raw .. ")")
                for _, wd in W.Words do -- the biggest word inside the band
                    local x = base * scale * W.Multiplier[wd]
                    if x <= median * 0.9 + 1e-9 and x >= median * 0.5 - 1e-9 then assert(W.WordRank[wd] <= W.WordRank[word], "biggest in band") end
                end
            end
        end
    end
end
assert(inBand > cases * 0.55, "the band is reachable for most medians 20..400: " .. inBand .. "/" .. cases)
for _, base in bases do -- every real player number from a fresh Tiny-spawn Compy to a fully grown Big T-Rex has a word in the band
    for median = math.ceil(65 * SMALL), 105 * 1.2 * 4 do
        local word = R.bandWord(base * SMALL, median, W.Words, W.Multiplier)
        local raw = base * SMALL * W.Multiplier[word]
        if median >= base * SMALL * 0.5 / 0.9 and median <= base * SMALL * 2 / 0.5 then
            assert(raw >= median * 0.5 - 1e-9 and raw <= median * 0.9 + 1e-9 or median * 0.9 < base * SMALL * 0.5, "real range " .. base .. "/" .. median)
        end
    end
end
assert(R.bandWord(95, 65, W.Words, W.Multiplier) == "tiny", "a Legendary against new Compys (65) is Tiny (47.5)")
assert(R.bandWord(105, 120, W.Words, W.Multiplier) == "normal" and R.bandWord(105, 200, W.Words, W.Multiplier) == "gigantic" and R.bandWord(95, nil, W.Words, W.Multiplier) == "tiny", "T-Rex vs 120 = Normal 105, vs 200 = Gigantic 158; no players = Tiny")
assert(R.bandWord(105, 10, W.Words, W.Multiplier) == "tiny" and R.bandWord(65, 2000, W.Words, W.Multiplier) == "jurassic", "outside: the nearest word")
-- 6. kid words and payload checks
assert(R.spawnText("legendary", nil, "T-Rex") == "Legendary T-Rex has spawned!", "spawn line")
assert(R.spawnText("mythic", "Red", "Spinosaurus") == "Mythic Red Spinosaurus has spawned!", "Mythic names its colour")
assert(R.spawnText("secret", nil, "Duck") == "Secret Duck has spawned!", "a secret SPAWN names the species (docs/261 s3.2)")
assert(R.spawnText("legendary", "Red", "T-Rex") == "Legendary T-Rex has spawned!", "only Mythic carries a colour word")
assert(R.caughtText("Mia", "legendary", nil, "T-Rex") == "Mia caught the Legendary T-Rex!", "caught line")
assert(R.goneText("mythic", "Black", "Mosasaurus") == "The Mythic Black Mosasaurus ran away!", "run-away line")
assert(R.TooSlow == "Too slow!" and W.Notes.too_slow == "Too slow!", "too slow")
assert(R.lineFromPayload({k = "spawn", kind = "spawn", rarity = "legendary", species = "T-Rex"}) == "Legendary T-Rex has spawned!", "payload: spawn")
assert(R.lineFromPayload({k = "spawn", kind = "caught", rarity = "secret", species = "Duck", name = "Mia_2"}) == "Mia_2 caught the Secret Duck!", "payload: caught")
assert(R.lineFromPayload({k = "spawn", kind = "gone", rarity = "mythic", species = "Spinosaurus", colour = "Red"}) == "The Mythic Red Spinosaurus ran away!", "payload: gone")
for _, bad in {
    {k = "all", kind = "spawn", rarity = "legendary", species = "T-Rex"},
    {k = "spawn", kind = "hatch", rarity = "legendary", species = "T-Rex"},
    {k = "spawn", kind = "spawn", rarity = "epic", species = "T-Rex"},
    {k = "spawn", kind = "spawn", rarity = "legendary", species = "<b>x</b>"},
    {k = "spawn", kind = "spawn", rarity = "legendary", species = string.rep("a", 30)},
    {k = "spawn", kind = "spawn", rarity = "mythic", species = "Spinosaurus", colour = "Gold"},
    {k = "spawn", kind = "caught", rarity = "legendary", species = "T-Rex"},
    {k = "spawn", kind = "caught", rarity = "legendary", species = "T-Rex", name = "<font>"},
    "x",
} do assert(R.lineFromPayload(bad) == nil and R.richLineFromPayload(bad) == nil, "a bad payload posts nothing") end
-- owner 2026-12-13: the rarity word wears its rarity colour, a Mythic colour word its own colour, not one flat line
local richL = R.richLineFromPayload({k = "spawn", kind = "spawn", rarity = "legendary", species = "T-Rex"}) :: string
assert(string.find(richL, '<font color="#FFB800">Legendary</font>', 1, true) and string.find(richL, ">T-Rex</font>", 1, true), "legendary word is gold")
local richM = R.richLineFromPayload({k = "spawn", kind = "gone", rarity = "mythic", species = "Spinosaurus", colour = "Red"}) :: string
assert(string.find(richM, '<font color="#FF2A2A">Mythic</font>', 1, true) and string.find(richM, ">Red</font>", 1, true), "mythic red + its colour word")
assert(string.gsub(richM, "<[^>]+>", "") == "The Mythic Red Spinosaurus ran away!", "rich line reads the same as the plain line")
-- owner 2026-12-13 "or weight" / "name of dinos also weight": rarity word, Mythic colour word and species are bold, the rest is not
assert(string.find(richL, '<b><font color="#FFB800">Legendary</font></b>', 1, true) and string.find(richL, '<b><font color="#FFFFFF">T-Rex</font></b>', 1, true), "legendary word and species are bold")
assert(string.find(richM, '<b><font color="#FF6A5C">Red</font></b>', 1, true), "mythic colour word is bold")
assert(not string.find(richM, "<b><font color=\"#D9DCE4\">", 1, true), "the rest of the line is regular")
-- owner 2026-12-14 "secret color is sometimes pink": Secret = black letters, white outline (the tag look), never pink
local richS = R.richLineFromPayload({k = "spawn", kind = "spawn", rarity = "secret", species = "Dodo"}) :: string
assert(string.find(richS, '<stroke color="#FFFFFF" thickness="1"><b><font color="#000000">Secret</font></b></stroke>', 1, true), "secret word is black with a white outline")
assert(not string.find(string.upper(richS), "FF5EC8", 1, true), "secret is never pink")
assert(string.gsub(richS, "<[^>]+>", "") == "Secret Dodo has spawned!", "rich secret line reads the same as the plain line")
for _, id in R.Rarities do
    if R.isAnnounced(id) then
        for _, name in NAMES do
            local line = R.caughtText(string.rep("W", R.MaxName), id, "Black", name)
            assert(#R.lineFromPayload({k = "spawn", kind = "caught", rarity = id, species = name, colour = if id == "mythic" then "Black" else nil, name = string.rep("W", R.MaxName)}) <= R.MaxLine, "line cap " .. line)
        end
    end
end
assert(R.tagLine("common") == "" and R.tagLine("legendary") == "Legendary" and R.tagLine("secret") == "Secret" and R.tagLine("zzz") == "", "tag rarity line")
-- 7. shared news cap (RareHatch.GlobalMax per GlobalWindow)
local st = Rare.newState()
for i = 1, Rare.GlobalMax do assert(Rare.takeGlobal(st, 100 + i * 0.1), "room " .. i) end
assert(not Rare.takeGlobal(st, 101), "the 5th line inside 10 s is dropped")
assert(Rare.takeGlobal(st, 100.1 + Rare.GlobalWindow), "room again after the window")
-- 8. the starter herd (gap 8)
assert(C.StarterMin == 2 and C.StarterMax == 3 and R.starterCount(0) == 2 and R.starterCount(0.99) == 3 and R.starterCount(nil) == 2, "2-3 dinos")
assert(C.StarterWord == "small" and C.StarterTier == 1 and C.StarterRadius == 25, "Small tier-1 within 25 studs")
for i = 0, 99 do
    local count = R.starterCount(i / 100)
    local radii = {}
    for k = 1, count do radii[k] = ((i * 37 + k * 11) % 100) / 99 end
    local spots = R.starterSpots(100, -40, count, i / 100, radii)
    assert(#spots == count, "one spot per dino")
    for _, s in spots do
        local d = math.sqrt((s.x - 100) ^ 2 + (s.z + 40) ^ 2)
        assert(d <= 25 + 1e-9 and d >= C.StarterRingMin - 1e-9, "within 25 studs, not on top: " .. d)
    end
end
assert(#R.starterSpots(0, 0, 9, 0, {}) == 3, "never more than 3")
for _, scale in {1, SMALL} do
    local me = W.display(W.sizeNumber(65, "normal", scale))
    local them = W.display(W.sizeNumber(65, C.StarterWord, scale))
    assert(W.tagColour(me, them) == "green", "the starter herd is green for a fresh Normal Compy at scale " .. scale .. " (" .. me .. " vs " .. them .. ")")
end
assert(R.starterGoHome(true, 1) and not R.starterGoHome(true, 0) and not R.starterGoHome(nil, 3), "starter: first catch, then HOME")
-- BD-1523: the spawn lesson (Config.WildSpawnLessonEnabled): Tiny / Small / Big Compy = green, green (the better one), red
local lesson = R.starterPlan(true, 2)
assert(#lesson == 3 and lesson[1].word == "tiny" and lesson[2].word == "small" and lesson[3].word == "big", "lesson Tiny, Small, Big")
for _, p in lesson do assert(p.species == "compy", "lesson dinos are Compies") end
for _, scale in {1, SMALL} do
    local me = W.display(W.sizeNumber(65, "normal", scale))
    local n = {}
    for i, p in lesson do n[i] = W.display(W.sizeNumber(65, p.word, scale)) end
    assert(W.tagColour(me, n[1]) == "green" and W.tagColour(me, n[2]) == "green" and W.tagColour(me, n[3]) == "red",
        "lesson colours at scale " .. scale .. ": " .. me .. " vs " .. n[1] .. " / " .. n[2] .. " / " .. n[3])
    assert(n[2] > n[1], "the Small one is the better catch")
end
local off = R.starterPlan(false, 3)
assert(#off == 3 and off[1].species == nil and off[1].word == C.StarterWord, "flag off: count x StarterWord, species picked by the caller")
assert(#R.starterPlan(false, nil) == C.StarterMin, "flag off, no count: StarterMin")
print("wild rare rules ok")
'''


def luau(runner, script, marker):
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'rare.luau'
        path.write_text(script, encoding='utf-8')
        out = subprocess.run([runner, str(path)], capture_output=True, text=True)
    return out.returncode == 0 and marker in out.stdout, (out.stdout + out.stderr).strip()


def small_scale():
    m = re.search(r'^    SmallSpawnScale = ([0-9.]+),', read('src/shared/Config.luau'), re.M)
    return m.group(1)


def rules_script(rules_text):
    names = re.findall(r'= "([^"]+)"', config_block('SpeciesDisplayNames'))
    return ('local MYTHIC = {' + ', '.join('"%s"' % n for n in mythic_colour_names()) + '}'
            + '\nlocal NAMES = {' + ', '.join('"%s"' % n for n in names) + '}'
            + '\nlocal SMALL = ' + small_scale()
            + '\nlocal Catch = ' + wrapped(read('src/shared/WildCatchRules.luau'))
            + '\nlocal RareHatch = ' + wrapped(read('src/shared/RareHatch.luau'))
            + '\nlocal Rules = ' + wrapped(rules_text) + '\n' + BODY)


MUTANTS = [
    ('Legendary weight 1', 'R.Weights = {70, 20, 7, 2.3, 0.6, 0.08, 0.02}', 'R.Weights = {70, 20, 7, 2.3, 1, 0.08, 0.02}'),
    ('weights shifted', 'R.Weights = {70, 20, 7, 2.3, 0.6, 0.08, 0.02}', 'R.Weights = {69.98, 20, 7, 2.3, 0.6, 0.08, 0.04}'),
    ('secret without secrets', 'if pick == "secret" and secretOk ~= true then return "common" end', ''),
    ('Epic announced', 'R.Announced = {legendary = true, mythic = true, secret = true}', 'R.Announced = {epic = true, legendary = true, mythic = true, secret = true}'),
    ('Secret not announced', 'R.Announced = {legendary = true, mythic = true, secret = true}', 'R.Announced = {legendary = true, mythic = true}'),
    ('two races at once', 'if R.isAnnounced(rarity) and n >= C.MaxAnnouncedAlive then return "epic" end', ''),
    ('claim overwrites', 'if record.claimedBy ~= nil then return false end', ''),
    ('last touch wins', 'if record.claimedBy ~= nil then return false end\n    record.claimedBy = who', 'record.claimedBy = who'),
    ('lives 4 minutes', 'Lifetime = 180,', 'Lifetime = 240,'),
    ('expires late', 'return (now :: number) - (spawnedAt :: number) >= C.Lifetime', 'return (now :: number) - (spawnedAt :: number) > C.Lifetime'),
    ('spawns at 80 studs', 'SpawnMinPlayerDistance = 90,', 'SpawnMinPlayerDistance = 80,'),
    ('near one player is fine', 'if planar(x, z, p.x, p.z) < C.SpawnMinPlayerDistance then return false end', ''),
    ('no beam pause', 'BeamCooldown = 300,', 'BeamCooldown = 0,'),
    ('pause ignored', 'return not (finite(pauseUntil) and finite(now) and (now :: number) < (pauseUntil :: number))', 'return true'),
    ('Epic beam everywhere', 'if rarity == "epic" then return finite(distance) and (distance :: number) <= C.EpicBeamRange end', 'if rarity == "epic" then return true end'),
    ('band ignored', 'if n >= lo - 1e-9 and n <= hi + 1e-9 then best = word end', 'best = word'),
    ('band too high', 'BandHigh = 0.9,', 'BandHigh = 1.2,'),
    ('secret name hidden', 'return title(rarity, colour, speciesName) .. " has spawned!"', 'return (if rarity == "secret" then "A secret dino" else title(rarity, colour, speciesName)) .. " has spawned!"'),
    ('free text accepted', 'if colour ~= nil and table.find(R.MythicColours, colour) == nil then return nil end', ''),
    ('Common on the tag', 'if not R.valid(rarity) or rarity == "common" then return "" end', 'if not R.valid(rarity) then return "" end'),
    ('starter 30 studs', 'StarterRadius = 25,', 'StarterRadius = 30,'),
    ('starter Normal', 'StarterWord = "small",', 'StarterWord = "normal",'),
    ('starter 4 dinos', 'StarterMax = 3,', 'StarterMax = 4,'),
    ('lesson without the big one', 'R.LessonWords = table.freeze({"tiny", "small", "big"})', 'R.LessonWords = table.freeze({"tiny", "small", "small"})'),
    ('lesson ignores the flag', 'if lessonOn == true then', 'if false then'),
    ('starter never goes home', 'return starter == true and finite(carried) and (carried :: number) >= 1', 'return false'),
]


def run(runner, full=True):
    errors = []
    src = read(RULES)
    ok, text = luau(runner, rules_script(src), 'wild rare rules ok')
    if not ok:
        return ['Luau rules: ' + text[-1500:]]
    if not full:
        return errors
    for name, old, new in MUTANTS:
        if src.count(old) != 1:
            errors.append('mutant "%s": its target is not found exactly once in %s' % (name, RULES))
            continue
        if luau(runner, rules_script(src.replace(old, new)), 'wild rare rules ok')[0]:
            errors.append('mutant "%s" survived: the checks do not catch it' % name)
    return errors


def static_checks():
    errors = []
    config, profiles = read('src/shared/Config.luau'), read('tools/release_profiles.py')
    if len(re.findall(r'^    WildRareSpawnsEnabled = false,$', config, re.M)) != 1:
        errors.append('Config.WildRareSpawnsEnabled must ship false exactly once')
    for needle in ('_flag_off("WildRareSpawnsEnabled",', 'Rule("WildRareSpawnsEnabled", "set", True,', '("WildRareSpawnsEnabled", "BD-1421'):
        if needle not in profiles:
            errors.append('release_profiles.py is missing ' + needle)
    if '"WildRareSpawnsEnabled"' not in read('tools/release_playtest.py'):
        errors.append('release_playtest.py FLAG_KEYS is missing WildRareSpawnsEnabled')
    for test in ('tests/test_rehearsal.py', 'tests/test_release.py'):
        if '"WildRareSpawnsEnabled"' not in read(test):
            errors.append(test + ' is missing WildRareSpawnsEnabled')
    rules = read(RULES)
    for bad in ('Instance.new', 'workspace', 'game:', 'require('):
        if bad in rules:
            errors.append('WildRareRules must stay pure (found %s)' % bad)
    service = read(SERVICE)
    for needle in ('local rareOn = (Config :: any).WildRareSpawnsEnabled == true',
                   'if verdict == "caught" and rareOn and not Rare.claim(w, p.player.UserId) then',
                   'if rareOn and w.announced then', 'if Rare.expired(w.spawnedAt, now) then',
                   'Rare.farFromAll(x, z, playerPts)', 'not Npc.inSafeZone(x, z)',
                   'Rare.bandWord(base * scale, Rare.median(numbers), Rules.Words, Rules.Multiplier)',
                   'player:SetAttribute("WildBeamPauseUntil", Rare.cooldownUntil(workspace:GetServerTimeNow()))',
                   'require(script.Parent.RareHatchService).spawnNews(',
                   'if (Config :: any).WildCatchEnabled ~= true or (Config :: any).WildRareSpawnsEnabled ~= true or starterHook == nil then return 0 end',
                   'local plan = Rare.starterPlan((Config :: any).WildSpawnLessonEnabled == true, Rare.starterCount(rng:NextNumber()))',
                   'local species = plan[i].species or pool[rng:NextInteger(1, #pool)]', 'local word = plan[i].word'):
        if needle not in service:
            errors.append('WildCatchService.luau is missing ' + needle)
    hatch = read('src/server/RareHatchService.luau')
    fn = hatch[hatch.find('function Service.spawnNews'):]
    if 'if (Config :: any).WildRareSpawnsEnabled ~= true or type(data) ~= "table" then return false end' not in fn or 'Rare.takeGlobal(state, os.clock())' not in fn:
        errors.append('RareHatchService.spawnNews must be flag-gated and share the server-wide cap')
    if 'event:FireClient(other, {k = "spawn"' not in fn or 'for _, other in Players:GetPlayers() do' not in fn:
        errors.append('RareHatchService.spawnNews must send k = "spawn" to everyone')
    client = read(CLIENT)
    if 'local rareOn = (Config :: any).WildRareSpawnsEnabled == true' not in client:
        errors.append('WildTagClient must gate the slice-2 look on WildRareSpawnsEnabled')
    if 'FireServer' in client or 'InvokeServer' in client:
        errors.append('WildTagClient must never report a catch')
    rare_client = read('src/client/RareHatchClient.client.luau')
    if 'if (Config :: any).WildRareSpawnsEnabled == true then require(script.Parent:WaitForChild("HatchNewsChat")).postSpawn(data) end' not in rare_client:
        errors.append('RareHatchClient must post spawn news only with the flag on')
    chat = read('src/client/HatchNewsChat.luau')
    if 'require(Shared:WaitForChild("WildRareRules")).lineFromPayload(data)' not in chat or 'DisplaySystemMessage' not in chat:
        errors.append('HatchNewsChat.postSpawn must rebuild the line from checked fields and post a system message')
    starter = read('src/server/StarterRunService.luau')
    if 'if (Config :: any).WildRareSpawnsEnabled == true then -- BD-1421' not in starter or '.starterHerd(player)' not in starter:
        errors.append('StarterRunService must call the starter herd only with the flag on')
    eggs = read('src/server/ProfileEggs.luau')
    if '(Config :: any).WildRareSpawnsEnabled == true and Config.SecretSpeciesEnabled == true' not in eggs:
        errors.append('ProfileEggs must create a caught secret entry only with both flags on')
    if CI_LINE not in read('.github/workflows/build-generated-place.yml'):
        errors.append('CI does not run verify_wild_rare.py')
    if CI_LINE not in read('tools/ci_shard_times.json'):
        errors.append('ci_shard_times.json has no entry for verify_wild_rare.py')
    for word in ('Robux', 'MarketplaceService', 'ProductId'):
        if word in rules or word in service[service.find('BD-1421'):]:
            errors.append('no Robux in the catch loop (found %s)' % word)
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
    print('Wild rare checks passed: rarity weights over 1,000,000 rolls, announce set, one race at a time, claimedBy once (same-step ties '
          'impossible), 180 s life, 90 studs from every player, 300 s beam pause, Epic beam range, number band, chat words and payload checks, '
          'shared news cap, starter herd; %d mutants caught; wiring' % len(MUTANTS))


if __name__ == '__main__':
    main()
