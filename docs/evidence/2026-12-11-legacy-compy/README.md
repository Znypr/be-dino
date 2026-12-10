# BD-1445 evidence: legacy Compy retired on the default line (2026-12-11)

Build: `python tools/build.py --output build/test-open/legacy-compy-default.rbxlx` (default build: ReleaseProfile "development", Config.LowPolyDinos = false, PlaceId 0). Studio Play mode, test window opened off-screen and closed afterwards.

- `01-owned-compy-default-profile.jpg`: the player's own Compy in the world, Play mode, HUD hidden for the shot. The character's LocalMeshVisual is the low-poly V4 model (attributes LowPoly = true, LowPolyVersion = v4, UploadedModelId = 119664584640022). `ReplicatedStorage.LowPolyDinoModels` held only `compy` (LowPolyDinosLoaded = 1, no other species loaded with the flag off) and `ResourceOverrides.compy` (the old mesh 79351996702566) no longer exists.
- `02-preview-compy-default-profile.jpg`: a full-screen test ScreenGui with the real `Shared/DinosaurPreview.add(frame, "compy", "base")` (the same call the Home / Index / Details / Fusion / hatch cards make). The viewport holds the V4 model (LowPoly = true, id 119664584640022), no flat-picture fallback. This is a test frame, not the Index menu itself.
- Server, same session: `LowPolyDinos.has("compy")` = true, `has("raptor")` = false, `enabled()` = false; `HitRadius.of(character)` = 3.27 at VisualScale 1 (the ScaleLadder Compy row) instead of measuring the hidden shell.

NOT verified: the real Index / hatch reveal screens opened through the menus, a wild or pen Compy on the default line (WildCatch / pens are flag-gated off there), the walk / idle animation by eye (only a still picture), phone. In the world shot the shadow sits a little below the feet; not investigated (could be the idle hop or the blob-shadow placement).
