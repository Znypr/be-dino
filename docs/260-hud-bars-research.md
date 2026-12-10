# 260 HUD bars research: growth, health, top middle, hatch words (BD-1392)

Desk research, 2026-12-10. Research only, no game code. Owner after the playtest: "research where other games would show hp bar, growth bar. do we need a bar or should we use a counter", "the bars are really massive and looks poor". Also seen in the same playtest: a noisy top middle (weather title, biome countdown "Volcano in 3 min", SIZE plate with GIANT/MAX and a health strip, +1/+3 floats) plus HP bars and a "!" over dinos, and hatch chips "Green" / "Plain" a new player does not understand.

Reuses [202](202-ui-standards-from-steal-an-egg-and-ride-a-dino.md) (Steal an Egg, Ride a Dino), [244](244-mobile-benchmark-2026-11-17.md) (phone HUDs of SAE, PS99, GAG, BGSI, SAB), [242](242-full-benchmark-2026-11-16.md), [252](252-genre-benchmark-and-ai-tool-scan-2026-12.md). New this time: video stills of Creatures of Sonaria, Dinosaur Simulator and Ride a Dino (built-in browser, 1 to 3 seeks each, small 500 px frames, so sizes are estimates). Nothing was saved; pictures are described in words only. **Not judged:** motion, sound, phone layouts of the two dino survival games.

## 1. Games, one table each

"% h" = share of the screen height, "% w" = share of the width.

### Ride a Dino (top dino game, 97 % likes, [252](252-genre-benchmark-and-ai-tool-scan-2026-12.md))
What it does: jump onto stampeding dinos, stay on until a pink heart meter fills to catch it, a green stamina meter drains while riding (zero = thrown off), caught dinos earn cash in your pen, cash buys stamina. Sources: https://allthings.how/ride-a-dino-beginner-s-guide-to-stamina-and-the-pet-pen/ , https://bloxodes.com/wiki/ride-a-dino (fan guides).

| Thing | Where | Bar or number | Size | Notes |
| --- | --- | --- | --- | --- |
| HP | none | none | - | No health at all. Failing = thrown off, a free revive offer. |
| Growth / power | bottom-left counter (bolt icon + "7.9K" stamina) | number | about 4 % h | Your power is a currency-like counter, not a bar. |
| Ride meters | near the rider while riding (green stamina, pink heart) | small meters | not measured (not in my frames; guide text) | Only exist **during** a ride. |
| Over a target dino | floating label | words + number | rarity word about 3 % h | "Epic" in purple, name in white, "Required [bolt] 10.3K" in red when you are too weak, a yellow ring on the ground (video PIet23DxjZc t=330). |
| Top middle | one thin line ("You earn ... offline") | text | about 2 % h | Nothing else there (t=150, t=420). |
| Level-ups | big outlined word popups ([202](202-ui-standards-from-steal-an-egg-and-ride-a-dino.md) 4.2) | words | - | Short, then gone. |

### Steal an Egg (closest real title, 924K playing in Oct, [202](202-ui-standards-from-steal-an-egg-and-ride-a-dino.md))
What it does: hold E at a guarded nest until a ring fills, carry the egg home past the safe line while a guardian chases you, hatch it, pets earn cash, cash buys speed, speed opens new zones. Source: https://allthings.how/steal-an-egg-beginner-guide-biomes-speed-and-pets-explained/ (fan guide).

| Thing | Where | Bar or number | Size | Notes |
| --- | --- | --- | --- | --- |
| HP | none | none | - | Getting caught drops the egg; no health. |
| Growth / power | bottom-left counter (shoe icon + speed) | number | about 4-5 % h on phone ([244](244-mobile-benchmark-2026-11-17.md)) | Same idea as Ride a Dino. |
| Steal progress | a ring on the key prompt, at the nest | ring | small | Only while holding E. A red "Drop" button only while carrying. |
| Top middle | the server event line only (icon, one line, timer under it, faint strip) | text | line 2.5 % h, timer 1.7 % h | [244](244-mobile-benchmark-2026-11-17.md) s2.13. |
| Timers | bottom-right, icon + time, no panel | text | small | [202](202-ui-standards-from-steal-an-egg-and-ride-a-dino.md) 4.3. |

### Dinosaur Simulator (classic eat-to-grow dino game)
Video "Growing ZILLA from BABY to ADULT" (https://www.youtube.com/watch?v=uiCjNvhxrNc t=128).

| Thing | Where | Bar or number | Size | Notes |
| --- | --- | --- | --- | --- |
| HP | bottom centre, a 2 x 2 block of thin bars (green, yellow, blue, red) | bar + small number | each bar about 1.5-2 % h, block about 25 % w | Always shown; survival game for older players. |
| Growth | in the same bottom block, a small percent number | number on a bar | tiny | No big growth plate. |
| Top middle | a slim pill (day count, DNA currency) and the area name under it | text | about 3 % h | Two quiet lines, no plates. |
| Other | quest list right, minimap top right, ability hexes bottom left | - | - | Messages ("too heavy to grab") sit top middle as plain text. |

### Creatures of Sonaria (survival creature game, reference in [252](252-genre-benchmark-and-ai-tool-scan-2026-12.md))
Video https://www.youtube.com/watch?v=xCIgZZ8EDuk t=520. Four gauges: HP, stamina, hunger, thirst (https://sportskeeda.com/roblox-news/creatures-sonaria-a-definitive-guide). Growth is "age" 0-100 with stage steps at 33 / 66 / 100 (fan calculator, https://www.game.guide/creatures-of-sonaria-growth-calculator).

| Thing | Where | Bar or number | Size | Notes |
| --- | --- | --- | --- | --- |
| HP and needs | bottom centre, a row of thin coloured bars under the ability icons | bar + number inside | about 1.5 % h each, row about 20 % w | Always shown, slim. |
| Growth | not seen on the HUD in my frame (**unverified**); growth tokens are a menu item | - | - | Stage changes are the visible reward (bigger model, new abilities). |
| Top middle | empty | - | - | Quests right, minimap top right. |

### Pet Simulator 99 and Grow a Garden (pet / collect sims, phone captures in [244](244-mobile-benchmark-2026-11-17.md))

| Thing | PS99 | Grow a Garden |
| --- | --- | --- |
| HP | none for the player | none |
| Growth / level | counters left (currencies); pet power as a number on the pet card | money counter bottom-left; a plant shows a small timer/label over itself |
| Top middle | one quest card | SEEDS / GARDEN / SELL word tabs |
| Hidden until needed | the main nav rail shows only while the pets menu is open | shop windows open from stalls |

### BGSI (from [244](244-mobile-benchmark-2026-11-17.md))
A **height bar at the bottom centre** is the only progress bar on screen; the top middle holds one quest card. Closest match to "eat to grow, show progress".

## 2. What the games agree on

1. **Kid collect games have no player HP bar at all** (Ride a Dino, Steal an Egg, PS99, Grow a Garden). Danger is shown by the thing that hurts you (a guardian, a meter while riding), not by a permanent bar.
2. **The survival dino games that do show HP keep it slim and at the bottom centre** (about 1.5-2 % h per bar), never at the top middle.
3. **Power you spend is a counter; progress to the next step is a bar.** Counters sit bottom-left with an icon. Bars are thin and appear only where progress is the point (BGSI height, Ride a Dino ride meters).
4. **The top middle holds one thing**: an event line or a quest card. Never a stack.
5. **Over other creatures: a name label with the rarity word in its colour**, plus "can I take it?" (Ride a Dino's red "Required" number). No HP bars over idle creatures.
6. **Level-ups are a short big word**, then gone; the creature itself gets bigger.

## 3. Our HUD today (from the code)
- Phone HUD (`src/client/PhoneHud.client.luau`, `src/shared/PhoneHudLayout.luau`): top middle = event banner (93 x 11 units, about 520 x 62 px at 1280 x 720) **plus** the SIZE plate under it (50.5 x 7.5 units, 283 x 42 px; with `GrowthStarEnabled` 64 x 9.5 units, about 358 x 53 px) with the health strip inside, plus a hint line and the "grown" word. Stacked, that is about 20 % of the screen height at the top middle. The references use 2-5 %.
- Over dinos (`src/client/CombatHud.luau`): pooled HP billboards (up to 12, shown out to `FAR_STUDS`) and a 52 px gold "!" bubble over an alert predator.

## 4. Recommendation for Be Dino!

**R1 Growth: keep a bar, but slim, at the bottom centre; no percent number.** Eating to grow is our core loop, so the player should see the bar fill (a counter hides "how close am I"). A bar plus the size word ("BIG") reads like the references; no "MAX", no percent.
- Place: bottom centre, just above LEAP / CHOMP (BGSI, Dinosaur Simulator, Creatures of Sonaria all put progress there).
- Size at 1280 x 720: **240 x 14 px** bar (19 % w, 2 % h), size word left of it at 20 px with outline. Phone (about 412 px tall canvas): **30 % of the width, 12 px tall**, word at the 19 px phone floor. That is about a quarter of today's plate area.
- Level-up: the next size word pops once in the middle ("GIANT!", 1.5 s), the dino grows, the bar restarts empty. No permanent "GIANT / MAX" plate.
- At the top size: the bar hides (nothing left to fill); only the word stays.

**R2 HP: hidden when full, only in danger.**
- Own HP: a thin strip (same width as the growth bar, 6 px desktop / 5 px phone) right under the growth bar, **only while hurt or in a fight**; it fades 3 s after HP is full again. Red under 25 %, with a soft pulse.
- Over other dinos: an HP bar **only on a dino you hit or that hit you in the last 5 s, only if not full, at most 3**, about 60 x 6 px. Idle dinos get nothing.
- The "!" replaces the bar on an alert predator (never both), 36 px instead of 52.

**R3 Top middle: one thing only, the event line.** Weather or biome news as icon + one short line ("Rain is here!"), shown for about 4 s when it starts, then it shrinks to the bottom-right timer chips. "Volcano in 3 min" lives only as a bottom-right timer (icon + "3 min"). +1 / +3 floats rise from the food in the world, never from the top middle. Hint lines move to the world (pointing at the food), not under a plate.

**R4 Hatch screen: one rarity line, not gene words.**
- Show the dino's rarity as **word + colour + stars**: Common 1 star (grey), Uncommon 2 (green), Rare 3 (blue), Epic 4 (purple), Legendary 5 (gold), Mythic 6 (red), colours from the handbook s5.2. Example: "Uncommon" in green with two stars.
- Colour and pattern are shown as **pictures, not words**: a paint dot in the dino's colour and a small pattern swatch. Common genes get no callout at all; a Rare or better gene gets one short tag ("Rare colour!", "Rare spots!") in its tier colour.
- Never show "Plain" (it reads as "boring"); no pattern means no swatch.
- A "NEW!" tag when the species or colour is a first find (ties into the Index).

## 5. Not recommended
- A percent or "12 / 40" growth counter as the main display: numbers are slow for young readers and hide the "almost there" feeling.
- Always-on HP bars over every dino: the references do not do it, and it is the "!" + bars noise the owner saw.
- Hunger / thirst bars (survival games for older players): off-tone for our audience.

## 6. Limits
Frames were small (500 px), so all sizes in section 1 are estimates. Ride a Dino ride meters come from two fan guides, not a frame. Creatures of Sonaria growth display is unverified. No phone captures of the two survival games. One video per game.
