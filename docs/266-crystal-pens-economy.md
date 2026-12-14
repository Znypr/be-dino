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
**OWNER 2026-12-10: "pens should look like in comparable games like steal an egg."** The reference is a Steal an Egg pen (gameplay frames kept locally, third-party, never committed). It overrides the first version of this section, which had 4 small pens, crystal heaps and a collect pad.
- **One big pen per player.** It is a plain rectangle with a low brown 2-rail wooden fence (posts and two rails). The floor is the normal bright ground: no pads, pedestals or moss beds. It has room enough that the dinos never overlap. The pen kit (fence, sign) is made in Blender (final art rule).
- **Dinos roam freely inside** at their real size, mixed together, using our wander and idle animations (server placement, `CaveShowOff` pattern).
- **A label over each dino** (billboard, [docs/264](264-name-tags-and-modifier-labels.md) style). It has three lines:
  - the rarity word in its rarity colour on top;
  - the name in big white outlined text;
  - the income in green under it, "+5 / min".

  The nearest label is readable; far ones are smaller.
- **Built 2026-12-11 ([BD-1442](kanban/rows/BD-1442.md)):** the server pays once a minute and on arrival through the one exactly-once transaction (`ProfilePens.collectPens`, one store write per player per minute); `client/PenIncomeFx` pops the green "+N" over each dino and shows the welcome line; the pad and heaps are gone.
- **Built 2026-12-11 ([BD-1443](kanban/rows/BD-1443.md)):** pen dinos at real size (ScaleLadder height x size word) walk and idle around their pen on each client (`client/LowPolyAnimator`, cosmetic); `client/PenLabels` shows the label over each dino, full size only in the nearest pen, fading with distance elsewhere.
- **No collect pad: income comes in by itself.** Each dino sends a green "+5" floating up as it earns, and the crystal counter pops (juice rules, [62](62-polish-sfx-goal-juice.md)). Credited by the server on its own clock, exactly once (`penClaimAt`).
- **A sign over the pen** reads "<name>'s pen", the total "+94 / min", and "Earns while you're away (up to 4 h)".
- **Pen spots** = how many dinos fit. Start with 4; buy more with crystals (s6), up to 12. No red "full" line (s6.1 B, LEAD 2026-12-11): when the next spot is affordable a green "More room: N" shows (slice 3).
  **Update 2026-12-14 ([BD-1548](kanban/rows/BD-1548.md), OWNER via PO and his own shots, Ride a Dino shots 13 + 14):** the big wooden name board is replaced by two pieces like the reference. (1) An owner label high over the back fence: round headshot, name in white bold, green crystal rate ("12/min"; the game counts per minute), a house icon. (2) A near-black "Upgrade Pen" sign by the gate: "Level 4 > Level 5" (level = dinos the pen holds) and a price bar with a crystal where the reference has "$": lime + a bobbing red "!" (owner only) when affordable, RED when not (OWNER 2026-12-14, his shot; replaces "never red" for this bar only), gold "MAX" at 12 spots. The E prompt stays only-when-affordable. Plain parts until the owner's sign art.
- **Filling:** new players' pens fill themselves with their best dinos (highest income first). "My Dinos" gets a **Put in pen / Take out** button. A dino can be in the pen AND be the one you play: owning it is enough (LEAD: simpler for kids, no "my best dino can't work" trade-off).
- **Where: the homes room behind the cave hub (OWNER 2026-12-10: "pens should not be on main island").** It is a cave room reached by a tunnel from the hub with a "Pens" sign, with the pens in a row ([BD-1437](kanban/rows/BD-1437.md), Steal-an-Egg style bases). Mocks: `docs/evidence/2026-12-10-crystal-pens/12-14` (option A). The meadow ring on the island (option B, pictures 10-11) is dropped. Code rule: `PenRules.offIsland` refuses any pen box that overlaps the island square (+-420 studs). PenService skips such a spot, and `tools/verify_pens.py` checks every spot. Slice 1's 4 compact plots in the hub are a stand-in until the room is built.
- **Built 2026-12-11 (BD-1437):** `CaveHubLayout.Homes` adds the room (3 ovals behind the Hall of Fame, ceiling 40) and the tunnel from the south-east nook, only when `CrystalPensEnabled` and `CaveHub` are on. The 4 pens sit in a 2x2 with a walkway, built from the Blender kit, under a PENS arch at the tunnel mouth. Checked by `tools/verify_homes_room.py`; pictures `docs/evidence/2026-12-11-homes-room/`.
- **OWNER 2026-12-10: "Yes, room A"** (dressed mock `docs/evidence/2026-12-10-crystal-pens/15-17`), with the lead's 6 notes for the real build:
  1. Grass in the hub's soft cave tone, not neon green.
  2. A warm wood brown fence, as in the reference.
  3. A lighter wood sign board, the name big, "+N / min" in green.
  4. Far labels fade; only the nearest pen's labels show at full size, so they never stack.
  5. One PENS sign at the tunnel; no extra floating label.
  6. A walk animation (at least a bob) before the playtest flag: gliding reads as broken.

  The room sits inside the cave lighting zone with no island weather.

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
Pens keep earning while you are away, **up to 4 hours** of income (LEAD, PROVISIONAL; D4 said online only for the small trickle, but a main economy needs the "welcome back" moment top games use). On join: "Your dinos earned 1,240 crystals!" (no pad: it is credited when you arrive, s4). Credited by the server on its own clock, exactly once (stored `penClaimAt`).

### 5.6 Feel check (numbers to aim for, measured in the playtest)
- First shop buy (a Common potion, 20) within about **3 minutes** of the first visit home with a catch. 4 Common Normal dinos = 4 / min.
- First trail (Fern Drift, 100) within about **15 minutes** of play.
- An evening's play (1-2 h) with a few Rare and Epic catches: about 40-60 / min, enough for Violet Pulse (780) in that session.
- Prices stay as they are until the playtest numbers say otherwise (s8 slice 5).

## 6. Spending (the sinks)
Existing shop lines stay: trails (speed), auras (growth), potions, the condition shop, the random egg (150), fast travel. New: **pen spots** 5th 100, 6th 400 (LEAD 2026-12-11, s6.1 B), 7th 1,200, 8th 2,500, 9th 5,000, 10th 9,000, 11th 15,000, 12th 25,000 (PROVISIONAL). No Robux in this spec: crystal packs stay off sale; any paid pen or income boost is a later owner decision behind its own off flag.

### 6.1 Balance proposal (2026-12-11)
**LEAD 2026-12-11: A and B approved as proposed.** Built: A and B part 1 ([BD-1450](kanban/rows/BD-1450.md)); slice 3 (buy spots, 5th 100 / 6th 400, green "More room: N" and the "More room" E prompt at the gate only when affordable) built in [BD-1469](kanban/rows/BD-1469.md).
Measured in Studio on the playtest build (docs/evidence/2026-12-11-pens-on): a brand-new player's first visit home has the Compy plus 5 Tiny / Small catches, the pen earns **+4 / min**, and the sign says red "Your pen is full!" (6 dinos, 4 spots). The session-1 smoke gives +6-8 / min after the first hatch. At 4 / min the first aura (Meadow Glow, 60) takes 15 min and the first potion (20) 5 min: too slow for s5.6 ("first buy within about 3 minutes").

**A. First buy within 3 minutes: a one-time pen starter gift (recommended).**
- `PenRules.StarterGift = 50` crystals, paid **once per profile** by the first pen transaction that opens the pens, in the same exactly-once UpdateAsync (additive field `penStarterPaid = true`; replays and second servers pay nothing; verify_pens gets the proof). Shown with the welcome line: "Your dinos found 50 crystals!" and the "+50" counter pop.
- Timeline for the measured new player (4 / min): **0 min** 50 crystals, a Common potion (20) at once; **3 min** 62, Meadow Glow (60); **~15 min** Fern Drift (100) as s5.6 aims.
- Why not cheaper first tiers: aura and perk prices are shared with the default line and every existing save (a price drop there changes the old economy too); a gift touches only the pens path and new profiles. Why not a higher Common income: it multiplies every dino forever (Common 1 -> 2 doubles all later numbers).

**B. No scolding on the first visit: the full line waits for a real way out (recommended).**
- Today "Your pen is full!" points at nothing: buying pen spots (slice 3) is not built. Proposal: the sign's small line stays "Earns while you're away (up to 4 h)" until slice 3 exists. With slice 3 the line becomes a friendly call to action, **shown only when the player can afford the next spot**: green "More room: 100 crystals" (never red), and the next empty spot carries a "Buy pen" sign.
- Make the **5th spot 100** (was 250) so it is the second goal of a new player (about 12 min at 4 / min after the gift), then 6th 400 (was 600); 7th+ unchanged (1,200 / 2,500 / 5,000 / 9,000 / 15,000 / 25,000).
- Alternative the lead may prefer: start with **5 spots** (`StartPens = 5`, 6th 250, the rest shifted). Simpler, but the first visit is still full with 6 dinos, so B's "only when affordable" rule is needed either way.

**What it costs to build:** A is a small server change (one constant, one additive field, one line in the welcome text) plus verify_pens mutants; B part 1 is a one-line sign change now; the prices wait for slice 3. Nothing paid, no Robux, default profile unchanged.

## 7. Questions answered by the lead (owner may overrule)
1. **Income comes in by itself** (OWNER 2026-12-10, Steal an Egg reference; this replaces the lead's first pick, a collect pad). The satisfying moment is the green "+N" pops over each dino and the counter pop. Offline income is credited on join (s5.5).
2. **Offline income:** yes, 4 h cap (s5.5).
3. **Pen + play the same dino:** yes (s4).
4. **One-time rewards stay** (goals, Index, codes, gifts); only repeat farming moves to pens.
5. **Random egg for crystals stays:** it's the "hope to get lucky" path the owner named.
6. **Catch cap** (docs/261 slice 7 "Let go"): unchanged; pens make duplicates useful (a second Rare earns too).

## 8. Slices (each its own PR, flag `CrystalPensEnabled`, playtest on after the owner OKs slice 1 pictures)
- **OWNER 2026-12-11: "Yes, turn pens on"** (after the BD-1443 clip). `CrystalPensEnabled` is on in the playtest profile; the default stays off ([docs/115](115-decisions-log.md)).
- **Slice 1b, the reference look (room A picked, s4; rows in order: [BD-1438](kanban/rows/BD-1438.md) Blender kit, BD-1437 the room in the cave lighting zone, BD-1442 income by itself, BD-1443 dino animations and label fade):** one big fenced pen per player at the picked place, dinos roam inside, labels over each dino, income credited by itself with "+N" pops (no pad, no heaps), pen sign, "Your pen is full!". Blender pen kit (BD-1438). **Done when:** Studio pictures side by side with the reference frames; phone camera check; verify_pens still proves exactly-once.
- **Slice 1, pens earn (the core, built first as PR #756; its pad and heaps are replaced by slice 1b):** home plot with 4 pens, auto-fill best dinos, income formula s5.1-5.3, crystal heap per pen, one collect pad, fly-to-counter juice. Same flag: run, streak, map and overflow crystals off (s3). Run Complete card shows eggs and catches only. New `src/shared/PenRules.luau`, `src/server/PenService.luau`, additive profile fields `pens` (list of dino identity ids) and `penClaimAt`. **Done when:** a verifier proves income = the table, exactly-once credit across reconnects, flag off = old settlement byte-identical; Studio pictures of a plot with 4 dinos, the heap and a collect; old profiles load.
- **Slice 2, choose:** Put in pen / Take out in My Dinos, income "+5 / min" on each sign and in My Dinos. **Done when:** Studio pictures; phone layout check.
  - **SPEC for review ([BD-1431](kanban/rows/BD-1431.md), gameplay session 2026-12-13; nothing built before the lead's OK).** Today the pens
    always hold the best earners (`PenRules.best`, re-picked by every pen transaction), so a hand pick would be undone a minute later.
  - **Rule (kid version): auto-fill stays, your choice wins.** A dino you **put in** stays in, even if it earns less. A dino you **take out**
    stays out until you put it back. Every other spot keeps auto-filling with your best earners, so a new catch still starts earning by itself
    and a player who never presses anything sees exactly today.
  - **Stored (ADDITIVE, both lazy, nil = today):** `penPicks` (ids the player put in, in order, at most MaxPens) and `penOut` (ids the player
    took out, at most 200, oldest dropped first). Ids are the same ids `pens` already holds (identity id, or the grouped `c:` id without the
    sidecar). A stale id (dino fused away, let go) is ignored when read and dropped by the next pen write.
  - **Fill rule (pure `PenRules.fill(owned, spots, picks, out)`):** the pens = the picks that still exist (first `spots` of them), then the
    best earners among the rest that are not in `penOut`, until the spots are full. Same ordering as `best` (income, then id) for the rest.
    `penTransaction` and `buyPenSpot` call `fill` instead of `best`; everything else stays (rebase keeps the grown heap, exactly-once clock).
  - **Put in (`ProfileRepository.setPenDino(player, id, true)`):** one lease-checked UpdateAsync on the STORED profile; refused unless the id
    is an owned dino (`not_owned`); removes it from `penOut`, adds it to `penPicks`. When every spot is already a pick: `pen_full` (the UI
    says "Take one out first"; no silent swap of another pick). Otherwise it takes the lowest-earning auto spot.
  - **Take out (`setPenDino(player, id, false)`):** removes it from `penPicks`, adds it to `penOut`; the spot refills with the next best
    (not out). Taking out the last dino is allowed (an empty pen earns 0).
  - **Both:** rebase the heap like a fill (`PenRules.rebase`, no crystals lost or doubled), `admit(player, "penPick")` rate limit (a player
    press), the same flag `CrystalPensEnabled` (no new flag: slice 2 of an already-on system; off = refused, fields ignored). A remote
    `SetPenDino(id: string, inPen: boolean)` shape-checks first (string 1-120, boolean) before any profile read.
  - **Data for the UI (server side here):** `listDinosaurs` rows get `inPen` (true / nil) and `penIncome` (the dino's `PenRules.income`,
    per minute) while the flag is on, so My Dinos can show "In pen" and "+5 / min" without its own maths.
  - **UI request row (UI session, with the build):** My Dinos card button "Put in pen" / "Take out", the "+5 / min" line, the "Take one out
    first" toast for `pen_full`; kid words, no numbers like "x1.5".
  - **Checks (with the build):** `verify_pens.py` grows: fill rule (picks kept even when weaker, out never auto-filled, stale ids ignored,
    no picks = `best` byte for byte), put / take exactly-once (replay, double press, second server), `pen_full`, `not_owned`, flag off, the
    heap is kept across a change; mutants for each; `verify_rollback` / `verify_profile_golden` for the two additive fields.
  - **Open for the lead:** (a) `pen_full` refuses rather than swapping out the weakest pick (kids may expect a swap; refusing is safer and
    one line of UI); (b) 200 cap for `penOut` (enough for any real collection; oldest dropped = that dino may auto-fill again).
  - **LEAD 2026-12-13 ([docs/115](115-decisions-log.md)):** (a) refuse with `pen_full`, kid line "Pen is full! Take one out first."
    (`PenRules.PenFullText`), never a swap; (b) cap 200, the oldest drops, never an error.
  - **Built (BD-1431, server side, 2026-12-13):** `PenRules.fill` / `keepOwned` / `MaxPenOut` / `PenFullText`; `ProfilePens.penState` uses
    `fill`, so `penTransaction` and `buyPenSpot` keep the player's choices; `ProfileRepository.setPenDino(player, id, inPen)` (admit
    `penPick`, one lease-checked UpdateAsync, `pen_full`, `not_owned`, replay = `unchanged` with no write); the RemoteFunction `SetPenDino(id,
    inPen)` in `PenService` (shape check first, answers `{ok, status, text}`, refreshes the owner's pen at once); `listDinosaurs` rows carry
    `inPen` / `penIncome` with the flag (`ProfileRepository.penRows`). One extra rule found while building: a change that would leave the
    grown heap with nothing to earn it back (the pen emptied) pays that heap to the counter in the same write, once (no crystals lost).
    Proof: `tools/verify_pens.py` (fill rule, put / take exactly once, pen_full, not_owned, flag off, out cap, heap kept; 72 mutants).
    NOT verified: Studio, phone, the My Dinos buttons (UI request [BD-1500](kanban/rows/BD-1500.md)). QA steps in the
    [BD-1431](kanban/rows/BD-1431.md) row.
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
