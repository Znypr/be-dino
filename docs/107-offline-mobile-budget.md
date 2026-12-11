# 107 Offline mobile budget estimate (2026-10-16, BD-321, BD-322)

Label: **ESTIMATE from source and offline tools, NOT a measurement.** No phone was used. It tells the owner where to look first when [BD-085](kanban/rows/BD-0085.md) is run; every number can be wrong by 2x. Reproduce with `python tools/estimate_world_budget.py --runner luau.exe` (prints everything below); `tools/verify_world_budget.py` (in CI) fails when a cap in section 6 is exceeded. Inputs: `Config.luau` (`WorldCulling`, density), the real placement grammar (`BiomePlacement`, `BiomeMap`, `IslandLayout`, same harness as `verify_world_art.py`), `WorldGeneratedMeshes`, `CaveHubProps`, [docs 89](89-catch-rate-4.md), 104, 105, 106, `CombatConfig`, `NpcPredatorRules`, `LowPolyTexture`.

## 1. Rules of thumb used (not Roblox limits)
Low-end Android phone (about 3 GB RAM, 2019-2021 class). These are community-style planning numbers; replace them with what BD-085 measures.

| Item | Rule of thumb used |
| --- | --- |
| Parts attached and in range | about 3,000 |
| Triangles in the scene | about 250,000 |
| Total client memory | about 1,200 MB (crashes start near 1.5 GB on 3 GB devices) |
| Network receive | about 30 KB/s sustained |
| Live particles, cosmetic (dino auras, trails, event mutations; no weather) | about 300 |
| Live particles, whole scene incl. weather ([docs/126](126-fx-budgets.md), `fx_budget_report.py`) | 3,300 (PROVISIONAL ratchet) |
| Dynamic lights | 16 ([docs/104](104-cave-hub-design.md)) |

## 2. What the world places (playtest profile = BiomeKit, density 1.25; default = legacy art)
Placement output at seed 1404, density 1.25. Colliders are invisible parts that are never culled (**phone class only since [BD-496](kanban/rows/BD-0496.md), 2026-10-17: culled by the prop radius**, [146](146-phone-forecast-2026-10-17.md) s10; the counts below are the unculled model). **Triangles are the weakest number:** 1,175 of 3,551 playtest props use Roblox-generated meshes (`WorldGeneratedMeshes`) whose face counts are not recorded anywhere; I use 1,630 each (the cave hub's own provisional average, `CaveHubLayout`), range 500 to 3,000. The other props use the measured Blender kit counts.

| Kind | props | colliders | tris (est, 1,630 per generated mesh) |
| --- | ---: | ---: | ---: |
| tree | 614 | 614 | 1,000,820 |
| giant tree/rock | 48 | 54 | 78,240 |
| log | 56 | 56 | 91,280 |
| rock | 187 | 336 | 304,810 |
| shrub | 1,125 | 0 | 483,862 |
| groundcover | 1,517 | 0 | 32,980 |
| landmark | 4 | 14 | 2,034 |
| **Total** | **3,551** | **1,074** | **about 1.99 M** |

| Biome (playtest) | props | colliders | tris (est) |
| --- | ---: | ---: | ---: |
| fern (33% of area) | 1,638 | 399 | 853,522 |
| conifer (24%) | 974 | 350 | 646,740 |
| meadow (14%) | 432 | 64 | 168,490 |
| badlands (10%) | 188 | 127 | 161,828 |
| marsh (8%) | 246 | 30 | 68,666 |
| volcanic (11%) | 73 | 104 | 94,780 |

Default profile (kit off, `WorldArtMode = "Legacy"`): the old baked models, about **15,762 world parts plus about 8,320 legacy food parts**, no culling of those (culling only tracks `WorldKit`). If the kit were on at density 1: 2,800 props, 900 colliders, about 1.6 M tris (est).

Always loaded, never culled: 2,400 food pickups (hidden by `LocalTransparencyModifier` only), about 600 other parts (`verify_world_art` residual), the cave hub (**300 parts, about 410,800 tris provisional**, docs/104; hub budget limit 410 / 730 k).

## 3. Distance culling effect (Config.WorldCulling, docs/89)
Prop MeshParts parented within the radius x 1.15 hysteresis, nearest first, capped by the budget. Worst spot = worst centre on a 64-stud grid over the arena.

| Class (radius / budget) | at spawn (0, 30): props | tris (est) | worst spot: props | tris (est, range at 500..3,000 per mesh) | food visible (of 2,400) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Phone (190 / 1,400) | 683 | 328 k | 905 at (-160,-160) | 551 k (182 k .. 999 k) | about 614 |
| Tablet (280 / 2,400) | 1,632 | 865 k | 1,769 | 917 k | about 1,334 |
| Desktop (440 / 5,000) | 3,408 | 1.94 M | 3,419 | 1.92 M | all |

The phone budget (1,400) is never reached with radius 190; the radius does the work, so a smaller radius is the lever, not the budget. Culling removes render cost only: **culled props stay in memory** and **all parts replicate at join** (no StreamingEnabled), so "parts loaded at join" stays **about 7,625** (3,551 + 1,074 colliders + 2,400 food + 600) in the playtest profile and about 24,700 in the default profile.

Phone scene at the worst spot with low-poly dinos on: 905 props + 1,074 colliders + 614 food + 600 other + 119 dino parts = **about 3,312 parts**, **about 551 k triangles (est)** plus dinos.

**[BD-473](kanban/rows/BD-0473.md) update (2026-10-16, placement grammar v3: Small band, clearings, `colossal`; offline, same estimator, NOT a phone measurement).** Measured with `tools/estimate_world_budget.py` on main `d874050` before and with the change after: playtest MeshPart props 3,692 -> 3,569, colliders 1,058 -> 871, parts loaded at join 8,950 -> 8,640. Phone scene at the worst spot (now (-224, 160) instead of (-160,-160)): **3,643 -> 3,434 parts and 557,976 -> 452,134 triangles (est)**; phone at spawn: 698 -> 726 props kept but 325,762 -> 315,764 triangles and 187 fewer colliders. The clearings remove about 140 trees, 15 logs and the heavier colossal layer (47 giants -> 31 colossal); the Small band is the same number of shrub placements at bigger scales (1,256 -> 1,224). Still above the 250 k rule of thumb; BD-085 decides.

## 4. Dinos, particles, network
Peak 12 players + 5 NPCs (`NpcPredatorRules`: 2 + (12 - 1) // 3) = **17 dinos in one server**.

| Item | Legacy dinos (default AND playtest: `LowPolyDinos = false`) | Low-poly dinos (flag on) |
| --- | --- | --- |
| Parts per dino | 1,424 (compy, tyrannosaurus) to 2,400 (ankylosaurus) (resource models, 6 species counted) | 7 ([docs/105](105-lowpoly-patterns-and-tiers.md)) |
| Peak parts, 17 dinos | **24,208 to 40,800** | 119 |
| Peak triangles | about 194 k to 326 k (8 per wedge, ESTIMATE) | about 120 k (7,030 faces per species average, measured total 154,660 / 22) |
| EditableImage | n/a | 0.8 MiB per distinct dino, cap 24 distinct = 19.2 MiB of the 80 MiB budget (12 distinct = 9.6 MiB, measured) |

Legacy dinos dwarf the whole world (24 k to 41 k parts vs 7.6 k for props, colliders and food together). This is the largest single risk for any 12-player phone test, and **the playtest profile ships with legacy dinos**. Other species with no baked model in `resources/roblox` may differ.

Particles per second: cave 25 desktop / 10 phone (docs/104, flag off by default), cosmetics up to about 32 per dino (aura 8 to 12, trail ESTIMATE 20) x 17 = about 544/s if every dino wears both, weather concurrent cap 6,000 with phone density 0.5 (client; **0.25 since [BD-497](kanban/rows/BD-0497.md)**, tablet 0.5, desktop 1). Lifetimes of 0.5 to 1 s put cosmetic live particles near 300, at the phone rule of thumb. **Reconciled 2026-10-17 ([BD-499](kanban/rows/BD-0499.md), [115](115-decisions-log.md) PB1):** the 300 above is the COSMETIC figure only (model: 168 live with 12 players, clear sky); the whole scene including weather is counted as live particles = emitter Rate x mean Lifetime against 3,300 (docs/126), and the QA overlay's particles per second is a proxy of the cosmetic number. They are different measures, not two values of one budget. Weather alone is 2,536 live at the old phone density 0.5 and 1,268 at the BD-497 density 0.25 ([146](146-phone-forecast-2026-10-17.md) s10).

Combat replication (`CombatEnabled` is off in both profiles): HP is one byte per dino, `HpSendHz = 5`, sent as an attribute change (ESTIMATE 24 bytes each with overhead). Worst case 17 dinos all changing = 17 x 5 x 24 = **2.0 KB/s**; a typical fight of 6 = 0.7 KB/s. Far under 30 KB/s; combat is not a bandwidth risk. Join replication of 7.6 k parts is the real network load.

## 5. Top 5 things to measure first on the phone (BD-085, BD-322)
Use the playtest build, Phone class (short side under 600 px). Record device model, Android version, RAM, graphics quality setting.

1. **Dino cost with 2, 6 and 12 dinos on screen (flag off vs on).** Stats (Shift+F3 / in-game Performance Stats): Instances, Primitives, FPS; MicroProfiler (Ctrl+F6, on a phone: Settings > Performance) Render and Physics rows. Capture 10 s per count. Question: do legacy dinos (1.4 k to 2.4 k parts each) alone drop below 30 fps? Repeat with `LowPolyDinos` true.
2. **Frame time and triangles at the worst spot.** Stand at the spawn (0, 30) and at the SW conifer corner (about -160, -160); Stats: Triangles, Draw Calls, FPS, plus the admin F2 "World parts" readout (visible props / budget / radius). Capture MicroProfiler Render for 10 s. Compare with section 3: if fps is under 30 at 330 k tris, the generated-mesh triangle estimate (1,630) is too low; read real face counts then and lower the Phone radius.
3. **Memory.** Developer Console (F9, Memory tab): Total, `PlaceMemory`, Mesh and Texture parts, `GraphicsMeshParts`; at join, after 10 minutes, after 20 hatches and after fusion. Read `LowPolyImagesLive`, `LowPolyImagesMiB`, `LowPolyCacheDenied` attributes on workspace. Culling does not free RAM; this is the number that crashes 3 GB phones.
4. **Join time and join memory.** Time from tap to controllable character, the memory jump during load, whether the load gate ([BD-210](kanban/rows/BD-0210.md)) times out. All 7.6 k parts replicate at join. If slow, StreamingEnabled or fewer colliders (1,074 invisible parts) is the next lever.
5. **Cave hub (flag on) and effects.** In the hub with 12 players: Triangles (hub est. 410 k, provisional) and lights; then Developer Console Network (Data Receive KB/s) during a fight (`CombatEnabled` true) and with auras/trails and weather on, plus particle count in Stats. Thresholds are in section 1.

## 6. Caps in CI and honesty
`verify_world_budget.py` caps (value now / cap, about +20%): playtest props 3,551 / 4,300; kit parts with colliders 4,625 / 5,550; parts loaded at join 7,625 / 9,150; phone props at spawn 683 / 820; phone props worst spot 905 / 1,090; phone scene parts 3,312 / 3,980; phone scene triangles (est) 551 k / 660 k; low-poly dino parts 119 / 145; low-poly image MiB 19.2 / 24; combat KB/s 2.04 / 2.5. It also prints WARN (never fails) when the phone scene is over the section 1 rules of thumb: **all three currently warn** (3,312 parts vs 3,000; about 551 k tris vs 250 k; 7,625 parts at join vs 3,000). So by these rules of thumb the playtest world is **likely too heavy for a low-end phone**, which agrees with [docs/106](106-friends-playtest-readiness.md) (NO-GO for phones). The most likely fixes if BD-085 confirms it: smaller Phone radius, generated-mesh face reduction, `StreamingEnabled`, culling colliders, and switching on low-poly dinos after [BD-309](kanban/rows/BD-0309.md).

**Update 2026-10-17 ([BD-494](kanban/rows/BD-0494.md)):** the same estimate with every empty asset id filled (V3 trees, plants and ground props, colossal LOD, cave FBX, all image slots), plus texture memory, FX peaks and the cave lights, is [146 phone forecast](146-phone-forecast-2026-10-17.md); run it with `python tools/qa/phone_forecast.py --runner luau.exe`. The limits in section 1 now live in `tools/qa/phone_budgets.json`.

**Update 2026-10-17 (s1 pass, desktop Studio, NOT a phone, [evidence](evidence/2026-10-17-s1-pass/README.md)):** first `Stats` read of the playtest build. The Studio total (3.4 to 3.9 GB) contains the editor and cannot be compared with the 1,200 MB rule; the render and content tags sum to 418 MB at join and 545 MB after a 5-minute run plus all 7 weather events. `GraphicsTexture` grew 59.7 -> 87.6 -> 135.7 MB over that session (the PROPOSED 200 MiB texture budget is not crossed in Studio, but the growth is real), `GraphicsMeshParts` 4.4, `GraphicsParticles` 16, workspace parts 6,387 at join (cap 9,150). `LowPolyImagesMiB` was never set (no EditableImage in the run), so the 80 MiB budget is untested.

**Update 2026-10-17 ([BD-498](kanban/rows/BD-0498.md), [147](147-streaming-experiment-2026-10-17.md)):** the s5 item 4 lever "StreamingEnabled" was tried in Studio (desktop, not a phone): with every arena Model Persistent and three small fixes ([BD-506](kanban/rows/BD-0506.md), inert while the flag is off) parts held at join go from 8,539 to about 4,250 and the core loop still works; default streaming without the fixes is worse than none. Studio never unloaded, so the mid-run saving is unproven until the BD-085 phone run; the flip is [BD-502](kanban/rows/BD-0502.md) (LEAD decision ST1 in [115](115-decisions-log.md)).

**Update 2026-12-03 ([BD-1336](kanban/rows/BD-1336.md), offline, NOT a phone):** the guard now measures the scene the playtest build ships. `estimate_world_budget.py` has a `v3` profile (`estimate(runner, v3=True)`): WorldV3 round island, ToonWorld bushes, VegetationV2 ground cover thinned to WorldFill.CoverKeep, the WorldFill ground detail and set pieces (one MeshPart each, set pieces add a collider box), the real V3 food map (3,600) and the IslandLife phone pools. Old island to V3 playtest: MeshPart props 3,569 to 1,465 (92 of them world fill); kit parts with colliders 4,440 to 1,823; parts at join 8,640 to 6,023; phone props at spawn 726 to 468; worst spot 922 to 706; phone scene parts 3,434 to 2,749 (incl. 44 island life parts); phone scene triangles (est) 452 k to 720 k (586 round bushes and the fill pieces count at the 1,630 generated-mesh estimate, so this number is the least certain one). New caps (measured + about 20%): props 1,760; fill pieces 110; kit parts 2,190; at join 7,230; spawn 560; worst spot 850; scene parts 3,300; scene triangles 865 k; island life 53. The old island numbers stay in `estimate()['profiles']['playtest']` because verify_colossal_lod, verify_world_props and phone_forecast compare against them.


**Update 2026-12-03 ([BD-1349](kanban/rows/BD-1349.md), offline, NOT a phone):** triangle sources are now reported. `tools/mesh_tris.py` reads binary FBX, OBJ and GLB (no Blender needed) and writes `tools/mesh_tris.json`; `estimate_world_budget.py` reads it (`SHIPPED`, entries with `how = "studio"` override the 1,630 estimate) and prints "ids measured vs estimated"; `verify_world_budget.py` prints the estimated share. Result: all 10 ids whose mesh is a repo FBX were already measured (FBX counts equal WorldKitData, checked by `mesh_tris.py --check`), so the V3 phone worst-spot total stays 712,832 and no cap changed. But 29 of 35 placed ids (586 bushes, all trees and rocks, the 96 WorldFill pieces) are Roblox generate_mesh assets with NO repo file: they stay at the estimate, which is 99 percent of the phone triangle number (432 meshes x 1,630 = 704 k of 713 k). To make that number real, read the triangle count of each published asset in Studio (EditableMesh from the asset id) and add it to `mesh_tris.json` as `how = "studio"`; the 23 repo FBX of those ids are only the fallback models and are listed under `fallback`.

**Update 2026-12-03 ([BD-1373](kanban/rows/BD-1373.md) map fill, offline, NOT a phone):** the map fill (groves, tree lines, path shoulders, grove floor) raises the V3 playtest scene on purpose: MeshPart props 1,458 -> 2,361, parts at join 6,039 -> 7,447, phone props at spawn 490 -> 964, worst-spot phone scene parts 2,753 -> 3,667 and triangles (est) 712,832 -> 1,124,780. New caps in `verify_world_budget.py` (measured + about 5 percent): props 2,500; kit parts 3,450; at join 7,850; spawn 1,020; worst spot props 1,160; scene parts 3,900; scene tris 1,190,000. Evidence `docs/evidence/2026-12-03-map-fill/README.md`. Phone check (BD-085) still decides.
