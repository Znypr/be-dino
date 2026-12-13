# 271 UI kit v2: painted 9-slice skins, one text style, one motion style (BD-1515 to BD-1518)

**LEAD 2026-12-14, after the owner's "our current approach isnt good"** (on the HUD next to the approved ChatGPT "UI Mock Sheet", panels A-F): stop drawing the look in code (gradients, outlines, shines). Top Roblox games use **painted 9-slice skins**. The approved sheet ([267](267-hud-ui-style-sheet.md) s12 note) is the look target; Art paints the pieces, code only places them.

Related: the style sheet [267](267-hud-ui-style-sheet.md), the older Toybox kit [230](230-toybox-ui-kit.md), asset rules [72](72-ui-copy-and-asset-standards.md), asset registry [77](77-asset-registry.md).

## 1. Pipeline (who does what)
1. **Art** asks ChatGPT for one kit-piece sheet in the approved mock style, **no text on any piece**: Button in 6 colours (green, blue, red, orange, purple, grey), Tile (red, orange), CounterPlate, PlusButton, TimerPill, Slot (normal, selected), Panel, TitleStrip, CloseButton, Card (4 rarity colours), Toggle (on, off), SettingsRow.
2. The owner picks. Art cuts the pieces out (rembg), cleans them, gives each a flat stretchable centre, scales each to 256 px on its long side, and packs them into one or two 1024 x 1024 sprite sheets. It also writes `UiSkinManifest`: per piece, the sheet, its rect and its SliceCenter.
3. The owner uploads the sheets. Art writes the ids into the manifest and adds a line to [77](77-asset-registry.md).
4. **UI** (this doc) places the pieces. Code never draws a final look. Until a piece has an id, the component falls back to today's kit surface (`UiKit`), so nothing changes in game before the upload.

## 2. Skin layer `Shared/UiSkin` (BD-1515)
- One manifest module `Shared/UiSkinManifest`: `sheets = {name = {id, w, h}}`, `pieces = {Piece_colour = {sheet, rect = {x, y, w, h}, center = {x, y, w, h}}}`. `center` is relative to the piece's rect (Roblox reads SliceCenter in ImageRect space; tested in Studio, s6).
- Components:
  - **Pieces:** `Button(colour)`, `Tile(colour)`, `CounterPlate`, `PlusButton`, `TimerPill`, `Slot(selected)`, `Panel`, `TitleStrip`, `CloseButton`, `Card(colour)`, `Toggle(on)`, `SettingsRow`.
  - **Build:** each one is an ImageButton (tappable) or ImageLabel with `ScaleType.Slice`, `ImageRectOffset / ImageRectSize` from the manifest, `SliceCenter` from `center`, and `SliceScale` per device (`UiSkin.sliceScale`).
  - **Contents:** words and icons are children on top (text style from s3); no piece paints a word.
- **Batching:** pieces from the same sheet are created one after another under one parent (same ZIndex band), so the renderer can batch them; `UiSkin.order(list)` sorts a build list by sheet.
- **SliceScale:** the pieces are painted at 256 px. A HUD piece's corner should be about 12 % of its short side, so `sliceScale = clamp(shortSide / 256 * k, 0.15, 1)`.
- **Fallback:** a piece with no id (`id == ""` or `"rbxassetid://0"`) builds the `UiKit` surface for its role (Button colour to kit role). Pure helpers (`UiSkin.resolve`, `UiSkin.sliceProps`, `UiSkin.sliceScale`, `UiSkin.order`) have no Roblox calls, so `tools/verify_ui_skin.py` checks them offline.

## 3. Text style `Shared/UiText` (BD-1516)
- **Two faces:** FredokaOne (Bold) for buttons and body text; LuckiestGuy for big numbers and titles.
- **Few sizes:** `small`, `body`, `button`, `number`, `title`. Each is a share of the viewport height, with the floors from [114](114-handbook.md) s13 (19 px on touch, 14 px on desktop).
- **Stroke:**
  - one dark `UIStroke`, `ApplyStrokeMode.Contextual`, `LineJoinMode.Round`;
  - thickness about 10 % of the text size ([267](267-hud-ui-style-sheet.md) s4);
  - `StrokeSizingMode = ScaledSize` where Studio has it (set in a pcall, so older clients keep the fixed thickness).
- **Use:** `UiText.apply(label, style, size?)`. It owns `FontFace`, `TextSize`, `TextColor3` (white) and the stroke.

## 4. Motion `Shared/KitMotion` (BD-1517)
(Not `UiMotion`: Windows paths ignore case, and `Shared/UIMotion` (BD-1182, the older presets behind `MotionPresetsEnabled`) already exists. Kit v2 pieces use KitMotion; UIMotion is on the s5 list.)
- **Press:** Quad Out, 0.1 s, to 0.92 scale. **Release:** Back Out, 0.3 s, to 1.
- **Panel pop:** from 0.8 to 1, Back Out, 0.3 s.
- **Sound:** a press plays the kit click sound and a panel pop plays the open sound. The kit defaults come from the existing Sounds config. Reduce Motion (Settings) skips the scale tweens.
- **Use:** `KitMotion.bind(button)` (press / release), `KitMotion.pop(panel)`. The durations and eases are numbers in the module, checked offline.

## 5. Old layers to delete once the HUD and menus use v2 (BD-1518; list only, nothing deleted yet)
Count = files that still use each one (2026-12-14).

| Module | Users today | Goes when |
|---|---|---|
| `HudCohesion.client` + `HudCohesionRules` | PhoneHud (rules) | the HUD pieces use UiSkin |
| `HudV2` | Bootstrap | HudV3 is the only HUD (its flag on by default) |
| `HudToybox` | HudTimers | the timers use `TimerPill` |
| `MenusCohesion` + `MenusCohesionRules` | ShopScreens, SmallScreens, ShopTiles, Toasts, WeatherTitle | every menu uses `Panel` / `TitleStrip` / `Card` |
| `ScreensCohesion` + `ScreensCohesionLayout` | HomeScreen, RunComplete, SmallScreens, MenusCohesion | same |
| `ShopToyboxCard`, `ShopToyboxPage`, `PotionToyboxPage`, `ToyboxShop` | ShopCards, ShopScreens | the Shop (sheet panel C) on v2 |
| `UIMotion` (BD-1182) + `MotionFx` | UITheme, MotionFx | every button and menu binds KitMotion |
| `ToyboxKit`, `ToyboxLayout`, `ToyboxSkin` | 21 / 10 / 4 files (hatch, index, eggs, fusion, settings, loading) | last: after every screen above; `UiKit` keeps only the fallback surfaces |

Order: HUD first, then Eggs + Settings, then Shop and My Dinos, then the rest. A module goes in its own PR, once `who_requires` (the check in BD-1518) shows 0 users and the flags that chose it are gone.

## 6. Studio test: 9-slice on an ImageRect region
**Question:** does `ScaleType.Slice` with `SliceCenter` work on an `ImageRectOffset / ImageRectSize` region of a sprite sheet?
- **If yes:** the pieces ship packed, 1-2 sheets.
- **If no:** each piece is uploaded on its own and the manifest gets one id per piece with a full-image rect.

**Result 2026-12-14 (Studio, 1280 x 720, edit mode, test GUI not saved): YES.** The test used the uploaded 256 x 112 Toybox green button. Its right half is the region: ImageRectOffset (128, 0), ImageRectSize (128, 112), `SliceCenter = Rect.new(8, 40, 80, 72)` in **region** pixels.
- At 600 x 112 the rounded right end stays crisp, like the whole picture sliced, and the cut left edge stays straight.
- At 300 x 56 with SliceScale 0.5 it is the same, only smaller.
- The same region drawn Stretch instead smears the end.

So the pieces ship packed in 1-2 sheets, and `center` in the manifest is in region space. The picture is local only: `build/bd-1486/80-slice-on-imagerect-region-test.png`.
