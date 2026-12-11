# 253 Biome identity cards: landmark, play rule, water and weather per biome (BD-1327, 2026-12-03)

Status: **SPEC.** No game code changed. Every number is PROVISIONAL (LEAD) until a Studio and phone check. Builds on [250](250-biome-overhaul-and-rotation.md) (rotation, looks), [251](251-biome-craft-and-map-plan.md) (kits, placement) and [252](252-genre-benchmark-and-ai-tool-scan-2026-12.md) #2.

## 1. Why
Creatures of Sonaria tells its biomes apart by a **landmark + a hazard + a water rule**, not by colour (docs/252 s1). Our island already swaps colour, fog, terrain and plants every 8 minutes ([BD-1314](kanban/rows/BD-1314.md), [BD-1315](kanban/rows/BD-1315.md)). What is missing: one thing per biome that **plays** differently, so a kid says "it's ice time, let's slide" and not only "it's white now".

## 2. Rules every card follows
1. **Kid-safe.** No damage, no death, no lost size, food, eggs or dino. A "hazard" only bumps, slows a little or changes the path. Worst case: you walk around it.
2. **Fair egg pace ([docs/119](119-catch-rate-15-per-run.md)).** About 15 run eggs per 5-minute run. A run (5 min) often sits inside one biome (8 min), so each biome alone must stay within **-5 % to +10 %** of the calm food per minute (120-140). Rules that add food take it from the same zone's food map; they never add a second food layer.
3. **One icon, one short line** on the title card (docs/250 lesson 5). No numbers like "x1.15" in kid text ([docs/72](72-ui-copy-and-asset-standards.md)).
4. **Same layout.** Paths, plaza, shops, food positions and colliders stay; the rule rides on what is there (docs/250 s4). The only collider change is the frozen lake (B below), which only adds a floor.
5. **Calm setting and Reduce Motion** (docs/72): every launch, shake or slide has a gentle version (puff only, no launch; normal grip).
6. **Flag off by default** (`BiomeIdentityEnabled`, needs `BiomeRotationEnabled`); on in the playtest profile only once the slice passes its gate.
7. **Art:** final meshes and textures from Blender, the owner, or a generate_mesh draft that passes the close-up check (docs/250 s8, docs/252 s3). Nothing code-drawn.

## 3. The cards
What exists today is named; "new" means not built yet.

### Sunny Meadow (home)
- **Landmark:** the fossil statue (meadow site) and the giant tree, as today.
- **Play rule:** none. Meadow is the calm home biome: easy eating, the baseline every other biome is measured against.
- **Water and weather:** lagoon at its normal level; light rain showers (rain pool).
- **Food look:** today's red berries and oranges.
- **Sound:** birds, bees, soft breeze.
- **Title line:** "Sunny Meadow! Easy eating."
- **Later idea (no row):** a butterfly trail that leads to a berry patch.

### Jungle
- **Landmark:** the giant tree as a vine-wrapped banyan, the waterfall at full flow (variants under [BD-1317](kanban/rows/BD-1317.md)).
- **Play rule: Fruit shake (new).** Bump a big canopy tree and 3 fruits drop at its feet, then that tree rests for about 30 s. The fruits come from that zone's own food map (moved, not added), so egg pace stays the same.
- **Water and weather:** lagoon about 1 stud higher (lush); warm rain is more likely (rain pool weight up); mist motes (today's particle).
- **Food look:** mangoes and banana bunches (food skins, BD-1317).
- **Sound:** tropical birds, frogs, water drips.
- **Title line:** "Jungle! Bump big trees for fruit."

### Desert Canyon
- **Landmark:** the lagoon arch as a red sandstone arch; the spire and ledge rocks of the desert kit; the fossil dig set piece (WorldFill).
- **Play rule: Oasis drink (new).** Walk into the oasis water: "Cool!" and a short run boost (proposal: +15 % speed for 30 s, then 60 s before it works again). Gives the oasis a reason to visit and a short trip across the open sand.
- **Water and weather:** the lagoon shrinks to a small oasis (lower level, smaller disc); a heat shimmer (mirage) far out on the sand; heat wave and sandstorm pool (sandstorm rig = BD-1317).
- **Food look:** pink cactus fruit; amber shows a little more often near the fossil dig (same total food points).
- **Sound:** dry wind, cicadas.
- **Title line:** "Desert! Drink at the oasis to run fast."

### Frozen Tundra
- **Landmark:** the waterfall frozen into ice (variant, BD-1317); ice spires and snowy ledges of the tundra kit.
- **Play rule: Frozen lake (new).** The lagoon freezes into a flat ice floor you can walk and **slide** on. A shortcut across the beach (Sonaria's land bridge, docs/252), and kids love sliding. Calm setting: normal grip.
- **Water and weather:** lagoon frozen solid (the water disc becomes walkable ice; today it is decorative and has no collisions); light snowfall all the time; blizzard pool.
- **Food look:** frosted snowberries and frost apples.
- **Sound:** winter wind, crunchy snow steps, soft ice creaks.
- **Title line:** "Tundra! The lake is ice. Slide!"

### Volcano
- **Landmark:** the volcano cone with its calm crater smoke and glow (today). Lava stays in the crater only; no lava on paths (docs/251 s4).
- **Play rule: Steam vents (new).** About 6 small vents on open ground. Every 40-60 s a vent glows for 2 s (warning), then puffs steam: a dino on it gets a soft hop up (no damage) and 3-5 treats pop out around it, taken from that zone's food map. Calm setting: puff and treats, no hop.
- **Water and weather:** the lagoon becomes a warm hot spring (steam over the water, warmer tint); soft ash flecks fall (today's volcano particle at low rate); volcanic bloom and earthquake pool.
- **Food look:** dragon fruit and amber chunks (no painted glow, docs/250 s8).
- **Sound:** soft distant rumble, bubbling spring, crackle (soft, never scary).
- **Title line:** "Volcano! Steam vents pop treats."
- **Not here:** extra mutation chance from ash fall. Mutations stay on weather and sky events ([BD-1328](kanban/rows/BD-1328.md)), so balance stays in one place (owner question 2).

## 4. Ranking (fun / effort)
Fun 1-5 is our player-role guess; effort S under a day, M a few days. Phone impact against [docs/107](107-offline-mobile-budget.md) (about 3,000 parts in range).

| Rank | Slice | Fun | Effort | Needs art | Owner decision | Phone impact | Row |
|---|---|---|---|---|---|---|---|
| 0 | Base: rule data, water rule per biome, title lines | 3 | M | no | no | 0 parts (the lagoon disc changes level, size, material) | [BD-1342](kanban/rows/BD-1342.md) |
| 1 | Tundra frozen lake | 5 | S-M | no (Ice material) | no | 0 parts; one collider switch | [BD-1343](kanban/rows/BD-1343.md) |
| 2 | Volcano steam vents | 5 | M | vent mesh ([BD-1347](kanban/rows/BD-1347.md)) | no | +6 parts, +6 emitters in volcano only; inside the weather particle budget | [BD-1344](kanban/rows/BD-1344.md) |
| 3 | Jungle fruit shake | 4 | M | no | no | 0 parts (existing trees and food) | [BD-1345](kanban/rows/BD-1345.md) |
| 4 | Desert oasis drink and mirage | 3 | S-M | mirage texture (BD-1347) | yes: boost size | 0-1 parts, 1 client emitter | [BD-1346](kanban/rows/BD-1346.md) |
| - | Art batch: vent mesh, mirage shimmer texture | - | M | yes (Blender / owner) | no | counted above | BD-1347 |
| - | Meadow butterfly trail | 2 | S | maybe | no | small | idea, no row |

Landmark variants (banyan, sandstone arch, frozen waterfall), food skins and sound beds are already in BD-1317; this doc only says which one belongs to which card. Sound ids in `WeatherSounds.luau` are empty slots for owner uploads ([docs/120](120-pending-owner-uploads-checklist.md)).

## 5. Gate per slice
1. Screenshot test (docs/251 s9) still passes, plus a **play test**: a tester does the biome's rule within 1 minute without being told how, from the title line only.
2. Egg pace: 5 playtest runs in that biome (`tools/telemetry_report.py`, docs/119 s5) stay within -5 % / +10 % of the calm food per minute.
3. Nothing lost: no damage, no size, food or egg loss; a dino can never get stuck (ice edge, vent hop, oasis).
4. Calm setting and Reduce Motion versions checked.
5. Phone: parts and particles within docs/107 and `WeatherLooks.Budget`.
6. Kid text: `python tools/lint_kid_text.py --baseline` passes for the title lines.

## 6. Open questions for the owner
1. **Oasis boost size** (balance): +15 % speed for 30 s, 60 s rest? Recommendation: yes, provisional, tuned in the playtest.
2. **No extra mutation chance in the volcano**: mutations stay on weather and sky events (BD-1328). Recommendation: yes.
3. **Meadow has no rule** (calm home biome). Recommendation: yes; the butterfly trail can come later.
