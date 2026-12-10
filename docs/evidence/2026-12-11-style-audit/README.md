# BD-1390 decoration style audit (2026-12-11)

Playtest build (main after #758), Studio Play mode, biome forced with the Studio-only `BiomeTestOffset`; same camera spot per biome
(spawn nest looking north) plus close-ups. HUD hidden for the pictures.

| # | Picture | Biome |
|---|---------|-------|
| 01 | close-up: crystals + green tree | volcano |
| 02 | tree with a grass disc + mushrooms at its foot, fire fern | volcano |
| 03 | wide | volcano |
| 04 | lagoon arch (flat Basalt colour) | volcano |
| 05 | lagoon arch (flat Sandstone) | desert |
| 06-09 | wide | desert, tundra, jungle, meadow |

## Verdict per biome

- Meadow, jungle, desert: one family (round glossy toy shapes, warm or green palette); no clash worth a rework.
- Tundra: mostly fine; the sharp translucent blue ice crystals are the one hard-edged piece in a soft world (minor).
- Volcano: the biome the owner flagged, and the worst by far.

## Worst offenders (ranked)

1. **Volcano crystals** (`veg2_volcano_crystals`, 107214976859144): glossy salmon-pink crystals on a bumpy purple rock base.
   Pink and purple are in no other volcano piece and fight the red/ochre ground. This is the "blue/purple rock pieces".
2. **Volcano arch** (`landmark_v3_lagoon_arch` with BiomeRules.Landmarks.volcano `flat = true`, Basalt 58,52,54): the texture is
   switched off, so the arch is one smooth dark blob with no rock detail. Under the red sky it reads purple-black. This is the
   "big smooth arch". (The desert arch is flat too, but its warm colour fits the biome.)
3. **Meadow trees left in the volcano**: about 130 meadow tree meshes (green round crowns, e.g. `veg2_tree_flower`, oak, fir)
   still show next to the red volcano trees. The kit swap doesn't cover every tree slot. This is a kit-mapping gap (code/data), not art.
4. **Grass disc at a tree's foot** (`veg2_tree_flower`: a green turf disc with mushrooms under the trunk): a base plate, which
   the world-art rule says no to. It shows in every biome but clashes most on red volcano ground.
5. Minor: tundra ice crystals (hard, translucent shards).

## Proposed fixes (for the lead and owner to pick)

- 1 and 4: Blender rework (final-art rule). Crystals: dark basalt base and amber/orange crystals with a warm inner glow. Flower tree:
  remove the turf disc, roots straight into the ground.
- 2: a volcano arch variant baked in Blender (basalt texture with cooled-lava cracks), or the tint route (`flat = false`) so the
  rock detail stays. Code-only, smaller.
- 3: map every tree slot to a volcano tree (charred / red tree) in the kit table. Code/data, no new art.
