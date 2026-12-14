# 267 HUD and menu style sheet: measured from Steal an Egg and Ride a Dino (BD-1480)

**OWNER 2026-12-13 (HUD reference = Ride a Dino):** "use the other game for hud reference not steal an egg" (pointing at the SaE counters). From then on the HUD reference is **Ride a Dino** (frames 01 and 09 of the owner's local `ride-a-dino` set and its sheet); it replaces Steal an Egg 20 in every side-by-side and in the HUD notes below. The layout stays ("keep this hud, also for mobile"); the HUD pieces take RaD's look: counters on small dark rounded plates (icon + white number) with a green square "+" right of the plate, the timers on the same plates, Shop / Index short wide buttons, the hotbar's dark slots right after the counters (desktop). SaE notes below are kept as history for the panels (s2-s8), not for the HUD.

**OWNER 2026-12-11** (with crops of the Steal an Egg "Sell Pets" panel, the "in 2m 39s" timer and the egg/paw/rift button column): "our hud / ui elements should be closer to these references. disect deeply things like background, padding, outline, font, opacity, edges, shading, colors, etc."

This page is the **rule** for every HUD piece and menu panel behind `RunHudV3Enabled` / `HudV3InventoryEnabled` (and every new one). Every number below was **measured** from the owner's crops (pixel scans; the reference frames are third-party and stay local only, `be-dino-reference-shots/steal-an-egg/20-24`, `ride-a-dino/01`, never committed). Sizes are given as a share of the measured element, so they scale to our canvases. Art: the **shapes are our own 9-slice kit pieces** ([230](230-toybox-ui-kit.md), [72](72-ui-copy-and-asset-standards.md)), with these colours and proportions. No logos, icons or names copied.

Related: run HUD and catch loop [261](261-catch-loop.md), the HUD v2 decision in [115](115-decisions-log.md), mobile layout [244](244-mobile-benchmark-2026-11-17.md), handbook UI floors [114](114-handbook.md) s13.

## 1. The look in one line
Bright, flat, toy-like: **thick near-black outlines on everything**, a **vertical 2-tone gradient** (lighter top, darker bottom) inside every button, **white bold text with a thick dark outline**, and **dark slate panels with a faint grid texture**. No soft shadows, no glow, no glass blur, no rounded "pill" bubbles.

## 2. Outline (the most important rule)
| Element | Outline |
|---|---|
| Panel (whole window) | 3 px near-black `#191622` (about 0.7 % of panel height), corners square with a ~4 px radius |
| Header bar | its own 2 px dark line `#2b1f25` top and bottom, inside the panel outline |
| Buttons (all) | 2-3 px near-black brown `#1f1a01` / `#332a00`, then a 1 px darker inner ring of the button's own colour |
| Cards | 1 px light grey `#5e5e5e` edge on a dark card (the only light outline: cards sit *in* the dark panel) |
| Text | 2-3 px dark `#070706` UIStroke on white text (Thickness about 9-12 % of the text height), LineJoin Round |
| Icons | the same 2 px dark outline as buttons (drawn in the art) |

**Rule:** if it is a button, a panel, a header or an icon, it has a dark outline. Ours today often has none or a thin light one: that is the main "cheap" tell.

### HUD icons: one outline
**OWNER 2026-12-13** (the right column): "eggs outline is differnt from dino outline. really incohesive. bad". Measured before: the egg (`egg-green-v1`) had a thin dark edge of **1.0-1.4 %** of its canvas with a light rim inside, the dino (`dinos.png`) a thick dark edge of **1.4-2.2 %** (it also filled 98 % of its canvas against the egg's 88 %). Every HUD icon now comes out of ONE Blender scene, `tools/blender/build_hud_icons.py` (scene `tools/blender/hud_icons.blend`), with these numbers:

| | Rule |
|---|---|
| Canvas | **512 x 512 px** RGBA, transparent; orthographic camera, scale 2.6 world units |
| Outline | ONE flat unlit plate behind the silhouette, colour **`#10100B`** (`UiTokens.Outline.icon`), **30 px at 512 = 5.9 % of the canvas** (about 2 px at phone size), round joins, never scaled with the symbol |
| Inner edge | none: no light rim, no second line |
| Padding | the outlined silhouette's longer side = **88 %** of the canvas, centred (6 % free on each side) |
| Light | one rig for all: crisp warm key 3.0 from the **top-left** (tight specular highlight there), cool fill 0.4, strong warm rim 2.4 from behind **lower-right**, low ambient 0.28 so the lower-right side is in real shade |
| Shading | real 3D volume (round parts are ellipsoids, spots are low domes), glossy coated plastic, colour darkened toward the silhouette (painted edge shade), ambient occlusion where parts meet. Never flat: the flat v1 was rejected by the lead review on 2026-12-13 ("reads as clipart"). The richness bar is the old painted DINOS icon |
| On the button | the icon at **76 %** of the square (`HudV3.placePaw`) |

Set today (shaded v2): `hud-egg-v2.png` (the green-spotted egg, bigger spots than the shop egg so it holds at 36 px) and `hud-paw-v2.png` (BD-1484: our own three-toed dino paw, green with cream claws; a cream variant was rejected because claws and toes merged on the orange square). New HUD icons are added as one more builder in that script, never as a separate render. Gate: `python tools/hud_icon_gate.py --out <png> [--row EGG,PAW ...] [--ref <local SaE frame>]` prints each icon's measured dark edge and fill and draws the rows (old painted first) on the kit egg/paw squares at phone size and 4x; `--ref` pastes a local-only reference crop beside it (never commit that picture). Evidence: `docs/evidence/2026-12-13-hud-icons/gate-v2-64px.png` (old / flat v1 / shaded v2).

## 3. Colours (measured)
**Panel**
- Body background `#2d2d36` to `#25263a` (dark slate, a touch of blue), **fully opaque**, with a faint grid/checker texture about 6 % lighter (`#3f4054`), squares about 1/12 of the panel width.
- Header gradient lime: top `#c1d45c` / `#8cf42d`, bright mid `#7ffa11`, with **2-3 diagonal lighter stripes** (`#bbed4c` to `#5cff4f`) running across it. Header = **13 % of the panel height**.
- Footer bar `#353736` with a 1 px light top edge `#8c8e8d`, about 12 % of the panel height.

**Buttons** (vertical gradient, top lighter about +15 % value, bottom darker)
| Role | Top | Bottom | Used for |
|---|---|---|---|
| Close X | `#f86770` | `#d41b1d` | red square, white X with dark outline, top-right of the header, inset 1 header-outline from the edge |
| Primary / selected | `#6cf520` | `#34d333` (outline `#0a5e13`) | Value (selected), Select All, Buy with crystals |
| Neutral / unselected | `#a29697` | `#7c777d` | Weight (unselected), Sell (disabled look) |
| Egg | `#fc525b` | `#db272a` | right column |
| Paw (inventory) | `#f4b77c` | `#e1782a` | right column |
| Purple (special) | `#bf95e5` | `#a578e0` | right column 3rd button |
| Paid (Robux) | pink `#e64ad2` family | | only where a paid line is ON (today: never) |

**Money / income green** `#34bc2e` to `#58cd47` on a dark green pill `#122b11`. Income text "+N/min" green with a dark outline.

## 4. Font
- One heavy rounded display face for everything: **Fredoka One** (`Enum.Font.FredokaOne`) at bold weight. Titles, numbers, buttons, timers: same face.
- **White fill + dark stroke** everywhere (section 2). Coloured fill only for rarity words (rarity colour + dark stroke) and income (green + dark stroke).
- Titles: about **55 % of the header height**, left-aligned after an icon. Numbers on the HUD: about 70 % of their plate height (HUD v2 already does this).
- Timers and HUD numbers can be **italic** (the timer "in 2m 39s" and SaE money are italic). Panel text is upright.

## 5. Padding and spacing (as a share of the element)
- Panel inner padding: about **3.5 %** of the panel width on all sides.
- Header: icon starts at 3 % from the left; the title follows after half an icon width; the close X is square, **75 % of the header height**.
- Left sort column: **22 %** of the body width; its buttons fill the column width minus padding, about 9 % of the body height each, **gap = 25 % of a button height**.
- Card grid: 4 columns on desktop; **gap = 6 %** of a card width; card ratio about 1 : 1.05; picture fills the top 65 %; the green income line then a dark value pill at the bottom; weight in small grey text at the top-left.
- Right button column: buttons are **square**, about 6.5 % of the screen height on desktop (42 px at 650 px); **gap = 1/3 of a button**; flush to the right edge with a gap of half a button.

## 6. Opacity and depth
- Panels, buttons and cards are **100 % opaque**. The only see-through things: the HUD stat plates and empty hotbar slots (dark, 0.25 transparency, HUD v2), and nothing else.
- **No drop shadows, no blur, no glow.** Depth comes from the outline plus the 2-tone gradient only.
- A thin inner highlight (1 px, about +20 % value) along the top edge of buttons is fine; that is the "toy plastic" shine.

## 7. Edges and shapes
- Rectangles with a small corner radius (about 8 % of the short side; **not** pills, **not** big rounded tiles).
- The header is a separate bar on top of the body (not a tab), the same width as the panel.
- The close X sits inside the header, not floating outside the panel.

## 8. HUD pieces without a background
- **Timers** (bottom right): **no plate at all**. An icon + white bold italic outlined text straight on the game view.
- **Big banner text** (top centre): the same, no plate.
- Everything that is a *button* gets the outlined gradient square; everything that is *information* is either outlined text on the view or a dark see-through plate (stats, hotbar).

## 9. What to change in ours (check list for BD-1479 and every panel)
1. Add the dark outline to every button, panel, header and icon.
2. Replace flat fills with the 2-tone vertical gradient (UIGradient top to bottom, the colours above).
3. Panel body: opaque slate `#2d2d36` with the faint grid texture (a tiled 9-slice art piece, Blender/owner-made per the art rule; a plain colour until it exists).
4. Header bar: lime gradient with diagonal stripes for the Dinos/inventory panel. Other panels get their own colour on the same recipe (Shop = blue, Index = purple, Settings = grey).
5. Text: Fredoka One, white, dark stroke about 10 % of the height, everywhere.
6. Timers and banners: no plate.
7. Right column: SaE squares (red egg, orange paw), 1/3-button gaps.
8. Measure ours with the same pixel scan and put the numbers next to these in the PR (side-by-side plus a table: outline px, gradient top/bottom, text stroke, padding %).

## 10. How these numbers were taken
A small pixel sampler scanned rows and columns through each crop and logged every colour change (edges = outline widths, flat runs = fills, top-to-bottom runs = gradients). Re-run it on our own screenshots to compare: the same scan on both is the gate.

## 11. HUD layout gate (BD-1489, QA, owner 2026-12-13)
Owner 2026-12-13 about the phone HUD (Music + gear top-middle, a floating Codes chip, the goal pill mid-screen, counters top-left): "in the future bad huds like this should fail, because it should be obvious that this is a no go in a relaseased game." The rules live in `tools/verify_hud_layout.py`, not in a builder's judgment.

| Rule | A HUD fails when |
|---|---|
| R1 no floating | a piece is not within the edge margin (3 % of the width + 16 px phone / 8 px desktop safe area) of a side edge, not in a corner, and not part of a stack that grows from one (a side stack grows vertically on the same edge, a corner row horizontally, a "+" sits beside its counter). Only the hotbar (bottom centre), the banner (top centre), toasts and open modals may be in the middle. |
| R2 zones | counters (stats and their "+") are not bottom-left; Shop / Index / Music / gear are not one left-edge stack (in a run the gear may close the right column); egg / paw / run squares are not a right-edge column; timers are not at the right edge, bottom (phone: directly above the jump button); on a phone the counters may also stand right on top of the thumbstick (BD-1486, LEAD 2026-12-13); Codes / Tell us / the test chip are not in a top corner; the goal pill is not at the right edge. |
| R3 no overlap | two pieces overlap, or a piece covers Roblox's top-left buttons, the thumbstick zone or the jump button. |
| R4 alignment | the pieces of one stack do not share their left (right) edge within 2 px, or their gaps differ by more than 2 px. |
| R5 tap size | a phone button's tap area is under 44 x 44 px. |
| R6 left column | on a phone the left column reaches past 1/5 of the width. |
| R7 visibility | a piece is visible that is not ALWAYS ON in the "HUD element purposes" table (a CONTEXTUAL piece only with its trigger, `--context`), or has no role. |

**Roles.** A piece's role is its `HudRole` attribute, else its PhoneHud `Destination`, else its name (map in the tool). A visible piece without a role fails R7: new HUD pieces set `HudRole`. R7 reads the "HUD element purposes" table in this doc (columns `Role` with the role id in backticks and `Shown` starting with ALWAYS ON or CONTEXTUAL: trigger); until that table exists every live run reports R7.

**How to run it (every UI / HUD PR, both sizes, docs/254 s4).**
1. Build the playtest place, open it in your own hidden Studio (`tools/monitor4.py launch studio <file> --hidden`).
2. Device Simulator by API (Edit datamodel): `StudioDeviceSimulatorService:CreateDeviceAsync({Name = "QA Phone 667", Width = 667, Height = 375, PixelDensity = 326})` and `{Name = "QA Desktop 1280", Width = 1280, Height = 720, PixelDensity = 96, DeviceForm = Enum.DeviceForm.Desktop}`, then `SetDeviceAsync(name)` and `SetScalingModeAsync(Enum.DeviceSimulatorScalingMode.ActualResolution)`.
3. Play, reach the idle hub and a run, and paste `tools/studio/dump_hud_layout.luau` into `execute_luau` (Client). Save each JSON string as `build/qa-<date>/hud-<w>x<h>-<state>.json`.
4. `python tools/verify_hud_layout.py <dumps...> [--context goal]`: it must print PASS for the hub and the run at 667x375 and 1280x720. Paste the output in the PR.

**Offline twin (CI).** `python tools/verify_hud_layout.py --offline --runner <luau> --baseline tools/hud_layout_baseline.json` checks R1-R6 on HudV3Rules' own rects (phone 667 and desktop 1280, hub and run). The baseline holds the failures of the HUD on 2026-12-13; any NEW failure fails CI. A UI fix that clears a failure removes its line from the baseline. The twin only knows the pieces HudV3Rules places (not Codes from GiftsPanel, the goal pill, banners or real visibility), so the live run stays required.

## 12. HUD element purposes
One job per piece (owner 2026-12-10). R7 reads this table: only ALWAYS ON pieces may show without their trigger; a CONTEXTUAL piece shows only while its trigger is on (`--context <word>`); anything else lives in a menu, not on the HUD. Owner 2026-12-13 ("keep this hud, also for mobile", on the 1280 hub picture of #833): the phone has the desktop's layout scaled down, only shrunk for 44 px taps. Owner 2026-12-14: "codes and tell us should be hidden inside the settings menu or so, not on the main screen": they are Settings rows on both sizes, and the top-right holds only Roblox's buttons (and a short phone's gear). The same day the owner approved the ChatGPT "UI Mock Sheet" (panels A-F) as the look target for the HUD and the menus. Owner 2026-12-13 on the PAW button: "remove the q, not needed here": no key hint on EGG or PAW (the Q key still works).

| Role | Purpose | Shown |
|---|---|---|
| `shop` | open the shop (the main spend loop) | ALWAYS ON (the hub, left edge at mid-height; RaD's short wide button, icon + word) |
| `index` | open the Dinos / Index menu (collection, the red "!" for new finds) | ALWAYS ON (the hub, under Shop) |
| `music` | Music on / off (a small switch under Index) | ALWAYS ON (the hub; a phone too short for the row: the Music row in Settings, BD-1391) |
| `gear` | open Settings (sound, look, controls, help) | ALWAYS ON (under Music; a short phone: alone in the top-right corner, right on top of EGG / PAW, so the timers fit above the jump button) |
| `stat` | size and crystals, the two numbers a player chases | ALWAYS ON (bottom-left, each on a dark plate, Ride a Dino; a phone: the same plates right on top of the thumbstick, in a run too, the carried-eggs row on top) |
| `plus` | the green square "+" right of its plate: get more of it | ALWAYS ON (with its counter) |
| `egg` | open the eggs to hatch | ALWAYS ON (the right column; no key hint) |
| `paw` | open your dinos (Q on a desktop, no hint drawn) | ALWAYS ON (the right column; no key hint) |
| `hotbar` | ride one of your top five dinos (1-5) | ALWAYS ON (the hub, bottom; a desktop: right after the counters) |
| `timers` | the biome / weather change countdown | ALWAYS ON (bottom right on dark plates like the counters, above the jump button on a phone) |
| `goalPill` | the next goal and its reward | CONTEXTUAL: goal (an active goal) |
| `banner` | an event announcement | CONTEXTUAL: event |
| `potions` | the running potion timers | CONTEXTUAL: potion (a potion is running) |
| `home` | end the run and go home | CONTEXTUAL: run |
| `fusion` | the fusion station's open button | CONTEXTUAL: fusion (near the station) |
| `quests` | open the Quests window (daily quests, n/5 bar, "!" while one can be claimed) | ALWAYS ON (QuestsV2Enabled; the hub: top of the left stack, Shop's size, right above Shop; QA 2026-12-14) |
| `testChip` | "Test game: not saved", so a playtester knows progress is not kept | ALWAYS ON (test builds only; top-left on both sizes, right after Shop only on Studio's 297 px phone canvas, where Shop must start at the top) |
| `admin` | the admin panel (test tools) | CONTEXTUAL: admin (admins only, test builds; right of the test chip, top-left) |
| `codes` | redeem a code, the group chest | never on the HUD (Settings: the Codes row, between runs only, a run closes the panel; owner 2026-12-14, BD-1521) |
| `tellUs` | send playtest feedback | never on the HUD (Settings: the Tell us! row, at home and in a run, once the first run ended; owner 2026-12-14, BD-1521) |

`python tools/verify_hud_layout.py --selftest`: a good phone HUD passes and 18 mutants (Music beside Shop, Codes top-middle, goal pill mid-screen, counters top-left, overlaps, a shrunk button, a wide left column, an unknown piece, a contextual piece without its trigger, the table parser) all fail.
