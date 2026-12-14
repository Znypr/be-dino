# 273 Run loop: stamina, cargo and depth rings (spec, owner picks 2026-12-14)

Written 2026-12-14 by the game designer (gameplay session). **Status: SPEC only, nothing built.** No game code, no Studio, no profile change; the default build is unchanged. Builds on the catch loop ([261](261-catch-loop.md)) and the pens economy ([266](266-crystal-pens-economy.md)). Labels as in the handbook ([114](114-handbook.md)): **OWNER**, **LEAD**, **CODE** (what the source does today), **PROVISIONAL** (number not final, with the reason).

## 0. Why (OWNER 2026-12-14)
The owner's problem: runs never end, eating always makes you bigger, there is no real threat, and new and strong players are mixed with nothing that separates them. He compared Ride a Dino (a ridden dino's stamina runs out, so the ride ends) and Steal an Egg (deeper map = harder; players meet but do not compete). The lead's proposal is the "Vision" artboard on the Be Dino! Design Board. **Owner picks:**
- **Build stamina + cargo + depth rings.**
- **No predators yet** ("No predators yet"). No HP, no fighting, nobody eaten ([BD-1427](kanban/rows/BD-1427.md) stays).
- **Weather can add pressure.**
- **Same island, no bigger map** (owner worried about phone lag: the phone forecast is already about 253k triangles against the 250k budget and about 7,000 parts at join against 3,000, [146](146-phone-forecast-2026-10-17.md)).
All four are logged in [115](115-decisions-log.md).

## 1. The loop in 6 lines
1. **Leave home** (the spawn plaza on the island) with a full **stamina** bar and an empty **cargo** (3 slots).
2. **Explore outward** through 4 **depth rings**: the deeper, the rarer the dinos, the richer the food, and the faster stamina drains.
3. **Catch dinos and find eggs** (the catch rule is unchanged: your shown number bigger than its shown number, [261](261-catch-loop.md) s2.3). They go into cargo. Full cargo makes you a little slower.
4. **Choose:** walk back to **bank** (cargo is kept for ever, stamina refills, the run goes on, your in-run size stays) or **push deeper** for better finds.
5. **The run ends early** when stamina hits zero ("Too tired!"), when you walk into a deadly zone (lava, deep sea), or when far-out bad weather drains you dry. You are carried home softly; **your cargo drops on the spot** for 30 s and anyone can grab it.
6. **Nothing permanent is ever lost:** banked dinos, eggs, crystals, the Index, your equipped dino and its size word, and run eggs from food ([BD-422](kanban/rows/BD-0422.md)) all stay. Only the unbanked cargo and this run's eaten growth (which already resets every run today, CODE) are at stake.

The tension is the Steal an Egg one: bank now or push deeper. A run is a chain of **trips** (home -> out -> home); a trip lasts 1 to 4 minutes (PROVISIONAL, matches the [261](261-catch-loop.md) target of 1 to 3 minutes per trip and the handbook's about-5-minute session shape).

## 2. What exists today (CODE, read 2026-12-14 on main 43d8a719)
| System | Today | Where |
|---|---|---|
| Growth by eating | `GrowthPerFood = 0.1`, scale `min(4, sqrt(1 + g/50))`, growth resets every run | `HubScaleRules`, `ProgressionConfig` |
| Catch rule | shown number strictly bigger catches (87 catches 86); bump to catch, small dinos flee 3 s then tire | `WildCatchRules.canCatch`, `WildCatchService` |
| Carry bag | `CarryMax = 5`; HOME (`ManualExit`) and a disconnect keep the bag, every other end loses it | `WildCatchRules.keepsOnEnd`, `takeForSettlement` |
| Run end | `RunLifecycle.tryEnd(reason)` -> one exactly-once settlement per `runId` | `RunLifecycle`, `ProfileEggs.commitRunSettlement` |
| Run eggs | from food, `FoodCatchRate = 12/500`, always kept | handbook s9, BD-422 |
| Wild spawns | `WildMax = 12`, 6 near a player, rarity `WildRareRules.Weights`, word rows per BiomeMap region or rotation biome | `WildCatchRules`, `WildRareRules` |
| Biomes | **rotation is ON in the playtest**: the whole island is one biome at a time, 8 min each, storm change ([250](250-biome-overhaul-and-rotation.md) s7). The side-by-side BiomeMap blobs (meadow at the centre, volcanic in the south-east) are the flag-off map | `BiomeRotation`, `BiomeMap.Blobs` |
| Weather | an event every `WeatherInterval = 300` s lasting `WeatherDuration = 180` s; a forecast window exists (`WeatherForecastRules`, behind `KitMenusV2Enabled`) | `WeatherClock`, `ProgressionConfig` |
| Speed buffs | attribute multipliers such as `OasisSpeedX` (1.15), all under `SpeedCap = 2.2`; `WalkSpeed = 22` | `OasisService`, `Config` |
| Pens | crystals come only from dinos in your pen in the cave homes room, off the island | [266](266-crystal-pens-economy.md), `PenRules.offIsland` |
| Nests | 5 slots, 3 h each; full nests: the egg waits ("Nests full!") | handbook s9, [266](266-crystal-pens-economy.md) s3 |
| Island | square +-420 studs around the spawn plaza at (0, 30) | `WorldV3.CenterX/Z`, `PenRules.offIsland` |

## 3. Stamina
| Rule | Value | Reason |
|---|---|---|
| Bar | 0 to 100, full at run start and on every bank | PROVISIONAL: a round number the HUD can show as a bar only (no number for kids) |
| Base drain | **0.25 per second** in ring 1 | PROVISIONAL: about 6.5 min of meadow play, so even a meadow-only run ends near the handbook's 5-minute session |
| Ring multiplier | ring 1 x1, ring 2 x2, ring 3 x3, ring 4 x4 (section 5) | PROVISIONAL: a ring-4 trip from a full bar is about 1.5 min of hunting after the walk out and back (about 17 s each way at `WalkSpeed` 22) |
| Size soft gate | below the ring's **comfy number** your drain is x1.5 | PROVISIONAL: separates new and strong players without a wall (section 5) |
| Weather | see section 6 | |
| Food | **does not refill stamina** | LEAD: food stays the growth treadmill (one job each, owner rule 2026-12-10); a refill from food would let runs go on for ever again |
| Refill spots | standing in shallow water that already exists (the lagoon disc of the oasis, pond edges) gives +20 once per 60 s, toast "Fresh water!" | PROVISIONAL: a reason to learn the map; no new parts |
| At 25 % | the bar glows softly, a toast "Getting tired! Go home?", the finder arrow points home | kid-friendly warning, no countdown panic (handbook s2) |
| At zero | "Too tired!", a soft 1.5 s fade (the existing defeat feel, handbook s3 Defeat; plain fade under Reduce Motion), you appear at home with a full bar and a new run | gentle failure |

- **Server authority:** stamina lives on the server per run (like `runStartedAt`), ticked with the existing run tick; the character gets a read-only public attribute `Stamina` (0-100, rounded) for the HUD. The client never reports stamina. No stored profile field.
- **Run end reason:** `Exhausted` (new reason string for `RunLifecycle.tryEnd`), settled exactly once like any other end.
- **HUD (UI session, not built here):** a bolt-icon bar above the size number (Ride a Dino's stamina pill, [272](272-ride-a-dino-copy-study.md) s2 H3); request row below.

## 4. Cargo
| Rule | Value | Reason |
|---|---|---|
| Slots | **3**; a dino fills 1, an egg fills all 3 | OWNER brief "about 3 dinos or 1 egg"; replaces `CarryMax = 5` while the flag is on |
| Weight | each carried dino slows you by its size: Tiny 2 %, Small 3 %, Normal 4 %, Big 5 %, Gigantic 7 %, Jurassic 9 %; an egg 12 %; total at most 20 % | PROVISIONAL: "heavier = slower" must be felt but never make a kid crawl; same attribute pattern as `OasisSpeedX` (`CargoSpeedX`) |
| Bank | walk into the **Home zone** (the spawn plaza circle, radius 40 PROVISIONAL, and the cave gate mouth) | LEAD: pens are off the island (owner, 266 s4), so the bank is where every trip starts; a banked dino goes to the collection (and the pen auto-fill), an egg to the nest queue |
| Bank feel | "Banked 3 dinos!", the cargo slots empty with a pop, stamina refills, **the run goes on** with your in-run size | the bank-or-push choice only works if banking does not reset your growth |
| Drop | stamina zero, a deadly zone or giving up drops the cargo where you were: dinos as wild dinos with their own word and number, an egg as a wild nest. They lie **30 s**; anyone can grab them by the normal rules (you too, a friend too); then the dinos run back to the wild and the egg fades | OWNER D1 drop-and-grab ([261](261-catch-loop.md) s7, 30 s PROVISIONAL); no fighting is involved, so it does not wait for the 5b combat decision |
| Leaving the game | **keeps your cargo** (banked, today's `Disconnect` path) | OWNER brief; a crash must never punish a child |
| HOME button | inside the Home zone: banks and goes to the cave as today. Outside it, with cargo: a card "Walk home to keep your dinos" with two buttons, **Walk home** (the arrow points home) and **Leave them** (drop, then home). Empty cargo: home at once as today | LEAD: otherwise HOME is a free teleport that makes the whole trip pointless |

- **Eggs as cargo (new source, small):** a **wild nest** with one egg spawns in rings 2 to 4: at most one per ring at a time, server-wide (3 total), reusing the existing egg-nest model ([71](71-egg-nests-v2.md)). The egg's rarity floor follows the ring (ring 2 Uncommon+, ring 3 Rare+, ring 4 Epic+), rolled with the normal egg odds above the floor. Picking it up needs all 3 slots free ("Make room for the egg!"). Run eggs from food are untouched (not cargo, always kept, BD-422).
- **Server authority:** cargo already lives in server memory per `runId` (`WildCatchService` `carried`); the egg joins that list as one entry. A bank is a **partial settlement** keyed `runId .. ":bank" .. n`, exactly once, through the same transaction as the run end; the run end settles only what is left. Additive save fields: none (banked dinos and eggs use today's collection and egg-queue writes).
- **Abuse:** "leaving keeps cargo" means a player could quit far out to bank without walking. Accepted (owner rule); the telemetry slice counts disconnects with cargo in ring 3-4. Fallback if it is abused: restore the cargo as cargo at the next run start instead of banking it (one additive field), owner OK first.

## 5. Depth rings on the SAME island
Rings are **distance bands from the spawn plaza** (0, 30) on today's island square (+-420). No new land, no new map. With biome rotation ON (the playtest) the whole island keeps showing the current biome; the rings change **what lives there and how fast you tire**, not the biome skin. With rotation off, the BiomeMap blobs already roughly follow this order (meadow in the centre, volcanic / badlands / conifer around radius 300 to 340).

| Ring | Kid name | Radius (studs) | Share of island | Wild rarity weights C / U / R / E / L | Word row ([261](261-catch-loop.md) s2.4) | Food growth | Food density | Drain | Comfy number | Wild nest egg | Announced spawns |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | **Home Meadow** | 0-140 | 9 % | 85 / 15 / 0 / 0 / 0 | meadow | x1 | 100 % | x1 | any | none | never |
| 2 | **Woods** | 140-250 | 19 % | 60 / 30 / 9 / 1 / 0 | fern | x1.25 | 90 % | x2 | 60 | Uncommon+ | never |
| 3 | **Wilds** | 250-340 | 24 % | 35 / 35 / 22 / 7 / 1 | conifer / marsh | x1.5 | 70 % | x3 | 85 | Rare+ | yes |
| 4 | **Deep Wilds** | 340 to the coast | 48 % (incl. beach) | 15 / 30 / 33 / 17 / 4 | badlands / volcanic | x2 | 50 % | x4 | 110 | Epic+ | yes (most) |

Reasons (all PROVISIONAL):
- **Radii:** ring 1 matches the meadow blob (radius 150 around the plaza), so the flag-off map and the rings agree; ring 4 is the biggest but sparsest, which helps the phone (section 8).
- **Rarity weights:** replace the one server-wide table (`WildRareRules.Weights` 70 / 20 / 7 / 2.3 / 0.6) by one row per ring; Mythic and Secret keep their own tiny weights and appear only in rings 3-4. A player who stays home still fills the Common and Uncommon Index; Epic+ needs the deep rings.
- **Food growth x1.25 to x2:** deep food is worth the trip (growth multiplier on pickup, same caps `GrowthCap`); food stays where `FoodLayer` puts it today.
- **Food density:** deeper rings show fewer food items at once (a longer respawn or fewer active points through `FoodRespawn`), which removes parts, never adds them.
- **Comfy numbers 60 / 85 / 110:** a fresh Normal Compy (65, or 39 with `SmallSpawnEnabled` in the playtest) is comfy in ring 2 only after some growth or a better equipped dino; a Big T-Rex (126) is comfy everywhere. Below the comfy number you can still go in (soft gate): you just tire x1.5. The numbers are compared with `WildCatchRules.playerNumber` (the one number helper), and must be re-read against the small-spawn scale in the build slice.
- **Ring border:** the HUD shows the ring name for 2 s when you cross a border ("Woods", "Deep Wilds") and a small depth meter (UI request). In the world: no new walls or props; at most 4 existing landmark or sign spots per border get a ring sign (art row, Blender, budget-neutral).
- **Players meet but do not compete:** everyone shares one island; strong players drift to the deep rings because that is where their finds are, new players stay where they are comfy. No player can hurt another (no fighting). The only shared race is the existing announced spawn (first catch wins, [261](261-catch-loop.md) s3.2), now only in rings 3-4.

## 6. Weather and deadly zones (pressure without predators)
**Weather drain** (multiplies the ring drain while an event is on):
| Weather kind | Ring 1 | Ring 2 | Ring 3 | Ring 4 |
|---|---|---|---|---|
| Calm (Rain, Aurora) | x1 | x1 | x1.25 | x1.5 |
| Stormy (Thunder, Blizzard, Volcano, Quake, Blood Moon) and the biome-change storm | x1 | x1.5 | x2 | x3 |

- PROVISIONAL: weather is on about 180 s of every 480 s (`WeatherInterval` 300 + `WeatherDuration` 180), so only far-out stormy weather really bites; home is always a shelter (x1).
- **Warning 1 minute ahead:** at 60 s before a stormy event (and before the biome storm) a toast "Storm in 1 min! Far out it's tiring." and the timer strip shows it (the forecast strip, [272](272-ride-a-dino-copy-study.md) s6). Calm copy, no countdown panic: the timer is already there for weather.
- **Upside:** weather already doubles the Rare-and-up wild weights ([261](261-catch-loop.md) slice 5a), so a storm is the best and the most tiring time to be deep.

**Deadly zones** (visible places that already exist; no new parts):
- **Deep sea** beyond the beach (the sea around the island, `WorldSea`), and **lava** where the Volcano biome shows it. Later, if wanted: a "storm core" (a dark drifting circle in ring 4 during stormy weather) needs FX art and its own row.
- An 8-stud **border band** warns first: soft orange screen edge (no flashing, static under Reduce Motion), toast "Too hot! Turn back!" / "Too deep! Turn back!", drain x10.
- **Inside the core:** stamina goes to zero, the normal "Too tired!" end (reason `Exhausted`, cargo drops at the last safe spot on land so it can be grabbed).
- The zone list is data (`RunLoopRules.DeadlyZones`, built from the existing sea level and lava geometry); a verifier checks no food, spawn, nest or Home zone point lies inside one.

## 7. Goals per level (new / mid / strong)
Level = the deepest ring where your **equipped start number** is comfy (section 5): **New** (ring 1), **Mid** (rings 2-3), **Strong** (ring 4). Shown as three goals at a time in the existing goals list ([66](66-intake-mini-objectives.md), `ObjectiveConfig`); rewards are crystals only, one-time (pens economy keeps one-time rewards, [266](266-crystal-pens-economy.md) s3).

| Level | Goals (kid words) | Reward (PROVISIONAL) |
|---|---|---|
| New | "Bring 3 dinos home", "Visit the Woods", "Bank a full cargo" | 10 / 10 / 20 |
| Mid | "Bring home a Rare from the Wilds", "Bring home an egg", "Bank 3 times in one run" | 20 / 30 / 30 |
| Strong | "Bring home an Epic from the Deep Wilds", "Bring home an Epic egg", "Bank during a storm" | 40 / 50 / 50 |

- Reason for the rewards: the same size as today's T13/T14 catch goals (10 and 20, [261](261-catch-loop.md) slice 6), growing with the level so the next level is worth reaching; small next to pen income ([266](266-crystal-pens-economy.md) s5.6).
- Goals count only **banked** finds (server events at bank time, like `wild_kept`), never carried ones.

## 8. Phone guardrails (owner worry: lag)
- **Rings add no parts and no triangles.** They are distance math on the server and a label on the client. The only optional world pieces are the ring signs (at most 4 per border, 12 total), placed only where an existing prop of the same size is removed (budget-neutral), checked by the phone forecast.
- **Deep rings are sparser:** food density 90 / 70 / 50 % in rings 2-4 and, in the art pass, vegetation density in ring 4 at most today's; nothing is added to ring 4. Wild nests: at most 3 models server-wide. Wild dinos keep `WildMax` 12 and the 6-near-a-player cap.
- **Every build slice runs `python tools/qa/phone_forecast.py`** and must not raise the worst-spot triangles (about 253k against 250k) or the parts at join (about 7,000 against 3,000). A slice that raises either fails its gate.
- **Prerequisite before the flags reach real players:** the streaming flip ([BD-502](kanban/rows/BD-0502.md), LEAD ST1: food, colliders and terrain stream; about -50 % parts held at join in Studio) and, only if a phone shows streaming does not unload, food pooling ([BD-498](kanban/rows/BD-0498.md)). These fix the existing overshoot; the run loop must not grow it.
- **Measurement:** the phone pass [BD-085](kanban/rows/BD-0085.md) adds one line for this loop: frame time and parts at a ring-4 spot during a stormy weather event with 12 players (the worst case: most weather particles, farthest from the plaza).

## 9. Kid-friendly rules (checked against handbook s0, s2, s3)
- Never lose permanent progress (section 1 line 6). The worst outcome is "your cargo dropped, go get it or catch more".
- No HP, no fighting, no predators, no being eaten (owner 2026-12-10 and 2026-12-14).
- Words: "Too tired!", "Getting tired! Go home?", "Banked 3 dinos!", "Walk home to keep your dinos", "Storm in 1 min!", "Too hot! Turn back!". No numbers on the stamina bar, no "x3 drain", no decimals (`lint_kid_text.py --baseline`).
- Calm: soft glows, no flashing, Reduce Motion variants for every warning; the fade is the existing gentle defeat.
- No Robux anywhere: no paid stamina, cargo slots or refills (the Robux line, handbook s11a, forbids selling power). A later crystal perk ("+1 cargo slot", "+20 stamina") would be a separate owner decision.

## 10. Flags and saves
| Flag (all `false` in source and the default profile) | Slice | Needs |
|---|---|---|
| `RunStaminaEnabled` | 1 | `WildCatchEnabled` |
| `RunCargoEnabled` | 2 | `RunStaminaEnabled` |
| `DepthRingsEnabled` | 3 | `RunCargoEnabled` |
| `RunLevelGoalsEnabled` | 4 | `DepthRingsEnabled` |
- Each flag joins `tools/release_profiles.py` (playtest ON only after its slice's Studio pictures, docs/157 standing rule), the rehearsal list and `verify_switch_on.py`.
- **Saves:** no new stored field in slices 1-3 (stamina and cargo are server memory; banks use today's writes). Slice 4 uses the existing objective progress fields. Old profiles load unchanged (`verify_rollback.py`, `verify_profile_golden.py`).
- One rules module `Shared/RunLoopRules.luau` (pure: drain, ring of a point, weights per ring, cargo weight, comfy check, deadly zones, level), one verifier `tools/verify_run_loop.py`.

## 11. Slices (build order; rows on the board)
| Row | Slice | Done when |
|---|---|---|
| [BD-1537](kanban/rows/BD-1537.md) | 1. Stamina + carried home | the verifier shows drain per ring and size gate, zero = `Exhausted` end exactly once, food never refills, refill spots once per 60 s, flag off = today; Studio clip of a run ending "Too tired!" |
| [BD-1538](kanban/rows/BD-1538.md) | 2. Cargo + bank + drop | 3 slots (egg = 3), weight under the 20 % cap, bank = partial settlement exactly once (bank twice, reconnect), drop lies 30 s and anyone can grab, disconnect keeps, HOME card; Studio pictures |
| [BD-1539](kanban/rows/BD-1539.md) | 3. Depth rings + weather + deadly zones | ring of a point, per-ring weights within 1 % over 100k rolls, food value and density, wild nests, weather table, zone checks; `phone_forecast.py` not worse; Studio pictures per ring |
| [BD-1540](kanban/rows/BD-1540.md) | 4. Goals per level | level from the equipped start number, 9 goals count banked finds only, exactly-once rewards; picture of the goal list for each level |
| [BD-1541](kanban/rows/BD-1541.md) | UI request (UI session) | stamina bar, cargo slots, depth meter and ring banner, warnings and the HOME card on phone + desktop, HUD layout gate passes |

## 12. Numbers I am least sure about (retune in the playtest from `RunTelemetry`)
1. **Base drain 0.25/s with x4 in ring 4**: decides trip length; target median trip 1-4 min.
2. **Comfy numbers 60 / 85 / 110**: must be re-read against `SmallSpawnEnabled` (fresh dinos start at 0.6 x the number in the playtest).
3. **Ring rarity weights**: the server-wide average must stay close to today's 70 / 20 / 7 / 2.3 / 0.6, or the pens economy shifts.

## 13. Mismatches noted (for [116](116-handbook-conflicts.md))
- The Vision artboard names the rings after biomes (Meadow, Fern/Conifer, Marsh/Badlands, Volcanic); the owner's 2026-11-23 rotation decision shows one biome on the whole island at a time (ON in the playtest). LEAD: rings are distance bands with depth names, the biome skin keeps rotating. Overturn: the owner picks fixed biomes per ring (that ends rotation).
- [261](261-catch-loop.md) "HOME keeps the bag" vs this spec's HOME card outside the Home zone: the card wins while `RunCargoEnabled` is on; flag off = 261 exactly.
- [261](261-catch-loop.md) puts drop-and-grab in slice 5b (waiting for the fighting decision); here the drop comes from stamina, not from a bite, so it is built in slice 2 without fighting.
