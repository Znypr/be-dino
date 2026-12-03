# BD-1363: compy head, eyes and nose shake while running (2026-12-03)

Label: STUDIO EVIDENCE, desktop Studio, own test place (`tools/studio_cycle.py --name compy`, playtest profile, Play, one player). Studio ran hidden / off-screen at about 15 fps; numbers are sampled at Heartbeat (60 Hz), pictures are single frames.

## Owner report
"the compy animations still are off, like his eyes and nose are shaking when moving" (2026-12-03).

## What the live compy is
Low-poly v1 (asset 94548957808227): 7 MeshParts (body, head, tail, 2 arms, 2 legs). The eye and the nostrils are painted in the head texture, there are NO separate eye or nose pieces. So eyes and nose move exactly when the head part moves, and the head part moves when the whole dino bounces.

## Checked and ruled out (numbers, clean 2 s straight runs at 22 studs/s)
- Head against body (the eye/nose frame): position range 0.05 studs, rotation about 2 degrees, second difference of the head weld smooth (pitch 0.17 deg median, max 0.55). No frame glitch. Heartbeat and PreRender readings agree (no one-frame lag).
- Root yaw while running straight: constant (90.00 deg), speed 21.9 to 22.0.
- Frames with DinoMotion writing Size: no change while running.

## Root cause (measured)
Two independent whole-body bobs ran on the same low-poly dino:
1. `LowPolyAnimator` (Gait.bob), locked to the legs: 3.6 Hz at full run.
2. `DinoMotion.client` footfall bob (BD-079/BD-211: 2.5 steps a second, sin squared, NOT locked to the legs), written on the same weld as the visible parts.
They do not share a frequency, so the dino bounces with a beat and the head, which is highest and carries the only high-contrast details (eye, nostrils), shows it most.

Measured (root-space vertical position, clean runs without food or growth events, same path, 2.5 s windows):

| | body p2p | head p2p | nose p2p | extra bounce at 2.2 to 2.6 Hz |
| --- | --- | --- | --- | --- |
| BEFORE (as shipped, DinoMotion bob on) | 0.380 / 0.389 | 0.449 / 0.461 | 0.509 / 0.521 | amp 0.074 / 0.088 / 0.081 |
| DinoMotion script off (control) | 0.231 | 0.302 | 0.363 | amp 0.012 |
| AFTER (fix, rebuilt place) | 0.231 (x5) | 0.289 | 0.350 | amp 0.011 to 0.016 |

(p2p = peak to peak, studs. One AFTER window hit a bump: 0.372 / 0.538 / 0.713 with a 7.2 Hz line, not the fix.) A second, noisy first measurement on hills agreed (0.209 vs 0.132 body).

## Fix
`src/client/DinoMotion.client.luau`: the footfall bob is skipped when the character's `LocalMeshVisual` is a low-poly dino (`LowPoly` attribute). DinoMotion still plays eat, jump squash, land, bite, death and the turn lean. Shared by every low-poly dino (the same visual attribute, the same animator); non-low-poly visuals keep the old bob. This changes the default profile only by removing the duplicate bounce.

Guard: `tools/verify_dino_motion.py` (`check_single_bob_owner`) pins the gate and that LowPolyAnimator still writes the bob.

## Also found, NOT changed (not compy)
`LowPolyDinos.roleOf` gives no role to head accessories, so `beak` (eaglesaurus), `hair` and `left ear`/`right ear` (foxosaurus), `crest` (cockatoosaurus) get only the shared bob and do not turn with the head: they would slide against it. Separate ticket if wanted. Ambient baby dinos (`IslandLife`) pose and move at 20 Hz.

## Pictures
- `before-run-frames.png`: 8 consecutive recorded frames of the running compy before the fix (about 10 fps capture), eye position moves between frames.
- `after-run-compy.jpg`: after the fix, running compy, camera behind and to the side.
A still picture cannot show bounce; the numbers above are the proof.

## NOT verified
Real 60 fps on the owner's PC and by eye (Studio ran at about 15 fps hidden); phone; remote players (20 Hz animation); that the owner no longer sees the shake after this alone (the remaining 3.6 Hz stride bob and the 0.23 stud bounce are by design, BD-388/BD-1217).
