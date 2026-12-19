# Playtest 1 avatar effects

These files target the Playtest 1 Studio place. Build 020 has its own cosmetics controller and is intentionally unchanged. The renderer and art modules come from ad7c8b6d. The old mutation controller and badge changes were excluded.

## Client

Place the AvatarAuras folder under StarterPlayerScripts.LabClient. Replace the old per-frame avatar loop and its dinosaur update loop together. Keep the existing wild dinosaur setup and mutation badges. The Edit integration uses this block.

```luau
do
	local startAvatarEffects = require(script:WaitForChild("AvatarAuras"):WaitForChild("Driver"))
	local stopAvatarEffects = startAvatarEffects(Rig, PC, dinoRigs)
	if stopAvatarEffects then script.Destroying:Connect(stopAvatarEffects) end
end

```

The driver binds changes to EquippedAuraId and EquippedTrailId. Only the local desktop player can own a full renderer. Other players, phones, tablets and players with LabSetFx off use the lightweight recipe. The driver caps effect updates at 30 Hz. The controller culls off-screen effects, steps distant ones at 10 Hz and eases back to 15 Hz under load. Audio is local and respects LabSetPopSound. Check Controller.slot for the explicit ten-slot mapping.

## Server

Place AvatarPasses under ServerScriptService.LabServer. Initialize it once with LabConfig.ExtraAuras and MarketplaceService. In LabConfig each paid row has paidOnly = true, a currently unassigned passId, and no price. Keep the crystal purchase guard before the balance check. Apply a single selection through EquippedAuraId. Use the existing food bonus and herd health and damage progression.

- Use load on join before restoring an equipped aura. Keep only a verified selection and send the resulting aura map through LabOwned.
- Use saved to copy ownership for inventory storage without paid flags. Remember the selection as a preference.
- Use listen for server-side purchase confirmation. Grant and equip only for a connected player with a loaded inventory. Verify again on manual equip. Reject stale results if a newer selection arrived.
- Reject missing, non-integer or duplicate pass IDs. Only purchased ownership counts. A trial or a failed marketplace call grants nothing.

## Checks

Studio tests used isolated rigs and mocked ownership. Nine effects initialized and stepped, one full effect stayed active through nine switches, and leaving removed the last one. Invalid or absent passes, rejected prompts, trials, failed ownership calls and saved paid flags did not grant access. The ordinary crystal aura and trail paths still worked. Real purchases, rejoin, hearing, mobile performance and a two-client session remain unverified.

## Binary Rain

Playtest 1 Studio save 223 adds the hidden cosmetic in slot 10. BinaryRain.patch records the changes to the five Studio scripts that live outside this folder. Apply against exports named after their Studio scripts. The renderer reuses existing texture sheets for smoke, floor and impacts.

Only the owner has access by default. In J → Gifts, choose a recipient and Binary · player, or choose Binary · server. Review and confirm to permanently grant the aura. The server targets loaded players in this instance and skips existing owners. No automatic join gifts. The card appears in the avatar shop only after ownership.

Studio checks covered owner equip, isolated non-owner rejection, both gift scopes, duplicate and unloaded targets, inventory serialization and hidden card visibility. No live gifts were issued.

## Full avatar renderer budget

The comparison uses a separate local Studio place. The original renderer is from 0fcc8fcf. Both variants use the same local avatar. Counts include all descendants of the effect folder after initialization, excluding the avatar and the folder itself. Run CheckAuraBudget.luau from the test client with the renderer modules in ReplicatedStorage.Optimized.

| Aura | Original objects | Updated objects | Original ms | Updated ms |
| --- | ---: | ---: | ---: | ---: |
| Eventide | 183 | 175 | 0.087 | 0.081 |
| Still Hour | 172 | 164 | 0.065 | 0.061 |
| Null Plume | 266 | 233 | 0.177 | 0.162 |
| Gale Crown | 376 | 246 | 0.170 | 0.136 |
| Rime Bloom | 188 | 179 | 0.105 | 0.103 |
| Stormbreak | 362 | 249 | 0.230 | 0.187 |
| Solar Eruption | 277 | 244 | 0.182 | 0.162 |
| Tidal Spiral | 371 | 249 | 0.294 | 0.214 |
| Sakura Reverie | 325 | 247 | 0.315 | 0.236 |
| Binary Rain | 571 | 250 | 0.264 | 0.153 |

Timing is the median CPU time of one scripted update in desktop Studio. Each variant ran twice in alternating order with 15 warmup steps and 150 measured steps per pass. The avatar position and facing changed at each step. Timing excludes rendering, setup, cleanup and the controller. It does not measure FPS, GPU time or device performance.

Binary Rain uses 16 multiline labels and six reusable pairs of ripples and mist. Gale Crown uses curved quarters with shared endpoints. Stormbreak keeps both lightning layers with fewer segments. Tidal Spiral shares tangents and reduces overlapping water strips. Sakura retains the blossom arch with fewer particles along the moving paths.
