# BD-1387: the new Compy replaces the old one; eyes fixed to the head (2026-12-11)

Label: STUDIO EVIDENCE, desktop Studio (hidden window, own test places `bd1387-old-playtest` / `bd1387-new-playtest`, both
`tools/build.py --profile playtest`, so `SmallSpawnEnabled`, `LowPolyDinos` and `DinoRigClipsEnabled` are on). Play mode, one player.
The old place is the same build with only the compy row pointed back at the v1 id. Nothing in Place1 or any other session's window was touched.

## Owner reports
- 2026-12-03: "his eyes and nose are shaking when moving".
- 2026-12-10: "Compy animation and rigging really clunky, eyes are floating".
- 2026-12-10 (scope): "i want the new compy to be the new main model, instead of the old one, and we retire the old one fully" (docs/115).

## Root cause (old Compy v1, asset 94548957808227)
The Roblox mesh generator split the v1 Compy badly: the part called `head` is only a thin slab on top of the skull
(0.87 x 0.31 x 0.75 studs at scale 1) that carries the eyes, while the snout, jaw and most of the head belong to the `body` part.
The animator (LowPolyAnimator) pitches, pecks and springs the `head` role about a guessed box corner (the generated model has no joint),
so the eyes slid over a face that stayed on the body: the "floating eyes". BD-1363 (2026-12-03) removed a second bob, which made it
smaller, but the split itself can not be fixed by code.

Measured (Heartbeat, 3 s, a point at the eye on the head part, in the frame of the part that holds the snout):

| | eye vs snout, range (studs) | run speed | dino height |
| --- | --- | --- | --- |
| OLD v1, flat stage, small spawn | 0.034 / 0.080 / 0.090 (x / y / z) | 22.0 | 3.97 |
| OLD v1, island run with food and egg pickups | 0.130 / 0.573 / 0.363 | 20.3 | 5.37 |
| NEW V4, island run, small spawn | **0.0000 / 0.0000 / 0.0000** (eye and nostrils are on the same Head part) | 22.0 | 4.03 |

NEW V4 for reference: eye against the body 0.096 / 0.090 / 0.043 (the whole head nods at the neck), largest head pitch step 2.65 degrees in one frame.

## The new Compy (V4, asset 119664584640022)
Owner pick D (Roblox Cube3D), master `ServerStorage.CompyRig_Master` in the showcase place. Its 7 meshes and 1024 px textures were read
in a scratch Studio (EditableMesh / EditableImage), rebuilt as a parts model in headless Blender by `tools/blender/build_compy_v4.py`
(origins: Head at the master's neck Motor6D, Tail at its tail root, arms and legs top centre), textures 512 / 256 px, no vertex colours,
exported with `tools/blender_export_roblox.py --embed-textures --faces +Y` and uploaded with `tools/roblox_asset_upload.py` (Approved).
Checked with `InsertService:LoadAsset`: 7 MeshParts, head at -Z, left arm at -X, Head PivotOffset = the neck joint, box 1.488 x 3.026 x 3.000.
In game: `LPJoint` is set on Head and Tail, so they turn about the real joints; scale 2.18 gives the ScaleLadder height 6.60 (small spawn 3.96).

## Pictures
| File | What |
| --- | --- |
| `strip-run-close.jpg`, `strip-walk-close.jpg`, `strip-idle-close.jpg` | OLD (top) vs NEW (bottom), 8 frames each, side camera, flat stage, small spawn |
| `strip-run-game.jpg`, `strip-walk-game.jpg`, `strip-idle-game.jpg` | the same at about the game camera distance (behind and above) |
| `old-run-walk-idle-*.gif`, `new-run-walk-idle-*.gif` | run 3 s, walk 3 s, idle 4 s, close and game camera |
| `03-new-wild-compy.jpg` | a wild Compy on the island (WildCatch, small word) is the new model |
| `04-new-owned-compy-hub.jpg`, `05-new-owned-compy-nest.jpg` | the player's own Compy in the Sanctuary hub |
| `06-new-preview-cards.jpg` | the Index / shop card, Gold tier and silhouette through `DinosaurPreview.add` (the preview code the Index, shop and hatch reveal use), Play mode |

`grep -rn 94548957808227 src/` returns nothing.

## NOT verified
- The hatch reveal on screen: the Eggs screen did not open from scripted clicks in the hidden Studio window, and the found eggs went to
  a nest with a 3 h timer. The reveal draws the dino with `DinosaurPreview` (pictured in `06`), but the live hatch scene was not captured.
- The Index screen itself (only its preview code, `06`).
- Phone, a live server, remote players (20 Hz), and the owner's eye on the motion.
- A wild dino far from the player showed its visual several studs behind its root on the client (streaming); not Compy-specific, not changed.

## Lead gate pictures (2026-12-11, lead session, playtest build of this branch, Studio Play mode)

- `07-new-compy-hatch-reveal-play.jpg`: the real hatch sequence (egg granted through the dev-only Studio demo hook, opened with the real OPEN path). The reveal model's 7 MeshIds equal the parts of asset 119664584640022 (checked in Play: InsertService load of the new and old asset, mesh ids compared); colour is the hatched egg's Cream gene.
- `08-new-compy-dino-index-play.jpg`: the Dino Index (key C) with the hatched Compy card and the side preview, both the new model.
- `git grep 94548957808227 -- src/` returns nothing (exit 1).
- Not verified: phone; a purple banner bar overlaps the Index title (layout, not this change).
