#!/usr/bin/env python3
"""BD-1534: the Quests window and HUD button (Config.QuestsV2Enabled) and the kit window fit band (Config.CardsV2Enabled).

Runs the REAL Shared/QuestsRules in the pinned Luau runtime and checks:
  * the quests come from the SERVER view (the game's real objectives): at most five, the tutorial task first, then daily, short and carried
    goals; claimed rows stay as "Done!"; bad input = no rows; progress is capped at the goal; the reward is the view's own number (never made up);
  * the HUD button: "done/total" (0/5 before the server answers), the fraction, the red "!" ONLY while something can be claimed;
  * the "finish all" row: progress of the claimed rows, no reward; the row buttons (Claim! / ... / Done!); the reset clock words (soonest group,
    short words, never "5m 0s");
  * the fit band: top bar to hotbar with a 10 px gap, a minimum, a window inside the band is KEPT, a scrolling window keeps its width and only gets
    shorter, the others are laid out again; checked over a grid of heights and tops that the result always sits inside the band;
  * source guards: both flags ship false; KitWindow fits only with Config.CardsV2Enabled and a scrolling window keeps its width; QuestsButton.mount(parent)
    keeps the API HudV3 calls and starts nothing with the flag off; the Quests window talks only to ObjectiveAction (view / claim with a token) and
    uses the UI kit only (no colour, outline, corner or font of its own); the old Tasks pill hides only under HUD v3 + QuestsV2; no Robux, no random.
The mutants put each defect back and a check must fail. NOT Studio or phone evidence.
Usage: python tools/verify_quests_v2.py --runner luau.exe [--no-mutants]"""
from pathlib import Path
import argparse
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
FILES = {
    'rules': 'src/shared/QuestsRules.luau', 'window': 'src/client/QuestsWindow.luau', 'button': 'src/client/QuestsButton.luau',
    'kitwindow': 'src/client/KitWindow.luau', 'objectives': 'src/client/ObjectivesPanel.luau', 'config': 'src/shared/Config.luau',
    'profiles': 'tools/release_profiles.py',
}


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


LUAU = r'''
local fails = {}
local function check(ok, what) if not ok then table.insert(fails, what) end end
local Q = require("QuestsRules")
local function task(id, goal, progress, crystals, extra)
    local t = {id = id, name = "Name " .. id, goal = goal, progress = progress, reward = {crystals = crystals, xp = 5}}
    for k, v in extra or {} do t[k] = v end
    return t
end
local view = {
    tutorial = task("T1", 10, 4, 10),
    daily = {task("D1", 60, 60, 50, {done = true}), task("D2", 3, 3, 40, {claimed = true}), task("D3", 3, 1, 30)},
    short = {task("S1", 10, 5, 15), task("S2", 40, 0, 10), task("S3", 1, 0, 15)},
    carry = {}, dailyResetsIn = 7200, shortResetsIn = 600,
}
local rows = Q.rows(view)
check(#rows == 5 and Q.Max == 5, "at most five quests")
check(rows[1].id == "T1" and rows[1].group == "tutorial" and rows[2].id == "D1" and rows[3].id == "D2" and rows[4].id == "D3" and rows[5].id == "S1", "tutorial first, then daily, short")
check(rows[2].claimable and rows[2].state == "claim" and not rows[2].claimed, "D1 can be claimed")
check(rows[3].claimed and rows[3].state == "done" and not rows[3].claimable and rows[3].progress == 3 and rows[3].fraction == 1, "D2 is claimed: stays as Done!")
check(rows[4].state == "open" and not rows[4].claimable and math.abs(rows[4].fraction - 1 / 3) < 1e-9, "D3 is open at 1/3")
check(rows[2].crystals == 50 and rows[1].crystals == 10 and Q.reward(rows[2]) == "+50" and rows[2].xp == 5, "the reward is the view's own number")
check(Q.count(rows[4]) == "1/3" and Q.count(rows[2]) == "60/60", "count words")
check(#Q.rows(nil) == 0 and #Q.rows("x") == 0 and #Q.rows({}) == 0 and #Q.rows({daily = "x", short = {1, "y", {id = 5}}}) == 0, "bad input = no rows")
local capped = Q.rows({daily = {task("D1", 3, 99, 5), task("D2", 2, -4, 5), {id = "D3"}}})
check(capped[1].progress == 3 and capped[1].claimable and capped[2].progress == 0 and capped[3].goal == 1 and capped[3].crystals == 0, "progress capped, odd numbers safe")
local dup = Q.rows({tutorial = task("X", 1, 0, 1), daily = {task("X", 1, 0, 1)}})
check(#dup == 1, "the same id only once")
local many = Q.rows({daily = {task("a", 1, 0, 1), task("b", 1, 0, 1), task("c", 1, 0, 1)}, short = {task("d", 1, 0, 1), task("e", 1, 0, 1), task("f", 1, 0, 1)}})
check(#many == 5, "six goals show five")
-- the HUD button
local s = Q.summary(rows)
check(s.done == 2 and s.total == 5 and s.claimable == 1 and s.badge == true and s.words == "2/5" and math.abs(s.fraction - 0.4) < 1e-9, "summary 2/5 with a badge")
local none = Q.summary(Q.rows(nil))
check(none.words == "0/5" and none.badge == false and none.fraction == 0 and none.total == 5, "before the server answers: 0/5, no badge")
local allClaimed = Q.rows({daily = {task("a", 1, 1, 5, {claimed = true}), task("b", 1, 1, 5, {claimed = true})}})
local sa = Q.summary(allClaimed)
check(sa.badge == false and sa.words == "2/2" and sa.fraction == 1, "all claimed: no badge, 2/2")
local open = Q.summary(Q.rows({daily = {task("a", 3, 1, 5)}}))
check(open.badge == false and open.words == "0/1", "nothing to claim: no badge")
-- the finish-all row
local b = Q.bonus(rows)
check(b.have == 1 and b.goal == 5 and not b.complete and b.words == "Finish all 5" and b.count == "1/5" and b.fraction == 0.2, "finish all: 1/5")
local bc = Q.bonus(allClaimed)
check(bc.complete and bc.words == "All done!" and bc.fraction == 1, "finish all: complete")
check(not Q.bonus(Q.rows(nil)).complete and Q.bonus(Q.rows(nil)).goal == 5, "finish all: nothing yet")
check(next(b) ~= nil and b.crystals == nil and b.reward == nil, "the finish-all row has no reward of its own")
-- row buttons
check(Q.button(rows[2], false).word == "Claim!" and Q.button(rows[2], false).ready, "Claim! when done")
check(Q.button(rows[2], true).word == "..." and not Q.button(rows[2], true).ready, "... while the claim is out")
check(Q.button(rows[3], false).word == "Done!" and not Q.button(rows[3], false).ready, "Done! when paid")
check(Q.button(rows[4], false).word == "Claim!" and not Q.button(rows[4], false).ready, "grey Claim! while open")
-- the clock
check(Q.resetSeconds(view, rows) == 600, "the soonest clock of the rows shown")
check(Q.resetSeconds(view, {rows[1]}) == nil, "the tutorial has no clock")
check(Q.resetSeconds(view, {rows[2]}) == 7200 and Q.resetSeconds(nil, rows) == nil, "daily clock; no view")
check(Q.resetWords(30) == "New soon" and Q.resetWords(61) == "New in 2 min" and Q.resetWords(3000) == "New in 50 min", "clock words")
check(Q.resetWords(3600) == "New in 60 min" or Q.resetWords(3600) == "New in 1 h", "an hour")
check(Q.resetWords(5400) == "New in 2 h" and Q.resetWords(7200) == "New in 2 h" and Q.resetWords(nil) == "" and Q.resetWords("x") == "", "hours, nothing")
for _, secs in {61, 119, 600, 3599, 3601, 86399} do check(not string.find(Q.resetWords(secs), "%d+m %d+s"), "never 5m 0s") end
-- the fit band
local band = Q.fitBand(764, 0, 614)
check(band.y == 60 and band.h == 544, "band: 60 px top bar to the hotbar minus the 10 px gap: " .. band.y .. "/" .. band.h)
check(Q.fitBand(764, 36, 614).y == 24, "an inset above the gui takes off the top bar")
check(Q.fitBand(720, 0, nil).h == 650, "no hotbar: down to the screen bottom minus the gap")
check(Q.fitBand(720, 0, 5000).h == 650, "a hotbar below the screen reads as none")
check(Q.fitBand(720, 0, 100).h == 200, "never under the minimum band")
check(Q.hotbarTop({{y = 620, h = 60}, {y = 614, h = 60}, {y = 0, h = 0}}) == 614 and Q.hotbarTop({}) == nil, "hotbar top")
local keep = Q.fitPlan({x = 100, y = 70, w = 500, h = 500}, band, false)
check(keep.mode == "keep" and keep.y == 70 and keep.h == 500, "a window in the band is kept")
local shop = Q.fitPlan({x = 100, y = 20, w = 977, h = 640}, band, true)
check(shop.mode == "shorten" and shop.h == 544 and shop.y == 60, "a scrolling window gets shorter")
local other = Q.fitPlan({x = 100, y = 20, w = 977, h = 640}, band, false)
check(other.mode == "relayout" and other.h == 544 and other.y == 60, "another window is laid out again for the band")
local low = Q.fitPlan({x = 100, y = 500, w = 400, h = 200}, band, true)
check(low.mode == "shorten" and low.h == 200 and low.y == 232, "a short window below the band is centred in it")
local inside = true
for h = 100, 1000, 50 do
    for y = 0, 700, 50 do
        for _, scroll in {true, false} do
            local p = Q.fitPlan({x = 0, y = y, w = 600, h = h}, band, scroll)
            if p.y < band.y or p.y + p.h > band.y + band.h then inside = false end
            if p.mode == "keep" and (p.y ~= y or p.h ~= h) then inside = false end
            if p.mode == "shorten" and (not scroll or p.h > h) then inside = false end
        end
    end
end
check(inside, "every plan ends inside the band; a scrolling window is never taller than it was")
if #fails > 0 then print("FAIL " .. table.concat(fails, "; ")) else print("OK") end
'''


def run(runner, texts):
    shim = [
        'local loaders, cache = {}, {}',
        'local function require(name) if cache[name] == nil then cache[name] = loaders[name]() end return cache[name] end',
        'loaders["QuestsRules"] = function()\n%s\nend' % texts['rules'].replace('--!strict', ''),
    ]
    source = '\n'.join(shim) + '\n' + LUAU
    with tempfile.NamedTemporaryFile('w', suffix='.luau', delete=False, encoding='utf-8') as handle:
        handle.write(source)
        path = handle.name
    result = subprocess.run([runner, path], capture_output=True, text=True, timeout=60)
    Path(path).unlink(missing_ok=True)
    out = (result.stdout + result.stderr).strip()
    return out.splitlines()[-1] if out else 'FAIL no output'


def code_of(text):
    return '\n'.join(line.split('--', 1)[0] for line in text.splitlines())


def guards(t):
    problems = []
    for flag in ('QuestsV2Enabled', 'CardsV2Enabled', 'IndexScrollEnabled'):
        if len(re.findall(r'^    ' + flag + r' = false,', t['config'], re.M)) != 1:
            problems.append('Config.%s must ship false exactly once' % flag)
    for needle in ('_flag_off("QuestsV2Enabled",', 'Rule("QuestsV2Enabled", "set", True,'):
        if needle not in t['profiles']:
            problems.append('release_profiles.py is missing ' + needle)
    kw = t['kitwindow']
    if 'if (Config :: any).CardsV2Enabled == true then\n        local band = Fit.fitBand(size.Y, inset, hotbarTop(gui))' not in kw:
        problems.append('KitWindow fits the band only with Config.CardsV2Enabled')
    if 'lay.window = {x = lay.window.x, y = plan.y, w = lay.window.w, h = plan.h}' not in kw:
        problems.append('a scrolling window keeps its natural width (only y and h change)')
    if 'lay = spec.layout(size.X, band.h, #spec.cards, 0)' not in kw or 'Fit.fitPlan(lay.window, band, spec.scrolls == true)' not in kw:
        problems.append('KitWindow must use QuestsRules.fitPlan and lay the other windows out again for the band')
    # the HUD button API HudV3 calls
    btn = t['button']
    if 'function M.mount(parent: GuiObject): TextButton' not in btn:
        problems.append('QuestsButton.mount(parent) is the API the HUD calls')
    flag_at, require_at = btn.find('QuestsV2Enabled ~= true then'), btn.find('require(script.Parent:WaitForChild("QuestsWindow"))')
    if flag_at < 0 or require_at < 0 or flag_at > require_at or 'b.Visible = false' not in btn:
        problems.append('QuestsButton with the flag off must start nothing (the window is required after the flag check)')
    if 'badge.Visible = s.badge' not in btn:
        problems.append('the "!" follows the summary badge only')
    # the window: real data only, kit only
    win = t['window']
    wc = code_of(win)
    for needle in ('"ObjectiveAction"', 'action = "view"', 'action = "claim", id = id, token = token'):
        if needle not in win:
            problems.append('QuestsWindow must use the ObjectiveAction remote: ' + needle)
    if 'require(Shared:WaitForChild("UiKit"))' not in win or 'require(Shared:WaitForChild("UiKit"))' not in btn:
        problems.append('the Quests files build through Shared/UiKit')
    banned = [(r'Color3\.(fromRGB|fromHex|new|fromHSV)\s*\(', 'a colour literal'), (r'Instance\.new\(\s*"(UIStroke|UICorner|UIGradient)"\s*\)', 'an outline / corner / gradient of its own'),
              (r'Enum\.Font\.', 'a font of its own'), (r'Font\.new\s*\(', 'a font of its own'), (r'TextStrokeTransparency', 'the old text stroke'),
              (r'Theme\.decorate', 'Theme.decorate'), (r'\.(BackgroundColor3|TextColor3|ImageColor3|BorderColor3)\s*=', 'a colour set by hand')]
    for name, text in (('QuestsWindow', wc), ('QuestsButton', code_of(btn))):
        for pattern, why in banned:
            if re.search(pattern, text):
                problems.append('%s has %s (UI kit rule)' % (name, why))
    for name, text in (('QuestsWindow', wc), ('QuestsButton', code_of(btn)), ('QuestsRules', code_of(t['rules']))):
        for word in ('Robux', 'MarketplaceService', 'ProductId', 'PromptPurchase', 'math.random', 'Random.new'):
            if word in text:
                problems.append('no paid line, no random item: %s in %s' % (word, name))
    if re.search(r'crystals\s*=\s*\d', code_of(t['rules'])):
        problems.append('QuestsRules must not make up a reward')
    # the old pill hides only with HUD v3 + QuestsV2
    ob = t['objectives']
    if 'local questsV2: boolean = Hud3 ~= nil and (require(Shared:WaitForChild("Config")) :: any).QuestsV2Enabled == true' not in ob or 'root.Visible = visible and not questsV2' not in ob:
        problems.append('the Tasks pill hides only with HUD v3 and Config.QuestsV2Enabled')
    return problems


MUTANTS = {
    'claimed rows dropped': ('rules', '    local claimed = raw.claimed == true\n', '    local claimed = false\n'),
    'badge always on': ('rules', 'badge = claimable > 0,', 'badge = true,'),
    'progress not capped': ('rules', 'local progress = math.min(whole(raw.progress), goal)', 'local progress = whole(raw.progress)'),
    'more than five rows': ('rules', 'if #out >= M.Max or', 'if #out >= 99 or'),
    'claimed not counted': ('rules', '        if r.claimed or r.claimable then done += 1 end\n', '        if r.claimable then done += 1 end\n'),
    'the finish-all row pays': ('rules', 'local complete = #rows > 0 and have >= #rows', 'local complete = #rows > 0 and have >= #rows\n    local crystals = 100'),
    'a made-up reward': ('rules', 'crystals = whole(reward.crystals)', 'crystals = 25'),
    'no gap': ('rules', 'M.Fit = {TopBar = 60, Gap = 10, MinBand = 200}', 'M.Fit = {TopBar = 60, Gap = 0, MinBand = 200}'),
    'no minimum band': ('rules', 'M.Fit = {TopBar = 60, Gap = 10, MinBand = 200}', 'M.Fit = {TopBar = 60, Gap = 10, MinBand = 0}'),
    'every window kept': ('rules', 'if win.y >= band.y and win.y + win.h <= band.y + band.h then', 'if true then'),
    'scrolling windows laid out again': ('rules', '    if scrolls then\n', '    if false then\n'),
    'clock in seconds': ('rules', 'return "New in " .. tostring(minutes) .. " min"', 'return "New in " .. tostring(minutes) .. "m 0s"'),
    'fit without the flag': ('kitwindow', 'if (Config :: any).CardsV2Enabled == true then\n        local band', 'if true then\n        local band'),
    'a scrolling window shrinks in width': ('kitwindow', 'w = lay.window.w, h = plan.h}', 'w = plan.h, h = plan.h}'),
    'the button starts with the flag off': ('button', 'if (Config :: any).QuestsV2Enabled ~= true then', 'if false then'),
    'the old pill always hidden': ('objectives', 'root.Visible = visible and not questsV2', 'root.Visible = false'),
    'a colour of its own': ('window', 'local ROLE =', 'local OWN = Color3.fromRGB(1, 2, 3)\nlocal ROLE ='),
    'a wrong remote': ('window', 'folder:FindFirstChild("ObjectiveAction")', 'folder:FindFirstChild("SomethingElse")'),
}
RUN_SIDES = ('rules',)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--runner', required=True)
    parser.add_argument('--no-mutants', action='store_true')
    args = parser.parse_args()
    texts = {k: read(v) for k, v in FILES.items()}
    out = run(args.runner, texts)
    problems = guards(texts)
    if out != 'OK' or problems:
        print('verify_quests_v2 FAILED:', out, problems)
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
            print('verify_quests_v2 FAILED: mutants survived:', survived)
            return 1
        print('verify_quests_v2: %d mutants killed' % len(MUTANTS))
    print('verify_quests_v2 OK: real quests only, button bar and badge, finish-all row, clock words, window fit band, flag off = today, kit-only code')
    return 0


if __name__ == '__main__':
    sys.exit(main())
