# Playtest 1 client performance

The patch records the December 17 Studio Edit changes. It targets the Playtest 1 scripts only. Build 020 uses different code.

For rollback, export the following sources as UTF-8 with LF endings to a scratch directory. Keep a backup of the current versions.

| Studio location | File |
| --- | --- |
| StarterPlayer.StarterPlayerScripts.LowPolyAnimator | LowPolyAnimator.luau |
| StarterPlayer.StarterPlayerScripts.LabEggPanel | LabEggPanel.luau |
| ReplicatedStorage.PenMachineArt | PenMachineArt.luau |

From the scratch directory run `git apply -R --check <absolute-path-to-client.patch>` and then `git apply -R <absolute-path-to-client.patch>` if the check passes. Inspect the diff before syncing those scripts back to Edit. Omit `-R` to reapply from the original versions.

## Checks

- A desktop Studio test used 151 models over 300 frames. Candidate selection averaged 0.053 ms before and 0.010 ms after, including eight nearby roots. A camera jump picked up the new set immediately. Newly spawned NPCs can take up to 125 ms plus frame scheduling to enter the pose loop.
- The dispenser alternated machine models through 12 tiers. All 48 initial ball texture checksums matched. The test excluded rendering cost and did not verify every animated frame.
- The nest test covered local ownership, a remote prompt, server re-enabling and removal from the world.
- Shared Studio playback, mobile GPU time and multiplayer load were not tested with these edits.

## Second pass

Apply `world.patch` after `client.patch`. Reverse in the opposite order. The second patch targets the same PenMachineArt module plus StarterPlayer.StarterPlayerScripts.IceSnow and ServerScriptService.BiomeVeg. Use IceSnow.luau and BiomeVeg.luau as filenames. The separate PenShadows.luau is a one-time Studio Edit script for ServerStorage.PenKit. It checks the original count of 712 small post bevels across the templates. Set cast to true to restore their shadows.

- In an isolated desktop Studio run machine construction took 276 ms after the patch and 938–1,031 ms before. All 51 sampled texture checksums matched, including housing and metal. The machine uses separate interaction prompts. Only non-interactive visual meshes use box collision geometry.
- Tested 120 replicas each of three jungle kits and one rock kit using proxy parts with the templates' sizes and transforms. All 6,600 part transforms, sizes and collision flags matched within 0.001 for geometric comparisons. Actual MeshPart physics cost is unmeasured.
- A simulated 24 FPS interval reduced the weather area from 140 × 140 to 100 × 100 and scaled requested particle rates by 10000/19600. At 60 FPS the original rates returned. Disabled weather faded to zero. This is a timing test, not device performance evidence.
- The second pass is in Edit only. Check the first biome swap, fence shading, all dispenser tiers and weather transitions in a fresh play session.

## Third pass

Apply `crowds.patch` last and reverse it first. It targets ServerScriptService.BiomeVeg and ReplicatedStorage.LabFx.FxRig. Export as BiomeVeg.luau and FxRig.luau. Keep the Shared.EffectsLod dependency from the place.

The lightweight effect update checks camera distance every 0.15 seconds. Remote rigs sleep beyond 192 studs on desktop and tablet or 92 studs for the phone profile. They wake within 180 or 80 respectively. The local character bypasses this distance check. Sleep keeps the rig allocated and stops dynamic work, including trails and emitters. Cleanup releases owned children before attachments and skips already destroyed objects.

Desktop Studio tests used the Playtest modules in a separate local place. Each simulated pair had a remote avatar with a lightweight shop aura and trail, plus a wild dino with a lightweight mutation. The driver harness supplied simulated equipment and 30 Hz timestamps. Each figure is the median of three 90-update means after 35 warm-up updates, in milliseconds per driver update.

| Pairs | Nearby | Before | After |
| --- | --- | --- | --- |
| 10 | 10 | 0.177 | 0.140 |
| 40 | 40 | 0.722 | 0.548 |
| 40 | 6 | 0.658 | 0.137 |
| 80 | 6 | 1.754 | 0.226 |

- All 560 enabled components returned in the largest test. Cleanup left zero anchors. A separate pooled reuse test failed after 240 releases on the old code and completed 2,400 with the patch, including roots destroyed before cleanup.
- Compared beam widths and curves, trail endpoints and emitter properties over 3,600 near-range updates across three simulated device profiles. This does not measure rendered frames, networking or real phone load.
- Tested the grid lookup against the old search on 2,604 plant and bush positions from Edit. All nearest-anchor results agreed. The isolated search took 67.8 ms before and 2.0 ms after. This work runs when resolving uncached spots.
- Five simulated biome cycles used folder stand-ins and the map's spot counts. Four non-meadow caches built once, then total instance count remained steady. These are lifecycle checks only. Live server timings and hardware memory measurements remain unverified.
