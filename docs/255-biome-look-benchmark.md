# 255 Biome look benchmark: our 5 looks vs top Roblox games (2026-12-03)

Researcher, every-3rd-wave cadence ([docs/254](254-autonomous-team-loop.md) s3, skill `genre-benchmark`). Desk research only; no game code changed. Extends [252](252-genre-benchmark-and-ai-tool-scan-2026-12.md) (Sonaria landmark + hazard + water rule) and [253](253-biome-identity-cards.md) (play rules). This page is about **how a biome looks and reads at a glance**: fog, saturation, landmarks, sky, HUD, spawn view.

## 1. Evidence and limits
- Ours: Studio captures of the playtest place, 2026-12-03 ([BD-1351](kanban/rows/BD-1351.md) volcano mist, PR #694): `docs/evidence/2026-12-03-volcano-mist/` (volcano, jungle, tundra, desert; meadow was not captured, it is "already the lightest look" per that README). Numbers below come from that README.
- Others: **no public source gives fog, haze or colour numbers for the named games.** Wikis and guides describe what a biome or weather *is*, rarely how it *looks*; no screenshots or video were judged (they are third-party, not committed, and not reachable through the text tools). Anything about a look that is not in a cited text is marked **unverified**. Sample size is small; treat as direction, not fact.

## 2. What the top games do (cited)
| Game | Finding | Source |
|---|---|---|
| Creatures of Sonaria | Biomes are told apart by landmark and terrain shape: Jungle has a green screen tint, thick vegetation and a raised centre; Desert has dunes and a central oasis; Tundra has snow plus fog and snow effects on entry; Volcano has lava pools and an active crater. Fog is a *biome or event feature* only in a few places (Tundra, Redwoods Halloween fog). Some biomes are "twilight" lit. | https://bloxodes.com/wiki/creatures-of-sonaria/biomes |
| Sonaria Hardcore realm | The same regions re-skinned darker: a cheap second look per biome. | https://bloxodes.com/wiki/creatures-of-sonaria/biomes |
| Grow a Garden | Weather **swaps the whole sky colour**: green sky for acid rain, red sky and moon for blood moon, dark purple sky with moon and stars for night, sea-green sky for tropical rain, orange gradient for Halloween. Fog is used as a hazard: acid rain gives dark green fog and cuts visibility by about 50 studs; sandstorm gives yellow fog and sandy-yellow ground. Clear identity words: "sky colour" first, particles second. | https://bloxodes.com/wiki/grow-a-garden/weather |
| Ride a Dino | A **zone strip** across the top of the screen shows the route, one labelled tile per zone, 10 zones in fixed order (Plains, Forest, Desert, Jungle, Snow, Giant Forest, Abyss Ocean, Volcano, Extinction, Cosmic). The strip, not the scenery, is how a player knows where they are. | https://bloxodes.com/wiki/ride-a-dino/eras |
| Pet Simulator 99 | Each area has its own theme name and the first area is a central plaza hub with eggs, Index and services: spawn view = hub, not wilderness. Theme names are concrete places (Colorful Forest, Castle, Cherry Blossom, Jungle Temple, Pirate Cove). Colour or fog numbers: **unverified**. | https://holdtoreset.com/pet-simulator-99-areas-list-and-whats-in-them |
| Fisch | Weather (Clear, Foggy, Windy, Rain, Eclipse, Aurora) is triggered by bought totems or random events, each with a spawn bonus (+35% for the matching weather). Island look: no source found, **unverified**. | https://www.gamezebo.com/walkthroughs/fisch-weather-guide/ |
| Bee Swarm Simulator | Fields are told apart by **flower colour** (red, blue, white, mixed) and by name; landmarks per field not found in the sources. | https://bee-swarm-simulator.fandom.com/wiki/Rose_Field , https://techwiser.com/all-fields-bee-swarm-simulator/ |
| Roblox official docs | Atmosphere: raising Density hides distant objects and the skybox; Offset lowers or raises the horizon silhouette; Haze adds depth toward the horizon and works with Color. The outdoor tutorial uses Density 0.272 with Haze 1 and says trees start to disappear around Density 0.391; pick a colour close to the average scene colour. | https://create.roblox.com/docs/en-us/environment/atmosphere , https://create.roblox.com/docs/en-us/tutorials/use-case-tutorials/lighting/enhance-outdoor-environments |
| Map design guidance (community) | One distinct colour per zone type, landmarks for navigation (tall or unique shapes), curves not boxes. Weak source. | https://playbooks.com/skills/taozhuo/game-dev-skills/map-design |

## 3. What we do (from our own captures)
Fog and haze after PR #694 (`docs/evidence/2026-12-03-volcano-mist/README.md`): volcano fog 90..480, Atmosphere density .3, haze .55, dusty horizon; jungle fog 80..470, haze .5, density .28; tundra fog 80..520, haze .4; desert unchanged. A verifier fails any biome with haze above .7 or density above .32 (`tools/verify_env_polish.py`). Our density sits at the official tutorial value (.272) and below the "trees vanish" point (.391), so view distance is not the problem any more.

Seen in the four pictures (own eyes, at the size the owner sees):
1. **Same landmarks in every biome.** The cone, the arch and the giant tree stand in the same place with the same silhouette in all four pictures; only the tint changes. The volcano cone is in the tundra shot too.
2. **Volcano and desert are both orange.** Two orange-washed pictures with similar horizon colour; at a glance (thumbnail) they are one biome.
3. **Sky is the same blue** in all four; only the horizon band changes. Top games swap the sky colour (Grow a Garden).
4. **Jungle ground path is a neon yellow-green** against a teal wash; saturation of the path is the loudest thing in the picture.
5. **Tundra reads** (white plus ice crystals, snow trees) but the path and sky are pale, so it is low-contrast; good for mood, weak for depth.
6. **HUD:** the title banner ("Volcano! Sunny Meadow in 4 min") is good and does what Ride a Dino's strip does for the *current* biome; the LEAP and CHOMP boxes are dark and heavy and take the lower fifth of the view; "Eat me!" sign hangs in mid view and covers the horizon in volcano and tundra.
7. **Spawn view:** first look is the island from a low angle with the sign in the middle; the biome landmark is small and far.

## 4. Gap table
| Topic | What top games do | What we do | Gap | Concrete proposal |
|---|---|---|---|---|
| Fog and view distance | Fog is a *hazard or event* with its own colour (Grow a Garden acid rain: dark green, 50 studs less visibility); calm state is clear | Always-on haze in every biome, 90..520 studs, density .28-.3 | Fog is mood, never an event; no "storm" moment | Keep calm values; storm events only: fog 20..220 for 60 s with the biome colour (needs weather pool, docs/253) |
| Saturation | One palette per zone, loud accents on food and interactables | Jungle path neon, others washed by fog colour | Ground competes with food; tundra too pale | Cap ground saturation (path S <= .55 HSV); keep food the most saturated thing |
| Biome at a glance | Sky colour, landmark shape, name (Sonaria, Grow a Garden) | One tint over the same scene | Volcano vs desert confusable; landmarks identical | Sky colour per biome; one different far landmark per biome ([BD-1317](kanban/rows/BD-1317.md) landmark variants cover part) |
| Sky | Whole skybox colour swaps per event | Same blue sky, horizon band changes | Sky carries no identity | Per-biome sky top colour (section 5, #1) |
| HUD over world | A strip or banner shows place; world stays visible | Banner good; dark ability boxes; sign mid-view | Bottom boxes and sign cover the view | Translucent ability buttons; move or hide "Eat me!" after first meal |
| Spawn moment | Pet Simulator 99: hub with eggs and services first | Island view with sign, small landmark | Landmark not in view at spawn | Face the spawn camera so the biome landmark is in the upper third |

## 5. Ranked proposals (max 8)
Effort S under a day, M days. **Taste** = needs the owner (colours, look). Covered = already on the board or in a doc.

| # | Proposal | Numbers | Effort | Taste | Row |
|---|---|---|---|---|---|
| 1 | **Per-biome sky colour** (top and horizon), like Grow a Garden's per-event skies. Keep it calm. | Volcano: ashen mauve top (about 120,96,104); Desert: pale gold; Tundra: pale lavender-blue; Jungle: deep teal-green; Meadow: current blue. Hue gap between volcano and desert sky at least 40 degrees. | S | yes (colours) | [BD-1355](kanban/rows/BD-1355.md) |
| 2 | **Glance test as a check**: render the 5 captures at 64 px wide, compute mean colour per picture, fail if two biomes are closer than a set distance. Extends `verify_env_polish.py` (barrier, not a louder rule). | CIE or plain RGB distance at least 40 of 255 between every pair; today volcano and desert would likely fail (unverified, to be measured). | S | no | [BD-1356](kanban/rows/BD-1356.md) |
| 3 | **Spawn view and HUD pass**: face spawn camera so the biome landmark sits in the top third; make LEAP and CHOMP translucent and smaller; "Eat me!" fades after the first bite. | Ability buttons height about 12% of screen, now about 20%; sign alpha 0 after first food. | S-M | yes (HUD look) | [BD-1357](kanban/rows/BD-1357.md) |
| 4 | **One distinct far landmark per biome** (frozen arch, banyan tower, red mesa, smoking cone, statue). Covered in part by BD-1317 landmark variants and docs/253 cards; this proposal says: finish them first because they matter more than fog. | 5 silhouettes, each readable at 100 px wide | M | yes (art) | covered: BD-1317 |
| 5 | **Cap ground saturation** (jungle path, desert sand) so food stays the loudest colour. | Path HSV S at most .55; food S at least .75 | S | yes | none yet |
| 6 | **Storm moments as fog events** (sandstorm, blizzard, ash): short visibility drop in the biome colour. | Fog 20..220 for 60 s; never in the first 20 s of a run; Reduce Motion: no camera shake | M | no | covered by weather pool in docs/253 and [BD-1328](kanban/rows/BD-1328.md) |
| 7 | **Zone strip** (Ride a Dino) as an upgrade of the banner: five small icons, current lit, next greyed, timer. | Strip 5 icons, 28 px each on phone | M | yes (UI) | none yet |
| 8 | **Dark "night" re-skin of each biome** for late game (Sonaria Hardcore). | Same layout, fog colour value x .6, sky dark | M | yes | covered: [BD-1334](kanban/rows/BD-1334.md) |

## 6. Not recommended
- Copying Grow a Garden's full sky swap with 60+ weather skies: cost and noise for kids; our 5 biomes need 5 skies, not 60.
- Raising fog density for atmosphere: our .3 is already at the official "trees start to hide" range; more fog hides landmarks, the thing we need.
- Pet Simulator 99 style gated linear worlds: our biomes rotate on one island ([docs/250](250-biome-overhaul-and-rotation.md)); a gate would break that.

## 7. Owner questions
1. **Sky colours per biome** (proposal 1): approve the direction (a clearly different sky per biome, calm) or keep one blue sky. Recommendation: yes.
2. **HUD ability boxes** (proposal 3): translucent and smaller, or keep dark placeholder until final art. Recommendation: translucent now.
3. **Jungle ground**: calm it (proposal 5) or keep the neon "toy" look the storyboard shows? Check the storyboard first; approved references win (docs/254 s4).

## 8. Limits
No screenshot or video of other games was judged; every "look" statement about them is from text pages and is marked as such. Pet Simulator 99, Fisch and Bee Swarm look numbers are **unverified**. Our captures cover four of five biomes; meadow was not shot. Numbers in proposals are PROVISIONAL (LEAD), to be set in a Studio pass.
