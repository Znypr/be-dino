# 263 Dino sizes: one source of truth (audit, spec, findings, fix rows)

Written 2026-12-10 ([BD-1397](kanban/rows/BD-1397.md), size designer helper of the catch-loop team; owner ask 2026-12-10 "one should work on the sizes"). **Status: audit and spec only. No game code, no config, no profile change; the default build is unchanged.** Labels as in the handbook: **OWNER** (owner said it), **LEAD** (proposal, owner may overrule), **CODE** (what the source does today), **MEASURED** (Studio box, docs/evidence), **PROVISIONAL**. All heights are studs. Sources read: `ScaleLadder.luau`, `HubScaleRules.luau`, `HudRules.luau`, `PlayCuesRules.luau`, `GrowthStarRules.luau`, `DinosaurVisual.luau`, `Dinosaur.luau`, `CameraFraming.luau`, `WildCatchRules.luau`, `WildCatchService.luau`, `WildTagClient.client.luau`, `Config.luau`, [docs 139](139-giant-dino-vegetation-scale.md), 261, evidence 2026-10-17-camfit and 2026-10-17-species-sizes.

## 0. Short version

1. The size of a dino is **always** `species model height x drawn scale`. Species model height is ONE table (`ScaleLadder.Dino.species`, MEASURED, Compy 6.6 .. T-Rex 10.6). Drawn scale today = `growth scale (1 to 4) x BIG (1.2)`. The catch loop ([docs/261](261-catch-loop.md)) adds a **size word** (Tiny .. Jurassic) that multiplies on top.
2. The **size NUMBER** shown to kids (docs/261: 65 .. 105 base) is the same thing in friendlier units: `base number = 10 x target height of the species' unlock tier`. Number and body always grow by the same factor.
3. **There is no separate "Tiny / Big / Giant style modifier" in the code.** Only three things change size: growth (food), the BIG trait (x1.2) and, new in PR #737, the wild size word. Potions never change drawn size (HubScaleRules header). `AdminMutationScale` is a per-player mutation CHANCE multiplier, not a size (FoodService.luau:31). See finding 11.
4. **Biggest risk (finding 5):** docs/261 slice 3 would stack word x growth. A Jurassic T-Rex at full growth is 8 x 10.6 = **85 studs**, far above the 51 studs the camera, vegetation and hub were verified for. Fix: one cap on the total drawn scale (4.8), see section 5.
5. Four copies of the growth curve, two places that decide drawn scale, and two competing kid word ladders (BIGGER / BIG / HUGE / GIANT on the HUD vs Tiny .. Jurassic on the tags) need one owner each (findings 1, 2, 8).

## 1. Where size lives today (audit)

| What | Where | Value (CODE) | Role |
|---|---|---|---|
| Species model size | `ScaleLadder.Dino.species` (MIRRORED from `LowPolyDinoAssets` clone scale, MEASURED box) | 22 shipped + 9 secret rows, spawn heights 4.6 to 10.6 | THE per-species size. Rule [BD-232](kanban/rows/BD-0232.md): height 6.6 x 1.1^(tier-1), fly/water/armored by bulk, T-Rex king one step above tier 5 ([BD-992](kanban/rows/BD-0992.md)) |
| Growth curve | `HubScaleRules.growthScale` (ScaleLadder.Dino.maxScale 4, HudRules.sizeFor, DinosaurVisual.scaleForScore) | `min(4, sqrt(1 + growth/50))`, `GrowthPerFood = 0.1` | in-run growth, resets every run |
| BIG trait | `Config.BigScaleMultiplier` 1.2, `BigChance` 0.03 (Config.luau:575-577) | x1.2 | hatched copy trait; max drawn 4.8 |
| Drawn scale of the player | `Dinosaur.luau:42-53` `desiredScale` -> `HubScaleRules.scale` | growth x BIG; exactly 1 in the cave hub (HubScaleRules.luau:30) | the ONE place a player's drawn size is decided |
| Drawn scale of a wild dino | `WildCatchService.luau:103,146` | `Rules.Multiplier[word]` via `clone:ScaleTo` | second, separate decision (finding 8) |
| Size words | `WildCatchRules.luau:15-19` | tiny 0.5, small 0.7, normal 1, big 1.2, gigantic 1.5, jurassic 2 (Tiny/Small/Big OWNER, rest PROVISIONAL) | catch loop |
| Size number | `WildCatchRules.sizeNumber` | `TierBase x word x growthScale`, bases 65/75/80/90/95, king 105 | who can catch whom (x1.1 margin = `Config.PredationScoreMultiplier`) |
| HUD size words | `PlayCuesRules.Milestones` (`GrowthStarRules` reads it), `HudRules.BarFullGrowth = 60` | BIGGER, BIG, HUGE, GIANT at 25/50/75/100 % of a bar that ends at growth 60 (x1.48) | growth call-outs |
| Camera | `Config.CameraMinZoom 12`, `CameraMaxZoom 110`, `CameraFraming.MaxDistance 90`, `CameraFit.luau` | min zoom = 12 x max(scale, body ratio), cap 90 | keeps the body 26 to 56 % of the screen (camfit evidence) |
| Hit size | `HitSize`, `HitRadius.of`, `MouthReach` read `ScaleLadder.dinoRow` | derived from box x scale | bump and eating reach follow the drawn size |
| Vegetation | `ScaleLadder.Plants/Trees`, `BiomePlacement` | ground cover 1.9-4.8, small plants 4.2-12, trees 4.7-42, colossal 80-140 | world scale vs dino (docs/139) |
| Hub | `ScaleLadder.Hub` | gate 30 x 20, tunnel 22 wide x 30 high | every dino 1x in the hub (OWNER 2026-10-16) |

## 2. Base size of every species vs a Roblox R15 player

R15 reference = 5 studs tall (stand-in dummy in the Studio lineup). Height = Studio box height at scale 1 (`ScaleLadder`, MEASURED; the T-Rex and secret rows are partly estimates, BD-992 / [BD-606](kanban/rows/BD-0606.md)). Base number = docs/261 table (10 x tier target height rounded to 5; secret species are tier 1). "Run" = a normal 5-minute run (growth scale 1.52), "max" = 7,500 food (x4), "BIG max" = x4.8.

| Species | Tier | Base no. | Sized by | Height at start | x R15 | Length | Height at run | Height at max | Height BIG max |
|---|--:|--:|---|--:|--:|--:|--:|--:|--:|
| compy | 1 | 65 | height | 6.6 | 1.3 | 7.7 | 10.0 | 26.4 | 31.7 |
| raptor | 1 | 65 | height | 6.6 | 1.3 | 7.7 | 10.0 | 26.4 | 31.7 |
| gallimimus | 1 | 65 | height | 6.6 | 1.3 | 7.8 | 10.0 | 26.4 | 31.7 |
| microraptor | 1 | 65 | bulk | 6.2 | 1.2 | 7.5 | 9.3 | 24.6 | 29.5 |
| dimorphodon | 1 | 65 | bulk | 5.1 | 1.0 | 5.7 | 7.8 | 20.5 | 24.6 |
| stegosaurus | 2 | 75 | height | 7.2 | 1.4 | 11.7 | 11.0 | 29.0 | 34.8 |
| pachycephalosaurus | 2 | 75 | height | 7.2 | 1.4 | 8.4 | 11.0 | 29.0 | 34.8 |
| parasaurolophus | 2 | 75 | height | 7.3 | 1.5 | 9.7 | 11.0 | 29.0 | 34.8 |
| archaeopteryx | 2 | 75 | bulk | 5.3 | 1.1 | 5.9 | 8.1 | 21.2 | 25.5 |
| pteranodon | 2 | 75 | bulk | 4.6 | **0.9** | 6.9 | 7.0 | 18.5 | 22.2 |
| triceratops | 3 | 80 | height | 8.0 | 1.6 | 8.6 | 12.2 | 32.0 | 38.4 |
| baryonyx | 3 | 80 | height | 8.0 | 1.6 | 9.3 | 12.1 | 32.0 | 38.4 |
| brachiosaurus | 3 | 80 | height | 8.0 | 1.6 | 8.7 | 12.2 | 32.0 | 38.4 |
| ichthyosaurus | 3 | 80 | bulk | 5.6 | 1.1 | 11.1 | 8.5 | 22.3 | 26.7 |
| plesiosaurus | 3 | 80 | bulk | 7.7 | 1.5 | 8.3 | 11.8 | 31.0 | 37.2 |
| elasmosaurus | 4 | 90 | height | 8.8 | 1.8 | 10.7 | 13.3 | 35.1 | 42.1 |
| therizinosaurus | 4 | 90 | height | 8.8 | 1.8 | 10.2 | 13.3 | 35.1 | 42.1 |
| ankylosaurus | 4 | 90 | bulk | 5.9 | 1.2 | 9.9 | 8.9 | 23.5 | 28.2 |
| quetzalcoatlus | 4 | 90 | bulk | 6.1 | 1.2 | 8.0 | 9.3 | 24.5 | 29.4 |
| spinosaurus | 5 | 95 | height | 9.7 | 1.9 | 12.1 | 14.7 | 38.6 | 46.4 |
| mosasaurus | 5 | 95 | bulk | 5.8 | 1.2 | **16.9** | 8.8 | 23.1 | 27.7 |
| tyrannosaurus (king) | 5+1 | 105 | height | 10.6 | 2.1 | 11.4 | 16.1 | 42.5 | **51.0** |

Secret species (tier 1 for size, base 65): chickosaurus, pigeon, dodo, duck, foxosaurus 6.6 (1.3 x R15); penguin, budgiesaurus, cockatoosaurus 6.1-6.7; eaglesaurus 5.5. All are Compy-sized by design (ScaleLadder.luau:76-83).

Reading the table: every species starts between 0.9 and 2.1 x a player. The T-Rex is the tallest and bulkiest at every growth step (BD-992). Long swimmers (Mosasaurus) and the Stegosaurus are longer than tall by design.

## 3. Size per growth stage

Growth scale = `min(4, sqrt(1 + growth/50))`, growth = food x 0.1 (CODE). Times to reach are docs/139 section 0 (a normal run is about 650 food; the owner kept this pacing, Q1).

| Stage | Food | Growth scale | Compy | T-Rex | Roughly | Small spawn: drawn scale, Compy / T-Rex ([BD-1419](kanban/rows/BD-1419.md)) |
|---|--:|--:|--:|--:|---|---|
| spawn | 0 | 1.00 | 6.6 | 10.6 | start of every run. **OWNER 2026-12-10: "spawn size should be like 4 studs or so, so the dinos start smaller"** | 0.60: 3.96 / 6.4 |
| run (HUD "GIANT" bar full at x1.48) | about 650 | 1.52 | 10.0 | 16.1 | a normal 5-minute run | 1.19: 7.9 / 12.6 |
| mid | 1,500 | 2.0 | 13.2 | 21.2 | about 11 minutes | 1.73: 11.4 / 18.4 |
| long | 4,000 | 3.0 | 19.8 | 31.9 | about 31 minutes | 2.87: 18.9 / 30.5 |
| max | 7,500 (cap) | 4.0 | 26.4 | 42.5 | about 58 minutes | 4.00: 26.4 / 42.5 (unchanged) |
| BIG max | 7,500 | 4.8 | 31.7 | 51.0 | rare (3 % BIG) | 4.80: 31.7 / 51.0 (unchanged) |

Size number follows the same factor: a Normal Compy is 65 at spawn, 99 at run size, 260 at max. In the hub every dino is exactly x1 (HubScaleRules).

### 3.1 Small spawn (BD-1419, flag `Config.SmallSpawnEnabled`, default off, playtest on)

**OWNER 2026-12-10:** "spawn size should be like 4 studs or so, so the dinos start smaller". **LEAD design** (this is CODE behind the flag): the growth scale s is unchanged; the DRAWN growth scale is `p + (s - 1) x (4 - p) / 3` with `p = Config.SmallSpawnScale = 0.6` (PROVISIONAL), in ONE pure function `HubScaleRules.drawnGrowthScale(score, smallSpawn, spawnScale)`. A fresh dino is 0.6 of the old spawn size (Compy 3.96 studs, about 0.8 x an R15; T-Rex 6.4); at s = 4 the result is exactly 4, so the max (x4), BIG max (x4.8), camera cap, vegetation and hub envelope of section 5 do not move. The drawn scale reaches 1 (the old spawn size) at growth 41.5 (about 415 food, a bit under 4 minutes of a normal run).

- **Who follows it.** `Dinosaur.desiredScale` passes the flag to `HubScaleRules.scale`, so VisualScale (body, collider `MovementEnvelope.collider`, contact shadow, hit radius through `HitRadius.of` with the new `HitSize.PlayerMinScale` floor 0.5, camera via `CameraFit`) all follow it; `MouthReach` lowers its scale floor to `SmallSpawnScale` with the flag on. The catch-loop size number of the player (`WildCatchService`, `WildTagClient`) reads `drawnGrowthScale`, so number and body stay in step (finding 8 is not fully fixed: the wild side still has its own path).
- **Cave hub.** Unchanged OWNER rule: exactly x1 in the hub, so a fresh dino is a bit bigger in the hub (1) than when it steps onto the island (0.6).
- **Flag off.** `drawnGrowthScale` returns `growthScale` bit for bit; `verify_hub_scale.py` asserts it for 18 scores x BIG x hub states.
- **HUD bar.** `HudRules.barFill` is a fraction of the growth scale; the remap is linear in s, so the bar fill is the same with or without the flag (no change needed).
- **Camera (finding 7).** `CameraFraming.minZoom` keeps its floor of 1 on purpose: the minimum zoom stays 12 studs while the dino is under scale 1, so a fresh dino looks about 0.6 as tall on screen (about 15 to 34 % of the screen height instead of 26 to 56 %) and the world looks bigger, which is the point of "start smaller". Pulling the camera in to about 7 studs would put the lens in the ground cover (1.9 to 4.8 tall). From drawn scale 1 the camera grows with the body as before. Studio check still open ([BD-1405](kanban/rows/BD-1405.md)).
- **Catch balance (changes with the flag on; kept behind the same flag).** A fresh Normal Compy is 39 instead of 65 (T-Rex 63 instead of 105). It can catch a Tiny tier-1 dino (33) at once, but a Small tier-1 (46, needs 50) only after about 160 food (about a minute and a quarter), a Normal tier-1 (65, needs 72) after about 540 food (about 4 minutes; flag off it needs about 105 food). In the start meadow (45 % Tiny, 45 % Small, 10 % Normal; tier weights 70/20/7/2.3/0.6) about a third of the spawns are green at the very start instead of almost 9 in 10 (arithmetic from WildCatchRules, not measured in play).
- **Wild dinos are unchanged** (size words multiply today's spawn size). With the flag on, a wild "Normal" Compy (6.6 studs, 65) is bigger than a fresh player Compy who is also called Normal (3.96, 39): the word "Normal" no longer means "your size at spawn". Not changed; see the owner question in section 9.
- **Not covered.** `CombatStats` clamps its combat scale to at least 1 (`CombatConfig.MinScale`), so a 0.6 dino fights like a 1 (all fresh players are equal, so fair); `ContactShadowRules` keeps its 4-stud minimum disc width (a bit wider than a 2.1-stud body); the `ScaleLadder.Dino.stages` table and [docs/114](114-handbook.md) s8.1 list the flag-off numbers.

## 4. What the size words multiply

The word multiplies the species base number AND the drawn body, so number and body stay in step (docs/261 section 2.2). CODE today: wild dinos only; a player only has Normal, or Big for the BIG trait.

| Word | Multiplier | Number: Compy / T-Rex | Height: Compy / T-Rex | Source |
|---|--:|---|---|---|
| Tiny | 0.5 | 33 / 53 | 3.3 / 5.3 | OWNER |
| Small | 0.7 | 46 / 74 | 4.6 / 7.4 | OWNER |
| Normal | 1.0 | 65 / 105 | 6.6 / 10.6 | OWNER (new neutral word) |
| Big | 1.2 | 78 / 126 | 7.9 / 12.7 | OWNER; same as the BIG trait |
| Gigantic | 1.5 | 98 / 158 | 9.9 / 15.9 | PROVISIONAL |
| Jurassic | 2.0 | 130 / 210 | 13.2 / 21.2 | PROVISIONAL |

Studio proof: `docs/evidence/2026-12-10-sizes/lineup-words-vs-r15.jpg` (Compy at each word next to a 5-stud R15 stand-in) and `lineup-stages-and-words.jpg` (both rows: growth stages back, words front). Pictures use the CompyRig master scaled so its height equals 6.6 x multiplier (the rig is a stand-in; its proportions are not the shipped low-poly Compy).

## 5. Hard caps (the envelope everything was verified for)

| Limit | Value | Why / source |
|---|---|---|
| Largest drawn scale | **4.8** (growth 4 x BIG 1.2) | camera, vegetation and screen fit were checked up to here (CameraFraming.luau:15 comment, [BD-513](kanban/rows/BD-0513.md); camfit evidence) |
| Largest drawn dino | T-Rex 51.0 studs tall; widest body about 8 x 4.8 | ScaleLadder rows x 4.8 |
| Camera | min zoom 12 x max(scale, body ratio), capped 90; user max zoom 110; occlusion off beyond 100 | CameraFraming.luau:15, Config.luau:32-33 |
| Phone screen fit | body 26 to 56 % of the screen height at scale 1, 2, 4 for all 22 species; docs/139 target 38 to 55 % | camfit README, docs/139 Q8 |
| Hub, doors, caves | every dino x1 in the hub; tallest dino at 1 is T-Rex 10.6; gate mouth 30 x 20, tunnel 22 wide x 30 high, so the T-Rex clears the gate by about 2 x | HubScaleRules.luau:9, ScaleLadder.Hub |
| Vegetation | ground cover 1.9-4.8, small plants 4.2-12, ordinary trees 4.7-42, colossal 80-140, nothing between 42 and 80 | docs/139 sections 5, 9; a max dino outgrows ordinary trees on purpose (Q3 (a)) |
| Pickup size | berry 0.7, fruit 1.0, egg 1.3; food does not grow with the dino | ScaleLadder.Food, docs/139 Q10 |
| Hit radius | clamped 0.8 to 14 | WildCatchService.luau:174, :193 |
| Wild dino tag | placed at model height - 1.5, at least 2.5 | WildTagClient.client.luau:82-84 |

**LEAD proposal (single cap):** the TOTAL drawn scale of any dino, player or wild, is `min(4.8, word multiplier x growth scale x 1)`; the BIG trait IS the Big word (never both). The size NUMBER uses the same capped product, so body and number never part. Consequences: a Normal player stops growing at 4 (as today); a Big at 4.8 (as today); a Gigantic or Jurassic caught dino reaches 4.8 sooner (Jurassic starts at 2.0, so it has only x2.4 of growth left); max number: Compy 312, T-Rex 504. Wild dinos never exceed 2.0 (T-Rex 21.2), inside the envelope. Alternative (not picked): let words stack to 8 and rebuild camera, vegetation and phone checks for 85-stud dinos, which is the cost docs/139 calls out for colossal art.

## 6. Kid words

Rules ([docs/72](72-ui-copy-and-asset-standards.md), [docs/160](160-agent-brief.md)): short, obvious words, whole numbers, text at least 14 px, never "x1.2", "multiplier" or decimals.

| Place | Today (CODE) | Proposal (LEAD) |
|---|---|---|
| Wild tag, My Dinos, toasts | Tiny / Small / Normal / Big / Gigantic / Jurassic + whole number ("Small 74") | keep; this is THE size vocabulary |
| HUD growth plate (GrowthStarEnabled) | SMALL, BIGGER, BIG, HUGE, GIANT, MAX | with the catch loop on show `SIZE 84` only (docs/261 slice 6); until then rename so no plate word equals a tag word (BIG and GIANT clash with Big and Gigantic) |
| Growth call-outs (GrowthPop, PlayCuesRules) | "Bigger!", "Big dino!", "Huge!", "Giant!" | "Bigger!", "Much bigger!", "Huge!", "Biggest yet!" (no tag words) |
| Shop odds line | "Normal size: 97%, BIG (Rare): 3%. Size only, 20% bigger." (ShopOdds.luau:43) | keep (it is a disclosure, docs/43); change "BIG" to "Big" when the tags go live so the word is the same everywhere |
| Species facts (Index) | none | optional later: "Tall as 2 players" is allowed (whole number), never studs |

## 7. Findings (numbered, with file:line)

1. **Growth curve is copied four times.** `min(4, sqrt(1 + g/50))` in `HubScaleRules.luau:15-18` (the real one), `DinosaurVisual.luau:40-42`, `HudRules.luau:12,37-40`, and the cap again in `ScaleLadder.luau:38`. A retune of one silently breaks the bar or the body. Fix: all call `HubScaleRules.growthScale`; verifier asserts equality at sample points.
2. **HUD "GIANT" is reached at x1.48.** `HudRules.luau:45-47` (`BarFullGrowth = 60`) and `PlayCuesRules.luau:77-82`: the bar full word is GIANT at about a normal 5-minute run, while the real top is x4/x4.8 and the catch words add "Gigantic" and "Jurassic". Three "big" ladders disagree.
3. **BIG x1.2 is stored twice.** `Config.luau:577` and `WildCatchRules.luau:18` (`big = 1.2`); `verify_wild_catch.py:87` only checks the literal, not equality with Config. Also `ScaleLadder.luau:39`.
4. **Base numbers are a second hard-coded table.** `WildCatchRules.luau:23-25` (65..95, king 105); the verifier recomputes them from `ScaleLadder.Sizing`, so this is safe but must stay in the verifier (do not remove).
5. **Words stack past the verified envelope (slice 3 risk, not built yet).** Word x growth is up to 8 (Jurassic) vs the 4.8 cap; Jurassic T-Rex = 85 studs, Jurassic Compy = 52.8. `CameraFraming.luau:15` cap 90 would clip it (the 4.8 widest body already needs 89.2), docs/139 vegetation and hub were not checked for it. docs/261 section 2.2 says "largest drawn size is 31.7": that is the Compy; the T-Rex is 51.0 (BD-992).
6. **Hub rule must cover words.** `HubScaleRules.luau:28-31` forces x1 only for its own inputs. A caught Jurassic T-Rex at 21.2 does not fit the 20-high gate (ScaleLadder.Hub gate), so slice 3 must route the word through the same function and keep x1 in the hub.
7. **Camera never zooms in for small bodies.** `CameraFraming.luau:31` clamps the scale to at least 1, so an equipped Tiny (x0.5) or Small (x0.7) Compy is framed like a Normal one and looks half size on screen. Acceptable for feel, but decide on purpose.
8. **Two sites decide drawn scale.** Player: `Dinosaur.luau:42-53` (growth x BIG). Wild: `WildCatchService.luau:103,146` (word). The number is computed in a third place (`WildCatchService.luau:189-190`, `WildTagClient.client.luau:158`). Fix: one pure function `ScaleLadder.drawnScale(word, growth)` and `ScaleLadder.sizeNumber(...)` that all three call.
9. **Number vs body for bulk species.** Mosasaurus base 95 but 16.9 long and 5.8 tall: a Compy at growth 1.65 (107, 10.9 tall, 12.7 long) can already catch a Normal Mosasaurus that is 4 studs longer. Correct by the bulk rule (BD-232) but kids read length. Cheap fix: keep, and say so in the Index text; or size the tag number for these species by length (changes BD-232, owner call).
10. **Stale text.** `HudRules.luau:12,36` cite `Dinosaur.scaleForScore` (now `DinosaurVisual.luau:40`); docs/139 lines 60, 137 say T-Rex BIG 49.4 (now 51.0, BD-992), line 217 proposes camera cap 60 (CODE 90); docs/261 section 2.2 largest drawn size (see 5).
11. **The owner's "Tiny / Big / Giant style modifiers" do not exist as style items.** Code has BIG (`Config.luau:575-577`), the wild words (`WildCatchRules.luau:15-19`) and growth. `AdminMutationScale` (`FoodService.luau:31-61`) scales mutation chance. Potions change growth speed only. If "style" (the Style station) should ever change size, that is a new rule that must go through the cap in section 5.
12. **Smallest species is below an R15.** Pteranodon 4.6 (0.9 x R15), Dimorphodon 5.1; Tiny Pteranodon would be 2.3 studs and the tag floor is 2.5 (`WildTagClient.client.luau:84`), fine, but hit radius floor 0.8 (`WildCatchService.luau:174`) should be re-checked at x0.5 on a phone.
13. **Legacy visual size.** The non-low-poly Compy is about 5.5 studs (ScaleLadder.luau:34); a wild dino drawn by the legacy path (`WildCatchService.luau:165`) uses `Visual.render(model, scale, ...)` while the low-poly path uses `ScaleTo`; both give the word multiplier but only the second has a measured box. Not verified in Studio.

## 8. Fix list (kanban rows; spec first, no game code in this PR)

| Row | Title | Priority | What |
|---|---|---|---|
| [BD-1401](kanban/rows/BD-1401.md) | One growth curve and one drawn-scale function | P1 | `ScaleLadder`/`HubScaleRules` own `growthScale`, `drawnScale(word, growth)` (capped 4.8) and `sizeNumber`; DinosaurVisual, HudRules, Dinosaur, WildCatchService, WildTagClient call them; verifier asserts all copies equal (findings 1, 3, 8) |
| [BD-1402](kanban/rows/BD-1402.md) | Size cap 4.8 for words x growth, hub x1 for words | P1 | implement section 5 before docs/261 slice 3 equips caught words; extend `verify_hub_scale.py` and `verify_camera_framing.py` with Jurassic; add camera check for a capped Jurassic Compy (findings 5, 6) |
| [BD-1403](kanban/rows/BD-1403.md) | One kid word ladder for size | P2 | rename HUD plate/call-out words so none equals a tag word; plate shows the number with the catch loop on (finding 2, section 6) |
| [BD-1404](kanban/rows/BD-1404.md) | Fix stale size text | P3 | HudRules comments, docs/139 numbers, docs/261 section 2.2 largest drawn size (finding 10) |
| BD-1405 | Studio check: Tiny/Small phone legibility and camera | P2 | Tiny and Small equipped dino on an 844 x 390 phone view, hit radius and tag at x0.5; decide on camera floor (findings 7, 12) |
| [BD-1406](kanban/rows/BD-1406.md) | Owner decision: bulk species number | P3 | keep BD-232 bulk for fly/water/armored in tag numbers, or use length for Mosasaurus-like swimmers (finding 9); ask the owner |
| BD-1419 | Small spawn (OWNER 2026-12-10 "like 4 studs") | P1 | built behind `SmallSpawnEnabled` (playtest on), section 3.1; Studio and phone look still open |

## 9. Owner questions

1. **Cap total drawn scale at 4.8 (recommended), or let Gigantic and Jurassic dinos grow past it?** Past it means 85-stud dinos, new camera, vegetation and phone work. **ANSWERED (LEAD 2026-12-10, owner may overrule, [docs/115](115-decisions-log.md)):** YES, cap the total drawn scale at 4.8.
2. **Is "Jurassic" (x2) and "Gigantic" (x1.5) the right top end?** Both are PROVISIONAL; a wild Jurassic T-Rex is 210 and needs a Normal Compy at growth about 3 (about 30 minutes) to catch. **ANSWERED (LEAD 2026-12-10):** keep both, still PROVISIONAL until a Studio play-mode check shows them next to a big plaza prop.
3. **(BD-1419) Should wild dinos start smaller too?** With small spawn on, a wild "Normal" Compy is 6.6 studs while your fresh Compy is about 4 and is also called Normal. Keep the words as they are (recommended for now: the first catches are Tiny ones), or scale the wild sizes down by 0.6 as well. **ANSWERED (OWNER 2026-12-10, "Shrink them too", [BD-1420](kanban/rows/BD-1420.md)):** with `SmallSpawnEnabled` every wild dino is drawn AND numbered at `SmallSpawnScale` (0.6), so a wild Normal Compy is 3.96 studs and number 39, the same as a fresh Compy; catch odds at spawn return to the flag-off ones.

## 10. What is not verified

No game code ran: tables come from reading the source and the existing MEASURED boxes (T-Rex row is an estimate, BD-992). The Studio lineup is a stand-in (rig master scaled to the intended heights), edit-mode captures only; nothing was checked on a phone, in the hub, or in a play session. Growth-time minutes are from docs/139, not re-measured.
