"""BD-1316 biome rotation S3 (docs/250): featured dinos per biome get a hatch boost. Proof of the rules (src/shared/BiomeFeatured.luau) in the pinned Luau runner, plus wiring.

    python tools/verify_biome_featured.py --runner <luau.exe>

1. The real modules, run bare (real BiomeRotation, BiomeRules, BiomeFeatured) with the real species weights read from Config.luau:
   - the flag needs WorldV3 AND BiomeRotation AND BiomeIdentity AND BiomeFeaturedEnabled; anything less = off;
   - every biome of BiomeRotation.Order has 3-4 featured species, all of them real hatchable species (in ChestSpeciesWeights and SpeciesRarities), none featured twice;
   - the multiplier: featured = x2 (inside 1 < x <= MaxMultiplier), everybody else and every unknown biome / species = 1, never 0, junk input does not crash;
   - the odds, for every biome: the sum of the probabilities is 1, nobody is at 0 (every dino stays hatchable), each featured dino's odds go up (by less than the multiplier),
     every other dino's odds stay within half of what they were, the rarity tiers keep their order (tier 1 > 2 > 3 > 4 > 5 share) and the input rows are not changed;
   - the badge words: only for a featured dino of the current biome, only with all flags on, "FEATURED IN <BIOME>".
2. Mutants: each broken copy of the module must fail the same checks.
3. Wiring: Config ships BiomeFeaturedEnabled = false once, the playtest profile turns it on and the default pins it off; RewardMath rolls through featuredWeights (flag-gated, lazy require,
   server only, reads CurrentBiome, same draws), the hatch card builds the ribbon behind the flag from BiomeFeatured.badgeText; CI runs this check.
"""
import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RULES = 'src/shared/BiomeFeatured.luau'


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


def wrapped(text):
    return '(function()\n' + text + '\nend)()'


def species_data():
    """The real ChestSpeciesWeights and SpeciesRarities from Config.luau as Luau table text."""
    config = read('src/shared/Config.luau')
    a = config.index('ChestSpeciesWeights = {')
    b = config.index('\n    },', a)
    weights = config[a + len('ChestSpeciesWeights = '):b + len('\n    }')]
    a = config.index('SpeciesRarities = {')
    b = config.index('\n    },', a)
    rarities = config[a + len('SpeciesRarities = '):b + len('\n    }')]
    return weights, rarities


BODY = r'''
local F, BR, B = Featured, BiomeRules, Biome
local ON = {WorldV3Enabled = true, BiomeRotationEnabled = true, BiomeIdentityEnabled = true, BiomeFeaturedEnabled = true}
assert(F.enabled(ON), "on with all four flags")
assert(not F.enabled({WorldV3Enabled = true, BiomeRotationEnabled = true, BiomeIdentityEnabled = true}), "needs BiomeFeaturedEnabled")
assert(not F.enabled({WorldV3Enabled = true, BiomeRotationEnabled = true, BiomeFeaturedEnabled = true}), "needs BiomeIdentityEnabled (the identity base)")
assert(not F.enabled({WorldV3Enabled = true, BiomeIdentityEnabled = true, BiomeFeaturedEnabled = true}), "needs BiomeRotationEnabled")
assert(not F.enabled({BiomeRotationEnabled = true, BiomeIdentityEnabled = true, BiomeFeaturedEnabled = true}), "needs WorldV3Enabled")
assert(not F.enabled({}), "empty config")

local known = {}
for _, row in WEIGHTS do known[row.speciesId] = true end
local seen = {}
for _, biome in B.Order do
    local list = B.Featured[biome]
    assert(list and #list >= 3 and #list <= 4, biome .. ": 3-4 featured species")
    for _, id in list do
        assert(known[id] and RARITIES[id], biome .. ": " .. id .. " must be a real hatchable species")
        assert(not seen[id], id .. " is featured in two biomes")
        seen[id] = biome
        assert(F.isFeatured(biome, id), biome .. " " .. id)
    end
end

assert(F.Multiplier > 1 and F.Multiplier <= F.MaxMultiplier, "the boost is real (> 1) and capped (<= MaxMultiplier)")
assert(F.Multiplier == 2, "PROVISIONAL x2 (docs/250 s7)")
assert(F.multiplier("desert", "stegosaurus") == F.Multiplier, "featured = boost")
assert(F.multiplier("desert", "compy") == 1 and F.multiplier("jungle", "stegosaurus") == 1, "not featured here = 1")
assert(F.multiplier("swamp", "compy") == 1 and F.multiplier(nil, "compy") == 1 and F.multiplier("desert", nil) == 1 and F.multiplier(5, {}) == 1, "unknown / junk = 1, no crash")
assert(F.multiplier("", "") > 0, "never 0")

local function tierShares(odds)
    local t = {0, 0, 0, 0, 0}
    for id, p in odds do t[RARITIES[id]] += p end
    return t
end
local baseOdds = F.odds(WEIGHTS)
local sum0 = 0
for _, p in baseOdds do sum0 += p end
assert(math.abs(sum0 - 1) < 1e-9, "base odds sum to 1")
local baseTiers = tierShares(baseOdds)
for t = 1, 4 do assert(baseTiers[t] > baseTiers[t + 1], "base tier order") end
local before = {}
for i, row in WEIGHTS do before[i] = row.weight end

for _, biome in B.Order do
    local rows = F.apply(WEIGHTS, biome)
    assert(#rows == #WEIGHTS, "same species count")
    for i, row in WEIGHTS do assert(row.weight == before[i], "the input rows are not changed") end
    local odds = F.odds(rows)
    local sum = 0
    for id, p in odds do
        sum += p
        assert(p > 0, biome .. ": nobody at 0 (" .. id .. ")")
        if F.isFeatured(biome, id) then
            assert(p > baseOdds[id] and p < baseOdds[id] * F.Multiplier, biome .. ": featured " .. id .. " goes up by less than the multiplier")
        else
            assert(p < baseOdds[id] and p >= baseOdds[id] * 0.5, biome .. ": " .. id .. " goes down by less than half")
        end
    end
    assert(math.abs(sum - 1) < 1e-9, biome .. ": odds sum to 1")
    local tiers = tierShares(odds)
    for t = 1, 4 do assert(tiers[t] > tiers[t + 1], biome .. ": rarity tier order kept (tier " .. t .. ")") end
    for t = 1, 5 do assert(tiers[t] > baseTiers[t] * 0.5 and tiers[t] < baseTiers[t] * F.Multiplier, biome .. ": tier " .. t .. " keeps its order of magnitude") end
end

-- the badge words
assert(F.badgeText(ON, "jungle", "raptor") == "FEATURED IN JUNGLE", "badge words")
assert(F.badgeText(ON, "desert", "stegosaurus") == "FEATURED IN DESERT", "short biome name")
assert(F.badgeText(ON, "jungle", "stegosaurus") == nil, "not featured now = no badge")
assert(F.badgeText(ON, "swamp", "raptor") == nil and F.badgeText(ON, nil, nil) == nil, "unknown biome = no badge")
assert(F.badgeText({}, "jungle", "raptor") == nil, "flags off = no badge")
assert(F.badgeText({WorldV3Enabled = true, BiomeRotationEnabled = true, BiomeFeaturedEnabled = true}, "jungle", "raptor") == nil, "needs the identity base")

-- one egg, desert: the odds before and after (printed for the PR)
local desert = F.odds(F.apply(WEIGHTS, "desert"))
for _, id in B.Featured.desert do print(string.format("desert %s %.4f%% -> %.4f%%", id, baseOdds[id] * 100, desert[id] * 100)) end
print(string.format("desert compy %.4f%% -> %.4f%%", baseOdds.compy * 100, desert.compy * 100))
print("biome featured ok")
'''

# (name, old, new): each must make the Luau checks fail.
MUTANTS = [
    ('featured at 0', 'BiomeFeatured.Multiplier = 2 --', 'BiomeFeatured.Multiplier = 0 --'),
    ('boost too big', 'BiomeFeatured.Multiplier = 2 --', 'BiomeFeatured.Multiplier = 40 --'),
    ('no boost', 'BiomeFeatured.Multiplier = 2 --', 'BiomeFeatured.Multiplier = 1 --'),
    ('everybody else boosted', 'then BiomeFeatured.Multiplier else 1', 'then BiomeFeatured.Multiplier else BiomeFeatured.Multiplier'),
    ('others lose their chance', 'then BiomeFeatured.Multiplier else 1', 'then BiomeFeatured.Multiplier else 0'),
    ('flag ignores the identity base', 'return BiomeRules.enabled(config) and config.BiomeFeaturedEnabled == true', 'return BiomeRotation.enabled(config) and config.BiomeFeaturedEnabled == true'),
    ('flag ignores its own flag', 'return BiomeRules.enabled(config) and config.BiomeFeaturedEnabled == true', 'return BiomeRules.enabled(config)'),
    ('apply changes the input', 'local copy = table.clone(row)', 'local copy = row'),
    ('odds not normalised', 'row.weight / total', 'row.weight'),
    ('badge ignores the flags', 'if not BiomeFeatured.enabled(config) or not BiomeFeatured.isFeatured(biome, speciesId) then return nil end', 'if not BiomeFeatured.isFeatured(biome, speciesId) then return nil end'),
    ('badge for every dino', 'if not BiomeFeatured.enabled(config) or not BiomeFeatured.isFeatured(biome, speciesId) then return nil end', 'if not BiomeFeatured.enabled(config) then return nil end'),
    ('featured is any biome', 'local list = BiomeRotation.Featured[biome]', 'local list = BiomeRotation.Featured.meadow'),
    ('badge words wrong', '"FEATURED IN " ..', '"FEATURED " ..'),
]


def luau(runner, rules_text):
    weights, rarities = species_data()
    rot = read('src/shared/BiomeRotation.luau')
    brules = read('src/shared/BiomeRules.luau').replace('require(script.Parent.BiomeRotation)', 'Biome')
    rules_text = rules_text.replace('require(script.Parent.BiomeRotation)', 'Biome').replace('require(script.Parent.BiomeRules)', 'BiomeRules')
    script = ('local WEIGHTS = ' + weights + '\nlocal RARITIES = ' + rarities + '\nlocal Biome = ' + wrapped(rot) + '\nlocal BiomeRules = ' + wrapped(brules)
              + '\nlocal Featured = ' + wrapped(rules_text) + '\n' + BODY)
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'featured.luau'
        path.write_text(script, encoding='utf-8')
        out = subprocess.run([runner, str(path)], capture_output=True, text=True)
    return out.returncode == 0 and 'biome featured ok' in out.stdout, (out.stdout + out.stderr).strip()


def run(runner):
    errors = []
    src = read(RULES)
    ok, text = luau(runner, src)
    if not ok:
        return ['Luau: ' + text[-1500:]]
    print(text)
    for name, old, new in MUTANTS:
        if src.count(old) != 1:
            errors.append('mutant "%s": its target is not found exactly once in %s' % (name, RULES))
            continue
        ok, _ = luau(runner, src.replace(old, new))
        if ok:
            errors.append('mutant "%s" survived: the checks do not catch it' % name)
    return errors


def between(text, start, end):
    a = text.find(start)
    b = text.find(end, a + 1)
    return text[a:b] if a >= 0 and b > a else ''


def static_checks():
    errors = []
    config, profiles = read('src/shared/Config.luau'), read('tools/release_profiles.py')
    if len(re.findall(r'^    BiomeFeaturedEnabled = false,$', config, re.M)) != 1:
        errors.append('Config.BiomeFeaturedEnabled must ship false exactly once')
    for needle in ('_flag_off("BiomeFeaturedEnabled",', 'Rule("BiomeFeaturedEnabled", "set", True,', '("BiomeFeaturedEnabled", "BD-1316'):
        if needle not in profiles:
            errors.append('release_profiles.py is missing ' + needle)
    if '"BiomeFeaturedEnabled"' not in read('tools/release_playtest.py'):
        errors.append('release_playtest.py FLAG_KEYS is missing BiomeFeaturedEnabled')
    for test in ('tests/test_rehearsal.py', 'tests/test_release.py'):
        if '"BiomeFeaturedEnabled"' not in read(test):
            errors.append(test + ' is missing BiomeFeaturedEnabled')
    rules = read(RULES)
    if 'Instance.new' in rules or 'workspace' in rules or 'game:' in rules:
        errors.append('BiomeFeatured must stay pure data and functions (no Instances, no workspace)')
    # server: the one place the species roll happens
    rm = read('src/server/RewardMath.luau')
    fw = between(rm, 'function RewardMath.featuredWeights', '\nend\n')
    for needle in ('Config :: any).BiomeFeaturedEnabled ~= true then return rows end', 'require(ReplicatedStorage.Shared.BiomeFeatured)', 'Featured.enabled(Config)',
                   'workspace:GetAttribute("CurrentBiome")', 'Featured.apply(rows, current)'):
        if needle not in fw:
            errors.append('RewardMath.featuredWeights is missing ' + needle)
    if fw.find('BiomeFeaturedEnabled') > fw.find('require(') >= 0:
        errors.append('RewardMath.featuredWeights must check the flag BEFORE it requires or reads anything')
    if 'local rows = RewardMath.featuredWeights(RewardMath.speciesWeights(eggCount))' not in rm:
        errors.append('computeChestReward must roll through RewardMath.featuredWeights(speciesWeights(...))')
    if rm.count('RewardMath.featuredWeights(') != 2:  # the definition and the one roll
        errors.append('featuredWeights must be called in exactly one place (the species roll)')
    if 'math.random' in fw or 'Random.new' in fw or 'NextNumber' in fw:
        errors.append('featuredWeights must not draw random numbers (same draws, only the odds move)')
    # client: the ribbon
    hs = read('src/client/HatchSequence.luau')
    for needle in ('(Config :: any).BiomeFeaturedEnabled == true', 'require(Shared.BiomeFeatured).badgeText(Config, workspace:GetAttribute("CurrentBiome"), r.speciesId)'):
        if needle not in hs:
            errors.append('HatchSequence.luau is missing ' + needle)
    # nothing else may re-weight the roll or write the profile from this slice
    if 'BiomeFeatured' in read('src/server/ProfileEggs.luau') or 'BiomeFeatured' in read('src/server/ProfileRepository.luau'):
        errors.append('the profile code must not know BiomeFeatured (no profile rewrite)')
    if 'python tools/verify_biome_featured.py --runner /tmp/luau/luau' not in read('.github/workflows/build-generated-place.yml'):
        errors.append('CI does not run verify_biome_featured.py')
    if 'python tools/verify_biome_featured.py --runner /tmp/luau/luau' not in read('tools/ci_shard_times.json'):
        errors.append('ci_shard_times.json has no entry for verify_biome_featured.py')
    return errors


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('--runner', required=True)
    args = ap.parse_args()
    errors = static_checks() + run(args.runner)
    for e in errors:
        print('FAIL:', e)
    if errors:
        sys.exit(1)
    print('Biome featured checks passed: 3-4 real featured species per biome, x2 weight (capped), nobody at 0, odds sum to 1, rarity tier order kept, '
          'badge words, flag gating, %d mutants caught, wiring' % len(MUTANTS))


if __name__ == '__main__':
    main()
