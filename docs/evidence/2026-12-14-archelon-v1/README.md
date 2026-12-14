# Archelon V1: first dino in the Archelon C art style (2026-12-14, BD-1550)

Label: STUDIO EVIDENCE, desktop Studio, my own test place (photo Studio of the dino-models-v2 session), Edit mode. Nothing in Place1 or any
other session's window was touched; the camera was left free.

## Owner decisions (2026-12-14)
- Archelon option C (Roblox Cube3D, explicit parts) is THE art style for new dinos: natural anatomy, small natural eyes, earthy painted
  colours, few soft facets.
- Kid-friendly pass, option 3 of 3: face x1.5, colours saturation x1.5, value x1.3, warmth +0.07.
- "Fix joints first": the neck no longer grows with the face; a stray generator piece (a lump on the forehead) is removed.
- Motion: "turtle stroke (2, 4)" over the game's current Water rows (1, 3).

## Route
1. Cube3D mesh with explicit parts, dumped by `tools/blender/mesh_receiver.py`; parts renamed so the game reads them as flippers
   (LeftArm -> FrontLeftFlipper, LeftLeg -> BackLeftFlipper, ...).
2. `tools/blender/build_dino_parts.py` (head joint at the seam, sleeve + joint ball), then `tools/blender/kid_friendly.py
   ... 1.5 1.5 1.3 0.07 0.4 Beak` (face grows from the neck joint with a smooth fade; drops the stray piece; colour pass).
3. Joint test poses with `tools/blender/pose_preview.py`, close-ups with `tools/blender/zoom_render.py`.
4. Motion tries rendered with `tools/blender/clip_preview.py` + `tools/blender/frames_gif.py` (game-idle / game-swim / turtle-idle /
   turtle-swim), owner picked turtle.
5. `tools/blender_export_roblox.py --embed-textures --faces +Y` -> `tools/roblox_asset_upload.py` -> 134777780876812 (Approved).
6. Loops `swimIdle` / `swimStroke` in `tools/blender/dino_clips.py` -> `src/shared/LowPolyClips.luau` (generated), played by
   `LowPolyGait.sampleSwim` for `LowPolyClips.SwimSpecies` under Config.DinoRigClipsEnabled.

## Gate
| check | result | how |
|---|---|---|
| art style = Archelon C | PASS | the owner's own pick and kid-friendly option 3 (sheet row 3) |
| joints hold in pose | PASS | head turned / raised, flippers up / swept: no gaps (row 3) |
| stroke reads in Roblox | PASS | both front flippers up together, then down together, roll signs and inner-edge pivots as LowPolyAnimator.pivotFor (rows 1-2) |
| loop data | PASS | `verify_lowpoly_clips.py`: seamless loops, limits, mirrored front pair, hover smaller than stroke, back pair small, Reduce Motion = rest |

`gate-sheet.jpg`: row 1-2 Studio (Edit-mode driver with the same sines the loop keys are sampled from), row 3 Blender rest and pose 2.

## NOT verified
- Play mode with the real animator: Archelon is not a game species yet (BD-1187 owns species data, the LowPolyDinoAssets row and scale).
- On the ground the downstroke tips dip into the floor in the Edit-mode driver; the animator's flipper lift (BD-556) should hold them up,
  not seen in Play.
- Gene recolour on the new texture, phone, the owner's eye in game.
