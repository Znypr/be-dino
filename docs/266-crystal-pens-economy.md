# 266 Crystal economy: dinos in pens earn crystals, runs don't (BD-1429)

Written 2026-12-10 by the lead / product owner. Status: **SPEC, OWNER direction, numbers PROVISIONAL.** Builds on the catch loop ([261](261-catch-loop.md)); replaces its slice 4 "home zoo + small crystal trickle" (OWNER D4) with a full economy. Labels as in the handbook ([114](114-handbook.md)): OWNER, LEAD, CODE, PROVISIONAL.

## 1. The owner's idea (OWNER 2026-12-10, his words)
"right now you get them just like you get eggs, from runs, i think simpler would be a crystal economy. similar to ride a dino or steal an egg that have money. so you dont gain crystals from runs, but you can put your dinos into a pen. they earn crystals over time. this should be a way simpler design. if you want to be faster with trails, or other perks. you need crystals, for more crystals you need more or better dinos, for bigger better dinos you need a good base dino to do runs, or eat a lot during a run, during a run you get good dinos, or you passively get eggs, and hope to get lucky."

## 2. The loop in one picture
```
 RUN (eat, grow, catch smaller dinos)  ──>  new / bigger / rarer dinos  ──>  PENS at home earn crystals over time
        ^                                        ^                                   │
        │                              EGGS (nests, passive, luck)                   v
        └──────────── faster trails, growth auras, potions, more pen spots  <──  SHOP (spend crystals)
```
One job per thing (owner rule 2026-12-10, "each ui should have one job"):
- **Runs** give dinos (catches) and growth. Not crystals.
- **Eggs** give dinos by luck. Not crystals.
- **Pens** give crystals. Nothing else.
- **Crystals** buy speed and perks. They don't give dinos directly (except the existing random egg, see s7).

## 3. What changes today (CODE sources of crystals, read 2026-12-10 on main 9093ed8f)
| Source today | Where | New economy |
|---|---|---|
| Run end crystals, 2.5 per egg, cap 300 | `RewardMath.runCrystals`, `ProfileEggs` settlement | **OFF** (0) under the flag |
| Streak bonus after a run | `RunStreakService`, `PlayAgain.crystalsFor` | **OFF** under the flag |
| Friend bonus after a run | `ProfileEggs` `friendBonus` | becomes **+10 % pen income while a friend is in the server** (s5.4) |
| Crystals lying on the map (+3 each) | `ProgressionService.crystalSpawns`, `CrystalPickup` | **OFF**: the map has food only |
| Full-nest overflow, 50 per egg | `Config.NestOverflowCrystals` | **OFF**: the egg waits, "Nests full!" (no hidden income) |
| Goals, Index milestones, codes, gifts | `ObjectiveRules`, `IndexZones`, `ProfileCodes`, `ProfileGifts` | **kept**: one-time rewards, not farming |
Everything above is switched by one flag, `CrystalPensEnabled` (default off; playtest on only after the owner OKs the Studio pictures). Flag off = today's game, byte-identical stored profiles.

## 4. Pens: what the player sees
- **Where:** your home spot in the cave hub (the same HOME the catch loop sends caught dinos to, [261](261-catch-loop.md) slice 4). Each player in the server gets one home plot with a row of pens; your plot shows your name sign.
- **A pen holds one dino.** The dino walks around inside it (cosmetic, server placement, `CaveShowOff` pattern). Above it: a small sign with the dino's name tag (docs/264 style) and its income, "+5 / min".
- **Crystals pile up in the pen** as a small amber crystal heap that grows. Walk over the **collect pad** in front of your plot: every pen's crystals fly to the crystal counter with a soft chime (juice rules, [245](245-juice-pass.md)). One pad for the whole plot, not one per pen.
- **Filling pens:** new players' pens fill themselves with their best dinos (highest income first). "My Dinos" gets a **Put in pen / Take out** button. A dino can be in a pen AND be the one you play: owning it is enough (LEAD: simpler for kids, no "my best dino can't work" trade-off).
- **Start: 4 pens.** More pens are bought with crystals (s6), up to 12.

## 5. How much a dino earns (PROVISIONAL, all in `PenRules`, one table)
### 5.1 Base income per minute by rarity
| Common | Uncommon | Rare | Epic | Legendary | Mythic | Secret |
|---:|---:|---:|---:|---:|---:|---:|
| 1 | 2 | 5 | 12 | 30 | 75 | 150 |
### 5.2 Size word multiplier (the catch-loop words, docs/261 s2.4)
Tiny x0.5, Small x0.75, Normal x1, Big x1.25, Gigantic x1.5, Jurassic x2. So a bigger catch of the same species earns more: "catch bigger" pays.
### 5.3 Traits
Shiny x2. Event mutation x1.5. Fused Gold x1.5 / Emerald x2 / Diamond x3 (one of the three). Multipliers multiply, then round down to a whole number, at least 1.
### 5.4 Server boost
+10 % for each friend in the same server, at most +30 %. Replaces the run-end friend bonus.
### 5.5 Offline
Pens keep earning while you are away, **up to 4 hours** of income (LEAD, PROVISIONAL; D4 said online only for the small trickle, but a main economy needs the "welcome back" moment top games use). On join: "Your dinos earned 1,240 crystals!" at the collect pad. Credited by the server on its own clock, exactly once (stored `penClaimAt`).

### 5.6 Feel check (numbers to aim for, measured in the playtest)
- First shop buy (a Common potion, 20) within about **3 minutes** of the first visit home with a catch. 4 Common Normal dinos = 4 / min.
- First trail (Fern Drift, 100) within about **15 minutes** of play.
- An evening's play (1-2 h) with a few Rare and Epic catches: about 40-60 / min, enough for Violet Pulse (780) in that session.
- Prices stay as they are until the playtest numbers say otherwise (s8 slice 5).

## 6. Spending (the sinks)
Existing shop lines stay: trails (speed), auras (growth), potions, the condition shop, the random egg (150), fast travel. New: **pen spots** 5th 250, 6th 600, 7th 1,200, 8th 2,500, 9th 5,000, 10th 9,000, 11th 15,000, 12th 25,000 (PROVISIONAL). No Robux in this spec: crystal packs stay off sale; any paid pen or income boost is a later owner decision behind its own off flag.

## 7. Questions answered by the lead (owner may overrule)
1. **Collect by walking over a pad, not automatic:** a satisfying moment ("satisfying" vibe word), like the genre's references. Offline income waits on the pad too.
2. **Offline income:** yes, 4 h cap (s5.5).
3. **Pen + play the same dino:** yes (s4).
4. **One-time rewards stay** (goals, Index, codes, gifts); only repeat farming moves to pens.
5. **Random egg for crystals stays:** it's the "hope to get lucky" path the owner named.
6. **Catch cap** (docs/261 slice 7 "Let go"): unchanged; pens make duplicates useful (a second Rare earns too).

## 8. Slices (each its own PR, flag `CrystalPensEnabled`, playtest on after the owner OKs slice 1 pictures)
- **Slice 1, pens earn (the core):** home plot with 4 pens, auto-fill best dinos, income formula s5.1-5.3, crystal heap per pen, one collect pad, fly-to-counter juice. Same flag: run, streak, map and overflow crystals off (s3). Run Complete card shows eggs and catches only. New `src/shared/PenRules.luau`, `src/server/PenService.luau`, additive profile fields `pens` (list of dino identity ids) and `penClaimAt`. **Done when:** a verifier proves income = the table, exactly-once credit across reconnects, flag off = old settlement byte-identical; Studio pictures of a plot with 4 dinos, the heap and a collect; old profiles load.
- **Slice 2, choose:** Put in pen / Take out in My Dinos, income "+5 / min" on each sign and in My Dinos. **Done when:** Studio pictures; phone layout check.
- **Slice 3, more pens:** buy pen spots 5-12 (s6), a "Buy pen" sign on the next empty spot. **Done when:** purchase is exactly-once and refuses without crystals; picture.
- **Slice 4, offline + welcome back:** 4 h cap, the "Your dinos earned N" moment on join. **Done when:** verifier for the cap and clock tricks; picture.
- **Slice 5, balance:** telemetry crystals / min, time to first buy, prices tuned to s5.6. **Done when:** a playtest table meets s5.6 or the gaps become rows.

## 9. Handbook check
- Pillars ([87](87-vision-and-feel-guide.md)): cozy home base (cave hub mood: "relax, shop and show off dinos", handbook s1.1) fits pens; rewarding, never harsh: income never goes down, nothing is lost.
- Food-only progression (handbook s1.1): food grows you; growth lets you catch; catches earn. No fighting needed (OWNER 2026-12-10: no fighting or HP for now).
- Currency colour: crystals are amber/yellow everywhere (handbook s5.3): the heap and the fly-to-counter use the amber crystal art, never the blue-purple cave crystals.
- Kid words: "+5 / min", "Your dinos earned 1,240 crystals!", "Put in pen". No "x1.5" anywhere on screen (copy rules, handbook s2).
- Robux line: looks + convenience only, flags off (handbook s1.1); this spec adds no paid item.
- Profiles: additive fields only; never rewrite stored profiles (CLAUDE.md).
