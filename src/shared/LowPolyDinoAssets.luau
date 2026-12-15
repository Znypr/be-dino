--!strict
-- BD-225 / BD-232: species -> published low-poly generated Model (Roblox mesh generator, 2026-10-16), all 22 shipped species.
-- Each asset is a Model with one MeshPart per body part (body, head/neck, tail, arms or wings or flippers, legs).
-- Pure data (no Roblox APIs) so tools/verify_lowpoly_dinos.py runs it. Gated by Config.LowPolyDinos (false by default).
-- Never invent ids: a species not listed keeps its current visual.
-- class = Ground/Fly/Water/Armored (docs/101 section 2 and 16; a Fly dino walks with wings folded, a Water dino stays low).
-- scale = studs multiplier applied once at clone time, THE ONE PLACE a species' in-game size is set (BD-232 owner rule "sizes follow about
-- 10% growth per unlock tier; fly and water species are scaled by bulk up to the T-Rex", LEAD decision 2026-10-17 in docs/115). The generated
-- models are all normalised to about 3 studs, so scale restores the intended size: scale = target size / the model's size at scale 1, where
-- the target comes from src/shared/ScaleLadder.luau Sizing (tier = Config.SpeciesRarities, the unlock tier):
--   Ground (and Elasmosaurus, a normal Ground dino): HEIGHT 6.6 x 1.1^(tier - 1), Compy tier 1 = 6.6.
--   Fly, Water and Armored: BULK = cube root of the bounding-box volume, 8.12 at tier 5 and 10% less per tier below (C-39, docs/116: Water was
--   sized by length until the owner's wording "fly/water scaled by bulk" was applied; a long low swimmer is now chunkier and much longer).
--   BD-992 (owner 2026-10-18, "T-Rex must be the biggest"): the T-Rex is one growth step ABOVE tier 5 (height 10.63, bulk 8.93) and the Armored
--   class is sized by bulk too, so the Ankylosaurus (bulk 9.95 by height) no longer outweighs it. No other species changed.
-- tools/verify_scale_ladder.py checks every species against that rule (tolerance 2%) and that this table equals ScaleLadder.
-- Compy 2.2 is the original spike value and the anchor. tier is stored per entry and tools/verify_lowpoly_dinos.py checks it against
-- Config.SpeciesRarities. History: BD-225 first used scale = 2.0 * 1.1^(tier - 1) * shape; the Studio boxes (BD-471) showed that shape
-- guess broke the owner rule (Stegosaurus 4.9, Mosasaurus 3.3 and Ichthyosaurus 3.5 below the 6.6 Compy, Raptor above Triceratops,
-- Therizinosaurus above the T-Rex).
-- BD-1307 (owner 2026-11-23 "Yes, wire them in"): ankylosaurus, microraptor, parasaurolophus and budgiesaurus are the V5 Hunyuan models
-- (tools/hy_dino.py, docs/169 section 8; v1/v2 ids: anky 125812700099310, micro 137027841072493, para 125203763120290, budgie 107910518074360).
return {
    -- BD-1387 (OWNER 2026-12-10: "the new compy to be the new main model ... retire the old one fully"): Compy V4 = the owner's pick D (Roblox
    -- Cube3D, 7 parts Head/Body/Tail/LeftArm/RightArm/LeftLeg/RightLeg, eyes and nostrils in the Head texture, head and tail turn about the
    -- real neck / tail joint via PivotOffset). Rebuilt as a parts model by tools/blender/build_compy_v4.py, 3.03 studs tall at scale 1.
    -- The generated v1 is retired (its eyes sat on a thin separate "head" slab that slid over the face: docs/evidence/2026-12-11-compy-rig).
    -- Creature rig pipeline proof of concept (owner 2026-12-15 "needs better rigging", 35 creatures): the same V4 meshes and textures, now
    -- skinned to a theropod skeleton (tools/blender/creature_rig, species/compy.json) and posed by src/shared/CreatureRig (IK feet, sneak).
    -- Group-owned upload so the game's server may load it. The rigid V4 (119664584640022) is the fallback if this is ever rolled back.
    compy = {assetId = 133425645956372, version = "v5", scale = 2.18, tier = 1, class = "Ground"},
    triceratops = {assetId = 107596736973492, version = "v3", scale = 2.86, tier = 3, class = "Ground"},
    tyrannosaurus = {assetId = 70893952304488, version = "v1", scale = 3.81, tier = 5, class = "Ground"},
    -- Dino models redo (OWNER 2026-12-14 "redo ... with the way we made the newest compy"): Raptor V6 = Roblox generate_mesh with explicit
    -- parts (Compy V4 route), rebuilt by tools/blender/build_dino_parts.py (joints at the seams with a sleeve and joint ball, tail x1.45,
    -- 512/256 textures), 3.00 studs tall at scale 1. v1 was 83260397513385 (guessed joints, quoted part names).
    raptor = {assetId = 89439310951151, version = "v6", scale = 2.2, tier = 1, class = "Ground"},
    stegosaurus = {assetId = 92335618053209, version = "v1", scale = 3.9, tier = 2, class = "Ground"},
    ankylosaurus = {assetId = 71224485443187, version = "v5", scale = 1.82, tier = 4, class = "Armored"},
    archaeopteryx = {assetId = 108659121473793, version = "v1", scale = 1.77, tier = 2, class = "Fly"},
    baryonyx = {assetId = 131708938808155, version = "v1", scale = 3.11, tier = 3, class = "Ground"},
    brachiosaurus = {assetId = 104593280278631, version = "v1", scale = 2.91, tier = 3, class = "Ground"},
    dimorphodon = {assetId = 117242533934118, version = "v1", scale = 1.71, tier = 1, class = "Fly"},
    elasmosaurus = {assetId = 76344726254379, version = "v1", scale = 3.58, tier = 4, class = "Ground"},
    gallimimus = {assetId = 99873366835296, version = "v1", scale = 3.89, tier = 1, class = "Ground"},
    ichthyosaurus = {assetId = 133825037148251, version = "v1", scale = 3.71, tier = 3, class = "Water"},
    microraptor = {assetId = 89552849463606, version = "v5", scale = 2.05, tier = 1, class = "Fly"},
    mosasaurus = {assetId = 116180724806366, version = "v1", scale = 5.64, tier = 5, class = "Water"},
    pachycephalosaurus = {assetId = 75417530223759, version = "v1", scale = 2.81, tier = 2, class = "Ground"},
    parasaurolophus = {assetId = 80788415993379, version = "v5", scale = 2.42, tier = 2, class = "Ground"},
    plesiosaurus = {assetId = 107885207120586, version = "v1", scale = 2.78, tier = 3, class = "Water"},
    pteranodon = {assetId = 101283644467729, version = "v1", scale = 1.54, tier = 2, class = "Fly"},
    quetzalcoatlus = {assetId = 126028097030256, version = "v1", scale = 2.04, tier = 4, class = "Fly"},
    spinosaurus = {assetId = 94005222354362, version = "v1", scale = 4.02, tier = 5, class = "Ground"},
    therizinosaurus = {assetId = 94894343028103, version = "v1", scale = 2.56, tier = 4, class = "Ground"},
    -- BD-606 (docs/149 s3, docs/173): the secret species whose model slot in Shared/SecretSpeciesConfig is filled. Foxosaurus v2 (BD-602 candidate C, 8 parts).
    foxosaurus = {assetId = 112996440434481, version = "v2", scale = 0.79, tier = 1, class = "Ground"},
    chickosaurus = {assetId = 108391746824463, version = "v3", scale = 3.06, tier = 1, class = "Ground"},
    pigeon = {assetId = 83982208995212, version = "v3", scale = 2.86, tier = 1, class = "Ground"},
    dodo = {assetId = 128146035116312, version = "v3", scale = 3.46, tier = 1, class = "Ground"},
    duck = {assetId = 129901658996389, version = "v3", scale = 3.03, tier = 1, class = "Ground"},
    penguin = {assetId = 120950430829492, version = "v3", scale = 2.38, tier = 1, class = "Water"},
    budgiesaurus = {assetId = 81211624431392, version = "v5", scale = 2.03, tier = 1, class = "Fly"},
    cockatoosaurus = {assetId = 77920946493998, version = "v1", scale = 1.11, tier = 1, class = "Fly"},
    eaglesaurus = {assetId = 116840996663024, version = "v1", scale = 1.0, tier = 1, class = "Fly"},
}
