# 265 Modifier looks on the dino model: Gold, Emerald, Diamond, Shiny, Rainbow, event mutations (BD-1399)

Spec and look tests, 2026-12-10. Owner ask: how modifiers (shiny, gold, rainbow and other mutations) look on the 3D model itself, and how tiny and big read. Sizes are [doc 263](263-dino-sizes.md), name tags and text badges are [doc 264](264-name-tags-and-modifier-labels.md). **No game code changed.** Studio results are look tests on the new AI-made Compy (`ServerStorage.CompyRig_Master`), not final art; final looks are made in Blender or by the owner. Taste kept: particle auras were "too 2D", untextured Neon shells "really poor" (docs [256](256-aura-fx-import-study.md), [258](258-anime-fx-research.md)); no paid tools or assets.

## 0. Recommendation (first)

1. **Tier looks (Gold, Emerald, Diamond) and Rainbow: a thin "gloss shell" over the textured dino**, one slightly larger (3 %) untextured Metal or Glass copy of each body MeshPart, partly transparent, plus a 1 px Highlight rim. The texture, face and eyes stay visible and the surface reads as real metal or gem. This was the only run-time route that looked like gold (picture 06) and the only one that looked like a rainbow (picture 10).
2. **Best final look, still the plan of record: a baked recolour of the species texture in Blender** (gold-painted, gem-painted), because the shell tints and cannot restyle. Shell is the cheap bridge until then, and stays on as the gloss layer on top.
3. **Shiny: Highlight rim pulse plus 2 to 3 sparkle glints at the head, not a body-wide particle cloud.** The current 4-glint emitter is almost invisible at phone distance (picture 07).
4. **Event mutations: keep the body tint + light, add a Highlight rim in the rim colour.** Never a Highlight fill over the green texture (it shifts the hue to yellow-green, pictures 04, 09).

## 1. Every modifier the game has today (audit, SEEN in code)

| Modifier | Where it is defined | Look on the model today | Notes |
| --- | --- | --- | --- |
| Fused tiers: Gold, Emerald, Diamond | `LowPolyTier.luau` (tint, Metal / Glass, reflectance, sheen, sparkle rate) | Baked into the low-poly texture, plus material and one low-rate sparkle emitter | Only for the old low-poly dinos. The new AI-made models (textured MeshParts) have **no tier look yet** |
| Event mutations (7): Dewdrop, Charged, Frost, Seismic, Ember, Aurora, Blood Moon | `MutationLook.luau` (tint pull max 0.35, rim, glow, mist, spark), `FxRecipes.luau` (layered motif, ring, motes), `CosmeticVisuals.client.luau`, `MutationReveal.luau` (hatch), `MomentRim` (1.5 s rim on the own dino) | Soft body tint, point light, ground ring, motes, mist; hatch burst once | `MutationEffects.luau` and `CosmeticEffects.luau` are the old strips, kept for history. [Docs 92](92-mutation-fx-brief.md) and 99 list the textures and the audit |
| Shiny | `ShinyEffects.luau` (4 glint emitters on the body, cap 8 dinos), `CosmeticEffects` (8/s sparkles, old) | Small warm-white glints, 1.5 per second each | Not visible at phone distance |
| BIG (1.2x) and the new size tags | Config, doc 263 | Scale only | Not mine |
| Egg conditions: Cracked, Dirty, Normal, Rainbow, Astra | `ProgressionConfig.Conditions` | **Egg only, never on the dino** ([87](87-vision-and-feel-guide.md)) | "Rainbow" on a dino would be a new modifier, see section 4 |
| Gene colours (16) and patterns | `ProgressionConfig`, CreatureGenes | The body texture itself | Base look, not a modifier |
| Auras and trails | `FxRecipes`, `FxRig`, shop | Layered particles and ribbons | Cosmetics, not modifiers; the owner called particle auras too 2D |

[Doc 20](20-gold-mutation-test.md) (Gold mutation test, 50 copies) is history; fusion is 6 Base to Gold, 3 to Emerald, 2 to Diamond ([90](90-fusion-ladder-v2.md)). [Doc 35](35-event-mutations-and-visual-upgrade.md) says Gold and Diamond clones should "drop painted texture layers and use metal and glass treatment", which is exactly what loses the face (finding F2).

## 2. Benchmark (thin, honest)

Web search found guides, not pictures. **Sources:** Twinfinite on Pet Simulator 99 (golden = fused copies, rainbow = fuse golden pets, rainbow glow reads cooler than gold); fan guides on Grow a Garden pet mutations (Golden and Rainbow exist; Rainbow is the top-tier look; nothing on the look); our own [252](252-genre-benchmark-and-ai-tool-scan-2026-12.md) for Ride a Dino (Golden, Rainbow mutations; weather mutations). Nothing found for Steal a Brainrot or Adopt Me neon visuals. **The rest below is from my memory of those games, NOT screen-verified in this session:**

| Game | Gold | Rainbow | Shiny / neon | Lesson for us |
| --- | --- | --- | --- | --- |
| Pet Simulator 99 | Whole pet recoloured gold with a metallic gradient, little sparkle | Animated colour-cycling surface, the loudest tier | Shiny = sparkle overlay on the pet | The tier is a **recolour of the surface**, not an aura. Rarer = more animated |
| Adopt Me | Neon = glowing neon colour parts, pulsing; Mega Neon = colour cycling | n/a | Neon is the "shiny" | Body surface carries the rarity, glow stays small |
| Grow a Garden | Mutation tint plus small particles per type | Cycling hue | n/a | One colour language per mutation, particles as seasoning |
| Steal a Brainrot | Gold / Diamond / Rainbow brainrots: tinted material with sheen, Rainbow cycles | Hue cycle | n/a | Material gets the look; a name tag carries the word (doc 264) |

Common rule: **rarity is read off the surface (colour, gloss, motion of colour), particles are small extras**. That matches the owner's "too 2D" verdict on auras.

## 3. Look tests in Studio (Compy, phone distance about 35 studs and close about 17 studs)

Test place `BeDino-catch-loop-2026-12-10.rbxlx`, folder `workspace.ModifierLooks` (3 rows, 25 clones; this folder is for the lead to delete after review). Pictures in `docs/evidence/2026-12-10-modifier-looks/`. Camera mirrors left and right (the capture tool looks from the -Z side), so each caption names the variant, not a position.

| # | Variant (what it is) | Result | Picture |
| --- | --- | --- | --- |
| G1 | Gold as Metal material + gold Color, texture kept | **No effect at all**: a textured MeshPart ignores Metal and the Color pull stays green | [03](evidence/2026-12-10-modifier-looks/03-gold-metal-keeptex-no-effect.jpg) |
| G2 | Gold as solid Metal, texture removed | Reads gold but the face, eyes and belly are gone (a statue, not our dino) | [02](evidence/2026-12-10-modifier-looks/02-gold-solid-metal-vs-rim.jpg) |
| G3 | Highlight fill gold 28 % + rim, texture kept | Lime-yellow, not gold (green under yellow); the rim line itself is clean | [02](evidence/2026-12-10-modifier-looks/02-gold-solid-metal-vs-rim.jpg), [05](evidence/2026-12-10-modifier-looks/05-gold-tint-and-fill.jpg) |
| G4 | Light Metal + Highlight fill 55 % + rim | Reads yellow, flat like a lemon; black eyes lost | [04](evidence/2026-12-10-modifier-looks/04-gold-fill-rim-and-shiny-pulse.jpg) |
| **G5** | **Gloss shell: Metal copy, 22 % see-through, gold, 3 % bigger, texture kept underneath** | **Warm gold, glossy, face and eyes visible. Best run-time gold** (a little olive on the green body; a stronger shell colour or a baked texture fixes that) | [06](evidence/2026-12-10-modifier-looks/06-gold-shell.jpg) |
| E1 | Emerald as Highlight fill 55 % + rim | Bright flat green, no gem feel, hardly different from the green dino | [08](evidence/2026-12-10-modifier-looks/08-emerald-diamond.jpg) |
| **D1** | **Diamond gloss shell: Glass, 45 % see-through, 35 % reflectance** | **Icy, glossy, glassy, still our dino. Best Diamond** | [08](evidence/2026-12-10-modifier-looks/08-emerald-diamond.jpg) |
| D2 | Diamond Highlight fill + rim + sparkles | Washed-out pale green wash (the left dino) | [08](evidence/2026-12-10-modifier-looks/08-emerald-diamond.jpg) |
| S1 | Shiny: 4 sparkle glints (as today) | Glints barely visible at phone distance; nice up close | [07](evidence/2026-12-10-modifier-looks/07-shiny-glints-vs-pulse.jpg) |
| S2 | Shiny: Highlight white fill 15 % + warm rim + a white point light | Rim pops and the body brightens, but the fill washes the colour pale | [04](evidence/2026-12-10-modifier-looks/04-gold-fill-rim-and-shiny-pulse.jpg), [07](evidence/2026-12-10-modifier-looks/07-shiny-glints-vs-pulse.jpg) |
| R1 | Rainbow: Highlight fill with hue cycling (own Heartbeat, `shared.__modLooksConn`) | Pastel pink wash, readable as "pink", not as rainbow | [10](evidence/2026-12-10-modifier-looks/10-rainbow-shell-vs-fill.jpg) |
| **R2** | **Rainbow gloss shell with hue cycling** | **Rich, glossy, saturated colour that moves through the spectrum while the face stays visible. Best Rainbow** | [10](evidence/2026-12-10-modifier-looks/10-rainbow-shell-vs-fill.jpg) |
| M1 | Ember as body Color tint + point light (as today) | Warm orange-brown, **eyes turn red** (the tint hits the whole texture) | [09](evidence/2026-12-10-modifier-looks/09-ember-tint-vs-rim.jpg) |
| M2 | Ember as Highlight fill + rim + light | Yellow-green, wrong hue; the rim alone is good | [09](evidence/2026-12-10-modifier-looks/09-ember-tint-vs-rim.jpg) |
| Z | Size: tiny 0.4, normal, big 1.6 with the same 1 px gold rim | The rim is a constant pixel width, so on a tiny dino it is relatively thicker and on a big one thinner; both still read | [11](evidence/2026-12-10-modifier-looks/11-size-tiny-normal-big-rim.jpg) |

Findings that decide the ranking:
- **F1** Run-time `Color` and `Material` on a textured MeshPart do not make a tier look (Metal ignored, Color only multiplies). Reflectance on an untextured shell does work.
- **F2** Taking the texture away (docs 20 and 35 idea) loses the face; the dino stops being the same dino.
- **F3** A Highlight fill shifts hue over a saturated green body (green plus yellow = lime). Use Highlight as a **rim only**.
- **F4** The shell keeps the texture and adds the gloss. It is not a Neon shell (owner rejected untextured Neon): it is see-through Metal or Glass, matte-lit like the world, with the real dino underneath.

## 4. Ranking per modifier

| Modifier | 1st | 2nd | Reject |
| --- | --- | --- | --- |
| Gold | G5 shell, later baked gold texture + shell gloss | Baked gold texture alone | G1, G2, G3, G4 |
| Emerald | Glass shell, green, 35 % see-through, plus rim | Baked gem texture | E1 alone |
| Diamond | D1 Glass shell (icy), plus 2 glints | Baked texture | D2 |
| Shiny | S2 rim pulse (slow, 2 s) plus 2 to 3 head glints | S1 alone | Body-wide particle cloud |
| Rainbow (new, proposal: owner decides if it is a dino modifier or stays egg-only) | R2 hue-cycling shell | Baked rainbow texture, static | R1 |
| 7 event mutations | Keep tint + light + ring, add a 1 px rim in the mutation rim colour; for Aurora a slow hue shell | M1 as today | M2 (fill) |
| Tiny / BIG | No extra look: scale is the signal (doc 263), the rim stays constant | | |

## 5. Performance (phone, many dinos)

- Shell: one extra MeshPart per body part (7 on Compy), anchored copies must be **welded or Motor6D-driven** to follow the rig (not tested; the test shells are static). Cost is 7 draw calls per modified dino with no textures, about the same as the tier's present sparkle emitter. Cap it like the glints: **full shell for the nearest 4 modified dinos, rim only beyond that, nothing past the effects LOD distance** (existing `EffectsLod`, Settings Effects Full / Lite / Off, Reduce Motion = static shell colour, no hue cycle).
- Highlight: Roblox allows only a limited number of active Highlights in the view (about 31 at a time, from Roblox docs as I remember them, NOT re-checked), so rims beyond the nearest dinos must be dropped, as the budget above does.
- Hue cycle: 4 Color3 writes per shell at 15 Hz is cheap; update only on the visible dinos.
- Sparkles: 2 to 3 emitters, rate 1 to 2 per second, cap 8 dinos as today.
- The shell doubles the triangle count of a modified dino (low-poly, so small). Not measured on a phone.

## 6. Plan (kanban rows, spec first)

[BD-1399](kanban/rows/BD-1399.md) (this spec), [BD-1407](kanban/rows/BD-1407.md) (gloss shell prototype, flag, rig weld, LOD cap, phone perf gate), [BD-1408](kanban/rows/BD-1408.md) (baked gold / emerald / diamond textures from Blender), [BD-1409](kanban/rows/BD-1409.md) (shiny rim pulse + head glints), [BD-1410](kanban/rows/BD-1410.md) (mutation rim, Aurora hue shell). All new flags off by default; profiles untouched (looks only read existing fields).

## 7. Not verified

- Phone screens, real device frame rate, shell weld to a moving or animated rig, the Highlight count limit, and any look in Play mode. Captures are Edit-mode stills (sparkle and hue are single frames). Night, cave and volcano lighting not tested (readability gate [BD-1331](kanban/rows/BD-1331.md) still applies).
- Benchmark pictures of PS99, Adopt Me, Grow a Garden and Steal a Brainrot were not looked at; table in section 2 is from memory and thin web text.
- No Blender baked-texture look was built (needs the species texture and an owner or Blender pass).

## 8. Open owner questions

1. Is "Rainbow" a dino modifier (new, like PS99) or does it stay an egg condition only? **ANSWERED (LEAD 2026-12-10):** egg-only. Handbook s4.3 / [BD-181](kanban/rows/BD-0181.md): conditions are egg-only and a dino never shows one. Not a dino modifier.
2. Is the gloss shell on top of the texture acceptable as the interim look until the baked gold, emerald and diamond textures exist? **ANSWERED (LEAD 2026-12-10):** YES, but gold must read gold (#FFD22B family), not olive. See section 9.

## 9. Gold fix (2026-12-10, lead ask "must read gold, not olive")

Cause of the olive: the G5 shell was a 22 % see-through **Metal** copy. The green texture showed through, and Metal mirrors the green grass, so the mix read khaki. Studio tests in `workspace.GoldFix` of the showcase place (edit mode, same light), pictures in [evidence/2026-12-10-gold-fix](evidence/2026-12-10-gold-fix/):

| Try | What | Result |
|---|---|---|
| BEFORE (G5) | Metal shell, 22 % see-through, colour 255,208,80 | olive / khaki |
| A | SmoothPlastic shell, colour 246,190,24, reflectance 0.08, body 6 % see-through, head 22 % | reads gold; eyes almost gone under the head shell ([00](evidence/2026-12-10-gold-fix/00-gold-first-fix-heads-olive.jpg) first try with a 45 % head still read olive) |
| B | body parts untextured gold, head textured + shell | reads gold; same eye problem; no belly |
| **C (pick)** | **the dino's own texture recoloured to a gold ramp** (shadow 150,95,10 to mid 246,190,24 to light 255,236,140), near-black pixels kept, pale parts capped to pale gold; SmoothPlastic, reflectance 0.12; no shell | **reads gold AND keeps the eyes, belly and shading** ([01](evidence/2026-12-10-gold-fix/01-gold-before-after-lineup.jpg): left to right C, B, A, BEFORE; [02](evidence/2026-12-10-gold-fix/02-gold-C-closeup-white-belly-first-try.jpg) first C try had a white belly, fixed by the cap) |

LEAD pick: **C** as the gold look; it is a palette swap of the approved art, not new art. In the test it ran in Studio with EditableImage; for the game the recoloured textures are made once offline (or in Blender) and uploaded as one texture set per species per tier, so nothing runs at play time. A (gold shell) stays the fallback for species whose gold texture is not made yet. Emerald and Diamond follow the same recolour route with their own ramps (not built yet). Not verified: play mode, phone, night/cave light.

**Bound ([BD-1424](kanban/rows/BD-1424.md), 2026-12-11):** `python tools/gold_bake.py` bakes all 31 species (the 26 after slice 1 with `--soften 0.05`: each pixel 5 % toward its own grey, the lead's note), the textures are uploaded (registry `docs/evidence/roblox-uploads.json`), `tools/gold_bake_map.py` writes `tools/gold_bake_images.json`, `tools/gold_textures_module.py` generates `src/shared/GoldTextures.luau` from it (the unit test `tests/test_gold_textures.py` checks module == JSON). Behind `Config.GoldBakedTexturesEnabled` (off by default, on in the playtest profile): `LowPolyDinos.tint` at the Gold tier gives each part with a baked id its gold TextureID, SmoothPlastic, Reflectance 0.12, no Metal shell, no runtime bake; a species or part without an id keeps the gloss-shell look (fallback). Pictures: [evidence/2026-12-11-gold-bake](evidence/2026-12-11-gold-bake/).
