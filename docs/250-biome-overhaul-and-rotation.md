# 250 Biome overhaul and biome rotation (plan, 2026-11-23)

Owner 2026-11-23:
- "research different bioms and how popular roblox experiences show them, then plan different bioms and work with chatgpt to create a dashboard with a biome overhall, where different vegetation and atomosphere is created"
- Earlier the same day: "instead of having differnet biomes on the map, how about every few minutes - similar to steal an egg where there is night and everything is closed up and reset - we have an event where the map is updated from 1 biome to another, which mean during biome events different dinos are hatchable or so. like we go from a desert biome, to a quick storm, which updates the map to a jungle biome or so."

Craft layer (what each biome kit needs, placement, ground patches, shared core kit): [251](251-biome-craft-and-map-plan.md).
Identity cards (landmark, play rule, water and weather per biome, [BD-1327](kanban/rows/BD-1327.md)): [253](253-biome-identity-cards.md).
Depth rings (2026-12-14, distance bands from the plaza on the same island; the biome skin keeps rotating): [273](273-run-loop-stamina-cargo-depth.md).

Status: PLAN, owner picks done (section 7). Colours, timings and boosts stay PROVISIONAL until Studio tuning. Board: the Design Board, Map page ("Biome overhaul").

## 1. What popular Roblox games do (research 2026-11-23)
Sources were web guides and wikis. Numbers they disagreed on are left out.

| Game | Biome model | Timed change | Tie to rewards |
|---|---|---|---|
| Grow a Garden | One plot, weather layered on top (rain, frost, blood moon, aurora) | Night about 10 min; rare weathers, some with a warning | Each weather gives a crop mutation with a sale multiplier |
| Steal an Egg | 9 biomes gated by speed (forest to cosmic) | Night every few minutes: countdown, then everyone is reset to the start | Eggs grow 30x faster at night; the farthest biome gives the best pets |
| Creatures of Sonaria | Named regions plus a global season cycle (about 2 min per season) | Weather about 5 min (rain, blizzard, heat wave, ash fall) plus disasters | Weather changes growth, egg speed and food; event creatures return later |
| Fisch | Islands; seasons of many hours, weather by chance | Rainbow follows rain; starfall is rare | Rare weather gives luck x10 or unlocks items; totems let players call weather |
| Adopt Me | Whole-map seasonal reskin (winter, Halloween) | Weeks | Event pets |
| Steal a Brainrot | Admin weather (lava, a red sky) | 15 to 20 min | Money multiplier |

Lessons we take:
1. **Reskin, don't rebuild.** Keep the layout, paths, plaza, cave, food spots and colliders. Swap terrain colours, vegetation, sky, fog, light and particles (Adopt Me).
2. **The change is an event.** A warning banner with a timer comes first, then a short storm hides the swap, then a title card (Grow a Garden warnings, Steal an Egg countdown).
3. **Kids should see 2 to 3 biomes per visit.** So a biome lasts minutes, not hours.
4. **Never lock a dino behind a missed biome.** A biome boosts its featured dinos. Every dino stays hatchable everywhere (Sonaria brings event creatures back).
5. **One icon and one short line per boost.** No x150 multipliers.
6. **Cheap first.** Atmosphere presets and terrain colours are cheap; a vegetation kit per biome is the expensive part.

## 2. The biomes
These are concept sheets from ChatGPT (`docs/evidence/2026-11-23-biome-overhaul/`). All are the same island in the same toy style.

| Biome | Look | Signature pieces | Weather pool | Featured dinos (proposal) |
|---|---|---|---|---|
| Sunny Meadow (home) | Warm golden light, flower fields | Round fruit trees, flowers, butterflies | clear, rain | Triceratops, Pachycephalosaurus, Compy |
| Jungle | Layered canopy, misty teal light, fireflies | Giant leaves, vines, ferns, mossy rocks, buttress trees | rain, thunderstorm | Raptor, Parasaurolophus, Brachiosaurus, Microraptor |
| Desert Canyon | Red-orange mesas and arches, hot haze, dust | Round flowering cacti, dry grass, bleached fossils, dunes | clear, heat wave, sandstorm | Stegosaurus, Gallimimus, Ankylosaurus |
| Frozen Tundra | Snow, ice crystals, cool blue light, snowfall | Snow pines, ice spikes, frozen pond, snow mounds | blizzard, northern lights | Therizinosaurus, Pteranodon, Ichthyosaurus |
| Volcano | Dark rock, glowing lava, ash, red-orange sky | Charred trees, lava streams, glowing crystals | volcanic bloom, earthquake | Tyrannosaurus, Spinosaurus, Baryonyx |
| Misty Swamp (rare special, later) | Purple-green dusk, fog, glowing mushrooms | Mangroves, lily pads, glow mushrooms | rain, blood moon | Elasmosaurus, Plesiosaurus, secret species |

## 3. Rotation
- **Order:** a fixed loop (Meadow, Jungle, Desert, Tundra, Volcano), so players can learn what comes next. The swamp shows up rarely, as a surprise (lesson 6 of the research).
- **Timing:**
  - Length: 8 min per biome.
  - Warning: 30 s before the change, "STORM INCOMING" with the next biome's icon.
  - Storm: 20 to 25 s, themed by where it is going (sandstorm into desert, blizzard into tundra, ash storm into volcano, warm rain into jungle, pollen breeze into meadow).
  - Title card: "JUNGLE TIME!".
- **Clock:** server time, the same on every server (`os.time()` modulo the loop). Then a player who rejoins lands in the same biome, and the HUD can show the time left.
- **Weather:** the existing weather events ([docs/84](84-weather-events-v2.md)) keep running inside a biome, drawn from that biome's pool.
- **HUD:** the existing weather chip becomes the biome chip: biome icon, name, time left, and the next biome icon.

## 4. What changes and what stays
| Changes per biome | Stays the same |
|---|---|
| Terrain material colours (`Terrain:SetMaterialColor`, instant) and a few material swaps (grass to sand or snow) | Island shape and height, paths, plaza, cave hub and shops |
| Vegetation visuals: each placed plant or rock slot shows that biome's mesh (`VegetationV2.visualFor(id, biome)` already takes a biome) | Placement positions and colliders, so collisions, food hosts and NPC paths never move |
| Sky, sun and ambient colour, fog, colour grade, bloom, particles | Food positions and food values |
| Ambient sound and music bed | Dino stats, growth and the economy |
| Featured dinos (hatch boost), biome egg look | Every dino hatchable everywhere |

Client-side swap: the server sets `CurrentBiome`, `NextBiome` and `ChangeAt` attributes. Each client swaps visuals in batches while the storm fog hides the island. One kit is visible at a time, so the phone part budget stays as it is today.

## 5. Atmosphere presets
ChatGPT proposed hex colours, fog, grade, bloom, particles and sound per biome. They are on the board and become `BiomeLooks` (a sibling of `WeatherLooks.luau`). Studio checks every preset against the readability rule: the near area (25 studs) stays clear.

## 6. Slices (backlog rows BD-1314 to BD-1318)
1. **S1, clock and atmosphere ([BD-1314](kanban/rows/BD-1314.md))** (cheap; it proves the feel): biome clock, HUD chip, warning and title card, the storm transition from the existing weather rigs, terrain colour swap, sky, fog and grade presets for 5 biomes. No new meshes.
2. **S2, vegetation kits ([BD-1315](kanban/rows/BD-1315.md))**: per-biome visuals for the existing slots (trees, bushes, cover, rocks), made in Blender, Hunyuan or generate_mesh from ChatGPT sheets. Coordinate with the tree-variety session (jungle kit first).
3. **S3, hatching ([BD-1316](kanban/rows/BD-1316.md))**: featured dinos per biome get a hatch boost (proposal: x2 chance), a biome badge on the egg card, and every dino stays available.
4. **S4, polish ([BD-1317](kanban/rows/BD-1317.md))**: storm sound and music per biome, biome food skins, landmark variants (snow-capped volcano, desert arch).
5. **S5, rare special ([BD-1318](kanban/rows/BD-1318.md))**: the Misty Swamp as a surprise biome with its own dino.

## 7. Owner decisions (2026-11-23, all four picked as recommended)
1. **Whole island** in one biome at a time. Today's five side-by-side zones go away once S1 ships.
2. **8 minutes** per biome.
3. **Featured dinos get a boost** (about x2 chance). Every dino stays hatchable in every biome.
4. **No reset:** the storm only reskins the island, and players keep playing where they are.

## 8. Art rule for every biome kit (owner 2026-11-23)
"make sure the maps / biomes and vegetation look realistic and cohesive for the game we are building, like a plant pot wouldn't make any sense, unless it's part of a shop decoration".

Every kit piece gets a close-up Studio check before it is wired:
- it grows from the ground;
- it has no pot, stand, base plate or foreign object;
- it matches its kit's palette and chunkiness.

Pots and plinths belong only to shop decoration (the tree-variety notes, docs/evidence/2026-11-23-tree-variety/README.md).

## 9. Depth and the horizon (owner 2026-11-23, BD-1319)
The owner said: "its cool that we see this mist or fog which gives depth for the world, however the horizon is perfectly visible between trees, which doesnt make sense. study how depth is handled in games to give bigger scale of map and immersion".

What we found:
- Roblox classic fog (FogStart, FogEnd, FogColor) colours parts and terrain but never the sky. The sky line stayed crisp behind fogged trees (Studio red-fog test, 2026-11-23).
- The Atmosphere object barely changes anything at this island's scale (Density 0.8 showed no visible change at 250 studs).

How games handle depth (research 2026-11-23):
- aerial perspective (far things paler and cooler);
- fog colour matched to the horizon colour;
- layered silhouettes (near, mid and far bands; Breath of the Wild's triangle hills);
- a painted horizon band in the skybox;
- a ring of far islands or mountains;
- sightlines blocked by ridges and tree belts;
- tall landmarks as scale cues.

What we do:
1. **Built ([BD-1319](kanban/rows/BD-1319.md)):** a soft fog band (`src/client/HorizonSkirt.luau`). Twenty-four bands stand at 0.9 x FogEnd around the camera in the live fog colour. They are solid below eye level and fade out up to 12 degrees above it, so land and sea dissolve into haze and the sky line disappears. Client only; no collisions or shadows.
2. **Next:** a skybox per biome with a horizon band in the fog colour (one texture set each).
3. **Next:** a ring of far island and mountain silhouettes beyond the coast, each layer paler than the one in front (low-poly, flat colour).
4. **Later (layout):** ridges and tree belts at the rim to block long sightlines, plus one tall landmark per biome as a scale cue.

