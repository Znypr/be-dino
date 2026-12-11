# 256 Study: getting our FX into Studio and Blender, and aura variants for the V3 dinos (2026-12-03)

Desk study ([BD-1362](kanban/rows/BD-1362.md)), no game code changed. Reads [70](70-aura-trail-concepts.md) (aura/trail styles, [BD-086](kanban/rows/BD-0086.md)..114), [93](93-anime-fx-direction.md), [123](123-anime-3d-fx-research-and-plan.md) (technique catalogue T1-T11, phases), [126](126-fx-budgets.md) (budgets, `EffectsLod.Live`), [143](143-vfx-lab-fire.md) (in-house fire lab, owner: "extremely poor"), [144](144-vfx-packs-trial.md) (Creator Store packs lab). Labels: **SEEN** (checked in the repo today), **WEB** (a doc or DevForum page, not tested here), **PROPOSED**.

## 1. Where we are (SEEN)

| Thing | State |
|---|---|
| Aura code | `FxRecipes` / `FxRig` / `CosmeticVisuals`: FX v3 layers per tier (glow, ring, motes, smoke flipbook, sparkles Rare+, flame wisps + rays Epic+), Full / Lite / Off, Reduce Motion, global caps `EffectsLod.Live` (phone 24 beams / 14 trails / 16 lights / 1 shell). |
| Readers already wired, slots empty | `AssetSlots.Meshes.shock_dome_mesh`, `shaft_cone_mesh`, `aura_shell_mesh` were `""`; `FxRig` builds the Epic+ aura shell and the equip dome only when a real id is there. **Bound 2026-12-03 ([BD-1366](kanban/rows/BD-1366.md)), see s7.** |
| Textures: uploaded, registry stale | **Correction (2026-12-03, same day):** the `fx_*` textures (smoke, flame tongue, star pop, rings, motifs, ribbon, shell edge, dome / shaft gradients) ARE uploaded and bound in `src/shared/EffectAssets.luau` `Requested`; only [docs/77](77-asset-registry.md) still says "awaiting owner upload". Still empty there: confetti, lavaCrust, rainbowStrip, rimRingUi, paint pieces, weatherCloud. `flameTongue` and `speedStreaks` are bound but nothing reads them yet ([BD-432](kanban/rows/BD-0432.md) leftover). The **3 FX meshes** in `assets/blender/fx/` (dome 112 tris, shaft 80, shell 144) were the part never uploaded. |
| Old blocker, now gone | 143 s3.2 said "the Studio MCP cannot import an FBX, needs the owner". Since [BD-659](kanban/rows/BD-0659.md), `tools/roblox_asset_upload.py` uploads FBX / glTF / PNG through Open Cloud (dry run by default, `--upload --register`), the route the V3 dinos and biome art (#707) already use. |
| Style never picked | BD-086 (pick Candy Pop / Mythic Glow / Storybook Ink, doc 70) is still Backlog, so [BD-087](kanban/rows/BD-0087.md)..112 never started. 70 recommends Candy Pop with Mythic accents for the top tiers. |
| Owner verdicts | Lab fire (143): flat sprites, decals and beams "look coded"; kept only F3 footprints, T2 tan dust, A3 warm puff, and the ground-ring decal. Packs (144): Pack 1's property recipe is right, its art is not ours. |
| Dinos | V3 species are imported MeshParts of different shapes (Hunyuan / Blender), so one round aura shell fits some species badly (a long Compy vs a tall Pachy). |

**Main finding (corrected):** the aura textures are live; what was missing was the 3 FX meshes (Epic+ shell, equip dome, light shaft) and the flame-tongue reader. Nothing new needs to be drawn for the first step.

## 2. Getting our effects in

### 2a. Into Studio / the game

| Route | How | Good | Limits |
|---|---|---|---|
| **R1 Open Cloud upload (recommended)** | `python tools/roblox_asset_upload.py <files> --upload --register`, then `bind_artwork.py` / the `AssetSlots` bind block | Scripted, repeatable, no Studio clicks, works for PNG and FBX; registry line written | Fresh images draw nothing for a short while ("content representation is being generated", 143 s2); preload with `ContentProvider:PreloadAsync` in labs. FBX uploads land as a Model; the MeshPart id inside still has to be read out (same step as the dino meshes). |
| R2 Studio 3D Importer by hand | owner imports the FBX | Shows import warnings live | Owner time; the old blocker. Fallback only. |
| R3 Studio MCP `execute_luau` lab builds | build test rigs in a test Studio window (never Place1) from uploaded ids | Fast A/B of property recipes, live screenshots | Cannot import files itself; needs R1 ids first. |
| R4 Animations (for skinned FX, variant V4 below) | Open Cloud accepts Animation as `.rbxm` / `.rbxmx` (WEB, [usage guide](https://create.roblox.com/docs/cloud/guides/usage-assets)); Blender exports the rig, Studio's animation tools save the clip | Real moving 3D flame tongues | Our upload tool has no `.rbxm` Animation mapping yet; the docs warn that files edited outside Studio can break. Untested. |

Engine facts that shape every variant (WEB): a MeshPart / SurfaceAppearance has **no UV offset**, so a mesh texture cannot scroll ([feature request](https://devforum.roblox.com/t/surfaceapperance-offset/3305524)); `Texture` objects scroll (`OffsetStudsU/V`) but use auto UVs on flat faces only ([Textures and decals](https://create.roblox.com/docs/parts/textures-decals)); scrolling on a curved mesh means `EditableMesh` UV edits every frame, which is client CPU per dino. On meshes, motion therefore comes from **CFrame spin / scale / transparency tweens, texture swaps, or bones**.

### 2b. Into Blender (a mock bench, not a shipping route)

Per "mock first" (memory, 2026-11-22), the cheapest place to judge a look is a Blender turntable, not a Roblox upload loop:
- Load a V3 dino mesh + our fx PNGs on camera-facing planes / particle instancers + the FX meshes, render a 2-3 s loop GIF per variant at game camera distance on the island grass colour.
- Iteration costs seconds, not upload waits; the render tools already exist (`render_fx_anime.py`, `render_vfx_lab_fire.py`, the hy3d game-clip GIFs).
- Limit: Blender draws Eevee/Cycles, not Roblox's particle blend (LightEmission / LightInfluence, additive wash-out on bright ground, 143/144). Treat it as a shape-and-taste filter; the winner is confirmed in Studio before code.

## 3. Aura implementation variants

Costs: per full-look own dino, ESTIMATE (no phone run; 123 scale XS..L).

| # | Variant | What it looks like | Cost | Art rule / fit | Verdict |
|---|---|---|---|---|---|
| **V1** | **Current FX v3, with the real textures bound** | the planned look: smoke flipbook, glow, ring, sparkles, Epic+ flame wisps and rays | S-M (within `EffectsLod.Live`) | Blender renders, done | **Do first.** Zero new art, zero code; just upload + bind. We have never seen it with its real art. |
| V2 | V1 + Pack-1 property recipe (144 s7) | flipbook tongues, `VelocityPerpendicular`, LightInfluence 0, Brightness 2-5, LightEmission 0.1-0.5, rate 1-3/s | S | own textures only, pack art never shipped | Cheap tuning pass on V1's emitters; fixes daylight wash-out. |
| V3 | **Ground-ring decal + puff base** (143 keeps) | a spinning painted ring under the dino + warm puffs; reads at phone distance | XS (1 part, 1 decal, 1 emitter) | Blender ring render exists (`fireRingGround`, `ringSoft`) | The owner-liked pieces; good Lite look and the base of every tier. |
| V4 | **Mesh shell** (`aura_shell_mesh` + `shellEdge`) | soft 3D volume around the body, breathing scale + slow spin | M (1 MeshPart, translucent overdraw) | mesh exists, reader exists | Epic+ only, as planned. Round shell fits some species badly: see V5. |
| V5 | **Per-species silhouette shell** (PROPOSED) | Blender: decimate the V3 dino mesh, inflate (Solidify / Displace along normals), smooth; a fresnel rim texture; weld to the dino, pulse scale | M per dino, 1 mesh per species (~200 tris) | Blender-made from our own meshes | The strongest "anime aura" read that fits every body shape. Needs one batch Blender script + 1 upload per species. |
| V6 | **Skinned flame tongues** (PROPOSED) | 4-6 low-poly tongue meshes on bones with a 1 s looping sway, cel-banded texture | M; animation playback is cheap, upload route R4 untested | Blender model + animation | Closest to the owner's fire references (143 s4.2 "real flame volume"). Highest effort; trial after V1/V5 are judged. |
| V7 | Blender fire/smoke sim baked to a flipbook | one coherent flame body per frame (8x8 of 128) instead of stacked stickers | S-M at runtime; CPU-heavy bake, free | Blender render | Fixes 143's "tongues read as separate stickers". A texture upgrade for V1/V2, not a separate rig. |
| V8 | Highlight rim | outline in the aura colour | M-L, engine cap 31 | no art | Own dino at moments only (already done for reveals, [BD-433](kanban/rows/BD-0433.md)). Not an always-on aura. |
| no | `EditableImage` / `EditableMesh` runtime art, Roblox AI `generate_mesh` / `generate_texture` | | | breaks "final art is Blender or owner" | Not used for final art. |
| no | Creator Store packs as shipped assets | | | 144 s6: foreign ids fail, look-alike "Roblox" uploaders | Recipes only. |

**Rarity ladder (PROPOSED, maps to doc 70 tiers):** Common/Uncommon = V3 ring + puffs; Rare = + V1 sparkles and motifs; Epic = + V4/V5 shell, flame wisps; Legendary = + V7 flame flipbook body, rays; Mythic = + V6 tongues or rainbow ramp. Lite = V3 only; Off = nothing (mutation cue kept); Reduce Motion = still ring, no spin.

## 4. Recommended order

1. **Upload + bind the 3 FX meshes** (R1; done 2026-12-03, s7). Then a test-Studio capture of all 6 auras on two V3 species, phone viewport. This answers "is our planned look already good?" before any new art.
2. **Owner picks the style** (BD-086) from those captures, not from 2D boards.
3. **Blender mock bench** (2b): V5 silhouette shell and V7 baked flame flipbook as turntable GIFs next to the step-1 captures.
4. Winners into Studio (R1 upload, R3 lab), V2 recipe tuning, `fx_budget_report.py` + `fx_probe` numbers on a phone profile ([BD-429](kanban/rows/BD-0429.md)).
5. V6 skinned tongues only if the Legendary/Mythic top still lacks wow.

## 5. Open questions (with the default used until answered)

1. Style direction (BD-086): default Candy Pop base + Mythic accents on top tiers (doc 70).
2. May every species get its own shell mesh (V5, ~10 small uploads)? Default yes; it is Blender work from our own meshes.
3. Fire-like auras for all, or fire only for Ember Crown and colour-themed shapes for the rest? Default: shape per aura theme (droplets for Tidal, leaves for Meadow), fire only on fire auras.

## 6. Not verified

- No Studio or phone run for this study; costs are estimates from 123 / 126.
- Animation upload through Open Cloud (R4) is from the docs only.
- Whether all 40 rendered textures still pass `verify_fx_textures.py` was not rerun.

## 7. Mesh upload (BD-1366, 2026-12-03)

- Uploaded with `tools/roblox_asset_upload.py --upload --register` (all Approved): models aura-shell 76498712689617, shock-dome 86025907832813, shaft-cone 109090787366180 (`docs/evidence/roblox-uploads.json`).
- Mesh ids read in the session's own test Studio with `InsertService:LoadAsset` (MeshPart.MeshId): `aura_shell_mesh` 130383220756514, `shock_dome_mesh` 124139392929978, `shaft_cone_mesh` 117190227423826, bound in `AssetSlots.Meshes`.
- **Lesson: FBX units.** The FBX files store centimetres, so Roblox imports them 100x (shell 393 x 400 x 393 studs). A SpecialMesh at Scale 1 drew nothing visible (camera inside a one-sided 400-stud shell); Scale 0.01 drew the planned 4 studs next to a 4-stud cube (test Studio capture). `FxRig` now uses native sizes 400 (`SHELL_NATIVE`, `DOME_NATIVE`) and starts each mesh at its planned size. Future FX meshes: export with unit scale 0.01 or record the native size.
- The shaft cone has no reader yet ([BD-434](kanban/rows/BD-0434.md) cave shafts).
- **Shell size per species.** In Play (Royal Nova, Legendary, on the playtest dino) the old fixed 4.2-stud ball sat inside a 4 x 6.6 x 7.8-stud dino. `FxRig` now fits the shell to the dino's bounding box on every axis (`FxRecipes.ShellPad` 1.18, box re-read at most once a second): 5.0 x 8.2 x 9.6 studs on that dino. This is variant V5 done cheaply (an ellipsoid per box, not a silhouette mesh).
- **Open (owner taste):** at today's calm opacity (14 %) the shell is barely visible on the volcano ground; a 35 % preview reads as a pale glass bubble. Opacity unchanged until the style pick (BD-086).
- Evidence: `docs/evidence/2026-12-03-fx-meshes/` (01-02 scale probe, 03 old size, 04 box fit at 14 %, 05 preview at 35 %). Not verified: phone, other species, the equip dome pop on screen.
