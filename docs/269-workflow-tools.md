# 269 Workflow tools Claude can drive (BD-1485)

**OWNER 2026-12-11:** "what other extensions could be profit from, where claude can use them natively ... not only blender, but other plugins, extendsions, apps" -> "Yes, install them". Free tools only (no paid add-ons). "Natively" = a session runs it from a script or the command line, with no clicks in a window.

All installs are on the owner's PC, outside the repo. Nothing here changes the game build.

## Installed and tested 2026-12-11
| Tool | Where | Tested | How a session uses it |
|---|---|---|---|
| **Blender MCP** (`blender-mcp==1.8.8`, matches the Blender add-on BlenderMCP 1.8 already in Blender 5.1) | Claude Code user config, server name `blender`, telemetry off | `claude mcp get blender` -> Connected | Live Blender control + viewport pictures. Needs Blender open with the BlenderMCP panel's "Connect" pressed; open Blender on monitor 4 (`tools/monitor4.py`). New sessions only (restart to load). |
| **Low Poly Colorizer 2.1** (extensions.blender.org, GPL) | Blender 5.1 extension `bl_ext.blender_org.low_poly_colorizer` | Headless: `bpy.ops.lpc.assign()` paints selected faces; makes `lpc_palette` (21x7), material `lpc_multicolor`, UV maps `lpc_uv0`/`lpc_uv1` | Palette-grid texturing: one small palette image + one material per mesh. The palette picker itself is a viewport click (owner). |
| **3D Print Toolbox 1.3** (official) | `bl_ext.blender_org.print3d_toolbox` | Headless: `bpy.ops.mesh.print3d_check_all()` runs (report read-out NOT verified yet) | Mesh gate before upload: holes, flipped/zero-size faces, intersections, thin parts. |
| **LoopTools 4.7** (official) | `bl_ext.blender_org.looptools` | Operators present (`mesh.looptools_*`) | Cleanup on generated meshes: relax, circle, bridge. |
| **rembg** (PyPI, MIT) | own venv in the user profile, `tools\rembg-venv` (`Scripts\rembg.exe`) | Cut out the Compy turnaround (build/compy-D-check.png) | Background removal for dino cutouts / reference images. |

Blender headless: `"<Blender 5.1 install folder>\blender.exe" -b --python <script.py>` (path in docs/160 runner notes).

## Rules and catches
- **Low Poly Colorizer -> Roblox:** Roblox reads only the FIRST UV map. LPC stores the colour cell in `lpc_uv0` (second map). Before FBX export: make `lpc_uv0` the first/active render UV map (or copy it into `UVMap`), use `lpc_palette` as the texture, upload as RGBA and check `IsLoaded` in Studio (palette PNGs have failed to load before). Strip vertex colours (they darken in Roblox). NOT verified in Studio yet.
- **rembg models:** the default model (BRIA RMBG 2.0) gives the best cutouts but is licensed **non-commercial** (CC BY-NC). Do NOT use it for anything that ships in the game until the owner decides. The open model `-m isnet-general-use` is safe but weaker (it washed out the back view of the test). Command: `rembg.exe i -m isnet-general-use <in> <out>`.
- Art rule unchanged: these tools help make and check art in Blender; final art is still Blender or owner made ([docs/72](72-ui-copy-and-asset-standards.md), owner 2026-12-11 exception for plain UI kit surfaces).
- Commands: one plain command per call, absolute paths, no `cd` chains or `| tail` (a global hook rejects them).

## Not installed yet (blocked)
- **rokit -> Asphalt, luau-lsp, selene.** Running the downloaded rokit installer (`rokit self-install`) was blocked by the session's safety check. The owner runs it once, then a session pins the tools in `rokit.toml`:
  - Asphalt: uploads images/sounds via Open Cloud (key from the environment only) and writes the ids into a Luau file. Uploading = publishing to Roblox: owner rule needed on who may upload.
  - luau-lsp + selene: type check and lint before CI.

## Considered, not now
Rojo (our Python build works; switching = big rewrite), StyLua (reformats everything), paid add-ons (free-only rule), Inkscape icons (code-drawn art), ready-made asset packs and plant generators (cohesive-world rule). Figma MCP, oxipng/pngquant, pixelmatch, OBS websocket, ComfyUI: later, each needs its own OK.
