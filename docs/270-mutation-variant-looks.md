# 270 Mutation variant looks: per-region recolour + 3D FX (pilot on Compy V4)

**OWNER 2026-12-13** (with a short of one buffalo mesh in 8 colour variants, via the lead): "can we do this for mutations?" This page is the pilot answer: what the reference does, our tools, the Compy V4 result, and how to roll it out. The reference frames are third-party and stay local only (`be-dino-reference-shots/instagram-buffalo-variants/`); nothing of theirs is committed or copied, only the technique.

Related: gold bake [BD-1424](kanban/rows/BD-1424.md) (`tools/gold_bake.py`), the live mutation look `src/shared/MutationLook.luau` (BD-155) and runtime texture bake `src/shared/LowPolyTexture.luau` (BD-225/306/518), Compy V4 [docs/77](77-asset-registry.md) `lowpoly_dino_compy_v4`, FX verdicts in [docs/115](115-decisions-log.md) (particle auras "too 2D", plain Neon shells "really poor").

## 1. What the reference does
The same mesh and rig in every variant, and per variant:
1. **A full repaint that keeps the shading**: each part type gets its own colour role (fur, horns, bells), not one tint over everything; some variants use a gradient across the body.
2. **A material feel**: crystalline sparkle (Ice), warm bright metal (Gold).
3. **One small 3D effect**: a halo ring above the head, a light disc on the ground, smoke wisps, glints.

## 2. Our tools (pilot)
| Step | Tool | What it does |
|---|---|---|
| Position maps (once per model) | `tools/blender/compy_variants.py --bake-pos` | bakes every texel's model-space position (0..1) into `build/variant-bake/pos/<part>.npy`, so gradients and sparkle run in 3D across head, body and tail without breaking at UV seams |
| Variant textures | `python tools/variant_bake.py --bake` | sorts each texel into a **region**: `eye` (black eyes + white glints, never touched), `accent` (grey claws; horns/spikes/plates on other species), `belly` (cream), `body` (the rest). Each region gets the variant's colour or gradient from `tools/variant_palettes.json`; the texel keeps its **value** (luma relative to its region's mean), so shading and soft edges survive; optional 3D-hash sparkle specks. `--selftest` checks the rules |
| Lab lineup | `tools/blender/compy_variants.py --render` | one shot per variant at one framing (front three-quarter, low), with that variant's **3D** effect: halo = torus with a two-colour gradient emission + a faint glow shell; ground light = emissive radial-gradient disc + a coloured point light; glints = four-point star meshes turned to the camera; smoke = volumetric wisps (noise density), not flat cards |
| Sheets | `python tools/variant_bake.py --sheet [--ref <local frame>]` | the grid and a phone-size strip; `--ref` pastes the local reference beside it (that file is never committed) |
| Scale | `python tools/variant_bake.py --scale` | upload count for the full rollout |

Palettes (pilot): Base, Gold, the 7 event mutations (Dewdrop, Charged, Frost, Seismic, Ember, Aurora, Blood Moon), plus two **ideas** that are not game mutations today (Shadow, Void). Each has body / belly / accent roles, gradients on Gold, Dewdrop, Charged, Seismic, Ember, Aurora, Blood Moon and Void, sparkle on Gold, Dewdrop, Frost, Ember, Aurora and Void.

## 3. Pilot result (Compy V4)
Evidence: `docs/evidence/2026-12-13-mutation-variants/sheet.png` (11 variants) and `phone.png` (each shot at about phone size).

Own check:
- **Distinct at phone size:** yes, all 11. The closest pair is Gold vs Charged (both yellow); Charged is told apart by its halo and blue claws, and would need a more electric hue (or a different FX) if both ship.
- **Shading survives:** yes. The Compy's textures are flat colour and its facet shading comes from the mesh, so the value-keeping recolour changes nothing there; on a species with painted shading the value rule keeps it (`--selftest` checks it).
- **Weaker than the reference:** the Compy has only body, belly, eyes and claws. The buffalo's richness comes from separate accessory parts (bells, horns) with their own colour role. Species with horns, frills, spikes or plates get more out of the accent role. The Compy could get accessories later (owner call).
- **FX:** 3D in the render. In game they become MeshParts with a rendered gradient texture plus Lights, which is not built yet.

## 4. Scale: per-variant uploads or runtime recolour
- **Offline bake + uploads** (as Gold today): 31 species, 219 part textures; 8 shipping variants (Gold + 7 mutations) = **1,752 images** (2,190 with the two ideas), each through moderation, binding and a slot. Gold alone was 219.
- **Runtime recolour (recommended):** the game **already** does this. `LowPolyTexture` reads each species texture once with `CreateEditableImageAsync`, bakes a gene-coloured copy per dino into an EditableImage, and already bakes the event mutation in (`MutationLook.pull`, a gentle pull capped at 0.35). The budget is measured (BD-306, docs/105 s3): about 0.8 MiB per distinct dino inside an 80 MiB per-client budget, with a cache and a tint fallback. The region palettes of this pilot are the same kind of per-pixel pass (the body weights already exist in `LowPolyRecolor`, and the position map already exists for the 3D patterns), so they can be ported into that pass as a Luau table: **0 uploads**, every species at once, palettes tunable without re-uploading.
- Limits of the runtime route: the read needs the place to have permission on the texture (already true: it runs for gene colours); a full budget falls back to the plain tint (the mutation still shows by its FX); gradients need the position map (already built for patterns). SurfaceAppearance tinting alone cannot do per-region colours, so it is not enough.
- Open product call (owner/lead): today a mutation is a *gentle pull* that keeps the dino's gene colours readable (MaxAmount 0.35, docs/87 "calm"). The reference repaints the whole body. Full repaints would override gene colours while mutated.

## 5. Next steps (not done in the pilot)
1. Studio lab row: the Compy per variant with in-game FX (MeshPart halo with a gradient texture, a ground light as a disc plus a PointLight, sparse glints), using the runtime recolour (no upload needed).
2. Port the region palette pass into `LowPolyRecolor` / `LowPolyTexture` behind a flag, plus a verifier against `tools/variant_bake.py` (same maths).
3. Pick the palettes with the owner (Gold vs Charged, and whether Shadow and Void become mutations).

## 6. Round 2: a signature effect per mutation, built from Roblox pieces (2026-12-13)
OWNER (on repaint vs tint): "Try more effects like the void one". So the effect matters more than the recolour. Colours stay as in round 1; how far to recolour is still open (s4).

**Rule of this round: the preview may only show what Roblox can build.** `tools/variant_fx_recipes.json` holds every look as Roblox pieces with Roblox property names:
- ParticleEmitter: flipbook texture, Rate, Lifetime, Size, Transparency, Color, Speed, EmissionDirection, SpreadAngle, Acceleration, Drag, Rotation, RotSpeed, LightEmission, Orientation, LockedToPart, Bursts;
- Beam: CurveSize, FaceCamera, Width0/1, texture stretched along it;
- Trail;
- at most one MeshPart;
- one PointLight.

`tools/blender/compy_fx_clips.py` plays those recipes the way the engine does, unlit and on EEVEE:
- camera-facing or flat sprites with the flipbook cells;
- strips along a Bezier for Beams and along the attachment's path for Trails;
- the Blender-only volumetric smoke of round 1 is gone.

Every texture is one we **already uploaded** (EffectAssets keys, files in `resources/effects/`), except one new 4x4 bubble sheet for Dewdrop. The preview stands in for it with the ring row of `sparkSheet`.

**Clips** (2.5 s seamless loops, three-quarter side view so the back, tail and the space behind the dino show):
- `docs/evidence/2026-12-13-mutation-variants/round2/fx-sheet.mp4`: all 10 in sync;
- `fx-sheet.gif`: the same as a GIF;
- `fx-sheet.png`: one frame;
- `round2/clips/<variant>.mp4`: one clip per variant.

| Mutation | Signature effect (Roblox recipe) |
|---|---|
| Void (the bar) | dark purple smokeSoft aura rising off the body, a flat looping swirl on the ground (VelocityPerpendicular), lilac motes |
| Ember | heat shimmer (smokeWispy, additive, fast rise), ember motes (motifEmbers), low dark smoke from the feet; flickering orange light |
| Frost | flat ground fog rolling out (smokeSoft lying on the floor, growing), small cold puffs, falling snow glints; **one MeshPart of 5 ice crystals on the back** (Glass) |
| Charged | 3 lightning Beams (lightningBolt; hand-hand, hand-foot, hand-tail); a script re-rolls CurveSize and TextureOffset every 0.08-0.12 s; claw sparks; a blue glow pulse; strong light flicker |
| Dewdrop | rising bubbles (needs the new bubble sheet), falling drips (motifDroplets), flat dew fog; wet sheen = the dino's MeshParts get Reflectance 0.25 |
| Seismic | dust kicked up in two thumps a loop (dustSand bursts), a flat dust shock ring, pebbles orbiting the feet (motifPebbles, LockedToPart on a spun helper attachment); a light pulse per thump |
| Aurora | 2 Trails on attachments spun on a wavy orbit (ribbonSoft, teal to violet), looping auroraCurtain sprites behind, motes |
| Blood Moon | a moon disc behind the dino (one FaceCamera Beam with bloodMoonDisc), red ground fog, red wisps, crimson motes |
| Gold | a gold ribbon Trail circling the body that sheds sparkle dust (an emitter on the same spun attachment), glitter falling off the body |
| Shadow (idea) | a dark copy of the dino just behind it (one merged MeshPart, ForceField material scrolling shellEdge), smoke drifting back off the body, red sparks |

**Cost per dino** (`python tools/variant_fx.py --costs`; the selftest fails any recipe over budget):
- Budget = the game's own per-dino device budget (`FxRecipes.R.Devices`): phone 3 emitters, 3 beams, 2 trails, 1 part, 1 light, 18 particles alive after rateScale 0.5.
- Recipes are written at desktop rates, at most 36 alive (desktop budget 45).

| Variant | Emitters | Beams | Trails | Part | Light | Alive desktop | Alive phone |
|---|--:|--:|--:|--:|--:|--:|--:|
| Void | 3 | 0 | 0 | 0 | 1 | 28.8 | 14.4 |
| Ember | 3 | 0 | 0 | 0 | 1 | 34.3 | 17.1 |
| Frost | 3 | 0 | 0 | 1 | 1 | 22.5 | 11.2 |
| Charged | 2 | 3 | 0 | 0 | 1 | 8.6 | 4.3 |
| Dewdrop | 3 | 0 | 0 | 0 | 1 | 24.3 | 12.2 |
| Seismic | 3 | 0 | 0 | 0 | 1 | 18.6 | 9.3 |
| Aurora | 2 | 0 | 2 | 0 | 1 | 12.5 | 6.2 |
| Blood Moon | 3 | 1 | 0 | 0 | 1 | 24.5 | 12.2 |
| Gold | 2 | 0 | 1 | 0 | 1 | 28.7 | 14.4 |
| Shadow | 2 | 0 | 0 | 1 | 1 | 19.7 | 9.9 |
| Budget | 3 | 3 | 2 | 1 | 1 | 36 (of 45) | 18 |

Every look fits the phone per-dino budget. Scene-wide caps (`EffectsLod.Live`, docs/126) still decide how many dinos show the full look.

**Uploads this needs:**
- 1 bubble sheet (Dewdrop);
- Frost crystals: 1 mesh per body shape;
- Shadow double: 1 merged mesh per species (31). It is an idea, not a mutation today.

Everything else uses textures that are already live.

**Honest limits of the preview:**
- Roblox has no heat-haze distortion, so "shimmer" is soft additive wisps.
- Sprites do not fade where they meet the ground (no soft particles). That is why ground fog lies flat and upright puffs start 0.35 stud up.
- The point light is approximate.
- Sizes assume a Compy 2.6 studs tall.
- NOT verified in Studio or on a phone. Next is a Studio lab row that builds these recipes from the JSON, plus a phone frame-time check.

## 7. Gene patterns x mutation colours (BD-1506)
**OWNER 2026-12-13:** "Also check out how the current patterns we came up with would look with the colors". Before more FX work.

**How it was made: the game's own paint path, offline.**
- `tools/pattern_variant_grid.py` ports `LowPolyPattern.mask3` (with its noise, dots, scales, threshold and coverage curve) and `LowPolyRecolor` 1:1 to numpy.
- `--check` runs the real Luau module on the pinned runner. Same masks (max difference 5e-10) and same seeds.
- Same inputs as the game:
  - bake sizes: body and head 256 px, limbs 128 px;
  - seed name `compy|<role>`;
  - the species base colour measured from the texture;
  - the u8 position map in model space (longest side = 1).
- `tools/blender/compy_pattern_grid.py` renders Compy V4 once per look. One side three-quarter angle, the meadow set, no FX.

**Rows:** the 8 patterns of `ProgressionConfig.EggPatterns`, each with a usual gene pair at blend 60 (Plain Green, Islands Teal + Lime, Dots Blue + Sky, Patches Clay + Cream, Bands Green + Amber, Waves Purple + Lilac, Diamonds Navy + Amber, Freckles Pink + Cream).

**Columns:** Base (the gene colours, as the game paints today), then the 10 palettes of `tools/variant_palettes.json`. Belly and claws take the palette's colours, as in round 1. Eyes never change.

**Two ways (sheets in `docs/evidence/2026-12-13-mutation-variants/`):**

| Sheet | Rule |
|---|---|
| `patterns-repaint.png` (a) | The mutation colour replaces both gene colours. The pattern stays as marks in the mutation hue: lighter on a dark palette, darker on a light one (contrast rule) |
| `patterns-keep.png` (b) | The mutation colour replaces the primary gene colour only. The pattern marks keep the gene's secondary colour |

Each sheet also has a `-phone.png` copy (a dino about 60 px tall) and a `-row-dots.png` crop (one row at full size).

**What reads, what doesn't:**

| | (a) Full repaint | (b) Pattern keeps its colours |
|---|---|---|
| Mutation recognisable | Every cell, at phone size too: one hue per mutation | Diluted: Waves on Void or Aurora reads as a normal purple dino; Lime islands cover half the body |
| Pattern readable | All 8 on all 10 palettes. Weakest: Diamonds on Void, Bands on Ember (still visible) | Vanishes where the gene colour is close to the palette: Amber bands/diamonds on Gold and Ember, Cream freckles/patches on Frost, Lilac waves on Aurora and Void |
| Clashes | None (one hue) | Lime on Blood Moon and Ember, Lilac on Gold and Ember (clown look), Amber on Dewdrop |
| Dark palettes (Shadow, Void) | Light marks read well; Islands and Patches a little muddy | Reads well: gene colours pop on near-black |
| Collection value | The pattern still counts (the shape is the gene's) | The gene colour also counts, but at the cost of the mutation look |

**Recommendation: (a) full repaint with the contrast rule.**
- A mutation must read at a glance, from across the pen and on a phone. (a) does that in every cell; (b) fails it in about a quarter of the cells.
- The pattern stays a real collectible: its shape comes from the genes, so a Gold Waves differs from a Gold Dots.
- Cost: none extra. It is the same bake as today with the two gene colours swapped for two shades of the mutation colour. `LowPolyTexture.paint` already has the hook (`Look.pull`).

**Not done:**
- Studio and phone check.
- Species other than Compy.
- Gradient palettes (Aurora, Void) use the round-1 gradient for the body colour; the marks follow it.

## 8. QA test hook (BD-1510)
A Studio-only way to show any mutation on the player's dino and on wild spawns, for the owner's context pictures. Look only: nothing is saved.

**Gate (both needed):**
- `RunService:IsStudio()`, read on the server.
- `Config.ArtTestHarnessEnabled = true`. It ships `false` and every release profile pins it off (`release_profiles.py` COMMON_RULES). Flip it only in your local test place, never commit it.

**Steps for QA:**
1. Local build with the switch on: set `ArtTestHarnessEnabled = true` in `src/shared/Config.luau` in your worktree (do not commit), `python tools/build.py`, open the place in your own Studio (never Place1). Or edit the Config ModuleScript in the opened test place before Play.
2. Press Play. The Output shows "BD-1510 mutation test hook is ON".
3. On the server (Command Bar in the Server view, or `workspace:SetAttribute` from the MCP), set the attributes:

| Attribute (on `workspace`) | Value | Effect |
|---|---|---|
| `BeDinoTest_Mutation` | an `EventMutations` id: `dewdrop`, `charged`, `frost`, `seismic`, `ember`, `aurora`, `bloodmoon` | The player's dino shows that mutation: body bake, ring and FX. Full rebuild at once |
| `BeDinoTest_Stage` | `gold`, `emerald` or `diamond` | The player's dino shows that stage |
| `BeDinoTest_Shiny` | `true` | Adds the Shiny glints |
| `BeDinoTest_WildMutation` | a mutation id | Every NEW wild spawn has that mutation (needs `WildCatchTraitsEnabled`, on in the playtest profile) |
| `BeDinoTest_WildStage` | `gold`, `emerald` or `diamond` | Every new wild spawn has that stage |
| `BeDinoTest_WildShiny` | `true` | Every new wild spawn is Shiny |

4. Clear an attribute (`nil`) to get the real look back. Wild dinos already spawned keep their look until they leave.

**Rules it keeps:**
- Mutations stack (docs/115, 2026-12-13): the forced mutation is a layer on top. Genes, pattern, Shiny and stage are never cleared.
- No save: the hook never touches the profile, DataStore or player attributes. Growth and speed bonuses keep the real mutation. A forced wild dino that you catch keeps its real rolled traits.
- Known limit: a plain dino with no genes (the starter Compy) gets the ring and FX but no body bake. The low-poly tint needs genes. For body pictures, equip a hatched or caught copy.
- Known limit: a Gold, Emerald or Diamond body gets no mutation body tint today (`LowPolyTexture`: fused tiers never take a mutation tint). The hook shows what the game draws; it does not change that rule.
- Proof: `python tools/verify_mutation_test_hook.py --runner <luau>` (gate, no-save, wiring, 11 mutants).
