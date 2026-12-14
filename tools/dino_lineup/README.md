# Dino line-up place (owner 2026-12-14)

An isolated Studio place for judging every dino model, its rig and its animation loops. Nothing of the game runs in it: no UI, weather,
map or game scripts, and no avatar. Test Studio only, never Place1. Lab tool: nothing here ships.

What it shows: every species in `src/shared/LowPolyDinoAssets.luau` in one grid (8 wide), a flat floor label with the name and a
light next to each dino: compy v4 is the best case (green); the rest are ranked against it (green = same rig quality with own joints,
yellow = clean newer model with guessed joints, red = old generator mesh with guessed joints; the RANK table in the script). All dinos play the same loop
with the game's real rig code (`LowPolyDinos.clone`, `LowPolyPose`, `LowPolyGait`, `LowPolyClips`, the weld maths of
`client/LowPolyAnimator`): IDLE, WALK, RUN (in place), EAT, HAPPY, LOOK, JUMP (Water: SURGE).

Make it:
1. `python tools/studio_cycle.py --no-studio --name DinoLineup` (playtest profile, so `LowPolyDinos` and `DinoRigClipsEnabled` are on).
2. Open `build/BeDino-DinoLineup-test.rbxlx` in Studio. In Edit, with the Studio MCP or the command bar:
   - load every species' model into `ReplicatedStorage.LowPolyDinoModels` (`InsertService:LoadAsset(assetId)`, Model named by species);
   - delete everything else: Workspace (keep Camera, Terrain), ReplicatedStorage (keep `Shared`, `LowPolyDinoModels`), ServerScriptService,
     ServerStorage, StarterGui, StarterPack, StarterPlayerScripts, StarterCharacterScripts, ReplicatedFirst, Lighting children;
   - add a plain floor part around (60, 599, 40), `Players.CharacterAutoLoads = false`;
   - add `DinoLineup.server.luau` as a Script in ServerScriptService and `FlyCam.client.luau` as a LocalScript in StarterPlayerScripts.
3. Save, press Play. Fly: WASD, E up, Q down, Shift 4x, hold right mouse to look, mouse wheel changes the speed.
