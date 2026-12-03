# BD-1369: head-attached parts follow the head (2026-12-03)

Label: STUDIO EVIDENCE, desktop Studio, own test place (`tools/studio_cycle.py --name headparts`, Play, one player, hidden window about 15 fps; sampled every PreRender frame, 2 s straight run at 22 studs/s). Follow-up to BD-1363 (docs/evidence/2026-12-03-compy-shake).

## Cause
`LowPolyPose.roleOf` knows only body-part words (head, tail, wing, leg ...). Pieces named `beak`, `crest`, `hair`, `left ear`, `right ear` got no role = body: they got the shared bob but not the head turn/peck, so they slid against the head.

## Live parts the old mapping missed
Dumped from Studio (InsertService:LoadAsset of all 31 LowPolyDinoAssets ids; list in `tools/lowpoly_part_names.json`): eaglesaurus `beak_geom`, cockatoosaurus `crest_geom`, foxosaurus `hair_geom`, `left ear_geom`, `right ear_geom`. All other 26 species have only body/head/neck/tail/arm/leg/wing/flipper/foot/fin names (checked, all mapped). No tail or arm extras exist. (Compy/raptor part names carry literal quote marks, `"body"_geom`; they map fine.)

## Fix
- `LowPolyPose`: `primaryRole` (old rules), `attachedRole` (whole words beak, bill, crest, comb, hair, mane, ear(s), horn(s), snout, muzzle, jaw, nose, eye(s), beanie, hat -> head), `pickAnchor` (nearest/most-overlapping body part, preferring the named role). `roleOf` = both.
- `LowPolyDinos.clone`: a part with no primary role (beak etc., or any future unknown name) takes the role/side/lead of its anchor part (named-role candidates first, else most overlap, else nearest at load) and gets attribute `LPFollow = anchor name`.
- `LowPolyAnimator`: a piece with an anchor is posed with the anchor's pivot, size and joint, and the motion is carried into its own frame (`m * anim * m^-1`), so it moves rigidly with the head. Same code runs for NPC rigs.

## Numbers (extra piece relative to the head, 2 s run; before = same visual with LPFollow removed and role body = old behaviour)
| species / piece | before: position range, max rotation | after |
| --- | --- | --- |
| foxosaurus hair | 0.125 studs, 11.1 deg | 0.000 studs, 0.03 deg |
| foxosaurus ears | 0.41 studs, 11.1 deg | 0.000, 0.03 deg |
| eaglesaurus beak | 0.249 studs, 6.4 deg (speed 4.7) | 0.000, 0.04 deg (speed 21.9) |
| cockatoosaurus crest | 1.075 studs, 14.2 deg (standing; head itself moved 5.4 deg) | 0.000, 0.06 deg (speed 21.9) |

Head against root in the same windows moved 0.3 to 0.5 studs and 5 to 12 deg, so the head motion itself is unchanged.

## Guard
`tools/verify_lowpoly_dinos.py`: manifest species set == LowPolyDinoAssets; every live part name gets a role equal to the expected one; beak/crest/hair/ears must map to head via the new rule (and not the old one); `pickAnchor` cases; source pins for LPFollow in clone and animator.

## NOT verified
Phone and real 60 fps; remote players (20 Hz); by-eye look on the owner's PC; other species' extras if their models change (re-dump the manifest). Before/after runs were not on identical terrain/speed (first eagle "before" ran at 4.7 studs/s); the relative-to-head numbers do not depend on speed.
