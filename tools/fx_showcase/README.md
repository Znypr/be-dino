# FX showcase place (BD-1372)

Every aura, trail and event mutation, the lab fire footprints, a few combos and the pack-look comparison, side by side on walking
dinos with signs, built with the game's REAL effect code (`src/client/FxRig.luau`, `src/shared/FxRecipes.luau`). Test Studio only,
never Place1.

1. `python tools/studio_cycle.py --name FxShowcase` (a playtest-profile test place in `build/`, ignored).
2. In that Studio: add a LocalScript `StarterPlayer.StarterPlayerScripts.FxShowcase` with the source of `FxShowcase.client.luau`.
3. Optional, row 5 reference only: insert the Creator Store "Fire Particle VFX Pack" (id 126470813643435) in Edit, delete every
   script and non-visual instance (docs/144 s3), and copy its `FlameSwirl`, `FlameSlice`, `FlamebitsFlipbook`, `FlareFlipbook` and
   `SmokeFlipbook` emitters into a Folder `ReplicatedStorage.Pack1Ref`. Without it the first dino of row 5 shows nothing.
4. Save, press Play. Rows: auras, trails, event mutations, footprints + combos, pack recipe (the pack | ours now | ours with
   `FxRecipes.PackLook`). The game's own camera keeps grabbing the view (hub at y 1200); bind a Scriptable camera at
   `RenderPriority.Last` to look at the stage (origin 0, 600, 0; rows 44 studs apart along Z).

Lab tool only: nothing here ships, and the pack's assets are never used in the game.

## Clean FX lab place (owner 2026-12-04: "dont use the actual game in the place")

`build/BeDino-FxLab.rbxlx` (ignored): a copy of the showcase place with the game stripped out: no server scripts, no HUD, no
loading screen, no world kit, plain daylight Lighting with a default Sky. Kept: `ReplicatedStorage.Shared` (inert modules the FX
code requires), `StarterPlayerScripts.Client.FxRig` + `Fx3D`, and two LocalScripts:
`FxShowcase` (this folder's `FxShowcase.client.luau`) and `LabFlyCam` (`LabFlyCam.client.luau`: right mouse look, WASD, E/Q, Shift).
The dino is `ReplicatedStorage.LabDinos.Compy`: the published low-poly Compy (`LowPolyDinoAssets` compy assetId, `InsertService:LoadAsset`
in Edit, scripts deleted, `ScaleTo(2.2)`). The showcase uses it when `LabDinos` exists, else the character's `LocalMeshVisual`.
`Workspace.PackLab` holds free Creator Store VFX packs for comparison (every script deleted on insert; lab only, never shipped).
