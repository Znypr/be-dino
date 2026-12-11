# 268 UI build methods: how we build HUD and menus, the options, one way forward (BD-1482)

**OWNER 2026-12-11:** "research how we currently make ui or hud elements, what other options there are, how to create reusable cohesive elements, with higher quality more closer to the references. do not assume our current solutions are final or good." The references are Steal an Egg (SaE) and Ride a Dino. Their look is measured in the 267 style sheet (`267-hud-ui-style-sheet.md`, BD-1480, its own PR; link it here once merged) (thick dark outlines, 2-tone vertical gradients, white Fredoka text with a thick dark stroke, opaque slate panels with a grid, square-ish buttons).

Research only: nothing in `src/` changes. Counts below were taken on `origin/main` at 52acdc11 (558 `.luau` files in `src/client` + `src/shared`). Related: Toybox kit [230](230-toybox-ui-kit.md), proposal [228](228-ui-toybox-proposal.md), UI rules [72](72-ui-copy-and-asset-standards.md), handbook [114](114-handbook.md) s13, HUD bars [260](260-hud-bars-research.md).

## Still needs the owner
1. **Is a plain native surface allowed as final?** A Frame with UIStroke + UIGradient + UICorner and no drawn detail (section 2c). Recommendation: yes for flat surfaces (fills, outlines, gradients); no for textures, stripes, shine and icons, which stay Blender/owner art. Default until he answers: native surfaces are marked `PLACEHOLDER` (docs/72) and the greyscale kit art (section 3) replaces them.

## 1. How we build UI today (from the code)

### 1.1 Three layers on top of each other
| Layer | Files (KB) | What it does | Evidence |
|---|---|---|---|
| Shared "theme" | `src/shared/UITheme.luau` (13.8) | 9 colours, `RarityColors`, `decorate(obj, radius)` = UICorner + 3 px UIStroke + a white-to-grey UIGradient; forces FredokaOne on TextButtons | `UITheme.luau:36` colours, `:51-60` decorate. 41 calls in 21 files |
| Text and chips | `src/shared/TextStyle.luau` (7.3), `ChipStyle.luau` (5.6), `UIFormat.luau` (2.2, words only) | `TextStyle.apply/outlined` (UIStroke on text), `Chip.Spec={radius=9,outline=3,textStroke=2}` | `TextStyle.luau:50,101`, `ChipStyle.luau:11` |
| Toybox 9-slice kit | `ToyboxKit` (33.7), `ToyboxSkin` (14.8), `ToyboxLayout` (11.9), `ToyboxShop` (8.6), `ShopKit2` (7.8), `src/client/Kit*.luau` (6 files, 28.6) | 23 Blender-rendered images (`AssetSlots.luau:97-119`), slice rects (`ToyboxKit.luau:29`), **re-skins UI after it is hand-built** (`ToyboxSkin.luau:58` `hideOld`) | Behind `Config.ToyboxUIEnabled = false` (`Config.luau:198`), on only in the playtest profile |
| Per-screen hand code | 64 of the 89 files that build GUI never touch the kit (Bootstrap, Toasts, HudV2, CombatHud, HatchSequence, GoalsPanel, ObjectivesPanel, MenusCohesion, ScreensCohesion, ShopTiles, FusionWidgets ...) | `Instance.new("Frame")` + local `plate`/`button`/`chip` helpers | e.g. `RunHud.luau:92-96` `plate()`, `HudV2.luau:40-44` |

### 1.2 Counts
| Thing | Count |
|---|---|
| `Instance.new` Frame / TextLabel / TextButton / ImageLabel / ImageButton | 212 / 75 / 50 / 72 / **0** |
| `Instance.new` UIStroke / UICorner / UIGradient | 78 / 81 / 19 |
| `Color3.fromRGB(` literals | 448 in 101 files, **273 distinct** (Theme has 9) |
| `Color3.fromHex(` | 37 (32 of them in `PhoneHud.client.luau`) |
| Local button factories | **about 23**: `AdminGiftPage:26`, `AdminPanel.client:36`, `Bootstrap.client:102`, `GiftsPanel.client:36`, `QaOverlay.client:53`, `shared/EggOutcomeView:21`, `FusionWidgets:48`, `FusionMenu:72 flatButton`, `HatchStoryboard:117`, `PhoneHud.client:381,387`, `DinoIndexPanels:98,126`, `EggReadyCue.client:55`, `MenusCohesion:42`, `ScreensCohesion:73`, `ShopCard:24`, `ShopScreens:58`, `KitButton:21`, `ToyboxSkin:178` |
| Close-X implementations | 4: `Bootstrap.client:134`, `ToyboxSkin:187`, `SceneKit:184`, plus per-screen ones |
| Plate / panel factories | 7: `RunHud:92`, `HudV2:40`, `HudCohesion.client:32`, `HatchStoryboard:382`, `MenusCohesion:49`, `ShopToyboxPage:119`, `ToyboxLayout:51` |
| Pill / chip factories | 6 local (`DinoIndexPanels:88`, `HudToybox:19`, `HatchStage:408`, `ShopCards:24`, `ShopToyboxPage:71`, `HatchSequence:92`) next to the shared `Chip.new/apply` |
| Text outline methods | 2 mixed: legacy `TextStrokeTransparency` 60x in 32 files (1 px, cannot be thicker) and UIStroke via `TextStyle`/`Kit.stroke` (26 calls) |
| Fonts | `Enum.Font.FredokaOne` 98, `Font.new(...FredokaOne.json)` 4, `GothamBold` 4, `Code` 2 |
| UICorner radius | `UDim.new(0.5,0)` (pill) **21x**, `(1,0)` 6x; `decorate` radius values 3..24 (12 different numbers) |
| Most repeated literals | grey 128,142,158 (10), outline 13,15,20 (9), gold 255,210,43 (8), green 93,237,31 (7), cream 255,244,214 (6): mostly copies of `Theme.Colors` |

### 1.3 Verifiers that guard the look
| Tool | Guards | Gap |
|---|---|---|
| `tools/verify_hud_cohesion.py` | HudCohesionRules numbers, flag off, the client may only create Frame/TextLabel/UICorner/UIStroke | no colour or font rule |
| `tools/verify_menus_cohesion.py:207-210` | no dark navy/slate colour (R1), no Gotham (R6), in MenusCohesion only | rule R1 now **contradicts 267**, which wants a dark slate panel |
| `tools/verify_screens_cohesion.py:217-218` | FredokaOne only, no Gotham | 2 files only |
| `verify_toybox_ui.py`, `verify_toybox_layout.py`, `verify_chip_style.py`, `verify_hit_sizes.py` | kit slice rects, layouts, chip spec, tap sizes | |
| `tools/verify_server_module_size.py` | every src file: 120 KB limit, 90 KB warning; `KNOWN_OVER` `Bootstrap.client.luau` 70,550 B | `HatchSequence.luau` is 100 KB |
**No repo-wide check bans colour literals, fonts, strokes or corners outside a shared module.**

### 1.4 Why it looks cheap next to 267
| 267 rule | Ours today | Where |
|---|---|---|
| 2-tone hue gradient per button (e.g. `#6cf520` to `#34d333`) | one white-to-grey UIGradient multiplied over every colour, so every button ends in a muddy grey-blue bottom | `UITheme.luau:58-60` |
| Gradient never touches text | the same UIGradient sits on TextButtons that also have a text stroke; Roblox warns "the gradient will try to blend with strokes and borders" (UIGradient reference) | `UITheme.luau:58-62` |
| Outline always dark | hover/press turns the outline **gold** | `UITheme.luau:68,103` |
| Text: white + 2-3 px dark stroke, ~10 % of text height | half the files use the 1 px legacy stroke; others 2..8 px | section 1.2 |
| Small radius, ~8 % of the short side, no pills | 21 pills (`UDim.new(0.5,0)`), 12 different radii | section 1.2 |
| Opaque slate panel `#2d2d36` with a grid | panel `42,40,53` close, but HUD plates and HudV2 are see-through (0.12-0.25) and no grid exists; `verify_menus_cohesion` R1 even forbids dark slate | `HudV2.luau:41`, verifier L207 |
| Header bar 13 % with stripes, close X inside it | no header component; 4 close X builds | section 1.2 |
| One recipe everywhere | 23 button factories, 273 colours, 2 skins (hand-built + Toybox re-skin on top) | section 1.2 |
| Thick outline on icons | icons have mixed or no outline (art dependent) | NOT VERIFIED per icon |
Root cause: **no single component layer.** Every screen styles itself; the Toybox kit is a paint coat applied afterwards (and only in the playtest profile), so the two never converge.

## 2. The options

### 2a. Roblox UI Styling (StyleSheet / StyleRule / StyleDerive / StyleLink)
- **Status:** full release ([devforum: Full Release UI Styling](https://devforum.roblox.com/t/full-release-ui-styling-is-officially-released/4275082)); StyleQuery and Styling Transitions also full release ([StyleQuery](https://devforum.roblox.com/t/full-release-stylequery-more-styling-features/4566519), [Transitions](https://devforum.roblox.com/t/full-release-styling-transitions/4646870)). Guide: [create.roblox.com/docs/ui/styling](https://create.roblox.com/docs/ui/styling).
- **How:** a token StyleSheet holds attributes (`SetAttribute("Primary", Color3...)`); theme sheets and the design sheet `StyleDerive` from it; a `StyleLink` under the ScreenGui applies the design sheet; each `StyleRule` has a `Selector` (class `Frame`, tag `.ButtonPrimary` via CollectionService, name `#Close`, state `:Hover`/`:Press` from `Enum.GuiState`, modifier `::UIStroke`/`::UICorner` that creates phantom components, query `@` with StyleQuery) and `SetProperties({BackgroundColor3 = "$Primary"})`. `Priority` resolves clashes ([StyleRule reference](https://create.roblox.com/docs/reference/engine/classes/StyleRule)).
- **From code:** documented pattern is a LocalScript building the sheets at runtime, so our `.rbxlx` pipeline needs no change. Writing StyleRule properties into the `.rbxlx` by `tools/build.py`: **NOT VERIFIED** (how StyleRule property tables serialise).

| Pros | Cons |
|---|---|
| Real tokens and variants (`$Primary`), hover/press states and transitions without our own tween code | One StyleSheet per tree; invalid property names **fail silently** |
| `::UIStroke` / `::UICorner` modifiers kill the per-file `Instance.new("UIStroke")` | Our offline Luau verify harness mocks instances: styles are not resolved there, so the 180 `verify_*.py` cannot see the final look (**NOT VERIFIED** how hard a mock would be) |
| Restyle every screen from one sheet | Style resolution is engine-side: phone cost NOT VERIFIED; debugging needs Studio |
**Fit:** good later layer for states and theming; not the first step, because our checks are offline.

### 2b. Native modifiers (current docs)
| API | What matters for 267 |
|---|---|
| UIStroke ([ref](https://create.roblox.com/docs/reference/engine/classes/UIStroke)) | `ApplyStrokeMode` Border vs Contextual (text). New: `BorderStrokePosition` (Center/Inner/Outer), `BorderOffset`, `StrokeSizingMode` (pixels or scaled to the parent), `ZIndex` among sibling strokes (so a dark outer ring + a 1 px inner ring of the button colour = 2 UIStrokes), `LineJoinMode` Round. A UIGradient child gives a gradient stroke. Thickness tweens on text are costly (doc warning). Some props may need the "Improved UIStrokes" beta: which ones NOT VERIFIED |
| UIGradient ([ref](https://create.roblox.com/docs/reference/engine/classes/UIGradient)) | Multiplies the parent's colour; on a TextLabel/TextButton it affects the text too and fights text strokes. Rule: gradient on a **fill Frame**, text on its **own label** above it. Doc suggests plain colour props where performance matters |
| UICorner | px or scale radius; no bevel+stroke combo ([devforum](https://devforum.roblox.com/t/add-a-bevel-option-to-uicorner-for-non-rounded-corners/4044818)) |
| UIPadding, UIListLayout, UIGridLayout, UIFlexItem, UIAspectRatioConstraint | padding % from 267 s5, card grid 4 columns, square right-column buttons (ratio 1), flex rows for sort column |
| Fonts | `Enum.Font.FredokaOne` exists and is our face; `Font.new("rbxasset://fonts/families/FredokaOne.json", weight, style)` gives italic for timers (267 s4). Whether FredokaOne has a real Bold weight or falls back: **NOT VERIFIED** |
| 9-slice | `ScaleType.Slice` + `SliceCenter` + `SliceScale` on ImageLabel/ImageButton; already used in 5 places (`KitArt.luau:40,70`, `ToyboxSkin.luau:43`, `HatchStoryboard.luau:98`, `ShopToyboxCard.luau:61`) |

### 2c. Image-based kits and our art rule
Rules quoted:
- AGENTS.md: "**Art rule (owner, 2026-10-14):** no Python- or code-drawn textures as final art."
- docs/72 line 19: "Do not generate UI art or icons ad hoc in code (vector shapes, native shape stacks) as final art. Such code drawings are PLACEHOLDERS".
- docs/114 s1: "nothing looks code-generated or unfinished".

Reading: a Frame + UIStroke + UIGradient is a native shape, so by docs/72 a **stack** of them pretending to be a drawing (stripes, shine, grid, icon) is a placeholder. A single flat surface with an outline is engine styling, but the rule does not say so: owner question 1.

| Kit type | Pros | Cons |
|---|---|---|
| Pre-rendered coloured 9-slices (today's Toybox) | exact art, rule-safe | one image per colour x state, re-upload for every colour change, look today = glossy studs, not 267 |
| **Greyscale 9-slice + tint** (white body, near-black outline, top highlight; colour comes from `ImageColor3` or a UIGradient on the ImageLabel) | one Blender render per shape serves every colour; multiply keeps the black outline black and turns the white body into exactly the token gradient; rule-safe | needs ~8 new renders; tint on non-white parts is muddy, so art must be white-on-black |
| Native frames only | zero art, instant | docs/72 placeholder; no grid, stripes or shine |

### 2d. Component libraries
| Option | Fit | Verdict |
|---|---|---|
| React-lua / Roact | Roblox-maintained, mature ([devforum](https://devforum.roblox.com/t/fusion-vs-react-lua-which-one-to-use-for-long-term-development/2781328)); large runtime, rewrite of 89 GUI files, our harness would need it vendored. Size NOT VERIFIED | no |
| Fusion | reactive, popular; 0.3 status NOT VERIFIED; same rewrite cost | no |
| Vide ([github](https://github.com/littensy/vide)) | small, typed, Solid-style; same rewrite cost | no |
| **In-house `UiKit` module** (tokens + plain functions that return instances) | matches how 89 files already work, runs in our offline harness, adoptable one screen at a time behind flags, verifiable by text scan | **yes** |

### 2e. What top games do
- SaE's own method: **NOT VERIFIED** (no public creator talk found). The measured look (267) is consistent with both native strokes and images.
- Sold "simulator" kits are mostly native GUI objects ("only Frames", "TextButtons and ImageButtons") with strokes and gradients, plus some image frames: [Simulator UI Pack](https://builtbybit.com/resources/simulator-ui-pack.109049/), [Advanced Simulator UI Kit](https://builtbybit.com/resources/advanced-simulator-ui-kit.107270/), [Stud UI Pack](https://builtbybit.com/resources/stud-ui-pack.109850/), [itch simulator buttons and frames](https://ivan1911.itch.io/simulator-buttons-and-frames-ui) (search snippets; pages not opened, BuiltByBit blocks fetches). These are paid: reference only (owner rule 2026-11-22: free routes only).
- DevForum [UI Design Guide](https://devforum.roblox.com/t/ui-design-guide/2975811): one font, one palette, a stroke on every button for definition.
- Gradient strokes and fill gradients are independent children ([devforum](https://devforum.roblox.com/t/how-do-i-make-outlines-with-gradient-and-round-corners/2189334)).

## 3. Recommendation
**One in-house kit: `Shared/UiTokens` (numbers from 267) + `Shared/UiKit` (components). Surfaces are greyscale Blender 9-slices tinted by tokens; native Frame+UIStroke+UIGradient is the fallback while a piece's art is missing (marked PLACEHOLDER). A verifier keeps every migrated file on it. UI Styling comes later for hover/press states once a Studio spike shows it works with our harness.**

### 3.1 Tokens (267 to code)
| Token | Value | 267 |
|---|---|---|
| `ink` | `#191622` panel, `#1f1a01` button outline, `#070706` text stroke | s2 |
| `panel` / `panelGrid` | `#2d2d36` opaque / grid tile `#3f4054` (art) | s3 |
| `card` / `cardEdge` | `#25263a` / `#5e5e5e` 1 px | s2, s3 |
| `footer` / `footerEdge` | `#353736` / `#8c8e8d` | s3 |
| `btn.primary` | top `#6cf520`, bottom `#34d333`, ring `#0a5e13` | s3 |
| `btn.neutral` | `#a29697` / `#7c777d` | s3 |
| `btn.close`, `btn.egg` | `#f86770` / `#d41b1d`, `#fc525b` / `#db272a` | s3 |
| `btn.paw`, `btn.special` | `#f4b77c` / `#e1782a`, `#bf95e5` / `#a578e0` | s3 |
| `header.inventory` | `#c1d45c` / `#7ffa11` + stripe art; Shop blue, Index purple, Settings grey on the same recipe (hues to pick) | s3, s9.4 |
| `income` / `incomePill` | `#34bc2e`..`#58cd47` / `#122b11` | s3 |
| `stroke.panel` / `stroke.button` / `stroke.header` | 3 / 2-3 / 2 px (scaled by screen, see risks) | s2 |
| `stroke.text(size)` | `max(2, round(0.10 * size))`, LineJoin Round | s2 |
| `radius(short)` | `round(0.08 * short side)` px; no pills | s7 |
| `pad.panel` / `gap.column` / `gap.card` | 3.5 % width / 25 % of button height / 6 % card width | s5 |
| `header.height` / `close.size` | 13 % of panel / 75 % of header | s3, s5 |
| `font` | FredokaOne; HUD numbers and timers italic | s4 |
| `transparency.hudPlate` | 0.25 (only HUD plates and empty slots) | s6 |

### 3.2 Components (all in `Shared/UiKit`)
| Component | Built from | Notes |
|---|---|---|
| `Text(kind)` | TextLabel + UIStroke Contextual | kinds: title, body, number, timer (italic), rarity, income |
| `Button(variant, size)` | ImageButton (greyscale 9-slice) + UIGradient tint, text on a child label | variants primary, neutral, close, egg, paw, special; press sink from `UIMotion`; outline never changes colour |
| `CloseButton` | `Button("close")` square + X glyph (Text "X" or icon art) | inside the header, 75 % of header |
| `Panel(title, icon, colour)` | 9-slice frame + grid tile body + `Header` + optional footer | opaque |
| `Header` | 9-slice + stripe overlay art, title 55 % height | |
| `StatPlate` | dark plate, `hudPlate` transparency, Text number | HUD |
| `HotbarSlot` | square plate + icon + count Text, selected = primary ring | HUD |
| `Card(rarity)` | dark card, 1 px light edge, picture 65 %, income line, value pill | inventory, shop |
| `Tab`, `Toggle`, `Badge`, `Chip` | Button variants / small plates | replaces 6 local pills |
| `Timer`, `Banner` | Text only, no plate | 267 s8 |

### 3.3 Art (who makes what)
Blender renders (art rule), greyscale, white body + near-black outline + 1 px top highlight, 256 px, slice rects recorded like `ToyboxKit.luau:29`: button, square button, panel frame, header, card, slot, plate, grid tile, header stripes. Icons stay Blender/owner (docs/72). New lines in [77](77-asset-registry.md). The 23 Toybox images stay for the playtest profile until the new set replaces them.

### 3.4 Keeping every screen on it
`tools/verify_ui_kit.py` (new): for every file in an allow-list that only grows, fail on `Color3.fromRGB/fromHex`, `Instance.new("UIStroke"|"UICorner"|"UIGradient")`, `Enum.Font.`, `TextStrokeTransparency`, `UDim.new(0.5, 0)` corners. Non-migrated files carry a per-file count that may only go down (same ratchet idea as `KNOWN_OVER` in `verify_server_module_size.py`). Also: tokens in `UiTokens` must equal 267's table (test), and `verify_menus_cohesion.py` R1 (no dark slate) must be retired when the Panel lands.

### 3.5 Migration order
| # | Screen | Files | Flag |
|---|---|---|---|
| 0 | `UiTokens` + `UiKit` + verifier, native fallback | new shared modules | none (unused until a screen asks) |
| 1 | Run HUD: stat plates, hotbar, timers, banner, right column | `RunHud.luau`, `RunHudRules`, `HudV2.luau` | `RunHudV3Enabled` |
| 2 | Inventory / My Dinos panel (the SaE "Sell Pets" twin) | `DinoIndexPanels`, `IndexTabs`, `DinoIndexZones` | `HudV3InventoryEnabled` (267) |
| 3 | Shop | `ShopScreens`, `ShopCards`, `ShopTiles`, `ShopToybox*` | |
| 4 | Eggs, Fusion, Potions, Settings | `EggsScreen`, `EggsPanels`, `FusionMenu`, `FusionWidgets` | |
| 5 | Toasts, Bootstrap generic `button`/`close`, admin/QA last | `Toasts`, `Bootstrap.client` | |
| 6 | Retire `Theme.decorate`, `ToyboxSkin` re-skin, local factories | | |
Each step: pixel scan of ours vs the reference (267 s10) in the PR.

### 3.6 Risks
| Risk | Mitigation |
|---|---|
| Fixed px strokes look too thick on phone, too thin on 4K | scale stroke tokens by the ScreenGui's UIScale / viewport; or `StrokeSizingMode` scaled (semantics NOT VERIFIED) |
| UIGradient cost on many slots | tint with `ImageColor3` where one colour is enough; gradients only on buttons and headers |
| Module size: `Bootstrap.client.luau` is already at its 70.5 KB ceiling, `HatchSequence` 100 KB | UiKit lives in its own shared module; migrations should shrink files (helpers deleted) |
| Two looks during migration (old + kit) | migrate one whole screen per PR behind its flag |
| Greyscale tint looks flat | 1 px top highlight and outline baked into the art; test one button first (small slice, owner OK) |
| UI Styling not testable offline | keep it out of step 0-5; spike in Studio first |

## 4. Proof sketch (not built; for review only)
```luau
-- Shared/UiTokens (numbers from docs/267)
local T = {}
local hex = Color3.fromHex
T.ink = {panel = hex("191622"), button = hex("1f1a01"), text = hex("070706")}
T.panel, T.card = hex("2d2d36"), hex("25263a")
T.button = {
    primary = {top = hex("6cf520"), bottom = hex("34d333")},
    neutral = {top = hex("a29697"), bottom = hex("7c777d")},
    close   = {top = hex("f86770"), bottom = hex("d41b1d")},
}
T.font = Font.new("rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Bold)
function T.textStroke(size: number): number return math.max(2, math.round(size * 0.10)) end
function T.radius(short: number): number return math.round(short * 0.08) end
T.art = {button = {image = "", slice = Rect.new(24, 20, 232, 88), scale = 0.5}} -- id bound later

-- Shared/UiKit: Button
local function button(variant: string, size: Vector2, text: string): ImageButton
    local c, art = T.button[variant], T.art.button
    local b = Instance.new("ImageButton")
    b.Size, b.BackgroundTransparency, b.AutoButtonColor = UDim2.fromOffset(size.X, size.Y), 1, false
    if art.image ~= "" then -- greyscale Blender 9-slice, tinted below
        b.Image, b.ScaleType, b.SliceCenter, b.SliceScale = art.image, Enum.ScaleType.Slice, art.slice, art.scale
    else -- PLACEHOLDER (docs/72) until the art is bound
        b.BackgroundTransparency, b.BackgroundColor3 = 0, Color3.new(1, 1, 1)
        local s = Instance.new("UIStroke"); s.Color, s.Thickness, s.Parent = T.ink.button, 3, b
        local r = Instance.new("UICorner"); r.CornerRadius, r.Parent = UDim.new(0, T.radius(math.min(size.X, size.Y))), b
    end
    local g = Instance.new("UIGradient") -- tint: white body becomes top->bottom; black outline stays black
    g.Color, g.Rotation, g.Parent = ColorSequence.new(c.top, c.bottom), 90, b
    local label = Instance.new("TextLabel") -- own label: the gradient never touches the text
    label.Size, label.BackgroundTransparency, label.Text = UDim2.fromScale(1, 1), 1, text
    label.FontFace, label.TextColor3, label.TextScaled = T.font, Color3.new(1, 1, 1), true
    local ts = Instance.new("UIStroke"); ts.Color, ts.Thickness, ts.Parent = T.ink.text, T.textStroke(size.Y * 0.55), label
    label.Parent = b
    return b
end
```
Open in the sketch: whether a UIGradient on an ImageButton also tints its child label (it should not: UIGradient applies to its parent only; NOT VERIFIED in Studio).
