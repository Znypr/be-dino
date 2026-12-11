# 258 Anime FX research: aura, footsteps, trails (BD-1372, owner ask 2026-12-03)

Scope: what is NEW beyond [docs 87](87-vision-and-feel-guide.md) / 93 / 123 / 144 / 256, plus a build plan per effect. Labels: **WEB** (a source says it, cited inline), **INFERENCE** (my reading, not stated by a source), **SEEN** (checked in the repo today). Free routes only. No Studio or phone run was made for this note.

Owner ask 2026-12-03: "research anime effects and how we can build them for aura; footsteps; trails. so they are fitting our theme, really vibrant and animated". Follow-up rows: [BD-1374](kanban/rows/BD-1374.md) (A1 scrolling bands), [BD-1375](kanban/rows/BD-1375.md) (F1 footsteps), [BD-1376](kanban/rows/BD-1376.md) (T1 candy ribbon). The Pack 1 property recipe from [144](144-vfx-packs-trial.md) is already built as [BD-1372](kanban/rows/BD-1372.md) (`FxRecipes.PackLook`, flag `FxPackLookEnabled`).

Note: the three owner reference images (`docs/reference/vfx-fire-*-ref.webp`) are NOT in this worktree or the main checkout (Glob found nothing; they look untracked or ignored). Their look is taken from the description in doc 144 (bold orange cel tongues, hot yellow core, ground fire ring, cream puffs, glowing foot pads).

## 0. What the repo does today (SEEN, short)

- Layer kinds in `FxRecipes`: `glow`, `emitter` (4x4 sheets), `pillar` (rays), `ring` and `spiral` (orbiting Beams), `trail`, `burst`, plus the Epic+ `shell` and the equip `dome` meshes in `FxRig`.
- `FxRig` never sets `Beam.TextureSpeed` (grep: no hit). Every ring, spiral and ribbon is moved only by orbiting its attachments, so the texture itself never flows. This is the cheapest "make it animated" win in this note.
- There is no footstep FX kind. `DinoMotion` already has a footfall bob (`MaxBob`), and the fire lab kept F3 prints (decal + ember burst) and the tan dust puff ([doc 143](143-vfx-lab-fire.md)).

## 1. Findings: techniques

### 1.1 Motion on meshes and ribbons

| Finding | Source |
|---|---|
| Beam texture scroll is one property: set a texture and raise `TextureSpeed`. Roblox's own tutorials use 2 for a fast laser and 0.4 for a slow waterfall; `TextureLength` + `TextureMode` Wrap set the repeat. | [DevForum: moving texture/beam](https://devforum.roblox.com/t/moving-texturebeam/1135657), [laser traps tutorial](https://create.roblox.com/docs/id-id/tutorials/use-case-tutorials/vfx/laser-traps-with-beams), [waterfalls tutorial](https://create.roblox.com/docs/id-id/tutorials/use-case-tutorials/vfx/create-waterfalls) |
| Beam has `Brightness`, `LightEmission`, `LightInfluence`, `ZOffset` and a `SetTextureOffset()` method (no description on the page). `SetTextureOffset` lets a script jump the texture phase, e.g. a fresh random phase per dino so rings are not in sync. | [Beam API](https://create.roblox.com/docs/reference/engine/classes/Beam) |
| Trail also has `Brightness`, `LightEmission`, `LightInfluence`, `WidthScale` (a NumberSequence), `MinLength`, `MaxLength` and `Clear()`. The page gives no descriptions. | [Trail API](https://create.roblox.com/docs/reference/engine/classes/Trail) |
| Meshes still cannot scroll UVs. The workaround is EditableMesh `SetUV` every Heartbeat: works, but only previews in Play and is code-heavy. | [Scrollable textures for MeshParts (2024)](https://devforum.roblox.com/t/scrollable-textures-for-meshparts/2820890) |
| Classic Roblox anime auras = several Blender meshes swapped by a script, plus colour, size, rotation and transparency changes on each. | [How do y'all make auras](https://devforum.roblox.com/t/how-do-yall-make-auras/1383893) |
| Slash / swirl meshes: a flattened sphere or crescent that spins with a texture on it; a wind-swirl example chains three 0.1 s Quad tweens (rotate + grow + fade). | [Crescent sword slash](https://devforum.roblox.com/t/crecent-sword-slash-effect/1113871), search summary of [devforum effects threads](https://devforum.roblox.com/t/how-to-replicate-that-effect/1565684) |
| Emitter throttling: several low-rate emitters hold up better than one high-rate emitter (one forum author). | [How to replicate that effect?](https://devforum.roblox.com/t/how-to-replicate-that-effect/1565684) |

**INFERENCE:** for our "no UV scroll on meshes" problem, the cheap anime motion stack is: Beams with `TextureSpeed` for flowing bands, and mesh spin + scale + transparency tweens for volume. EditableMesh UV scrolling is not worth client CPU per dino.

### 1.2 Flipbooks and how stylised sheets are made

| Finding | Source |
|---|---|
| **NEW (client beta, 2025-10-13):** `FlipbookLayout = Custom` with `FlipbookSizeX/Y` 1-64, non-power-of-two textures allowed, rectangular frames (e.g. 32x8 of 128x512 on a 4096 sheet). Claimed no runtime cost. Replies ask for "no frame crossfade" and "no blurry interpolation": today frames blend. | [Custom flipbook layouts](https://devforum.roblox.com/t/client-beta-optimize-your-particle-animations-with-custom-flipbook-layouts/4005128) |
| Stylised games rarely go past 4x4 (16 frames); frames are often hand-drawn in Krita etc.; white/greyscale frames tinted by the engine; random-frame "sprite sheets" break repetition for flames; keep padding at cell edges. | [VFX Apprentice: flipbooks](https://www.vfxapprentice.com/blog/what-are-flipbooks-in-games) |
| Blender-only slash flipbook: deform a mesh into an arc, Voronoi + gradient shader, animate the ColorRamp stops, render PNGs on black, pack with a free sheet packer, Roblox Grid4x4 OneShot. | [Animated slash effects with only Blender](https://devforum.roblox.com/t/how-to-make-animated-slash-effects-with-only-blender/1794034) |
| Hard two-tone (cel) bands in Blender: Shader-to-RGB -> ColorRamp set to **Constant**; a Map Range before the ramp stops bunching; a third stop gives a mid band. | [TehMerow toon shading wiki](https://github.com/TehMerow/Tutorials/wiki/Toon-Shading-with-Eevee), [StraySpark](https://www.strayspark.studio/blog/how-to-get-anime-toon-look-blender) |
| Stylised puff shape: cluster of circles, most opaque in the centre, opacity steps 80/60/40/20 %, random scales, slight blur. Star = two stretched crossed circles + centre dot. | [Kenney: drawing particle sprites](https://www.kenney.nl/learn/drawing-particle-effect-sprites) |
| Free procedural cartoon flame for Blender 4.4 exists (July 2025). The page refused automated fetch (403), so steps are unverified. | [J. S. Abbott tutorial](https://jsabbott.artstation.com/blog/boDj0/tutorial-create-a-procedural-cartoon-animated-flame-in-blender-4-4) |

### 1.3 Colour, layering, timing (general VFX craft)

| Finding | Source |
|---|---|
| Three influences: shape, colour, motion. Every effect = anticipation -> climax -> dissipation. Climax: "Biggest Contrast, High Saturation"; dissipation: "Low Contrast, Low Opacity" and short. Use greyscale textures and recolour with a 1-4 colour gradient. Budget more complexity for rare effects, less for frequent or long ones. | [80.lv: VFX staples](https://80.lv/articles/vfx-staples-shape-color-and-motion/) |
| Primary elements: high value range, strong contrast, clear silhouette, high opacity. Secondary: smaller, blurrier, lower opacity. | [League of Legends VFX style guide (PDF)](https://nexus.leagueoflegends.com/wp-content/uploads/2017/10/VFX_Styleguide_final_public_hidpjqwx7lqyx0pjj3ss.pdf) |
| Tempo slower than a heartbeat reads friendly; for heal-like effects stay under 60 BPM; pair fast with slow elements, one growing while another shrinks. | [VFX Apprentice: timing](https://www.vfxapprentice.com/blog/the-soul-of-effects-what-is-timing-in-vfx) |
| A dev on a friendly cooking game found anime-style run dust "too Japanese anime" for the tone; dust must be World-space and synced to steps. | [Unity: puff of dust effects](https://discussions.unity.com/t/puff-of-dust-effects/816268) |
| Unreal's footstep dust quick start: tan cloud mesh, one-shot burst of 10, low flat cylinder spawn so it hugs the ground. | [Niagara quick start](https://dev.epicgames.com/documentation/en-us/unreal-engine/quick-start-for-niagara-effects-in-unreal-engine) |

**INFERENCE for our theme:** "hot core, darker saturated edge" (doc 93 palette rule 3) matches the LoL hierarchy; our aura loop is a long, frequent effect, so per 80.lv it should be the *least* busy, and the wow belongs in short moments (equip pop, rare hatch). Heartbeat rule fits doc 93's 0.55 Hz breathing (33 BPM).

### 1.4 Footsteps on Roblox

| Finding | Source |
|---|---|
| Distance-based steps (every 2-3 studs while `MoveDirection` is non-zero), raycast down for position, surface normal and **material**, alternate L/R, a per-material template. Replies: do it on each client, not via server remotes. | [Visual footstep trail tutorial (2024)](https://devforum.roblox.com/t/how-to-create-a-visual-footstep-trail-for-your-character/3090127) |
| Sand/snow: spawn a flat textured part on foot contact, fade, delete on a timeout. | [Footsteps in sand or snow](https://devforum.roblox.com/t/footsteps-in-sand-or-snow/1093558) |
| Running dust: client-side, enable when speed > 0, randomise sprite size; server scripts for this lag. | [Mario 3D World running dust thread](https://devforum.roblox.com/t/how-to-go-about-making-3d-running-dust-particles/3078334) |
| Ground cracks / craters: community "rocks" and crater modules (ring of rock parts matching ground material, optional flying debris, a no-dust option). Licences mostly unstated. | [Rocks Module](https://devforum.roblox.com/t/rocks-module-useful-for-anime-games-skill-effects/1687374), [Crater system by Frodev](https://devforum.roblox.com/t/crater-system-by-frodev/2628508), [Crater creation module](https://devforum.roblox.com/t/crater-creation-module/2196023) |

### 1.5 New Roblox tooling (2025-2026)

| Item | Status | Source |
|---|---|---|
| Custom flipbook layouts | Client beta, Oct 2025 | link above |
| EditableMesh batching APIs (`BatchSetValues` etc.), parallel queries | Full release in published games 2026-09-15; ID-verification and permission rules still "in progress" | [Full release post](https://devforum.roblox.com/t/full-release-editablemesh-batching-apis-parallel-queries/4779401) |
| EditableMesh / EditableImage in published games | Beta since 2025-01, 13+ ID-verified creators, owned assets only | [Client beta post](https://devforum.roblox.com/t/client-beta-in-experience-mesh-image-apis-now-available-in-published-experiences/3267293) |
| **Arc** (free forever): timeline plugin, keyframe parts/meshes, emit particles on frames, exports a ModuleScript with `Start()` / `Cancel()`; posted 2026-09-29 | free | [Arc](https://devforum.roblox.com/t/arc-a-vfx-animation-plugin/4903133) |
| **Effect Designer Suite** (free since 2026-08-18, open source on GitHub): curve editor, Oklab colour sequence editor, emit/delay/duration, BasePart animation | free | [Effect Designer Suite](https://devforum.roblox.com/t/effect-designer-suite-%E2%80%94-vfx-tooling-assets-and-more/4754553) |
| VFX Editor (free on GitHub, paid on store), Lumina (free, open source, node UI) | free routes | [VFX Editor](https://devforum.roblox.com/t/vfx-editor-all-your-vfx-needs-in-one/3103467), [Lumina](https://devforum.roblox.com/t/lumina-a-custom-particle-system/2963557) |
| New Beam / Trail properties in 2025-2026 | **none found** (searches thin) | [Beam docs](https://create.roblox.com/docs/effects/beams) |

**INFERENCE:** Arc / Effect Designer Suite are useful as Studio *authoring benches* for timing (owner can scrub a timeline), but we should copy the numbers into `FxRecipes`, not ship their runtime modules (code we do not own, plugin trust; doc 144 trust warning). Review any plugin source before installing.

### 1.6 Game references (thin)

Searches for how popular games build auras came back thin: no developer write-ups.
- Pet Simulator 99: legendary/mythical pets "glow, pulse, and trail sparkles"; aura look scales with rarity; a "Rainbow Swirl" item gives a short colourful aura with no stat effect ([earnaldo comparison, 2026](https://earnaldo.com/blog/blox-fruits-vs-pet-simulator-99), [Twinfinite](https://twinfinite.net/roblox/pet-sim-99-rainbow-swirl/)).
- Sol's RNG (an aura-collecting game): headline auras use "chromatic colour cycling", "radiant sparkles", "pulse particles at the base and a flame beam in the middle"; each rarity class has its own announce cutscene and sound; Mythic shows an eight-pointed star ([Sportskeeda](https://www.sportskeeda.com/roblox-news/sol-s-rng-aura-update-guide), [Pocket Gamer](https://www.pocketgamer.com/roblox/rarest-aura-sols-rng)).
- Creatures of Sonaria / Dragon Adventures (creature games, closest to dinos): nothing found about footsteps or trails.

**INFERENCE (what makes these read):** a base element on the ground (pulse ring), one vertical hero shape (beam/flame), sparkles as secondary, and rarity shown by *more colours and more motion*, not more brightness. That matches doc 93's ladder; the gap in ours is motion inside the bands, not layer count.

## 2. Build plan

Rules applied: Blender or owner art only; white-on-alpha textures tinted from `FxRecipes` palettes; Full / Lite / Off + Reduce Motion; phone cap 100 particles/s per emitter, phone budget doc 93 s5 (3 emitters, 3 beams, 2 trails, 18 alive on the own dino). Costs are **ESTIMATES** on the [doc 123](123-anime-3d-fx-research-and-plan.md) scale. Bright, bubbly theme: rounded shapes, candy palette, no dark smoke, no jagged lightning, no cracks that look like damage.

### 2.1 Aura

**A1 "Flowing bands" (RECOMMENDED).** Keep the FX v3 layers, make them move inside.
- Layers: ground ring Beams (existing `ring`) with a new **dashed bubble band** texture and `TextureSpeed` 0.3-0.6; spiral Beams (existing `spiral`) with a **soft flame-band** texture scrolling upward, `TextureSpeed` 0.8-1.2; `SetTextureOffset(random)` per dino; flame flipbook emitter (`flameTongue`, already bound but unread) at rate 2-3/s, `Orientation` VelocityParallel, `Squash` 0.3-0.6 for tall tongues; motes/sparkles as now; LightInfluence 0, Brightness 2-3, LightEmission 0.2-0.4 (doc 144 Pack 1 recipe) so it holds on bright grass.
- Blender: two 1024x128 tileable strips rendered flat from a plane: (a) row of rounded capsules with a 3-band Constant ColorRamp (white core, 70 % grey mid, 40 % grey edge) so the tint gives hot core / saturated edge; (b) wavy flame-band from a Wave texture + Constant ramp. Make tileable by rendering a cyclic Wave (`Phase` offset) and checking seams.
- Animation: band scroll continuous; ring spin stays 0.45 rad/s; breathing Width0/Width1 0.9-1.1 at 0.55 Hz; equip = anticipation 0.15 s (widths shrink to 0.6) -> overshoot to 1.25 at 0.35 s (Back ease out) -> settle 1.0 at 0.6 s.
- Phone cost: S. No new instances; +0 emitters (flame replaces mist on Epic+), beams unchanged (3).
- Map: `FxRecipes` layer fields `tex`, `scroll` (TextureSpeed), `texLen`; `FxRig` sets `TextureSpeed` / `TextureLength` / `SetTextureOffset` when building `ring` / `spiral`. Reduce Motion: `scroll = 0`. Add a `verify_fx.py` limit (scroll <= 1.5).

**A2 "Bubble shell + tongues" (Epic+ upgrade on top of A1).**
- Layers: the bound `aura_shell_mesh` (box-fitted, [doc 256](256-aura-fx-import-study.md) s7) with a cel **rim texture** (fresnel-like ring, white edge, clear centre) instead of the soft edge; 4-6 tongue MeshParts (Blender low-poly teardrops, ~40 tris each) placed round the feet, each tweened: scale Y 0.7 -> 1.15 -> 0.7 over 0.9-1.3 s, random phase, slow yaw 0.3 rad/s; tongue texture = Constant ColorRamp three bands (no scroll possible, motion from scale/tilt).
- Blender: tongue = cone, proportional-edit pull to a teardrop, bend with Simple Deform, export unit scale 0.01 (doc 256 lesson); rim texture rendered from a sphere with Layer Weight -> Fresnel -> Constant ramp, baked to a 512 equirect.
- Phone cost: M (shell overdraw + 4-6 transparent meshes; tween CPU in one Heartbeat loop). Phone: shell only, no tongues.
- Map: new `kind = "tongues"` (count, height, hz) driven in `Rig:update`; shell texture key swap in `EffectAssets`.

**A3 "Flipbook hero" (Legendary/Mythic only).** One big 8x8 or Custom-layout flame body flipbook (Blender toon-fire render, Constant ramp, 64 frames of 128) on a single emitter, rate 1.5/s, life 1.2 s, `FlipbookMode` Loop, plus A1. Cost S at runtime, M memory (1024 sheet; low-memory phones drop flipbooks, doc 144). Custom layout is still beta: stay on Grid8x8.

Recommendation: **A1 now** (pure property work on existing assets, biggest "animated" gain per cost), A2 for Epic+ after the owner picks a style ([BD-086](kanban/rows/BD-0086.md)), A3 only if the top tier lacks wow.

### 2.2 Footsteps

**F1 "Puff + pop ring" (RECOMMENDED).**
- Layers per step (World-space, pooled): (1) 2-3 cream/tan puff particles from the existing `smokeSheet` (owner liked T2 dust), `Emit(2..3)`, life 0.5-0.7 s, size curve 0.4 -> 1 at 30 % -> 1.1, alpha 0.3 -> 1, speed 1.5 outward + 0.5 up, Drag 6, emitted from a flat Disc shape so they hug the ground; (2) one **squash ring**: a flat MeshPart disc (Blender torus flattened, ~48 tris) with a candy ring texture, tween size 0.4 -> 1.6 studs (Quad out, 0.35 s) and transparency 0.2 -> 1 (Quad in, 0.35 s); (3) Rare+: one `starPop` particle on alternating steps.
- Trigger: the DinoMotion footfall phase (already exists) on the client; fallback = every 2.5 studs of travel (DevForum method). Raycast down for normal and **material**: tint puffs per biome (sand = warm beige, snow = white-blue, grass = pale green; no puffs in water, a ripple instead).
- Bubbly read: rounded puffs, no cracks, never darker than the ground.
- Phone cost: XS-S. Own dino only on phone, at most ~3 puffs alive per step, 2 steps/s = ~6/s, far under 100/s. One pooled emitter + a pool of 6 ring parts.
- Map: new recipe group `FxRecipes.Steps[id]` with layers `{kind = "stepPuff"}`, `{kind = "stepRing"}`; new small client module (or `FxRig` method `Rig:step(cf, material)`) called from the footfall hook; Lite = puff only; Off = nothing; Reduce Motion = nothing (static prints are fine).

**F2 "Glowing prints" (cosmetic tier, matches the owner's footstep reference).** F1 plus a pooled flat part with a footprint Decal (doc 143 `fireFootprintL/R` style, but a rounded dino 3-toe print drawn in Krita / rendered in Blender), colour tween from the aura's `light` to `primary` to transparent over 1.5 s (a "cooling" fade), 5-spark ember burst on fire skins only. Cost S (pool 8 parts). Map: `kind = "print"` with `fade` time and pool size in the recipe.

**F3 "Stomp crown" (moments only: landing, Colossal dinos, equip).** A shock ring + 4-6 rounded pebble meshes that pop up and sink (Back out, 0.25 s up, 0.4 s down) instead of anime rock cracks; reuse the bound `shock_dome_mesh` for the dome. Community crater modules show the pattern but licences are unclear: build our own, Blender pebbles. Cost M briefly; budget `EffectsLod.Domes`.

Recommendation: **F1** as the base for every dino (it is the biggest "alive" signal and cheap), F2 as a sellable cosmetic later.

### 2.3 Trails

**T1 "Scrolling candy ribbon" (RECOMMENDED).**
- Layers: main `trail` with a Blender **ribbon texture that has structure** (rounded dashes or soft bubbles along the length, 3-band Constant ramp), `TextureMode` Wrap, `TextureLength` 2-3 studs, `WidthScale` 1 -> 0.15 (taper), LightInfluence 0, Brightness 2, LightEmission 0.3; the wide `under` trail stays soft. Trails have no TextureSpeed (Trail API lists none), so motion comes from the dino moving through the wrapped pattern plus a **short Lifetime** (0.35-0.6 s reads faster, Roblox trail docs per doc 144) and a sparkle shed (existing `shed`, starPop on Rare+).
- Speed lines (existing `lines`): swap to the bound `speedStreaks` texture (unread today) and only show above a speed threshold.
- Blender: a 1024x128 strip, capsules along X spaced for a clean wrap; second strip with a white centre line and soft edge for `lines`.
- Phone cost: S (2 trails + 1 emitter, as today).
- Map: `FxRecipes` trail layers get `tex`, `texLen`, `wrap = true`, `minSpeed`; `FxRig` reads them where it builds `kind = "trail"`; `speedStreaks` gets its reader (closes the [BD-432](kanban/rows/BD-0432.md) leftover).

**T2 "Beam comet tail".** A Beam from the tail attachment to a lagging attachment (spring-follow 0.25 s) with a scrolling texture (`TextureSpeed` 1-2) so the tail visibly flows even at walking speed; curve via `CurveSize` from the dino's turn rate. Cost S (1 beam). Good for Epic+ because it animates even when the dino is slow, which trails cannot do.

**T3 "Flipbook sparkle stream".** World-space emitter (`LockedToPart` false) of a 16-frame star/heart/leaf flipbook per theme, rate tied to speed (0-6/s), random start frame. Cheapest, very kid-friendly; weaker "ribbon" read.

Recommendation: **T1** now (texture + property work on existing layers), T2 as the Epic+ upgrade.

## 3. Suggested order (PROPOSED)

1. A1 + T1 property pass (TextureSpeed, LightInfluence 0 / Brightness, wrap textures) using already-bound textures first, then the 3 new Blender strips (aura band, flame band, candy ribbon).
2. F1 footsteps (new `Steps` recipe + client hook), own dino first.
3. Mock in Blender / test Studio, owner picks; then A2 tongues and F2 prints.
4. Optional: install Effect Designer Suite or Arc in the *test* Studio only, to tune timings with a scrubber; copy numbers into `FxRecipes`.

## 4. Not verified / thin

- No Studio, phone or Blender run; costs are estimates.
- No source describes how top Roblox games build their auras; game references are journalism, not tech.
- No 2025-2026 Beam/Trail property additions found; Trail has no TextureSpeed (from the API property list).
- Custom flipbook layout is beta; EditableMesh permissions still changing.
- The Abbott Blender flame tutorial could not be fetched (403).
- The owner reference images are missing from the repo checkout.
