--!strict
-- BD-1430 (docs/266 slice 1, OWNER 2026-12-10 "you dont gain crystals from runs, but you can put your dinos into a pen. they earn crystals
-- over time"): the PURE rules of the crystal pens. No Roblox APIs and no requires: plain numbers and tables only, so tools/verify_pens.py runs
-- this same file in the pinned Luau runner and drives every branch. Glue: server/ProfilePens (the stored transactions), server/PenService (the
-- home plot; BD-1442 credits by itself once a minute), client/PenIncomeFx (the green "+N" pops). Everything is behind Config.CrystalPensEnabled.
-- Every number here is PROVISIONAL (docs/266 s5, LEAD); slice 5 retunes them from playtest telemetry.
--
-- Stored (additive, docs/266 s8): profile.pens = {identity instance ids} (at most MaxPens) and profile.penClaimAt = server os.time() of the
-- last credit. Income accrues on the server clock from penClaimAt; a collect credits floor(rate x elapsed / 60) and moves penClaimAt forward
-- by exactly the seconds it paid for, in ONE transaction, so a replay, a reconnect or a second server pays nothing twice.
local R = {}

R.StartPens = 4 -- docs/266 s4: start with 4 pens
R.MaxPens = 12 -- docs/266 s4: up to 12 (spots 5-12 are slice 3)
-- docs/266 s6 / s6.1 B (LEAD 2026-12-11): the price of each extra pen spot in crystals (spot number -> price). Stored additive profile.penSpots
-- (StartPens when missing); bought with crystals only, never Robux.
R.SpotPrices = {[5] = 100, [6] = 400, [7] = 1200, [8] = 2500, [9] = 5000, [10] = 9000, [11] = 15000, [12] = 25000}
-- The player's spots from the stored value (missing / odd shapes = StartPens; never below StartPens or above MaxPens).
function R.spots(value: any): number
    if type(value) ~= "number" or value ~= value then return R.StartPens end
    return math.clamp(math.floor(value), R.StartPens, R.MaxPens)
end
-- The price of the next spot, nil at MaxPens.
function R.nextSpotPrice(spots: number, curveV2: any?): number?
    local price = R.SpotPrices[spots + 1]
    return if price and curveV2 == true then price * 30 else price
end
function R.spotPriceText(price: number): string -- the prompt's object line
    return string.format("%d crystals", math.max(0, math.floor(price)))
end
-- BD-1548 (OWNER 2026-12-14, Ride a Dino shots 13 + 14 and his own shots): the "Upgrade Pen" sign at the gate. The level is how many dinos
-- the pen holds ("Level 4 > Level 5"); the price bar is lime when you can pay (+ a bobbing red "!" over the sign, owner only), RED when you
-- cannot (his shot; this replaces docs/266 s6.1 B "never red" for the price bar only), gold "MAX" at MaxPens. A crystal stands where the
-- reference has "$".
function R.levelText(spots: number): string
    if spots >= R.MaxPens then return string.format("Level %d", R.MaxPens) end
    return string.format("Level %d > Level %d", spots, spots + 1) -- kidtext-ok: the owner's Ride a Dino reference reads "Level 7 > Level 8"
end
-- Short numbers like the reference: 12, 950, 1.5K, 2M (never "0.0").
function R.shortNumber(n: number): string
    n = math.max(0, math.floor(n))
    local s = if n >= 1e6 then string.format("%.1fM", n / 1e6) elseif n >= 1e3 then string.format("%.1fK", n / 1e3) else tostring(n)
    return (string.gsub(s, "%.0([KM])$", "%1"))
end
-- The rate under the owner's name over the pen (the game counts per minute, like every other pen number).
function R.rateShortText(perMinute: number, curveV2: any?): string
    if curveV2 == true then
        local n = math.max(0, perMinute / 60)
        if n >= 1000 then return R.shortNumber(n) .. "/s" end
        return (string.gsub(string.format("%.1f", n), "%.0$", "")) .. "/s"
    end
    return R.shortNumber(perMinute) .. "/min"
end
-- "buy" | "locked" | "max" from the next price (nil at MaxPens) and the crystals the player has.
function R.signState(price: number?, crystals: number): string
    if price == nil then return "max" end
    return if crystals >= price then "buy" else "locked"
end
R.StarterGift = 50 -- docs/266 s6.1 A (LEAD 2026-12-11): paid ONCE per profile (stored penStarterPaid) by the first pen transaction with a dino in the pens
R.MaxAccrueSeconds = 4 * 3600 -- docs/266 s5.5 (LEAD, PROVISIONAL): pens keep earning up to 4 hours while nobody collects

-- Home pens in the homes room behind the hub (BD-1437; OWNER 2026-12-10 "Yes, room A"; CaveHubLayout.Homes): local cave coordinates (x, dz from
-- CaveHubLayout.CenterZ). One big pen per player in join order (Steal-an-Egg reference: one 44 x 32 fenced pen, the dinos inside), 2 x 2 with
-- the walkway between the rows (dz 184..204). Pen-local: the gate (a 10 stud gap) is on the local -Z side, facing the walkway; the sign stands
-- behind the pen on the local +Z side, facing the walkway across the pen. yaw follows CFrame.Angles(0, yaw, 0) (yaw 0 faces -Z).
R.PlotSpots = {
    {x = -27, dz = 168, yaw = math.pi}, -- front row, west
    {x = 27, dz = 168, yaw = math.pi}, -- front row, east
    {x = -27, dz = 220, yaw = 0}, -- back row, west
    {x = 27, dz = 220, yaw = 0}, -- back row, east
}
R.Pen = {halfX = 22, halfZ = 16, gate = 10, postEvery = 6, signZ = 17.4, signPostHeight = 16.6, -- pen-local studs
    -- BD-1548: the owner label over the back fence (height, billboard studs) and the Upgrade Pen sign by the gate (x, centre height, studs
    -- out from the gate side, board size)
    labelY = 11, labelSize = {10, 8.4}, upgradeSign = {x = 9, y = 4.6, out = 2.5, w = 6, h = 4.5}}
-- OWNER 2026-12-10: "pens should not be on main island". The island play area is the square inside its boundary walls (Arena, +-418 studs);
-- a pen box (centre, half sizes in world studs) may never overlap it. PenService skips any spot that fails this; verify_pens checks every spot.
R.IslandHalf = 420
function R.offIsland(cx: number, cz: number, halfX: number, halfZ: number): boolean
    return math.abs(cx) - halfX > R.IslandHalf or math.abs(cz) - halfZ > R.IslandHalf
end
R.PenOffsets = {{-11, -5}, {11, -5}, {-11, 7}, {11, 7}, -- where the dinos start inside the pen (pen-local); the first 4 are the start pens,
    {0, 1}, {-16, 1}, {16, 1}, {-5, -9}, {5, -9}, {-5, 11}, {5, 11}, {0, -1}} -- spots 5-12 (slice 3); the client roams them apart (BD-1443)
R.HomeMarkOffset = {0, -21} -- BD-1442: the invisible "Your home!" mark just outside the gate, on the walkway (the collect pad is gone)
R.CreditPopText = "+%d" -- the green pop over a dino as it earns (BD-1442)
-- The plot box in plot-local studs (fence, sign and the gate mark): non-collider dressing inside it is hidden while the flag is on.
R.PlotHalf = {x = 23, zMin = -24, zMax = 19}
function R.insidePlot(x: number, z: number): boolean
    return math.abs(x) <= R.PlotHalf.x and z >= R.PlotHalf.zMin and z <= R.PlotHalf.zMax
end

-- s5.1 base income per minute by rarity rank (1 Common .. 5 Legendary, 6 Mythic, 7 Secret)
R.RarityNames = {"Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret"}
R.BaseIncome = {1, 2, 5, 12, 30, 75, 150}
R.SecretRank = 7
R.BaseIncomeV2 = {30, 120, 480, 1920, 7680, 30720, 122880} -- per minute, .5 / 2 / 8 / 32 / 128 / 512 / 2048 per second
R.SizeTwentiethsV2 = {tiny = 16, micro = 16, small = 18, normal = 20, big = 27, gigantic = 40, giant = 40, titan = 50, colossal = 60, jurassic = 60}
R.EquipBestId = "@equip-best" -- reserved command, never an identity id

-- s5.2 size word multiplier, in QUARTERS so the product stays exact integer math (Tiny x0.5 .. Jurassic x2)
R.SizeQuarters = {tiny = 2, small = 3, normal = 4, big = 5, gigantic = 6, jurassic = 8}

-- s5.3 traits, as num/den pairs (Shiny x2, event mutation x1.5, fused Gold x1.5 / Emerald x2 / Diamond x3)
R.ShinyMul = {2, 1}
R.MutationMul = {3, 2}
R.StageMul = {base = {1, 1}, gold = {3, 2}, emerald = {2, 1}, diamond = {3, 1}}

local function rank(value: any): number
    if type(value) ~= "number" or value ~= value then return 1 end
    return math.clamp(math.floor(value), 1, #R.BaseIncome)
end

-- The size word of a dino: its stored catch word (docs/261 s2.5), else Big with the BIG trait, else Normal.
function R.sizeWord(dino: any): string
    local tag = if type(dino) == "table" then dino.sizeTag else nil
    if type(tag) == "string" and R.SizeQuarters[tag] ~= nil then return tag end
    if type(dino) == "table" and dino.big == true then return "big" end
    return "normal"
end

-- Crystals per minute for one dino: {rarity = rank, sizeTag?, big?, shiny?, mutationId?, stage?}.
-- Multipliers multiply, then round down to a whole number, at least 1 (s5.3).
function R.income(dino: any): number
    if type(dino) ~= "table" then return 0 end
    local num = R.BaseIncome[rank(dino.rarity)] * R.SizeQuarters[R.sizeWord(dino)]
    local den = 4
    if dino.balanceV2 == true then
        local size = (R.SizeTwentiethsV2[dino.sizeTag] or R.SizeTwentiethsV2[R.sizeWord(dino)]) / 20
        local traits = 1
        if dino.shiny == true then traits *= 2 end
        if type(dino.mutationId) == "string" and dino.mutationId ~= "" then traits *= 1.5 end
        local stage = R.StageMul[if type(dino.stage) == "string" then dino.stage else "base"] or R.StageMul.base
        traits *= stage[1] / stage[2]
        -- Diminishing trait returns: a fully upgraded lower rarity cannot overtake the next rarity's weakest size.
        local multiplier = size + (3.15 - size) * (1 - 1 / traits)
        return math.max(1, math.floor(R.BaseIncomeV2[rank(dino.rarity)] * multiplier + 1e-8))
    end
    if dino.shiny == true then num *= R.ShinyMul[1] den *= R.ShinyMul[2] end
    if type(dino.mutationId) == "string" and dino.mutationId ~= "" then num *= R.MutationMul[1] den *= R.MutationMul[2] end
    local stage = R.StageMul[if type(dino.stage) == "string" then dino.stage else "base"] or R.StageMul.base
    num *= stage[1]
    den *= stage[2]
    return math.max(1, num // den)
end

-- Sum of the income of the dinos in the pens (a list of dino tables, nil entries = an empty pen).
function R.rate(dinos: {any}): number
    local total = 0
    for _, dino in dinos do total += R.income(dino) end
    return total
end

-- Seconds that count from a stored penClaimAt to now: 0 for an unusable or future clock (a clock going backwards never pays and never
-- moves penClaimAt back), at most MaxAccrueSeconds.
function R.elapsed(claimAt: any, now: any): number
    if type(claimAt) ~= "number" or type(now) ~= "number" or claimAt ~= claimAt or now ~= now then return 0 end
    if claimAt == math.huge or now == math.huge or now <= claimAt then return 0 end
    return math.min(R.MaxAccrueSeconds, math.floor(now - claimAt))
end

-- Crystals earned by `rate` per minute over `seconds`.
function R.earned(rate: number, seconds: number): number
    if rate <= 0 or seconds <= 0 then return 0 end
    return (rate * seconds) // 60
end

-- One collect: returns credit, newClaimAt. Pays floor(rate x elapsed / 60) and moves penClaimAt forward by exactly the whole seconds paid
-- for (the part of a crystal still growing is kept, never lost). A capped wait (over 4 h) restarts the clock at now - kept seconds.
-- An unset penClaimAt starts the clock at now and pays nothing.
function R.collect(claimAt: any, now: number, rate: number): (number, number)
    if type(claimAt) ~= "number" or claimAt ~= claimAt then return 0, now end
    local seconds = R.elapsed(claimAt, now)
    if seconds <= 0 then return 0, if now < claimAt then claimAt else now end
    local credit = R.earned(rate, seconds)
    if credit <= 0 then
        -- nothing whole yet: keep the clock unless the cap was reached (then it restarts with the kept seconds)
        return 0, if now - claimAt > R.MaxAccrueSeconds then now - seconds else claimAt
    end
    local paidSeconds = (credit * 60 + rate - 1) // rate -- the fewest whole seconds that earn `credit`
    local kept = math.max(0, seconds - paidSeconds)
    return credit, now - kept
end

-- Re-pen: the pens change from `oldRate` to `newRate` with `seconds` already counted. The crystals already in the heap stay (rounded down
-- by less than one): returns the new penClaimAt so that earned(newRate, now - result) is the old heap, never more than one second of new
-- income above it. newRate 0 keeps the clock as it is. nil = the heap cannot be kept at the new rate within the 4 h window (the pens lost
-- income): the caller keeps the old pens until the next collect empties the heap.
function R.rebase(claimAt: any, now: number, oldRate: number, newRate: number): number?
    if type(claimAt) ~= "number" or claimAt ~= claimAt then return now end
    if newRate <= 0 or now <= claimAt then return claimAt end
    local heap = R.earned(oldRate, R.elapsed(claimAt, now))
    if heap <= 0 then return now end
    local seconds = (heap * 60 + newRate - 1) // newRate
    if seconds > R.MaxAccrueSeconds then return nil end
    return now - seconds
end

-- Pick the best dinos for `count` pens: highest income first, ties by id so every server picks the same. `candidates` = list of
-- {id = string, income = number}. Returns a list of ids (at most `count`).
function R.best(candidates: {any}, count: number): {string}
    local list = table.clone(candidates)
    table.sort(list, function(a, b)
        if a.income ~= b.income then return a.income > b.income end
        return a.id < b.id
    end)
    local out = {}
    for i = 1, math.min(count, #list) do table.insert(out, list[i].id) end
    return out
end

-- BD-1431 (docs/266 s8 slice 2, LEAD 2026-12-13): the player chooses. Stored ADDITIVE and lazy (nil = today): profile.penPicks = ids the player
-- put in (in order, at most MaxPens) and profile.penOut = ids the player took out (oldest first, at most MaxPenOut; when full the OLDEST is
-- dropped and may auto-fill again, never an error). Kid rule: auto-fill stays, your choice wins.
R.MaxPenOut = 200
R.PenFullText = "Pen is full! Take one out first." -- LEAD 2026-12-13: every spot is a pick: Put in refuses (pen_full), never a silent swap
-- The pens: the picks that still exist (the first `count` of them), then the best earners among the rest that are not taken out, until
-- `count` is full (the same order as `best`: income, then id). Stale ids (a dino fused away or let go) are ignored. No picks and nothing
-- taken out = `best` exactly.
function R.fill(candidates: {any}, count: number, picks: {string}?, out: {string}?): {string}
    local owned = {}
    for _, c in candidates do owned[c.id] = true end
    local chosen, used = {}, {}
    for _, id in picks or {} do
        if #chosen >= count then break end
        if owned[id] and not used[id] then
            used[id] = true
            table.insert(chosen, id)
        end
    end
    for _, id in out or {} do used[id] = true end
    local rest = {}
    for _, c in candidates do if not used[c.id] then table.insert(rest, c) end end
    for _, id in R.best(rest, count - #chosen) do table.insert(chosen, id) end
    return chosen
end
-- A stored pick / out list without stale ids (only ids in `owned`), for the next pen write.
function R.keepOwned(ids: {string}, owned: {[string]: any}): {string}
    local kept = {}
    for _, id in ids do if owned[id] ~= nil then table.insert(kept, id) end end
    return kept
end

-- The stored pens list, cleaned: only string ids, no repeats, at most `max` (MaxPens when nil). nil/other shapes = no pens yet.
function R.storedIds(value: any, max: number?): {string}
    local out, seen = {}, {}
    if type(value) ~= "table" then return out end
    local cap = max or R.MaxPens
    for _, id in value do
        if type(id) == "string" and #id > 0 and #id <= 120 and not seen[id] and #out < cap then
            seen[id] = true
            table.insert(out, id)
        end
    end
    return out
end

function R.sameIds(a: {string}, b: {string}): boolean
    if #a ~= #b then return false end
    for i = 1, #a do if a[i] ~= b[i] then return false end end
    return true
end

-- BD-1535 (owner 2026-12-14, the shop test v2 PEN PANEL; Config.PenPanelEnabled): the pure rules of client/PenPanel, the dark list docked at the
-- right while the player is OFF the island. The panel only shows and asks: Equip / Unequip are the existing SetPenDino remote (the server
-- re-checks everything), Equip Best is a plan of SetPenDino calls from this file's `best`. Rows come from the Dinos list the client already
-- holds: {id, income, inPen?, name?, rarity?}; the income is the server's (penIncome), never computed from client data.
R.PanelWords = {Equip = "Equip", Unequip = "Unequip", Best = "Equip Best", Empty = "No dinos yet!", Busy = "One moment!", Failed = "Try again!"}
R.PanelMaxRows = 60 -- the list draws at most this many rows (the 3D portraits are not free); the rest wait behind "+N more"
function R.activeText(active: number, spots: number): string
    return string.format("%d/%d Active", math.max(0, math.floor(active)), math.max(0, math.floor(spots)))
end
function R.storedText(stored: number): string
    return string.format("%d stored", math.max(0, math.floor(stored)))
end
-- The panel shows only off the island (pens, homes, hub), never while the player hunts: world x, z of the player's root.
function R.panelVisible(x: any, z: any): boolean
    if type(x) ~= "number" or type(z) ~= "number" or x ~= x or z ~= z then return false end
    return not (math.abs(x) <= R.IslandHalf and math.abs(z) <= R.IslandHalf)
end
-- The rows in order: the dinos in the pens first (best earner first), then the stored ones (best earner first, ties by id). Returns
-- {rows = {{id, income, inPen, ...}}, active = n, stored = n, rate = sum of the active incomes, spots}.
function R.panelRows(dinos: any, spots: any): any
    local cap = R.spots(spots)
    local active, stored = {}, {}
    if type(dinos) == "table" then
        for _, d in dinos do
            if type(d) == "table" and type(d.id) == "string" and #d.id >= 1 and #d.id <= 120 then
                local income = if type(d.income) == "number" and d.income == d.income and d.income >= 0 then math.floor(d.income) else 0
                local row = table.clone(d)
                row.income = income
                row.inPen = d.inPen == true
                table.insert(if row.inPen then active else stored, row)
            end
        end
    end
    local function order(a: any, b: any): boolean
        if a.income ~= b.income then return a.income > b.income end
        return a.id < b.id
    end
    table.sort(active, order)
    table.sort(stored, order)
    local rows, rate = {}, 0
    for _, row in active do table.insert(rows, row) rate += row.income end
    for _, row in stored do table.insert(rows, row) end
    return {rows = rows, active = #active, stored = #stored, rate = rate, spots = cap}
end
-- Equip Best as a plan of SetPenDino calls: first take out the active dinos that are not among the best `spots`, then put in the best that
-- are not active yet. {steps = {{id, inPen}}}; empty when the pens already hold the best. At most 2 x MaxPens steps; the server decides each.
function R.equipBestPlan(dinos: any, spots: any): {{id: string, inPen: boolean}}
    local cap = R.spots(spots)
    local candidates, active = {}, {}
    if type(dinos) == "table" then
        for _, d in dinos do
            if type(d) == "table" and type(d.id) == "string" and #d.id >= 1 and #d.id <= 120 then
                local income = if type(d.income) == "number" and d.income == d.income and d.income >= 0 then math.floor(d.income) else 0
                table.insert(candidates, {id = d.id, income = income})
                if d.inPen == true then active[d.id] = true end
            end
        end
    end
    local want, wanted = R.best(candidates, cap), {}
    for _, id in want do wanted[id] = true end
    local steps = {}
    local outs = {}
    for id in active do if not wanted[id] then table.insert(outs, id) end end
    table.sort(outs)
    for _, id in outs do table.insert(steps, {id = id, inPen = false}) end
    for _, id in want do if not active[id] then table.insert(steps, {id = id, inPen = true}) end end
    while #steps > 2 * R.MaxPens do table.remove(steps) end
    return steps
end
-- The kid line for a SetPenDino answer that is not applied.
function R.statusText(status: any): string
    if status == "pen_full" then return R.PenFullText end
    if status == "rate_limited" then return R.PanelWords.Busy end
    return R.PanelWords.Failed
end

-- Kid words (docs/266 s9): one number, no multipliers on screen.
function R.rateText(perMinute: number, curveV2: any?): string
    if curveV2 == true then return "+" .. R.rateShortText(perMinute, true) end
    return string.format("+%d / min", math.max(0, math.floor(perMinute)))
end
function R.collectText(crystals: number): string
    return string.format("+%d crystals!", math.max(0, math.floor(crystals)))
end
function R.popText(perMinute: number): string
    return string.format(R.CreditPopText, math.max(1, math.floor(perMinute)))
end
-- BD-1442: shown once on arrival when the time away paid something (docs/266 s5.5)
function R.starterGiftText(crystals: number): string -- docs/266 s6.1 A: the one-time starter gift, told once at the pens
    return string.format("Your dinos found %d crystals!", math.max(0, math.floor(crystals)))
end
function R.welcomeText(crystals: number): string
    return string.format("Your dinos earned %d crystals!", math.max(0, math.floor(crystals)))
end

return R
