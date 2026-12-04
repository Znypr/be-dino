"""BD-1380: offline check of the weather pack layer and the mutation strike (src/shared/WeatherPackFx.luau) with the pinned Luau runtime.
Every texture is a real asset id with a valid grid and mode and is never one of the ids that failed the Studio preload; every layer, hit and
strike recipe is complete and uses known textures, volumes and colour slots; per-weather and per-strike particle budgets hold; every event
mutation and every weather id has its entry. A source scan checks the flag gate, the hooks and Reduce Motion / Settings handling.
"""
from pathlib import Path
import argparse
import re
import subprocess
import tempfile
ROOT = Path(__file__).resolve().parents[1]


def module(path):
    return '(function()\n' + (ROOT / path).read_text(encoding='utf-8') + '\nend)()'


BODY = r'''
local WEATHER = {"rain", "thunder", "blizzard", "volcano", "aurora", "quake", "bloodmoon"}
local MUTATIONS = {"dewdrop", "charged", "frost", "seismic", "ember", "aurora", "bloodmoon"}
local ORIENT = {FacingCamera = true, FacingCameraWorldUp = true, VelocityParallel = true, VelocityPerpendicular = true}
local DIRS = {Top = true, Bottom = true, Left = true, Right = true, Front = true, Back = true}
local MODES = {Loop = true, OneShot = true, PingPong = true, Random = true}
local missing = {} for _, id in P.Missing do missing[id] = true end
for key, t in P.Tex do
    assert(type(t.id) == "number" and t.id > 1000 and t.id == math.floor(t.id), key .. " id")
    assert(not missing[t.id], key .. " uses an id that failed the preload")
    assert(t.grid == 1 or t.grid == 2 or t.grid == 4 or t.grid == 8, key .. " grid")
    assert(MODES[t.mode], key .. " mode")
    assert(type(t.lab) == "string" and #t.lab > 3, key .. " lab source")
    assert(t.add == nil or t.add == true, key .. " add flag")
end
local function seqOk(s, what)
    assert(type(s) == "table" and #s >= 1, what)
    local last = -1
    for _, kp in s do assert(kp[1] >= 0 and kp[1] <= 1 and kp[1] > last, what .. " times") last = kp[1] end
    if #s > 1 then assert(s[1][1] == 0 and s[#s][1] == 1, what .. " spans 0..1") end
end
local function colourOk(list, slotsAllowed, what)
    assert(type(list) == "table" and #list >= 1 and #list <= 2, what .. " colours")
    for _, c in list do
        if type(c) == "string" then assert(slotsAllowed and P.ColourSlots[c], what .. " colour slot " .. c)
        else assert(#c == 3, what) for i = 1, 3 do assert(c[i] >= 0 and c[i] <= 255, what .. " rgb") end end
    end
end
local function transOk(s, what)
    seqOk(s, what) for _, kp in s do assert(kp[2] >= 0 and kp[2] <= 1, what .. " transparency") end
end
-- layers
for _, id in WEATHER do
    local layers = P.Layers[id]
    assert(layers and #layers >= 1, "weather without pack layers: " .. id)
    local alive, big = 0, 0
    local names = {}
    for _, l in layers do
        local what = id .. "." .. l.name
        assert(not names[l.name], what .. " duplicate name") names[l.name] = true
        assert(P.Tex[l.tex], what .. " texture " .. tostring(l.tex))
        assert(P.Volumes[l.at], what .. " volume " .. tostring(l.at))
        assert(l.rate > 0 and l.rate <= 150, what .. " rate")
        assert(l.life[1] > 0 and l.life[2] >= l.life[1] and l.life[2] <= 12, what .. " life")
        assert(l.speed[2] >= l.speed[1] and l.speed[1] >= 0, what .. " speed")
        assert(DIRS[l.dir] and ORIENT[l.orient], what .. " dir / orient")
        seqOk(l.size, what .. " size") transOk(l.transparency, what)
        colourOk(l.color, false, what)
        assert(l.light >= 0 and l.light <= 1 and l.bright >= 0 and l.bright <= 6, what .. " light")
        if P.Tex[l.tex].add then assert(l.light == 1, what .. " additive texture needs LightEmission 1") end
        local a = P.alive(l) alive += a
        if P.peak(l.scale, l.size) >= 20 then big += a end
        -- big sprites never get the zoom rate growth (Studio 2026-12-04: a zoomed-out camera multiplied the rolling mist by 5 into a
        -- white wall); near the player (fog sheets) they never go more opaque than a veil. Far / dome sky layers may be solid.
        if P.peak(l.scale, l.size) >= 20 then
            assert(l.fixed, what .. " big sprite must be fixed (no zoom rate growth)")
            if l.at ~= "far" and l.at ~= "dome" then
                for _, kp in l.transparency do assert(kp[2] >= 0.85, what .. " big sprite is more than a veil") end
            end
        end
    end
    assert(alive <= P.Budget.layerAlive, id .. " pack layer particles " .. alive)
    assert(big <= P.Budget.layerBigAlive, id .. " pack big sprites " .. big)
end
for id in P.Layers do assert(table.find(WEATHER, id), "unknown weather " .. id) end
-- hits
local function hitOk(h, slots, what)
    assert(P.Tex[h.tex], what .. " texture " .. tostring(h.tex))
    assert(h.count >= 1 and h.count <= 30, what .. " count")
    assert(h.life[1] > 0 and h.life[2] >= h.life[1] and h.life[2] <= 2, what .. " life")
    assert(h.scale > 0 and h.scale <= 60, what .. " scale")
    if h.size then seqOk(h.size, what .. " size") end
    if h.transparency then transOk(h.transparency, what) end
    if h.orient then assert(ORIENT[h.orient], what .. " orient") end
    colourOk(h.color, slots, what)
    assert((h.bright or 1) <= 6, what .. " brightness")
    -- Studio 2026-12-04: an additive (black background) texture at LightEmission 0.4 drew its black square on the ground
    if P.Tex[h.tex].add then assert((h.light or 0.2) == 1, what .. " additive texture needs LightEmission 1") end
    -- an 8x8 flipbook plays its 64 frames once: one big sprite per hit, not a spray
    if P.Tex[h.tex].grid == 8 then assert(h.count == 1, what .. " 8x8 flipbook is a single sprite") end
end
for kind, hits in P.Hits do
    local n = 0
    for i, h in hits do hitOk(h, false, kind .. "#" .. i) n += h.count end
    assert(n <= P.Budget.hitParticles, kind .. " hit particles " .. n)
end
for _, kind in {"thunder", "volcano", "quake"} do assert(P.Hits[kind], "missing hit " .. kind) end
-- mutation strikes
for _, id in MUTATIONS do
    local s = P.Strike[id]
    assert(s, "missing strike " .. id)
    assert(s.seconds > 0 and s.seconds <= P.Budget.strikeSeconds, id .. " strike length")
    assert(s.shake >= 0 and s.shake <= 0.6, id .. " shake (kept gentle)")
    -- Studio 2026-12-04: a brightness 9 / range 24 flash lit the snow and the mist into a white wall; keep the flash a soft glow
    assert(#s.light == 3 and s.light[1] <= 2.5 and s.light[2] <= 14 and s.light[3] > 0, id .. " light")
    local n, last = 0, 0
    for i, h in s.steps do
        hitOk(h, true, id .. "#" .. i)
        n += h.count
        -- near the dino: the pack's low LightEmission, no additive bloom blob over the dino (Studio 2026-12-04)
        if (h.lift or 0) <= 6 then
            if P.Tex[h.tex].add then
                assert((h.bright or 1) <= 1.5, id .. "#" .. i .. " near-dino additive step too bright (bloom blob)")
            else
                assert((h.light or 0.2) <= 0.4 and (h.bright or 1) <= 3, id .. "#" .. i .. " near-dino step too bright (bloom blob)")
            end
        end
        assert((h.delay or 0) >= 0 and (h.delay or 0) + h.life[2] <= s.seconds + 0.5, id .. "#" .. i .. " ends inside the strike")
        last = math.max(last, h.delay or 0)
    end
    assert(n <= P.Budget.strikeParticles, id .. " strike particles " .. n)
    -- the rune circle opens every strike (one shared read for all seven)
    assert(s.steps[1].tex == "magicCircle" and (s.steps[1].delay or 0) == 0, id .. " opens with the rune circle")
end
assert(P.Budget.strikeCooldown >= 2)
assert(P.layout(8) == "Grid8x8" and P.layout(4) == "Grid4x4" and P.layout(2) == "Grid2x2" and P.layout(1) == nil)
assert(P.enabled({WeatherPackFxEnabled = true}) and not P.enabled({}) and not P.enabled(nil))
print("verify_weather_pack: OK")
'''


def script():
    return 'local P=' + module('src/shared/WeatherPackFx.luau') + '\n' + BODY


def scan():
    cfg = (ROOT / 'src/shared/Config.luau').read_text(encoding='utf-8')
    assert re.search(r'\n    WeatherPackFxEnabled = false,', cfg), 'flag must default off'
    main = (ROOT / 'src/client/WeatherVisuals.client.luau').read_text(encoding='utf-8')
    assert 'if require(Shared.WeatherPackFx).enabled(require(Shared.Config)) then' in main, 'pack layer only behind the flag'
    assert main.index('ctx.packHit=') < main.index('local strikesMade=Strikes(ctx)'), 'packHit set before the one-shots are built'
    strikes = (ROOT / 'src/client/WeatherStrikes.luau').read_text(encoding='utf-8')
    quake = (ROOT / 'src/client/WeatherQuake.luau').read_text(encoding='utf-8')
    assert 'if ctx.packHit then ctx.packHit("thunder",bottom) end' in strikes
    assert 'if ctx.packHit then ctx.packHit("volcano",position) end' in strikes
    assert 'if ctx.packHit then ctx.packHit("quake",crack.holder.Position) end' in quake
    # the quake hit sits in the moving (not static / Reduce Motion) branch
    branch = quake[quake.index('if not static then'):]
    assert branch.index('ctx.packHit("quake"') < branch.index('\n            end'), 'quake pack hit only with motion'
    pack = (ROOT / 'src/client/WeatherPack.luau').read_text(encoding='utf-8')
    assert 'Instance.new' not in pack[pack.index('local function hit('):], 'pack hits are pooled'
    strike = (ROOT / 'src/client/MutationStrike.client.luau').read_text(encoding='utf-8')
    assert 'if not P.enabled(Config) then return end' in strike, 'mutation strike only behind the flag'
    assert 'factor <= 0 or not Theme.MotionEnabled' in strike, 'Effects Off and Reduce Motion play nothing'
    assert 'strikeCooldown' in strike and 'Players.LocalPlayer' in strike
    for path in ('src/client/WeatherPack.luau', 'src/client/MutationStrike.client.luau', 'src/client/PackFxKit.luau'):
        text = (ROOT / path).read_text(encoding='utf-8')
        assert not re.search(r'rbxassetid://\d', text), path + ': texture ids live only in Shared/WeatherPackFx'


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--runner', required=True)
    args = parser.parse_args()
    scan()
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'weather_pack.luau'
        path.write_text(script(), encoding='utf-8')
        result = subprocess.run([args.runner, str(path)], capture_output=True, text=True)
        print(result.stdout, end='')
        print(result.stderr, end='')
        raise SystemExit(result.returncode)
