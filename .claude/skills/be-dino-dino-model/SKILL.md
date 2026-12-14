---
name: be-dino-dino-model
description: Make a new or redone Be Dino! dino model start to finish (Archelon C art style) with owner feedback at every cheap stage - Cube3D tries, kid-friendly pass, joints, motion tries, upload, clips, PR. Use when the owner asks for a new species model, a dino redo, a "better looking" dino, new dino animations, or when a session is the dino artist/rigger. Built from the Archelon V1 run (2026-12-14, BD-1550).
---

# Dino model: start to finish, feedback early

The owner's rules behind this skill (2026-12-14): "all really bad. thats why i want faster feedback" and "create faster good models start
to finish, with early feedback so we dont waste tokens or time". So: **one species at a time, 2-3 raw tries per stage, show them at once,
ask, then go on.** Never batch 6 species, never polish a model the owner has not picked, never build clips before the joints are OK.

## The 6 stages and their gates

| # | stage | shows the owner | gate (owner's words or button) | cost |
|---|---|---|---|---|
| 1 | Cube3D tries | 3 tries + the real animal + the current game model, one sheet | picks one (or "all bad" -> change the prompt, not the route) | ~5 min |
| 2 | Kid-friendly pass | 3 options of head size / colour on the pick | picks one | ~3 min |
| 3 | Joints | rest + 2 test poses, then close-ups if asked | "yes, animate" or "fix joints first" | ~5 min |
| 4 | Motion tries | one GIF grid: the game's current motion vs a new one | picks | ~5 min |
| 5 | In game data | upload, clip loops, Studio check | none (I gate myself) | ~15 min |
| 6 | PR | evidence, registry, kanban, checks, merge | CI green | ~10 min |

Each "shows the owner" = `SendUserFile` right away + an `AskUserQuestion` / wrap-up button. Rules that always hold: memory
`dino-models-staged-approval`, `dino-models-fast-feedback`, `review-sheet-layout` (max 2-3 columns, ~760 px tiles), `show-images`,
`never-lock-review-camera`, `v3-dino-lineup` (never old Resources dinos or v3 cutouts as references).

## Stage 1: Cube3D tries (art style = Archelon C)

- Style prompt (memory `dino-style-archelon-c`): `simple friendly <species>, <real anatomy in 5-10 words>, <natural colours>, low poly, few
  flat facets, matte`. Never "cute", "chunky", "big eyes", "kids game", "toy" (they gave the rejected chocolate-egg / chibi look).
- Real anatomy words come from the real animal (Wikipedia paleoart, refs in `build/dino-models-v2/refs/`). Say what Cube3D gets wrong
  (it adds horns, makes theropods four-legged): write the anatomy positively ("walks on two long legs", "flat shovel head").
- `generate_mesh` in YOUR OWN test Studio (never Place1, never another session's window), explicit parts with the game's role words:
  Head, Body, Tail, (Neck), LeftArm/RightArm, LeftLeg/RightLeg, or LeftWing/RightWing, or FrontLeftFlipper/.../BackRightFlipper.
  maxTriangles 8000. **3 jobs at a time** (about 18 at once hits the rate limit). Local Cube3D (`build/cube3d`) gave worse shapes: don't.
- Place tries on a floor in a grid folder (`workspace.NewSp`), capture 3/4 front + side with `screen_capture`, then
  `python tools/blender/proposal_sheet.py <out.jpg> "Try A: prompt gist=<3/4>|<side>|<refs/real.jpg>" ...`. After captures set
  `workspace.CurrentCamera.CameraType = Custom`. A script that walks up parents must stop at `workspace` (one renamed the Workspace).

## Stage 2: dump, rebuild, kid-friendly pass

1. `python tools/blender/mesh_receiver.py --timeout 600` (background), then run `dump_parts.luau` (this folder) with MODEL / DIR set.
2. Part names decide the animation role (`LowPolyPose.primaryRole`: head, tail, wing, flipper/fin, neck, arm, leg, body). Rename with
   `python tools/blender/rename_dump.py build/dino-dump/<a> build/dino-dump/<b> LeftArm=FrontLeftFlipper ...`. Look at every part: a
   generator "Tail" can be a tiny lump somewhere else (Archelon: on the forehead) - drop it in step 4.
3. `blender --background --factory-startup --python tools/blender/build_dino_parts.py -- build/dino-dump/<b> <out>-joints.blend <prefix> [tail_stretch]`
   (joints at the seams, sleeve + joint ball, debris removal, 512/256 px padded textures, no vertex colours).
4. Three options in one go: `tools/blender/kid_friendly.py -- <in> <out> <head> <sat> <val> <warm> [fade] [drop]`. The Archelon pick was
   `1.5 1.5 1.3 0.07 0.4 Beak`; offer e.g. 1.2/1.2/1.1/0.03, 1.35/1.35/1.2/0.05, 1.5/1.5/1.3/0.07. The face grows from the neck joint
   (fade 0.4), so the neck keeps its size and the seam still fits.
5. Render: `tools/blender/render_parts_views.py -- <blend> <out stem>` (3/4, side, front), sheet as in stage 1.

## Stage 3: joints

- `tools/blender/pose_preview.py -- <in> <out> Head:z:25 FrontLeft*:y:30 ...` (pivots = `LowPolyAnimator.pivotFor`: head/tail at the
  origin, flippers/wings at the inner edge, legs/arms top centre). Render rest + 2 poses; sheet.
- Check yourself before sending: `tools/blender/zoom_render.py -- <blend> <out.png> Head 0 0 3.2 1 1 0.5` close-ups of every joint.
  Fat neck, gaps, lumps, stretched skin = fix first, then send. Before/after sheet: front views, not zoomed crops (the sheet crops them).

## Stage 4: motion tries

- `tools/blender/clip_preview.py -- <blend> <frames dir> <motion> [seconds] [fps]` renders frames (game-idle / game-swim are the game's
  current Water motion; add new motions as functions there), `python tools/blender/frames_gif.py <out.gif> 15 "1 label=dir" ...` joins
  them in a 2-column grid. Always show the game's current motion next to the new one. The GIF is big (~18 MB): never commit it.
- Keep it calm (docs/240): angles under 45 degrees, soft sines, nothing mirror-flat.

## Stage 5: into the game data

1. Export: `blender --background --factory-startup <blend> --python tools/blender_export_roblox.py -- --embed-textures --faces +Y --out <fbx> --report <json>`.
2. Upload (owner already approved the model): `python tools/roblox_asset_upload.py <fbx> --name "BeDino <Species> V1" --description ... --upload --register`
   (Open Cloud key only from the environment, never printed).
3. Loops: keys in `tools/blender/dino_clips.py` (`_loop(length, n, fn)` samples a sine), then `python tools/blender/gen_dino_clips_luau.py`
   (never edit `LowPolyClips.luau` by hand). Species-only loops: like `SWIM_SPECIES` + `LowPolyGait.sampleSwim`. Extend
   `tools/verify_lowpoly_clips.py` with what the motion must do (e.g. front pair mirrored, stroke bigger than hover).
4. Studio check with the uploaded asset in your test Studio: same roll signs and pivots as the animator (roll > 0 lifts a flipper/wing tip
   on both sides), stroke top and bottom captured. Reset the pose and free the camera after.
5. Wiring a NEW species into the game (species data, rarity, LowPolyDinoAssets row, ScaleLadder) is gameplay work: leave it to its row
   (e.g. BD-1187) and say so.

## Stage 6: PR

- Evidence `docs/evidence/<date>-<species>-v1/README.md` (owner decisions, route, gate table, NOT verified) + one `gate-sheet.jpg`.
- `assets/blender/creatures/<Species>_V1.blend` (textures packed), a `docs/77-asset-registry.md` line, a kanban row
  (`python tools/next_bd_id.py`, `python tools/kanban.py add ... --status "Review / test"`).
- Commit (explicit files; never `build/`, `*.rbxl*`, frame folders), `git merge origin/main`, `python tools/checks_for.py --run`
  (background), `python tools/build.py`, `python tools/verify_release.py --profile default`, push, PR, merge when `build` is green.

## What went wrong before (don't repeat)
- Big batches (6 species, 3x3 sheets) -> "all really bad", hours lost. One species, 3 tries.
- Picture-hint route and local Cube3D: realistic, dark, worse shapes.
- Scaling the whole head x1.5 made a fat striped neck tube; grow the face from the joint instead.
- Labels that lie ("side" on a pose picture): check every sheet image before sending.
- Smoothing applied after subdivision shows no change; A/B options that look identical waste a round.
