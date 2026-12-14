# Raptor V6: first dino of the models redo (2026-12-14)

Label: STUDIO EVIDENCE, desktop Studio, my own test place `BeDino-dinomodels-test.rbxlx` (`tools/studio_cycle.py --name dinomodels`, playtest
profile), Edit mode. Nothing in Place1 or any other session's window was touched.

## Owner ask (2026-12-14, via the lead)
"Currently a lot of them have bad or outdated looks, bad rigging and bad animations. Start with easy to model dinos first, use the way we
made the newest compy and it's animation, make sure the sneak, scare, successful tamd, angry, attack assassination are in too, as well as the
others like idle, walk, run". Audit + ranking: Raptor first (small biped, closest to the Compy).

## Route (the Compy V4 route, docs/169 s8.1)
1. Roblox `generate_mesh` in my Studio, text prompt (realistic raptor proportions, long thick tapering tail, organic shapes, no base),
   explicit parts Head/Body/Tail/LeftArm/RightArm/LeftLeg/RightLeg. Two candidates; A (orange, striped) read most like the real animal.
2. Meshes and 1024 px textures read with EditableMesh / EditableImage and posted to `tools/blender/mesh_receiver.py`
   (build/dino-dump/raptor_a, ignored).
3. `tools/blender/build_dino_parts.py` (general version of build_compy_v4.py): joints at the seams, sleeve + joint ellipsoid at head and
   tail, tail x1.45, debris check, 512/256 px textures, no vertex colours.
4. `tools/blender_export_roblox.py --embed-textures --faces +Y`, `tools/roblox_asset_upload.py` -> 89439310951151 (Approved).
5. Clips: shared role clips in `tools/blender/dino_clips.py` -> `src/shared/LowPolyClips.luau` (one-shots scared, tamed, angry, bite, lunge;
   loop sneak; idle/walk/run already there). Names follow the Walk a Dino Core lab words (fleeUntil/scared, TamedSeq, angry, BiteSeq,
   lunge, sneak). "Assassination" = `lunge`, the ambush pounce finisher.

## Gate (owner's recent verdicts)
| check | result | how |
|---|---|---|
| not mirror-symmetric in pose | PASS | walk/run legs half a stride apart; every new clip turns head/tail to one side (sheet rows 3-5) |
| organic, not geometric | PASS | generated sculpted shapes, no boxes (rows 1-2) |
| thick tapering tail of real length | PASS | thick at the hip, tapers to a point; stretched x1.45 to about half the body length (row 1) |
| real animal proportions, stylised not chibi | PASS | long low skull, S-neck, horizontal body, long legs; next to Compy V4 at the same height (rows 1-2) |
| no debris / holes / seams | PASS | 1 island per part, closed shells (model check 17 pass); neck seam fixed with sleeve + joint ellipsoid (row 6; a 1-pixel dark fleck under the jaw remains at close range only) |
| no stone base | PASS | none |

`gate-sheet.jpg`: rows 1-7 (row 6 is from the previous upload 133975407700187, same head and neck; row 7 = before).

## NOT verified
- In Play mode with the game's own animator (LowPolyAnimator / LowPolyGait): the poses here come from a small Edit-mode driver
  (ServerStorage.GatePose in my test place) that samples the same LowPolyClips module about the parts' PivotOffset joints.
- The new one-shot clips are data only: nothing in src/ plays scared/tamed/angry/bite/lunge/sneak yet (the Walk a Dino Core lab has those
  states; wiring them is gameplay work).
- Gene recolour on the new texture, phone, the owner's eye.
