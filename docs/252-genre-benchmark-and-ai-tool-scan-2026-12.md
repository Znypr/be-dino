# 252 Genre benchmark and AI tool scan, 2026-12

Desk research, 2026-12-03. Extends the standing benchmark [235](235-top-games-benchmark.md) and [242](242-full-benchmark-2026-11-16.md); does not repeat them. Search was thin for Reddit and YouTube: gaps are marked **unverified**. Tracker numbers are one sample, not a total. Method for repeating this: skill `genre-benchmark`.

## 1. Competitors

### Creatures of Sonaria (reference for biomes and growth)
- 38 mapped biomes in 3 realms: Main World (12 land, 5 underwater), Hardcore (10 + 5), Aquatic realm (opened 2026-05-15, 6 swim-only). https://bloxodes.com/wiki/creatures-of-sonaria/biomes
- Good: a biome is a **landmark + a hazard + a water rule**, not only a colour (Jungle: plateau and poison plants; Desert: dunes and a central oasis; Tundra: snow, scarce water; Volcano: lava pools and active crater). Same source.
- Good: water changes (tides, seasonal floods open land bridges); one Warden shrine landmark per region. Same source. Storms and weather abilities trigger floods. https://creatures-of-sonaria-official.fandom.com/wiki/Main_World_(Sonaria)
- Good: Hardcore realm re-skins the same regions darker (cheap content). Same bloxodes source.
- Good: growth stages (pre-pubescent, teen, adult) unlock Glide or Flight; a "Satiated" buff cuts growth time up to 50%. https://sportskeeda.com/roblox-news/creatures-sonaria-a-definitive-guide (fan guide)
- Good: a wiki page per creature shows every mutation. https://creatures-of-sonaria-official.fandom.com/wiki/Momola
- Complaints: none found (unverified).

### Prior Extinction (Jacys Studios, since 2021, 30 players per server)
- Good: maps by era, each with its own biome mix; growth (juvenile, adult, elder) raises health and armour; mesh models praised. https://namu.moe/w/Prior%20Extinction
- Complaints (same source): bug that reverts creatures to juvenile (players lost elders), griefing, hackers, unpredictable updates, pricey skins, dark skins hard to see at night, some unnatural animations. Paid "Faster Growth" and "More Amber" passes.

### Era of Terror: Reborn
- Weather (fog, light and heavy rain and snow), stamina, sleep bar, packs per species, skins per dino. Rating moved from 16+ to Moderate (9+). https://nerdschalk.com/every-new-feature-and-dinosaur-in-era-of-terror-reborn-roblox/ Fan guide, no official notes. Be Dino! is for kids: no gore, no crippling.

### Smaller references
- Dinosaur Era (WIP, one team did models, rigs, animation): https://devforum.roblox.com/t/dinosaur-era-information/3544165
- Dinosaur Simulator (classic): big map, many species, "no goals", glitches. Weak source (school-site review, undated): https://sites.google.com/hcpss.org/reswebsiters22-gamersrev-rslm/roblox-games/dinosaur-simulator

### Newer hits, 2025-2026
- **Ride a Dino** (Aug 2026): peak 110K concurrent (Oct 2026), 97.3% likes, 39.6M visits. 70+ dinos, 11 zones, 10 rarity tiers (Common to Divine), mutations (Golden, Rainbow), **weather and sky events each give their own mutation**, fuse 3 of the same dino into a bigger one, offline earnings. https://rowatcher.com/games/10758824872/ride-a-dino (two listings disagree on the peak; tracker sample).
- **Craft a Creature**: part-based building, regions with egg machines, offline earnings, tutorial prompts with pulsing outlines. https://devforum.roblox.com/t/craft-a-creature-%E2%80%93-full-changelog/4034629
- **Be Dino (Jurassic Dinosaur Simulation)** already exists: about 4K concurrent in one snapshot. Loop: lobby, dino card, portal, spawn at Size 0, eat, hunt smaller, avoid bigger; Jungle and Tundra; death offers "Revenge" (70 Gems) or "Keep Size" (35 Gems). https://rowatcher.com/games/8246907060/be-dino-jurassic-dinosaur-simulation and https://allthings.how/be-dino-how-to-grow-bigger-and-survive-each-run-in-roblox/

What we already have (docs/235): weather events with mutation eggs, offline nest, fusion. So Ride a Dino's hook is partly covered; the gap is variety and a visible schedule.

## 2. Top 10 adoptions

Effort: S under a day, M a few days. Order = recommendation.

| # | Adopt | Why (source) | Effort | Row |
| --- | --- | --- | --- | --- |
| 1 | **Name clash: decide title and icon** (owner decision, section 4) | A ~4K-player game has our name and a similar Size/hunt loop (rowatcher, allthings) | S | [BD-1326](kanban/rows/BD-1326.md) |
| 2 | **Biome identity card**: landmark + hazard + water rule per biome | Sonaria separates 12 land biomes this way (bloxodes); we have landmarks ([docs/251](251-biome-craft-and-map-plan.md)), no hazard or water rule | S doc, M build | [BD-1327](kanban/rows/BD-1327.md) |
| 3 | **More sky events** (meteor, aurora, ash fall) with their own mutation, plus a visible schedule | Ride a Dino's hook, 97% likes (rowatcher); we have weather eggs only | M | [BD-1328](kanban/rows/BD-1328.md) |
| 4 | **Growth stages with visible abilities** (e.g. swim or glide at a stage) | Sonaria, Prior Extinction (sportskeeda, namu) | M | [BD-1329](kanban/rows/BD-1329.md) |
| 5 | **Never revert a grown dino**: test stage-threshold saves in the rollback and profile checks | Top Prior Extinction complaint (namu) | S | [BD-1330](kanban/rows/BD-1330.md) |
| 6 | **Skin readability gate**: every mutation skin checked at night and in every biome | Dark skins hard to see (namu) | S | [BD-1331](kanban/rows/BD-1331.md) |
| 7 | **Trial the official Studio MCP** (screen_capture, playtest input, execute_luau) against our current Studio route | Official, free, 30 tools, Claude Code listed (https://create.roblox.com/docs/studio/mcp) | S | [BD-1332](kanban/rows/BD-1332.md) |
| 8 | **generate_mesh triangle cap** (100-1,000 simple props, up to 2,000 plants) for props and plants | Update 2026-03-19 adds cap and box fit (https://devforum.roblox.com/t/assistant-updates-mesh-generation-new-mcp-server-tools-screenshot-tool-and-more/4527258) | S | [BD-1333](kanban/rows/BD-1333.md) |
| 9 | **Hard-mode mirror biomes**: darker re-skins of the same regions for late game | Sonaria Hardcore realm (bloxodes) | M | [BD-1334](kanban/rows/BD-1334.md) |
| 10 | **Animation capture test**: one biped clip; quadrupeds stay Blender/FBX | Free beta, under 15 s, one person (https://create.roblox.com/docs/en-us/animation/capture); fit for dinos unverified | S | [BD-1335](kanban/rows/BD-1335.md) |

## 3. Tool routes

**Use**
- Built-in Studio MCP (30 tools incl. screen_capture, execute_luau, playtest input, save_place) and agentic Studio (Planning Mode, Playtesting Agent beta). https://create.roblox.com/docs/studio/mcp and https://about.roblox.com/newsroom/2026/04/roblox-studio-going-agentic . The official Rust MCP is legacy: https://github.com/Roblox/studio-rust-mcp-server
- Rojo, Wally, Lune via Rokit (listed "not maintained by Roblox"). https://create.roblox.com/docs/en-us/projects/external-tools
- Blender for final art and rigs; Hunyuan3D 2.1 shape stage locally (~10 GB VRAM, custom community licence: read terms before shipping, territory limits unverified). https://raw.githubusercontent.com/Tencent-Hunyuan/Hunyuan3D-2.1/main/README.md , https://huggingface.co/tencent/Hunyuan3D-2.1
- Cube `generate_mesh` (beta, no price stated for the 2026 update). Already used for plants, rocks and set pieces from ChatGPT sheets with a close-up check ([docs/250](250-biome-overhaul-and-rotation.md), docs/251). Rule here: **never for dinos; props and plants only as a draft or a piece that passes the close-up check; owner rule stays final art by Blender or the owner.** Add the triangle cap.

**Do not use, and why**
- TRELLIS.2: 24 GB+ VRAM, Linux only tested. https://github.com/microsoft/TRELLIS.2
- Hunyuan texture stage: ~21 GB, did not run on this PC; keep shape plus projected texture.
- TripoSR (~6 GB, weak texture) and Stable Fast 3D (gated weights, free only under USD 1M revenue): not better than the current route. https://github.com/VAST-AI-Research/TripoSR , https://raw.githubusercontent.com/Stability-AI/stable-fast-3d/main/README.md
- Any paid generator, credit or API: owner rule "no money only".
- `generate_animation` and `generate_avatar`: R15 humanoids only, no dino fit found (unverified). 4D generation: in-experience feature, not a content tool. https://about.roblox.com/newsroom/2026/02/accelerating-creation-powered-roblox-cube-foundation-model
- Community MCPs (https://github.com/boshyxd/robloxstudio-mcp, https://github.com/kolvian/roblox-mcp-server) and Blender rig plugin (crashes reported, https://devforum.roblox.com/t/blender-rig-exporteranimation-importer/34729): maturity unverified, not needed now.

## 4. Owner decision: name clash

"Be Dino (Jurassic Dinosaur Simulation)" is live, with a near-identical name and a Size-grow loop (section 1). Risks: search and store confusion, a takedown or complaint, and our game read as a copy. Options: **(a) keep "Be Dino!" and make icon, logo and tagline clearly different (cheapest, risk stays); (b) rename now, while the player base is private; (c) ask Roblox support.** Recommendation: b, or at least pick a subtitle before any public launch. Not decided here. Row BD-1326 waits for the owner.

## 5. Limits
Tracker counts are samples. Fan guides are not official. No sound, motion or Reddit data. Ride a Dino numbers differ between two listings.
