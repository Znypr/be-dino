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
