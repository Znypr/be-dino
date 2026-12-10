# 259 Fast core loop: something visible every 20 to 30 seconds (BD-1388)

Owner playtest 2026-12-10: "there is no real fast paced looping, i could be walking around for minutes, with no real progression visible." Same playtest: eggs are found silently by eating and a card appears out of nowhere (BD-1384 owns that card), the top HUD is noisy (BD-1385 owns that). This page measures today's loop, compares it with top games and splits the fix into small PRs. Docs only; every number below that is not read from the code is **PROVISIONAL**. Labels: **CODE** (read from main `a1e8ab8d`), **MODEL** (offline walker, not a person), **ESTIMATE** (reading of videos / docs, not timed).

## 1. Today's loop, measured

### 1.1 The rules that set the pace (CODE)

| What | Number | Where |
| --- | --- | --- |
| Food kinds (share of the map, points) | berry 70 % x1, fruit 20 % x4, egg-food 7 % x15, amber 3 % x50; 3,600 foods | `FoodService` TYPES, `Config.FoodClusterItems` |
| Respawn (playtest profile, tiers on) | berry 8 s, fruit 12 s, egg-food 40 s, amber 120 s | `Config.FoodRespawnByKind` |
| One run egg | every 41.7 raw food points (`FoodCatchRate` 12 / 500); growth never speeds eggs up | `Config.FoodCatchRate` |
| Growth | 0.1 per food point; size `sqrt(1 + growth / 50)` | `Config.GrowthPerFood`, `HubScaleRules.growthScale` |
| SIZE bar steps (GrowthStar / PlayCues) | 4 steps at 25 / 50 / 75 / 100 % of the bar = **128 / 271 / 428 / 600 food points** (bar is full at growth 60) | `PlayCuesRules.Milestones`, `HudRules.BarFullGrowth` |
| What a step looks like | size x1.12 at step 1 (hard to see on the body); call-out "GROWN!" + `level_up` sound | `GrowthStarRules` |
| Egg moment (toast + sparkle + `egg_found` sound) | only the **first 4 eggs of a run**, 5 s apart; every later egg = the counter pops, nothing else | `FtueRules.MomentsPerRun`, `MomentGap`, `HudV2` |
| Starter run | ends at 3 eggs = 125 food points | `Config.StarterRunEggs` |

### 1.2 Seconds to each reward (MODEL)

Walkers of `tools/food_pace.py` on the playtest food map (`food_layer_data_v3_hosts_veg2`, respawn tiers on), 7 starts each, 22 studs/s, 5 minutes. Run with a scratch copy of the walker that logs the second of every egg and SIZE step (slice S0 turns it into a tool).

| Model | Food points / 5 min | First egg | Gap between eggs (median / longest) | SIZE steps 1 / 2 / 3 / 4 |
| --- | ---: | ---: | ---: | --- |
| **Slow kid** (sees 60 studs, 1.5 s to choose each food) | 229 | 47 s | 64 s / 65 s | 178 s / rarely / - / never |
| Seeking kid (sees 60 studs, 0.6 s to choose) | 838 | 18 s | 17 s / 27 s | 57 / 112 / 145 / 207 s |
| Wanderer (runs around, never aims) | 804 | 10 s | 13 s / 77 s | 57 / 100 / 117 / 163 s |

The slow kid matches the only human-like runs we have: docs/192 (274 s, 247 food, 7 eggs) and docs/145 (322 s, 570 food, 13 eggs). The scripted bots of docs/194 (4,000+ food) are an upper bound, not a player.

What it means, in the owner's words "walking for minutes":

* **Size**: a slow player sees the first size step after about **3 minutes**, and it is +12 % on the body. A fast player fills the bar by **about 3.5 minutes** and then has nothing left to grow toward for the rest of the run.
* **Eggs**: a slow player finds an egg about **once a minute**; only the first 4 get a toast and sound, so from egg 5 on (minute 1.5 for a fast player) eggs are **silent**.
* **Eating**: each bite gives a "+N" pop (PlayCues), but nothing links bites together: no chain, no count, no "next".
* Result: at the slow pace the gap between two visible moments is **60 s or more**, and between two size moments about **3 minutes**.

## 2. What top games do (ESTIMATE)

From docs/242 (videos of PS99, Grow a Garden, BGSI, Steal an Egg), docs/252 (genre scan) and docs/245; not timed with a stopwatch.

| Game | Smallest visible reward | Bigger reward |
| --- | --- | --- |
| Pet Simulator 99 | a coin pile breaks every 2 to 5 s, number pops at once | an egg hatch whenever the coins allow (about every 30 to 60 s early), a new area every few minutes |
| Bubble Gum Simulator INFINITY | every click = +bubbles, number rises | sell every 20 to 30 s, egg every 30 to 60 s |
| Be Dino (Jurassic Dinosaur Simulation, docs/252) | a SIZE number that goes up on every bite | a bigger dino to eat, a size tier |
| Grow a Garden | plants grow while you watch | harvest and sell every 30 to 60 s, shop restock every 5 min |

Common pattern: **a number that moves on every action**, a **small reward every 20 to 30 s**, a **bigger moment every 1 to 3 minutes**, and the **next goal is always on screen**. Creatures of Sonaria grows slowly (minutes per stage) but shows hunger bars and unlocks abilities, and it targets older players.

## 3. Target loop (PROVISIONAL)

**Target**: for the slow-kid model in the first 5 minutes of a run, **a visible moment at least every 30 s, median 20 s or less**. A moment = size level up, egg find, or combo tier. Measured by the tool of slice S0.

Four parts, all reusing existing systems and flags (playtest on, default off, docs/157):

1. **Size levels, not 4 quarters.** The bar shows **SIZE levels** that keep going all run. Level *n* needs `20n + n²` food points (PROVISIONAL): L1 21, L2 44, L3 69, L4 96, L5 125, L8 224, L10 300, L15 525, L20 800. Slow kid: a level about every 25 to 35 s; seeking kid: every 10 to 15 s. Each level: bar refill, a short rising tick sound (pitch up per level), "+1 SIZE" pop at the dino. The 4 milestone words (Bigger!, Big dino!, Huge!, Giant!) stay for every 5th level as the big call-out. Growth itself (`GrowthPerFood`, the body size) does **not** change: this is how growth is shown, not how fast it is. Uses `GrowthStarEnabled`, `GrowthStarRules`, `PlayCuesRules`, `Sfx`.
2. **Every egg is a moment.** Remove the 4-per-run silence: eggs 1 to 4 keep the toast; from egg 5 a compact moment (egg pops out at the dino, flies to the EGGS counter like the JuicePass crystals, `egg_found` sound, no toast). Plus a small **next-egg ring** on the EGGS counter that fills with food points (41.7 per egg), so a kid sees the next egg coming. This is also the answer to "found silently" (BD-1384 keeps the card). Uses `FtueRules`, `JuicePassEnabled` fly path, `HudV2` / `PhoneHud`.
3. **Eating combo.** Bites within 3 s of each other chain: "x5", "x10", "x20" at the dino, a small tier sound at 5 / 10 / 20 / 40. Show-only by default; an optional growth bonus is an owner call (section 5). Slow kid eats about every 2 to 4 s, so chains of 5 to 10 happen in berry bushes. New pure rules module + client view, behind a new flag `EatComboEnabled`.
4. **One next-goal line in the run.** A single line under the size plate: "SIZE 6 in 12 food" or, when an egg is closer, the egg ring is the goal. It **replaces** the hint line in a run, so the HUD gets no busier (coordinate with BD-1385). Uses `NextGoal`, `GrowthStarRules`.

Expected (MODEL, to be proven by S0): slow kid about 9 levels + 5 eggs + 10 or more combo tiers in 5 minutes = about 25 moments, a median gap near 12 s; the longest gap is the first egg (47 s) unless the first level and combo come earlier, which they do (L1 at about 25 s).

## 4. Slices (one PR each, in this order)

| # | Slice | Done when |
| --- | --- | --- |
| S0 | `tools/loop_pace.py`: the walker of section 1.2 as a tool, reads Config / PlayCues numbers, prints per model: food, eggs, levels, combo tiers, median and longest gap between moments; `--target` exits 1 if the slow kid misses the section 3 target; unit test | prints today's baseline (slow kid: median gap 60 s or more, fails `--target`) and the number is in the PR |
| S1 | Size levels (part 1) in `GrowthStarRules` / `PlayCuesRules`, flag `GrowthStarEnabled`; level tick sound; milestone words every 5th level; bar never full mid-run | `loop_pace.py` slow kid: a level by 30 s and at least 7 levels in 5 min; `verify_growth_star` (or its successor) and `lint_kid_text --baseline` pass |
| S2 | Every egg a moment + next-egg ring (part 2) | `loop_pace.py` counts every egg as a moment; a verify check shows `momentAllowed` is true for egg 5 and later; a Studio capture of the ring and the egg fly (with BD-1384's card) |
| S3 | Eating combo (part 3), flag `EatComboEnabled`, show-only | `loop_pace.py --target` passes for the slow kid (median 20 s or less, longest 30 s or less); new `verify_eat_combo.py` passes |
| S4 | Next-goal line (part 4), replaces the hint line in a run | `verify_next_goal.py` covers the level and egg goals; a phone-size capture shows one line, no new HUD element (BD-1385 count unchanged) |

Each slice: flag off in the default profile, on in the playtest profile, client presentation only (S0 to S4 change no save, economy or Robux line). The PROVISIONAL numbers are tuned with S0, then checked by one human run (BD-575).

## 5. Owner decisions (max 3)

1. **Combo bonus**: show-only (recommended, no balance change), or a real growth bonus (for example +10 / 20 / 30 % growth during a chain; eggs unchanged).
2. **Cheaper first eggs per run**: keep 41.7 points per egg (recommended until S0 to S3 are measured), or make eggs 1 to 3 of every run cost 20 / 30 / 40 points (about +1 egg per run, first egg at about 25 s for the slow kid).
3. **Size level words**: show a number ("SIZE 7") or only words and the bar (the kid-text rule prefers words; a small number reads like the top games).
