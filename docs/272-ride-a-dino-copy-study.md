# 272 Ride a Dino copy study: HUD, menus, shops, pens, signs, boards, weather

**OWNER 2026-12-14** (sent 16 of his own Ride a Dino screenshots): "copy the upgrade pen sign and functionality. copy what the pens look like and how ownership and money per second is shown. copy the leaderboards on the map and what they look like. study the menus like sell dinos, equip best dinos for pens menu, study where the inventory and settings buttons are placed in the native roblox menu and apply it. copy the weather forecast button and menu, and add a weather machine as well. copy the shops, features, single items like money, trails, etc. copy the hud and alingment and the buttons and assets used. the only thing i dont like in ride a dino is the settings menu page. it should fit more the style of the shops. first focus on studying it, isolating the elements, and building a mockup."

This page **replaces every earlier HUD/menu reference** ([267](267-hud-ui-style-sheet.md) s1-s8 and the egg-carry / PS99 picks) wherever they disagree. The shots are third-party, so they stay local: `be-dino-reference-shots/ride-a-dino-owner-2026-12-14/` (01-16), with labelled cut-outs in its `parts/` folder (H1-H8 HUD, M1-M5 map, S1-S5 shop, W1-W3 weather, P1-P6 menus, X1 settings). Never commit them. We copy **layout, behaviour, proportions and colours**; every icon, picture and name is our own (Blender / owner-picked art, docs [72](72-ui-copy-and-asset-standards.md)).

Order of work: (1) this study, (2) the mockup of every screen, built from these parts, owner OK, (3) the kit pieces cut from the approved mockup (the kit v2 image-skin pipeline, PR #835), (4) build, one slice at a time.

## 1. The look in one line
Flat, chunky, toy-like. **Thick black outlines** on every panel, button and card. **White bold rounded text with a thick black stroke.** Panels are a **dark slate body with a faint stud/brick pattern** under a **bright coloured header bar with a diagonal light glare**. Buttons are **saturated flat colour with a lighter top half**. Prices are always on **lime-green bars**. Red square **X** top-right of every header.

## 2. HUD (shot 01, 1893x1003 desktop)
| Piece | Where | Size (share of screen) | Look |
|---|---|---|---|
| H1 inventory + settings | **In Roblox's native top bar**, right of the menu/chat/mic group: a backpack circle, then a gear circle | top bar icon size (about 44 px) | Same dark round chips as Roblox's own buttons. **No inventory or settings button anywhere else on the HUD.** |
| H2 left stack | Left edge, vertically centred (y 31-70 %) | each button 14 % wide x 8.5 % tall, 1 % gap | Wide rectangles, black outline, 2-tone fill with a diagonal glare stripe, big 3D icon left, white stroked label right. Order: Daily Quests (cream `#eebe57`, with a "0/5" dark progress bar), Shop (red `#ec696c`), Index (blue `#86b4ed`), seasonal event (green `#89c99e`). Red round "!" badge top-right when something is new. |
| H3 counters | Bottom-left, 2 rows | plate 12 % wide x 7 % tall | Dark translucent plate (`#4e71a3` over the sky = about 40 % black), icon left (bolt yellow `#ffd019`, cash stack), big white stroked number, **green square "+"** (`#92ee85` rim) outside the plate on the right. |
| H4 hotbar | Bottom-centre | 7 slots, each 4.9 % wide | Empty slots = thin black square outline only, no fill. Filled slot: dino icon + short name. **Q** key badge (white rounded square) on slot 1. |
| H5 timers | Bottom-right on one dark strip | about 27 % wide | Event icon + red timer "3m 03s left" with the event name small under it, a ">" then the next event icon (moon) + "in 2m 29s". Text italic bold. |
| H6 paw | Right edge, centred | 4.4 % square | Orange square (`#ff8974` paw on orange), black outline: opens My Dinos / pen list (P1). |
| H7 pack offer | Top-right corner | about 10 % wide | Round badge art with a yellow "SALE!" ribbon, "EPIC PACK!" + "ONLY (R$) 120" under it. |
| H8 action button | Bottom-right, above the timers | about 10 % circle | Big dark translucent circle with a white ring, action icon inside, **F** key chip under it. |

Mobile: the same pieces, the left stack shrinks to icons + short labels (to be measured from a phone shot; ask the owner for one when we build mobile).

## 3. Menus: one frame for all
| Part | Measure |
|---|---|
| Frame | Black outer outline (~4 px at 1000 px), dark slate body `#353544` with a faint stud pattern, square corners (2-4 px radius). |
| Header | Full-width bar 12-14 % of the panel height, **colour per menu** (Shop sky blue `#39ade5`, Sell Dinos lime `#93e822` to `#54d512`, Weather lavender, Index blue), diagonal white glare stripes on the right half, optional icon at the far left, title white heavy font with black stroke, left-aligned. |
| Close | Red square X (`#e03a3a` area) with black outline, inside the header on the right. |
| Section titles | Centred, uppercase, coloured by section (FEATURED yellow `#ffea44` with "-- --", MONEY green `#00ff14`). |
| Scrollbar | Thin grey bar on the right edge of the body. |

## 4. Shops (shots 04, 05, 10; parts S1-S5)
- **Featured** (S2): one wide offer card on a red/maroon frame: a "New!" green tag, title (yellow, stroked), "Limited Time!", "Ends in 20d 22h" top-right, a row of item pictures with **% chances**, the biggest item on the right with its name tag. Under it a row of **price buttons**: purple gift square + lime price bar with the Robux icon ("2800 / 50 Eggs", "640 / 10 Eggs", ...). The best deal shows a crossed-out old price in red.
- **Single items** (S3/S4): 3 tiles a row on cyan (`#0fc3f7`) cards with a black outline; big item picture, "+$420B CASH" stroked label (green number, white word), and under it the **gift button + lime price bar** (`#6dff00`). Bigger packs follow in a second row of 2 wider tiles.
- **Trail-type items** (S5, the Auras menu): tall cards, **card colour = rarity colour** (silver, lime, cyan, cobalt...), name + "Lvl 1 Common" (rarity word coloured), a cream picture box, the boost line ("x1.5 Stamina", green multiplier), and a lime **Equip** button. Horizontal scroll.
- Be Dino! map: Featured = egg offers (our eggs, % per mutation tier), single items = Coins packs, Food, Luck boosts, trail-type = trails and pen decor. Paid lines stay off by default (flag rules, [115](115-decisions-log.md)).

## 5. Settings (NOT copied as is)
RaD's settings (X1: grey brick rows, orange slider knobs, "-Sound-" titles) is the one page the owner dislikes. **Ours uses the shop frame**: a coloured header like the shop's, sections as coloured section titles (SOUND, DINOS, GRAPHICS, plus our CODES and TELL US! rows), each setting on a **bright card** like the shop tiles, sliders and toggles in lime/white. Rows we need: Music, Effects, Nature/ambient sliders (0-100 %); View others' dinos, View your dinos, Performance mode toggles; Codes; Tell us!.

## 6. Weather (shots 07, 16; W1-W3, M5)
- **HUD button**: the timers strip (H5) is the button; tapping it opens the forecast.
- **Forecast menu**: lavender header with a bell icon, title "WEATHER FORECAST" centred. Rows on dark cards (`#2a2433`): event icon, NAME (coloured caps), zone small under it, one-line description for the current event; right side "in 6m 33s" white + the **mutation it gives** in its colour (FOSSILIZED gold, FROZEN cyan). The current one has a **pink outline** (`#e0566e` area) and a yellow **NOW** pill (`#eebd1c`) and "1m 52s left". Footer card (purple `#3b295f`, lighter outline): the rare event ("NEXT ECLIPSE in 2h 57m", local time on the right).
- **Weather station on the map (M5)**: a big board on posts showing the same list (FORECAST title, rows with NOW at the top), in the world near spawn. Owner: "add a weather machine as well": ours is a machine model with the board on it (Art: Blender), list fed by the same server schedule. The weather schedule itself is Game Loop's ([biome decisions 2026-12-03](115-decisions-log.md)).

## 7. Pens (shots 13, 08; M1, P1)
- **Ownership**: above each pen, floating: the owner's round avatar picture, name in white bold, **"$17.5K/s" in green** under it. Visible from far away. Pens are plain fenced squares with fairy lights; dinos stand inside.
- **Pen list (P1)**, opened from the paw: a compact panel "14/14 Active" + "0 stored", rows on near-black cards: dino picture, name, size word coloured (TINY/BIG/GIANT), **"$135M/s" green**, red **Unequip** button. Under the panel a lime **Equip Best** button. A red ">" tab on the left side collapses the panel.
- **Inventory (P5)**, opened from the native top-bar backpack: a translucent blue-grey panel, tabs on the left as small square icon buttons (Dinos paw, Lassos), title "Dinosaurs" + count, a search box, an x; empty text "Your stored dinosaurs appear here". Our tabs: Dinos, Eggs, Items.

## 8. Signs (shots 14, 15; M2, M3)
- **Upgrade Pen**: a dark navy board (`#171d2b`) on one post, tilted toward the path: "Upgrade Pen" white italic, "Level 7 > Level 8" green (`#30ff00`), a lime price bar "$1T" with a cash icon. A big red **"!"** floats above when the player can afford it. Touch / prompt buys it; the level grows the pen (more slots).
- **Upgrade Machine**: same board, plus the dino name in green, the gain line "+400 > +1K Stamina/s", two prices side by side (lime cash, magenta Robux-gem).
- Be Dino! use: one Upgrade Pen sign per pen (more slots per level, [266](266-crystal-pens-economy.md)), same look for other upgrade stations.

## 9. Leaderboards on the map (shot 12; M4)
Three tall dark boards side by side on stone pillars, each with a 3D prop on top (dumbbell, book, glasses). Header: small yellow "WORLDWIDE / HALL OF FAME", title white caps ("TOP STAMINA", "TOP COLLECTORS", "TOP EARNERS"), subtitle small. Rows on dark green-black (`#142c29`): rank number, avatar, name + @handle, value right in gold/green, rank 1 row tinted gold. Footer: the player's own value ("YOUR PEN $469.1M/s"), refresh timer. Be Dino! boards: Top Earners (money/s), Top Collectors (dino variants), Top Growth or Rarest (owner to pick), using our ranking work.

## 10. Owner asks this page leaves open
- Which three leaderboards (third board).
- A phone screenshot of RaD for the mobile HUD (left stack on phones).
