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
