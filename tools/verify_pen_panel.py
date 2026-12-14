#!/usr/bin/env python3
"""BD-1535 (owner 2026-12-14, the shop test v2 PEN PANEL), behind Config.PenPanelEnabled.

Runs the REAL Shared/PenRules panel functions in the pinned Luau runtime and checks:
  * the words ("2/4 Active", "5 stored", Equip / Unequip / Equip Best) and the kid line of every refusal (pen_full = the pen words);
  * panelVisible: the panel is for OFF the island only (|x| and |z| both inside PenRules.IslandHalf = hidden, either outside = shown;
    NaN, nil and strings = hidden), the same test the Pen sign uses;
  * panelRows: the dinos in the pens first, then the stored ones, each best earner first with ties by id; the counts and the earning rate
    are the sums of the SERVER incomes; junk rows (no id, an id over 120 characters, not a table) are dropped; NaN / negative incomes are 0;
    the spots are clamped to the real 4..12;
  * equipBestPlan: random inventories (300 of them): applying the steps in order (every step a SetPenDino call the server would accept)
    ends with the pens holding exactly PenRules.best of the candidates, the pens never hold more than the spots on the way (take out first),
    a pen that is already best gives no steps, no id is invented (every step id is a row the panel was given), at most 2 x MaxPens steps;
  * source guards: PenPanel is built through UiKit with no colour / outline / corner / gradient / font of its own (the tools/verify_ui_kit.py
    rules), sends ONLY SetPenDino(id, inPen) (one InvokeServer, no other remote, no purchase call, no Robux), takes the income from the
    server's list (penIncome), shows only off the island and never over a menu, uses the PenRules plan for Equip Best, is started only behind
    Config.PenPanelEnabled (and CrystalPensEnabled), and the flag ships false and is pinned off in the default profile (on in the playtest one).
The mutants put each defect back and a check must fail. NOT Studio evidence: the pictures need a Studio or phone run.
Usage: python tools/verify_pen_panel.py --runner luau.exe [--no-mutants]"""
from pathlib import Path
import argparse
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
FILES = {
    'rules': 'src/shared/PenRules.luau', 'panel': 'src/client/PenPanel.luau', 'boot': 'src/client/PenPanelStart.client.luau', 'bootmain': 'src/client/Bootstrap.client.luau',
    'service': 'src/server/PenService.luau', 'config': 'src/shared/Config.luau', 'profiles': 'tools/release_profiles.py',
}

BANNED = [
    (r'Color3\.(fromRGB|fromHex|new|fromHSV)\s*\(', 'a colour literal'),
    (r'Instance\.new\(\s*"(UIStroke|UICorner|UIGradient)"\s*\)', 'an outline / corner / gradient of its own'),
    (r'Enum\.Font\.', 'a font of its own'),
    (r'Font\.new\s*\(', 'a font of its own'),
    (r'TextStrokeTransparency', 'the old text stroke'),
    (r'UDim\.new\(\s*0\.5\s*,\s*0\s*\)', 'a pill corner'),
    (r'Theme\.decorate', 'Theme.decorate'),
    (r'\.(BackgroundColor3|TextColor3|ImageColor3|BorderColor3)\s*=', 'a colour set by hand'),
]

LUAU = r'''
local fails = {}
local function check(ok, what) if not ok then table.insert(fails, what) end end
local R = require("PenRules")

check(R.activeText(2, 4) == "2/4 Active" and R.activeText(0, 12) == "0/12 Active" and R.activeText(-3, 4.9) == "0/4 Active", "active words")
check(R.storedText(5) == "5 stored" and R.storedText(-1) == "0 stored", "stored words")
check(R.PanelWords.Equip == "Equip" and R.PanelWords.Unequip == "Unequip" and R.PanelWords.Best == "Equip Best", "button words")
check(R.statusText("pen_full") == R.PenFullText and R.statusText("rate_limited") == R.PanelWords.Busy and R.statusText("not_owned") == R.PanelWords.Failed and R.statusText(nil) == R.PanelWords.Failed, "refusal words")

-- the panel is for off the island
check(R.panelVisible(0, 0) == false and R.panelVisible(300, -300) == false and R.panelVisible(R.IslandHalf, R.IslandHalf) == false, "on the island: hidden")
check(R.panelVisible(0, 750) == true and R.panelVisible(-500, 0) == true and R.panelVisible(R.IslandHalf + 1, 0) == true and R.panelVisible(0, -R.IslandHalf - 1) == true, "off the island: shown")
check(R.panelVisible(nil, 0) == false and R.panelVisible(0, "z") == false and R.panelVisible(0 / 0, 750) == false and R.panelVisible(0, 0 / 0) == false, "odd positions: hidden")
for i, s in R.PlotSpots do check(R.panelVisible(s.x, 580 + s.dz) == true, "the home plot " .. i .. " shows the panel") end

-- panelRows
local view = R.panelRows({
    {id = "c", income = 5, inPen = false}, {id = "a", income = 5, inPen = false}, {id = "b", income = 30, inPen = false},
    {id = "x", income = 2, inPen = true}, {id = "w", income = 12, inPen = true},
    "junk", {income = 3}, {id = "", income = 1}, {id = string.rep("z", 121), income = 9},
    {id = "n", income = 0 / 0, inPen = false}, {id = "neg", income = -4, inPen = true}, {id = "str", income = "9"},
}, nil)
local ids = {}
for _, r in view.rows do table.insert(ids, r.id) end
check(table.concat(ids, ",") == "w,x,neg,b,a,c,n,str", "rows: pens first (best first), then stored (best first, ties by id): " .. table.concat(ids, ","))
check(view.active == 3 and view.stored == 5 and view.rate == 14 and view.spots == 4, "rows: counts and the earning rate are sums of the server incomes")
check(R.panelRows({}, 99).spots == 12 and R.panelRows({}, 1).spots == 4 and R.panelRows(nil, nil).spots == 4 and R.panelRows("x", 6).spots == 6, "spots clamped to 4 .. 12")
check(#R.panelRows(nil, 4).rows == 0 and R.panelRows(nil, 4).rate == 0, "no dinos: no rows")
check(view.rows[3].income == 0 and view.rows[7].income == 0, "NaN / negative incomes read 0")

-- equipBestPlan: a random walk of inventories
local seed = 12345
local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648 return seed % n end
for round = 1, 300 do
    local spots = 4 + rnd(9)
    local count = rnd(40)
    local dinos, inPen, active = {}, 0, {}
    for i = 1, count do
        local id = string.format("d:%d", i)
        local pen = inPen < spots and rnd(3) == 0
        if pen then inPen += 1 active[id] = true end
        table.insert(dinos, {id = id, income = rnd(8) * rnd(8), inPen = pen})
    end
    local steps = R.equipBestPlan(dinos, spots)
    check(#steps <= 2 * R.MaxPens, "plan size")
    local known = {}
    for _, d in dinos do known[d.id] = d end
    local now, n, peak = table.clone(active), inPen, inPen
    local seen = {}
    for _, step in steps do
        check(known[step.id] ~= nil and type(step.inPen) == "boolean", "no invented ids")
        check(not seen[step.id], "an id twice in one plan")
        seen[step.id] = true
        if step.inPen then
            check(now[step.id] == nil, "put in a dino that is already in")
            now[step.id] = true n += 1
        else
            check(now[step.id] == true, "took out a dino that is not in")
            now[step.id] = nil n -= 1
        end
        peak = math.max(peak, n)
        check(n <= spots, "the pens never hold more than the spots on the way")
    end
    local cands = {}
    for _, d in dinos do table.insert(cands, {id = d.id, income = d.income}) end
    local want = {}
    for _, id in R.best(cands, spots) do want[id] = true end
    local same = true
    for id in want do if now[id] ~= true then same = false end end
    for id in now do if want[id] ~= true then same = false end end
    check(same, "after the plan the pens hold exactly the best (round " .. round .. ")")
    if #steps == 0 then
        local alreadyBest = true
        for id in want do if active[id] ~= true then alreadyBest = false end end
        for id in active do if want[id] ~= true then alreadyBest = false end end
        check(alreadyBest, "an empty plan only when the pens already hold the best")
    end
end
check(#R.equipBestPlan(nil, 4) == 0 and #R.equipBestPlan("x", 4) == 0 and #R.equipBestPlan({{id = "a", income = 1, inPen = true}}, 4) == 0, "best already / no dinos = no steps")
local swap = R.equipBestPlan({{id = "a1", income = 1, inPen = true}, {id = "a2", income = 1, inPen = true}, {id = "a3", income = 1, inPen = true},
    {id = "a4", income = 1, inPen = true}, {id = "b", income = 30, inPen = false}}, 4)
check(#swap == 2 and swap[1].id == "a4" and swap[1].inPen == false and swap[2].id == "b" and swap[2].inPen == true, "a full pen: take the weakest out first, then put the best in")
local room = R.equipBestPlan({{id = "a", income = 1, inPen = true}, {id = "b", income = 30, inPen = false}}, 4)
check(#room == 1 and room[1].id == "b" and room[1].inPen == true, "free room: just put the stored one in")

if #fails > 0 then print("FAIL " .. table.concat(fails, "; ")) else print("OK") end
'''


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


def run(runner, texts):
    shim = [
        'local loaders, cache = {}, {}',
        'local function require(name) if cache[name] == nil then cache[name] = loaders[name]() end return cache[name] end',
        'loaders["PenRules"] = function()\n%s\nend' % texts['rules'].replace('--!strict', ''),
    ]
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
    panel = t['panel']
    code = code_only(panel)
    for pattern, why in BANNED:
        for m in re.finditer(pattern, code):
            problems.append('PenPanel:%d: %s (%s)' % (code.count('\n', 0, m.start()) + 1, why, m.group(0)))
    if 'require(Shared:WaitForChild("UiKit"))' not in panel:
        problems.append('PenPanel does not build through Shared/UiKit')
    if code.count('InvokeServer(') != 1 or 'InvokeServer(id, inPen)' not in code:
        problems.append('PenPanel sends exactly one request: SetPenDino(id, inPen)')
    if code.count('FindFirstChild("SetPenDino")') != 1 or re.findall(r'FindFirstChild\("(?!BeDinoRemotes|SetPenDino|BeDinoUI|HumanoidRootPart)', code):
        problems.append('PenPanel knows no other remote than SetPenDino')
    for banned in ('FireServer', 'RemoteEvent', 'MarketplaceService', 'PromptProductPurchase', 'PromptPurchase', 'Robux', 'crystals ='):
        if banned in code:
            problems.append('PenPanel: nothing that spends or pays: ' + banned)
    if 'penIncome' not in code or 'Pen.rateText(' not in code:
        problems.append('PenPanel shows the SERVER income (penIncome through PenRules.rateText)')
    if 'Pen.panelVisible(root.Position.X, root.Position.Z)' not in code:
        problems.append('PenPanel shows only off the island (PenRules.panelVisible)')
    if 'if MenuManager.screen() ~= "" then return false end' not in code:
        problems.append('PenPanel never shows over a menu')
    if 'Pen.equipBestPlan(dinoRows(), spots())' not in code or 'pressOne(r.id, not r.inPen)' not in code:
        problems.append('PenPanel: Equip Best is the PenRules plan, Equip / Unequip flip the row')
    if 'if Config.PenPanelEnabled ~= true or Config.CrystalPensEnabled ~= true then return end' not in code:
        problems.append('PenPanel.start returns at once without both flags')
    if 'local body = if touch then 19 else 16' not in code or 'local small = if touch then 19 else 14' not in code:
        problems.append('PenPanel text floors: 19 px on touch, 14 px on desktop (docs/114 s4.4)')
    if len(re.findall(r'^    PenPanelEnabled = false,', t['config'], re.M)) != 1:
        problems.append('Config.PenPanelEnabled must ship false exactly once')
    if '_flag_off("PenPanelEnabled",' not in t['profiles'] or 'Rule("PenPanelEnabled", "set", True' not in t['profiles']:
        problems.append('release_profiles.py: PenPanelEnabled pinned off by default, on in the playtest profile')
    boot = code_only(t['boot'])
    if 'if Config.PenPanelEnabled ~= true or Config.CrystalPensEnabled ~= true then return end' not in boot or \
            boot.index('then return end') > boot.index('require(script.Parent:WaitForChild("PenPanel"))') or 'pcall(function() return require(script.Parent:WaitForChild("PenPanel")) end)' not in boot:
        problems.append('PenPanelStart.client requires PenPanel only after the two flag tests, inside a pcall')
    if 'PenPanel' in code_only(t['bootmain']):
        problems.append('Bootstrap.client is at its size ceiling: it must not know the pen panel (PenPanelStart.client starts it)')
    svc = code_only(t['service'])
    if 'if Config.PenPanelEnabled == true then PrivateState.set(player, "PenSpots", view.spots) end' not in svc:
        problems.append('PenService publishes PenSpots only with the flag')
    return problems


def evaluate(runner, texts):
    return run(runner, texts), guards(texts)


MUTANTS = [
    ('panel shown on the island', 'rules', 'return not (math.abs(x) <= R.IslandHalf and math.abs(z) <= R.IslandHalf)', 'return true'),
    ('rows not sorted', 'rules', 'table.sort(active, order)\n    table.sort(stored, order)', ''),
    ('rate not summed', 'rules', 'for _, row in active do table.insert(rows, row) rate += row.income end', 'for _, row in active do table.insert(rows, row) end'),
    ('income taken from the client as is', 'rules', 'row.income = income\n', ''),
    ('spots not clamped', 'rules', 'local cap = R.spots(spots)\n    local active, stored = {}, {}', 'local cap = spots\n    local active, stored = {}, {}'),
    ('plan puts in before taking out', 'rules', 'for _, id in outs do table.insert(steps, {id = id, inPen = false}) end\n    for _, id in want do if not active[id] then table.insert(steps, {id = id, inPen = true}) end end',
     'for _, id in want do if not active[id] then table.insert(steps, {id = id, inPen = true}) end end\n    for _, id in outs do table.insert(steps, {id = id, inPen = false}) end'),
    ('plan never takes out', 'rules', 'for id in active do if not wanted[id] then table.insert(outs, id) end end', ''),
    ('pen_full words lost', 'rules', 'if status == "pen_full" then return R.PenFullText end', ''),
    ('a colour literal', 'panel', 'local M = {}', 'local M = {}\nlocal bad = Color3.fromRGB(1, 2, 3)'),
    ('a second remote', 'panel', 'local function reload()', 'local function sneaky() ReplicatedStorage.BeDinoRemotes.Other:FireServer(1) end\nlocal function reload()'),
    ('the panel buys', 'panel', 'local function reload()', 'local function sneaky() game:GetService("MarketplaceService"):PromptProductPurchase(player, 1) end\nlocal function reload()'),
    ('panel ignores the island', 'panel', 'return Pen.panelVisible(root.Position.X, root.Position.Z)', 'return true'),
    ('panel over a menu', 'panel', 'if MenuManager.screen() ~= "" then return false end', ''),
    ('start without the flag', 'panel', 'if Config.PenPanelEnabled ~= true or Config.CrystalPensEnabled ~= true then return end', ''),
    ('client computes income', 'panel', 'income = if typeof(d.penIncome) == "number" then d.penIncome else 0', 'income = 99'),
    ('starter without the flag', 'boot', 'if Config.PenPanelEnabled ~= true or Config.CrystalPensEnabled ~= true then return end', ''),
    ('starter requires the panel unguarded', 'boot', 'local ok, panel = pcall(function() return require(script.Parent:WaitForChild("PenPanel")) end)', 'local panel = require(script.Parent:WaitForChild("PenPanel")) local ok = true'),
    ('bootstrap knows the panel', 'bootmain', 'if RunService:IsStudio() then require(script.Parent.ScreenTour)', 'if Config.PenPanelEnabled then require(script.Parent.PenPanel) end if RunService:IsStudio() then require(script.Parent.ScreenTour)'),
    ('flag ships on', 'config', '    PenPanelEnabled = false,', '    PenPanelEnabled = true,'),
    ('spots attribute without the flag', 'service', 'if Config.PenPanelEnabled == true then PrivateState.set(player, "PenSpots", view.spots) end', 'PrivateState.set(player, "PenSpots", view.spots)'),
]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--runner', required=True)
    parser.add_argument('--no-mutants', action='store_true')
    args = parser.parse_args()
    texts = {key: read(path) for key, path in FILES.items()}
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
    print('pen panel: rules and source guards OK')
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
        print('pen panel: %d mutants all caught' % len(MUTANTS))
    return 0


if __name__ == '__main__':
    sys.exit(main())
