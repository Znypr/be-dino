# 261 Catch loop: hunt wild dinos, catch the smaller ones, bring them home (owner pick 2026-12-10)

Written 2026-12-10. **Status: spec only, nothing built.** No game code, no Studio, no profile change; the default build is unchanged.
Built since: slice 1 ([BD-1395](kanban/rows/BD-1395.md), `WildCatchEnabled`); slice 2 ([BD-1421](kanban/rows/BD-1421.md), `WildRareSpawnsEnabled`, `Shared/WildRareRules`, `tools/verify_wild_rare.py`;
LEAD picks inside it: one announced dino alive at a time (a second announced roll becomes Epic), the number band beats the "Epic and up at
least Normal" minimum word, Common shows no rarity line on the tag, the run-away is a plain removal (no fade yet), no QA force switch yet);
slice 3 ([BD-1448](kanban/rows/BD-1448.md), `WildCatchEquipSizeEnabled`, `tools/verify_wild_equip.py`, see the Slice 3 paragraph for what changed);
slice 5a ([BD-1465](kanban/rows/BD-1465.md), `WildCatchTraitsEnabled`, `tools/verify_wild_traits.py`, see the Slice 5a paragraph).
**Next layer (OWNER 2026-12-14):** stamina, cargo and depth rings turn trips into a bank-or-push-deeper choice: [273](273-run-loop-stamina-cargo-depth.md).
Labels as in the handbook: **OWNER** (owner said it), **LEAD** (lead/designer proposal, owner may overrule), **CODE** (what the source does
today), **PROVISIONAL** (number not final).

**OWNER 2026-12-10 (new core loop, replaces "walk around and eat"):** "main problem: it feels senseless, I don't have a job, I just walk
around and hope to find food, no clear objective." He compared Ride a Dino (hunt rare dinos, get a good one, reset) and Steal an Egg (walk
in a line, grab a rare egg, run back) and picked the rare-dino hunt with a twist: "you can grab any dino if you are bigger, and get them.
They have attributes like small, tiny, big, gigantic, jurassic for sizes, then shiny etc, gold, diamond, ember for more. So you can either
eat more food, become bigger, then go for bigger dinos, then use them in the next run to start going for bigger dinos faster. Or do smaller
runs and smaller increments. People focus on finding dinos instead; food is secondary, similar to what the treadmill does to increase speed."

**OWNER addition 2026-12-10:** wild dinos have RARITIES like Steal an Egg (Common ... Legendary, Mythic, Secret); rare spawns are announced
to the whole server in chat ("Secret Honey T-Rex has spawned!"), players compete, the first to catch it gets it (one catch per spawn,
the server decides).

Words: in this doc a **catch** is a caught WILD DINO. Today (CODE, AGENTS.md) "catches" means run eggs (`CatchScore`). To keep the two
apart every new name is `WildCatch...` and the player sees **DINOS**, never "catches" (section 5.6).

## 1. The loop in 5 lines

1. **Spawn as your equipped dino** with its SIZE NUMBER = species base number x its size word (a new player's Normal Compy is **65**).
2. **Spot wild dinos**: each wears a tag over its head: size word + number (green = you can catch it, red = it can catch you) and its rarity and traits. An edge arrow points to the nearest green one.
3. **Catch any dino whose shown number is smaller than yours by bumping it** (owner 2026-12-10: 87 catches 86; it flees for 3 s, then tires): soft pop, toast "Caught a Small Raptor!", the DINOS count goes up (carry up to 5).
4. **Bring the run HOME** (the existing Home button / cave gate) to keep what you carry; being defeated drops the carried dinos on the spot for 30 s for anyone to grab (OWNER D1, section 7).
5. **Equip your biggest catch** in My Dinos: the next run starts at its number, so bigger dinos are in reach at once. Food grows your number inside the run.

Run length target **1 to 3 minutes** (one trip). What closes the loop: the carry limit (5, PROVISIONAL) plus the HOME payoff; telemetry
(`RunTelemetry`, flag already in the playtest profile) measures it in slice 7.

## 2. Size numbers and size words (tags)

**OWNER D2 2026-12-10 (changed from the first draft's "word decides"):** "they all have numbers like in Ride a Dino, but the sizes just
multiply the base species: tiny makes it like 50% the size, small like 70%, big like 120% etc." So every species has a BASE SIZE NUMBER,
the size word is a MULTIPLIER, and the NUMBER decides who can catch whom. A Big Compy may or may not catch a Small T-Rex: the numbers say.

### 2.1 Base size number per species

Derived from the existing size rule (CODE, ScaleLadder `Sizing`: height target 6.6 studs at tier 1, x1.1 per unlock tier, the T-Rex king one
step above tier 5), as **10 x the target height, rounded to the nearest 5** so kids see friendly whole numbers like Ride a Dino's:

| Unlock tier (`Config.SpeciesRarities`) | Target height (studs) | **Base number** | Species |
|---|---:|---:|---|
| 1 Common | 6.60 | **65** | Compy, Raptor, Gallimimus, Microraptor, Dimorphodon (and every secret species, tier 1 for size) |
| 2 Uncommon | 7.26 | **75** | Archaeopteryx, Stegosaurus, Parasaurolophus, Pachycephalosaurus, Pteranodon |
| 3 Rare | 7.99 | **80** | Triceratops, Brachiosaurus, Baryonyx, Ichthyosaurus, Plesiosaurus |
| 4 Epic | 8.78 | **90** | Ankylosaurus, Elasmosaurus, Quetzalcoatlus, Therizinosaurus |
| 5 Legendary | 9.66 | **95** | Spinosaurus, Mosasaurus |
| King ([BD-992](kanban/rows/BD-0992.md)) | 10.63 | **105** | T-Rex (still the biggest base, owner "T-Rex must be the biggest") |

One table in code (`WildCatchRules.BaseNumber`, derived from `ScaleLadder.Sizing` + the tier, checked by the verifier so it never drifts).
Fly, Water and Armored species use the same tier number (their bodies are already sized by bulk to the same tier level, [BD-232](kanban/rows/BD-0232.md)).

### 2.2 Size words are multipliers

| Word | Multiplier | Compy (65) | Triceratops (80) | T-Rex (105) |
|---|---:|---:|---:|---:|
| **Tiny** | x0.5 (OWNER) | 33 | 40 | 53 |
| **Small** | x0.7 (OWNER) | 46 | 56 | 74 |
| **Normal** | x1.0 (OWNER, new word) | 65 | 80 | 105 |
| **Big** | x1.2 (OWNER) | 78 | 96 | 126 |
| **Gigantic** | x1.5 (PROVISIONAL, owner said "etc") | 98 | 120 | 158 |
| **Jurassic** | x2.0 (PROVISIONAL) | 130 | 160 | 210 |

- **SIZE NUMBER = base x word multiplier x in-run growth**, shown rounded to a whole number. Wild dinos do not grow, so their number is
  fixed; yours grows with food (section 4).
- In-run growth is the existing curve `HubScaleRules.growthScale(g) = min(4, sqrt(1 + g / 50))` (CODE) with `GrowthPerFood = 0.1`:
  about **330 food = x1.29** (Compy 65 -> 84), about 650 food (a normal 5-minute run, ScaleLadder stage "run") = x1.52.
- **Body follows the number:** drawn scale = word multiplier x growth scale on top of the species' own measured model (ScaleLadder rows,
  unchanged). So the body and the number always grow together, and at the same word the T-Rex is still the biggest. A Jurassic T-Rex is
  10.63 x 2 = 21.3 studs, below today's largest drawn size (Compy x4 x BIG 1.2 = 31.7 studs), so [docs/139](139-giant-dino-vegetation-scale.md) vegetation scale and the camera
  rules already cover it.
- The existing BIG trait (x1.2) is exactly the Big word: hatched BIG copies are Big; wild dinos never roll BIG (the word replaces it).

### 2.3 What "bigger than" means

- **OWNER 2026-12-10 ("not 10 % just bigger, could be 1 size bigger ... kids might see 80, they are 87 and cant hunt it, doesnt make
  sense"): you can catch a wild dino when YOUR shown whole number is bigger than ITS shown whole number** (87 catches 86; equal cannot,
  a soft bump and "Same size!"). Both numbers are the displayed, rounded ones (`WildCatchRules.display`, same as the tag), so what the kid
  reads is what the rule does. No margin: the old x1.1 is gone from the catch rule (predation keeps `Config.PredationScoreMultiplier`
  unchanged, it is a separate rule).
- The "under half is grey, gives nothing" anti-snowball rule (slice 3) is dropped; no grey tier. Big players hunt big dinos by choice.
- Species, class, traits and rarity never change the rule: only the two numbers.
- Example: Big Compy 78 vs Small T-Rex 74: green, catch. 87 vs 87: white, no catch. 80 vs 87: red from the 80 side, green from the 87 side.
- **Tag colour** (from your point of view, recomputed on the client whenever your number changes): green = its number is smaller than
  yours, red = bigger, white = equal.
  The tag shows the word and the number ("Small 74"). Tags show only within 60 studs or on catchable dinos (gap 12). Colours from
  handbook s5 (UITheme), text >= 14 px.

### 2.4 How a wild dino's word is rolled

Per spawn, server side, seeded like NpcPredatorRules (deterministic in tests):
1. Rarity (section 3.1), then species from that rarity tier (`Config.SpeciesRarities`), then **word from the biome table**:

| Biome (`BiomeMap.Order`) | Tiny | Small | Normal | Big | Gigantic | Jurassic |
|---|---:|---:|---:|---:|---:|---:|
| meadow (start, harmless only) | 45 | 45 | 10 | 0 | 0 | 0 |
| fern | 20 | 35 | 30 | 12 | 3 | 0 |
| conifer, marsh | 10 | 25 | 35 | 20 | 9 | 1 |
| badlands | 0 | 15 | 30 | 30 | 20 | 5 |
| volcanic | 0 | 0 | 25 | 35 | 28 | 12 |

2. **Rarer = bigger:** rarer species already have bigger base numbers (2.1); on top, Rare and up are at least Small and Epic and up at
   least Normal (re-roll inside the biome row, else take the minimum). All weights PROVISIONAL.
3. Tiny, Small and Normal dinos may spawn inside the start meadow (NpcPredatorRules keeps predators out of it with `SafeRadius = 80`;
   catchable dinos are harmless there because they never bite, section 5.1). A new Normal Compy (65) can catch Small tier-1 dinos (46)
   and Tiny tier-1 to tier-3 dinos (33 to 40), so a new player finds a catch within seconds of spawning.

### 2.5 Start number of an equipped dino

- A caught dino stores its word (additive field `sizeTag`, section 5.4) and starts the next run at base x that word.
- Dinos without a word (every hatched, fused, starter or bought dino; all stored dinos today): **Normal**, or **Big** when the copy has
  the existing BIG trait (`BigScaleMultiplier = 1.2`, CODE). Nothing stored is rewritten; the word is derived on read. So today's dinos
  keep exactly today's size.

## 3. Rarity and trait tags

### 3.1 Rarity per spawn (owner addition 2026-12-10)

Names and colours are the existing rarity table (`Theme.RarityColors`: Common, Uncommon, Rare, Epic, Legendary, Mythic); Secret reuses
the secret-species look ([docs/149](149-secret-species.md)). Weights per spawn, PROVISIONAL, flatter than the [docs/88](88-exponential-rarity.md) hatch ladder because a spawn is seen, not owned:

| Rarity | Weight % | Species pool | Announced | Approx. one per ... (about 20 spawns a minute on a full server) |
|---|---:|---|---|---|
| Common | 70 | tier 1 species | no | - |
| Uncommon | 20 | tier 2 | no | - |
| Rare | 7 | tier 3 | no (tag only) | - |
| Epic | 2.3 | tier 4 | no; local sparkle + beam for players within 120 studs | 2 min |
| Legendary | 0.6 | tier 5 | **yes, chat line + beam for everyone** | 8 min |
| Mythic | 0.08 | tier 5 with a Mythic colour (ProgressionConfig colours `red`, `black`) | yes | 1 h |
| Secret | 0.02 | a secret species (SecretSpeciesConfig, only while `SecretSpeciesEnabled`, else counts as Common) | yes | 4 h |

**What rarity adds on top of size and traits:** which species can appear (so the Index fills by hunting), the tag colour, the minimum
word (2.4), and for Legendary and up the server announcement, the beam and the race. Rarity never changes the catch rule and gives no stat.

### 3.2 Announced spawns (Legendary, Mythic, Secret)

- **Chat line**, reusing the [BD-1227](kanban/rows/BD-1227.md) rare-hatch news path (`RareHatchService` decides on the server, client `HatchNewsChat` posts one
  TextChatService system line; `RareHatch.GlobalMax = 4` per 10 s server cap reused): "**Legendary Red T-Rex has spawned!**" (rarity word,
  colour name, species name). LEAD: unlike hatch news ([docs/115](115-decisions-log.md) SS9 hides a secret's name), a secret SPAWN names the species, as in
  the owner's own example, because players need to know what to look for. Second line when it is caught: "**Sam caught the Legendary T-Rex!**".
- **World marker**: a soft vertical beam in the rarity colour over the dino, visible from anywhere, plus a small arrow at the screen edge
  (reuse the glow-guide arrow, [BD-396](kanban/rows/BD-0396.md)). Calm: no flashing, Reduce Motion = static beam.
- **Despawn**: 3 minutes (PROVISIONAL `WildRareLifetime = 180`); the dino fades out like a defeated NPC (`FadeSeconds`, CODE) and one quiet line
  "The Legendary T-Rex ran away!".
- **First to catch wins, ties impossible**: catches are decided only in the server catch step; each spawn record has a `claimedBy` field
  set once inside that single-threaded step; the first player whose touch the step sees gets it, every later touch in the same step is
  refused ("Too slow!"). The client never reports a catch, it only shows what the server says.
- **Fairness (no camping):** an announced dino spawns at a random valid biome point (NpcPredatorRules.spawnPointOk) at least
  `SpawnMinPlayerDistance = 90` studs from every player, never in the start meadow; its word is picked so its number lands between
  half and 0.9 x the median player number in the run (so most of them CAN catch it); the number rule still applies, so its shown number must be
  smaller than yours (owner 2026-12-10).
  A player who caught an announced dino gets no beam for the next announced one for 5 minutes (PROVISIONAL), so one big player cannot
  take them all.

### 3.3 Trait tags (from existing systems)

Rolled per spawn, independent of rarity, shown as a small second tag line (icon + word):

| Trait | Existing system (CODE) | What it does when you equip the caught dino | Wild chance (PROVISIONAL) |
|---|---|---|---|
| **Shiny** | `Config.ShinyChance = 0.006`, `EggTraits.roll` | looks only | 0.6 % (no weather gate for wild dinos) |
| **Gold / Emerald / Diamond** | fusion stage (`LowPolyTier` looks, collection `gold/emerald/diamond`) | looks only (no stage stat exists in code) | Gold 1 %, Emerald 0.25 %, Diamond 0.05 % (OWNER D3 2026-12-10: a REAL fusion stage, credited to `gold/emerald/diamond`; rates PROVISIONAL) |
| **Ember, Frost, Dewdrop, Seismic, Charged, Aurora, Blood Moon** | `ProgressionConfig.EventMutations`, `MutationLook` badge/tint | the existing perks through `ProgressionRules.multipliers`: e.g. Ember growth 1.18, speed 1.04; Frost growth 1.12; Charged speed 1.10 | the active weather's mutation at its own `chance` (2-8 %), plus the biome's: volcanic Ember, conifer Frost, marsh Dewdrop, badlands Seismic at 3 % |
| **Colour and pattern** | `EggGenetics`, `PatternGenes` (8 patterns, colour tiers Common..Mythic) | the existing colour growth bonus (+1 % per colour tier) | rolled exactly like an egg's genes, so every catch is a full identity |

So the owner's "shiny, gold, diamond, ember" all exist; the catch loop only adds a new SOURCE for them. Perks stay small (growth/speed
inside the run), so the size number stays the thing that matters.

## 4. Food as the treadmill

- Food stays exactly as it is (FoodService, `GrowthPerFood = 0.1`, CODE). It now has one clear job: **grow your size number inside this run**.
  About 330 food = x1.29, about 650 food = x1.52 (section 2.2). Growth still resets every run (CODE: GrowthScore is per run).
- Two ways to play, as the owner described: (a) **big runs**: a Normal Compy (65) eats for about 2.5 minutes, reaches 84, and can then
  catch Normal Raptors (65) and Small Triceratops (56); (b) **small increments**: catch the biggest green dino, go home, equip it (a Big
  Raptor 78 is +20 % on the next start), repeat. Path (b) climbs without much eating; path (a) can skip ahead.
- The HUD SIZE plate (GrowthStarEnabled, CODE) shows your number big ("SIZE 84") with your word under it; a "+N" pops as you eat ([BD-1231](kanban/rows/BD-1231.md)
  growth pop, CODE). One HUD ladder only: with the catch loop on, the plate shows the number instead of BIGGER/BIG/HUGE/GIANT (slice 6).
  [BD-1467](kanban/rows/BD-1467.md) (`RunHudV3Enabled`, OWNER 2026-12-11 "Yes, build it"): the SIZE plate and the grow hint leave the run HUD; your number
  (`WildCatchRules.playerNumber`) sits bottom-left one row above CRYSTALS with a "+N" pop and a "BIG!" pop on a new step, and a dino card
  top-left shows your portrait, name and word chips. See [115](115-decisions-log.md).
  [BD-1473](kanban/rows/BD-1473.md) (same flag; OWNER 2026-12-11 rejected that card HUD: copy the layout of the top dino/egg games, our own art only): the card is
  gone; your number heads a bottom-left stat stack (dark see-through plates, "+N" beside it; top-left on a phone), the carried catches show
  in a 5-slot hotbar bottom centre (portrait, short name, rarity border) instead of DINOS n/5, an angled banner says BIG! or RARE!/EPIC!/
  LEGENDARY! for a Rare+ catch, and a biome strip names the biome on run start and after each biome storm.
- Single balance knob: an optional catch-mode food boost `WildCatchFoodBoost = 1.0` (slice 7 retunes from telemetry if runs drift past 3 minutes).
- Eggs from food (owner decision [BD-418](kanban/rows/BD-0418.md), `FoodCatchRate = 12/500`) stay in slices 1-6 (section 5.7).

## 5. Rules and risks

### 5.1 Wild dinos, predators and combat
- **Slice 1:** a new calm herd. Wild dinos wander (NpcPredatorRules patrol: `PatrolSpeed = 5`, idle, leash, sleep beyond
  `SleepRange = 160`), never bite. A wild dino SMALLER than you flees in a minimal form (lead gap 3): it runs away at your speed +10 %
  for 3 s, then tires (walks at patrol speed for 4 s before it can flee again), so a short chase always ends in a catch by bump.
  The existing predator NPCs (`NpcPredatorsEnabled`, 2..6, CombatEnabled on in the playtest profile) are untouched.
- **Slice 5:** one wild world: a wild dino about your size (white tag) ignores you; a BIGGER one (red tag; for the bite the predation margin 1.1 still applies, owner 2026-12-10 changed only the catch rule) may chase and bite through the existing NpcPredatorRules chase/windup/bite and
  CombatRules (`ChaseSpeed = 11`: you can always run). The four predator species stop being a separate list; any big wild dino can be the threat.
- Home is refused while a bigger wild dino is chasing you (extend `RunLifecycle.predatorNearby`, `HomeThreatRadius = 30`, CODE today checks only players).
- **Budget (explicit numbers, lead gap 13, all PROVISIONAL):** at most 16 wild dinos per server (`WildMax`); at most 6 within 120 studs
  of any one player (`WildNearCap`, the phone cap: the spawner never adds a 7th near you); a wild dino more than 200 studs from every
  player for 20 s despawns (`WildDespawnFar`, announced rare spawns excepted until their 3-minute lifetime ends); beyond 160 studs a wild
  dino sleeps (`SleepRange`, CODE). Low-poly model + shell tint (NpcLowPoly, no EditableImage). 16 is above the [docs/101](101-hp-combat-classes-animations.md) s13 NPC budget of 8,
  so slice 1 records a phone number in `tools/qa/phone_budgets.json` before the flag goes to real players. Water species spawn only beside pools (slice 5).

### 5.2 Catching
- Server catch step every 0.1 s (`PredationTickSeconds`, CODE): planar distance <= your hit radius + its hit radius (`HitRadius`, the one
  hit-size rule, CODE), vertical within 7 studs, you in an active run, your shown number > its shown number (owner 2026-12-10, no margin, no grey), carry not full. Exactly once per wild dino.
- Feedback: the dino pops in a puff of soft sparkles (existing fx), toast "Caught a Small Raptor!", the existing `pickup_hi` cue (no new
  sound, max 2 cues, [docs/114](114-handbook.md) s7), DINOS count pops (HudRules pop). Too big: "Too big! Grow first" with the `ui_click` cue, at most once per 3 s.
- **Carry bag 5** (PROVISIONAL `WildCarryMax`): when full, toast "Bag full! Go HOME" and the finder arrow turns to point home (section 8
  gaps 1 and 4). This is the trip length.

### 5.3 Losing and keeping
- HOME (`ManualExit`) banks every carried catch in the same exactly-once settlement transaction as run eggs (`settledRuns`, CODE).
- **OWNER D1 2026-12-10: defeat = drop-and-grab.** The carried catches fall out as wild dinos at the spot for 30 s (PROVISIONAL) with
  their own word and number, and anyone, you included after respawn, can catch them by the normal number rule; after 30 s they fade.
  Soft copy "Your dinos ran back to the wild!". Built in slice 5; until then (slices 1-4) defeat simply loses them. [BD-422](kanban/rows/BD-0422.md) "eggs caught
  are ALWAYS kept, also when eaten" stays true for run EGGS; only carried wild catches drop.
- Respawn after defeat: you keep your equipped dino and its number, and get the existing spawn protection (`Config.SpawnProtectionSeconds = 5`,
  CODE, reused through `RunLifecycle.isProtected`; the lead's "3 s" is shorter than what exists, so the existing 5 s stays unless retuned in slice 7).
- Disconnect: catches are kept (LEAD; a crash must not punish a child). Abuse (quitting to dodge a chaser) is limited because nothing else
  is gained and only up to 5 dinos are at stake.

### 5.4 Saves (never rewrite stored profiles)
- A catch credits the existing grouped collection exactly like a hatched copy: `collection[speciesId].base += 1` (or gold/emerald/diamond
  for a wild stage, OWNER D3) plus a variant in `entry.variants`, and one identity in the DinosaurIdentity sidecar with
  `origin = {kind = "catch", runId, n}` (CODE origin today: `hatch`, fusion parents).
- **Additive fields only:** `variant.sizeTag` / `instance.sizeTag` (word id: tiny, small, normal, big, gigantic, jurassic) and `instance.wildRarity`; absent = derived (2.5). The
  number is never stored: it is always base x word, so a later retune of a multiplier changes every copy consistently. The variant key
  gets a `:size<N>` suffix ONLY when a word is present, so every stored key stays byte-identical. `EggTraits.valid` learns to accept the optional
  field. Proof: `verify_rollback.py`, `verify_profile_golden.py` (every Build 020 profile still loads).
- **Storage risk:** the identity sidecar fails closed near 1,000 identities (about 938 KB measured, DinosaurIdentity header). Five catches a run
  reach that in about 200 runs. Slice 7 adds a cap with "Let go" (release a dino for a few crystals); until then the catch is refused with
  "Your dino home is full!" before the cap is reached. Caught Base copies are also fusion donors (6 Base = Gold, CODE), which uses them up.
- Server-authoritative: catches live in server memory per runId (like `runStartedAt`), never in a client-writable attribute; the character
  only shows a read-only count attribute `WildCatchCount`.

### 5.5 Flags and money
- `Config.WildCatchEnabled = false` in source and the default profile, **true in the playtest profile** ([docs/157](157-playtest-profile-newest-features.md) standing rule), added to
  `release_profiles.py`, the rehearsal list and `verify_switch_on.py`. Later slices get their own flags only where they can be judged alone
  (`WildCatchRareNewsEnabled`, `WildCatchEquipSizeEnabled`).
- **No Robux anywhere in this loop**: no paid catch, no paid lure, no paid carry space, no paid size; spawns are not a paid random item
  (docs/43). The Robux line (handbook s11a) already forbids selling size or power.

### 5.6 Words for children (docs/72)
- HUD plate: **DINOS 3/5** and **SIZE 84**. Tags: word + whole number, e.g. **Small 74** (words Tiny / Small / Normal / Big / Gigantic /
  Jurassic). Toasts as above.
- Never "catch score", "x1.29", "multiplier" or decimals in player text. `python tools/lint_kid_text.py --baseline` on every slice.

### 5.7 Eggs and hatching in the new loop (LEAD decision, owner delegated 2026-10-16)
- **Keep eggs as the secondary source, unchanged in slices 1-6**; retire nothing. Options: (A) keep (picked), (B) retire run eggs and nests,
  (C) eggs only from catches. Why A: hatching is the only source of new colour/pattern combinations for fusion, the hatch party and the
  Index milestones and daily eggs all hang on it, and BD-418 is an owner number; (B)/(C) would rewrite settlement, nests and the profile
  queue in one go. The catch loop sits on top: a run gives both. Slice 7 re-tunes `FoodCatchRate` downward only if telemetry shows the
  hatch party drowning the catches. Overturn: owner says "retire eggs".

### 5.8 Existing systems reused, not rebuilt
NpcPredatorRules (spawn points, walkable, patrol, sleep, chase, deterministic RNG), NpcPredatorService (model, server-owned physics),
NpcLowPoly + LowPolyDinos (looks), HitRadius, CombatRules (bites), ScaleLadder / HubScaleRules (heights, growth curve), GrowthStarRules +
HudRules (plates, pops), EggTraits / EggGenetics / PatternGenes (traits), LowPolyTier + MutationLook (stage and mutation looks),
RunLifecycle + ProfileRepository settlement (exactly once), DinosaurIdentity (origins), ProfileCollection.equipSpecies (equip),
MyDinos / FusionSelection (filters: add a `size` filter), RareHatch + RareHatchService + HatchNewsChat (chat news), ObjectiveConfig
(T4 "Equip a dino" already exists).

## 6. Slices (one PR each; every slice flag-off by default, ON in the playtest profile)

Seven slices after the lead review (section 8 added a home-zoo slice). Slice 1 stays the smallest loop that is not "walk and hope".

**Slice 1: size tags, finder arrow, catch smaller, keep at HOME.** Calm wild herd (`WildMax` 12 to start, near cap 6, far despawn, 5.1);
tags "word + number" coloured green/white/red from your view, shown only within 60 studs or on catchable (green) dinos (gap 12); your
number = your species base x Normal (or Big with the BIG trait) x growth (equip of a caught word comes in slice 3); finder arrow at the screen edge to the nearest green dino + soft `pickup_lo` cue when one
comes within 40 studs (gap 1); smaller dinos flee in the minimal form (+10 % of your speed for 3 s, then tire, 5.1); bump = caught (toast,
`pickup_hi`, DINOS n/5); bag full = toast "Bag full! Go HOME" and the arrow points home (gap 4); HOME settles the catches as collection
entries + identities with `origin.kind = "catch"`; defeat simply loses them in this slice (OWNER D1 drop-and-grab comes in slice 5).
Files: new `src/shared/WildCatchRules.luau` (base numbers, word multipliers, sizeNumber, canCatch = shown number strictly bigger ([BD-1428](kanban/rows/BD-1428.md)), tag colour, flee timer, biome word roll, bag, tag range), new
`src/server/WildCatchService.luau` (spawn via NpcPredatorRules helpers, near cap, far despawn, flee, catch step), new
`src/client/WildTagClient.client.luau` (tags, finder arrow, cue), `src/client/PhoneHud` count plate, `src/server/RunLifecycle.luau`
(snapshot), `src/server/ProfileRepository.luau` + `DinosaurIdentity.luau` (credit), `src/shared/EggTraits.luau` (optional sizeTag),
`src/shared/Config.luau`, `tools/release_profiles.py`, `tools/verify_wild_catch.py`, `tests/test_wild_catch.py`, CI line,
`tools/qa/phone_budgets.json`.
**Done when:** `verify_wild_catch.py` proves the base table matches `ScaleLadder.Sizing`, canCatch and the tag colour (strictly bigger shown number, 87 vs 86 / 87 vs 87)
for every species x word (22 + 9 secret species x 6 words, against each other), the flee/tire timer, bag cap, tag range, near cap and far
despawn, exactly-once settlement (HOME twice, reconnect), defeat loses and disconnect keeps; `verify_rollback.py` and
`verify_profile_golden.py` pass; Studio pictures show green/white/red tags, the finder arrow, the "Caught" toast with the count and the
caught dino in My Dinos after HOME; default build unchanged.

**Slice 2: rarity, announced rare spawn, first 30 seconds.** Rarity roll per spawn (3.1), tag shows rarity colour; Legendary/Mythic/Secret:
chat line, beam + edge arrow, 3-minute despawn, first-catch-wins with `claimedBy`, the 90-stud random spot and the number band (half to 0.9 x the median player), caught line.
Starter (gap 8, with `StarterRunEnabled`): a brand-new save spawns as its Normal Compy (65), 2-3 green Small tier-1 wild dinos (46)
within 25 studs, first catch inside 20 s, then the arrow points home. (The review said "spawn Tiny"; with the owner's numbers a Tiny
Compy is 33 and could catch nothing, so the starter stays Normal and the herd is Small.) Files: `WildCatchRules.luau` (rarity, announce rule, fairness, starter herd), `WildCatchService.luau`,
`src/shared/RareHatch.luau` (spawn/caught text), `src/server/RareHatchService.luau` (shared rate limit), `src/client/HatchNewsChat.luau`,
new beam client, `src/server/StarterRunService.luau`, verifier + test.
**Done when:** the verifier shows two players touching in the same step = exactly one owner, the lifetime and cooldown, the text for each
rarity, and a fresh save meeting 2-3 Small dinos within 25 studs; Studio pictures of the chat line, the beam and the starter herd; one rare
spawn forced by a QA switch that stays off in every profile.

**Slice 3: equip a catch, start at its number, no snowball.** Equip a caught copy in My Dinos (existing `equipSpecies(species, variantKey)`);
the run begins at base x its word; the body is drawn at word multiplier x growth on the species' own model (2.2); hatched copies Normal /
BIG = Big; after a defeat you respawn with the same equipped dino and the existing spawn protection (gap 15); the anti-snowball grey tag
(under half) is dropped (owner 2026-12-10);
My Dinos card shows "Big 78"; filter "Size". Files: `ProfileCollection.luau`, `RunLifecycle.begin`, `Dinosaur.luau` / `DinosaurVisual`
scale input, `MyDinos.luau`, `FusionSelection.luau`, `WildCatchRules.luau`, `WildTagClient`. **Done when:** a Big Raptor catch equipped
starts the next run at 78 and drawn x1.2 (verifier + Studio side-by-side picture of a Normal and a Big start), T-Rex stays biggest at each word (number check), old profiles load unchanged in size.
**Built (BD-1448, `Config.WildCatchEquipSizeEnabled`, off by default, ON in the playtest profile; `tools/verify_wild_equip.py`):**
- Save: additive field `equippedSizeTag` (a word or absent). The equip remote takes an optional 5th argument (the word); the server
  accepts it only with the flag on, together with the "plain" key, when the identity sidecar still holds a CAUGHT plain copy of that species
  with exactly that word (`WildCatchRules.ownsCaughtWord`, checked again inside the transaction). Every other equip removes the field; a pick
  during a run is kept for the next spawn like any other ([BD-613](kanban/rows/BD-0613.md)). Old profiles (no field) play exactly today's word (Normal, BIG = Big).
- In play: player attribute `EquippedSizeTag` (classified public "render") and character attribute `SizeTag` = `WildCatchRules.playerWord(big,
  word)`, set where `BigDinosaur` is set at every spawn, so a respawn keeps the dino and its word. `WildCatchService` and `WildTagClient`
  read it: number = base x word x growth (Big Raptor 78 at growth 1).
- Body: `Dinosaur.desiredScale` draws word multiplier x drawn growth (`WildCatchRules.bodyScale`); the hub stays x1. LEAD: capped at today's
  largest drawn size 4.8 (growth 4 x BIG 1.2) so camera, collider, movement and vegetation stay inside what is verified; only Gigantic and
  Jurassic dinos near full growth reach the cap, their number keeps growing (the s2.2 "21.3 studs" note left growth out).
- My Dinos: the dino list carries `sizeTag` for caught copies (flag on only); each caught copy is its own card with a "Big 78" pill and a
  "Size" row, EQUIP sends its word, the EQUIPPED tag follows the word, and a "Size" filter lists the owned words (`FusionSelection` field `sizeTag`).
- With `SmallSpawnEnabled` (playtest) a fresh dino is drawn at 0.6 growth, so the shown start number is 0.6 x the table (Big Raptor 47,
  Normal 39); the order and every catch comparison stay the same.
- [BD-1452](kanban/rows/BD-1452.md) (Studio QA follow-up): one number helper `WildCatchRules.playerNumber(species, word, growthScore, Config, HubScaleRules)` is used
  by the catch step, the tags and the My Dinos card, so they cannot drift; the card pill and the "Size" row show the number a run REALLY
  starts at (`startLabel`, growth 0: "Big 47" in the playtest, "Big 78" without small spawn). ONE "Size" filter (Tiny / Small / Normal /
  Big, owned words only, `FusionSelection.sizeWord`): a caught copy's word, an egg copy with the BIG trait = Big, else Normal; the separate
  BIG chip is gone. The picked copy card has its gold ring again (Toybox card stroke is a Border stroke; it was Contextual since [BD-1189](kanban/rows/BD-1189.md)).

**Slice 4: home zoo (gap 6).** **REPLACED 2026-12-10 (OWNER):** crystals now come only from dinos in pens at home, not from runs; see [266](266-crystal-pens-economy.md) ([BD-1429](kanban/rows/BD-1429.md)..1434). The text below is history. Your caught dinos walk around your home spot in the cave hub (CaveHub, `CaveShowOff` pattern: cosmetic,
server-side placement, at most 8 shown, rarest first); rarer ones earn a small crystal trickle while you are online (OWNER D4 yes; no
Robux, PROVISIONAL Epic 1 / Legendary 3 / Mythic 6 / Secret 10 crystals per 10 min, capped per hour, credited by the server on its own clock).
Files: new `src/server/HomeZooService.luau`, new `src/shared/HomeZooRules.luau`, `src/server/ProfileRepository.luau` (crystal credit,
additive `zooClaimAt`), `Config.luau`, `release_profiles.py`, verifier + test. **Done when:** the verifier shows the trickle never exceeds the
hourly cap, nothing is paid while offline, exactly-once crediting across reconnects; Studio picture of the zoo; old profiles load.

**Slice 5: traits, biome tables, chase, drop-and-grab, pounce.** Trait rolls (3.3) incl. wild Gold/Emerald/Diamond as real stages (OWNER D3); biome word tables (2.4) with the biome's featured
species as spawn favourites (gap 9: `BiomeRotation.Featured`, `BiomeFeaturedEnabled`; with `BiomeRotationEnabled` the table keys on the
current rotation biome meadow/jungle/desert/tundra/volcano instead of the BiomeMap region); weather events double the Rare-and-up weights
while they last; bigger wild dinos chase and bite via NpcPredatorRules + CombatRules, the old predator list folds in, Home blocked by a
chaser; OWNER D1 drop-and-grab (gap 5); the hidden LEAP (CoreFocusEnabled hides the button, [BD-1389](kanban/rows/BD-1389.md)) returns as "Pounce": a short lunge that
catches on landing (gap 3). Files: `WildCatchRules.luau`, `NpcPredatorRules.luau` (chase by number), `WildCatchService.luau`,
`NpcPredatorService.luau`, `RunLifecycle.luau`, `src/server/LeapService.luau`, client leap button copy.
**Done when:** verifier covers chase/ignore by number, per-biome odds within 1 % over 100k rolls, the weather boost, dropped dinos
grabbable for exactly 30 s; `verify_npc_predators.py` still passes; Studio pictures of an Ember tag, a chase and a pounce.

**Split 2026-12-11 (LEAD, [BD-1464](kanban/rows/BD-1464.md)):** the owner paused fighting and HP ([BD-1427](kanban/rows/BD-1427.md), "no fighting or hp ... decide later"), so slice 5 is
split. Everything that hurts, chases or drops is 5b and waits for the owner's fighting decision; 5a is the safe half.

**Slice 5a: wild traits, featured spawns, weather boost** (flag `WildCatchTraitsEnabled`, off by default, ON in the playtest profile).
1. **Trait rolls per spawn** (3.3), server side, seeded like the word roll: Shiny 0.6 %; Gold 1 % / Emerald 0.25 % / Diamond 0.05 %
   (OWNER D3: a real fusion stage); the active weather's mutation at its own `chance` plus the biome mutation at 3 % (volcanic Ember,
   conifer Frost, marsh Dewdrop, badlands Seismic); colour and pattern genes rolled like an egg's. All PROVISIONAL.
2. **The tag shows the trait** as the small second line (icon + one word, highest first: Diamond > Emerald > Gold > Shiny > mutation;
   one word only, kid text [docs/72](72-ui-copy-and-asset-standards.md)). The wild body uses the existing looks (`MutationLook`, `LowPolyTier`, shiny sparkle); a wild Gold
   dino uses the baked gold textures when `GoldBakedTexturesEnabled` is on ([BD-1424](kanban/rows/BD-1424.md)), else today's gold look (LEAD 2026-12-11).
3. **The caught copy keeps its traits:** settlement credits a stage catch to `collection[species].gold/emerald/diamond` (the existing
   fusion counters) and the identity record stores shiny / mutation / genes as additive fields; plain catches stay exactly as slice 1.
   Nothing stored is rewritten; flag off = slice 1 settlement byte for byte.
4. **Featured spawns:** with `BiomeFeaturedEnabled` the current biome's `BiomeRotation.Featured` species are about x2 as likely inside
   their rarity tier (every species stays possible). With `BiomeRotationEnabled` the word table keys on the rotation biome
   (meadow / jungle / desert / tundra / volcano mapped onto the 2.4 rows) instead of the BiomeMap region.
5. **Weather boost:** while a weather event is active (`workspace` attribute `WeatherId` not "clear"), the Rare-and-up rarity weights
   double; the Common/Uncommon share shrinks to keep 100 %.
Files: `WildCatchRules.luau` (pure rolls), `WildCatchService.luau`, `WildTagClient.client.luau`, `ProfileEggs.luau` settlement,
`DinosaurIdentity.luau` (additive fields), Config + release profiles. **Done when:** verifier shows the trait odds, per-biome word odds
and featured x2 within 1 % over 100k rolls, the weather boost, a stage catch credited to gold/emerald/diamond exactly once, flag off =
slice 1 settlement; Studio pictures of an Ember tag and a Gold wild dino, and the caught Gold copy in My Dinos.
**Built (BD-1465, `Config.WildCatchTraitsEnabled`, off by default, ON in the playtest profile; `tools/verify_wild_traits.py`):**
- Rolls (pure, `WildCatchRules`: `rollTraits`, `rollStage`, `rollMutation`, `weatherMutation`, `pickSpecies`, `wordBiome`, `boostWeights`,
  `tagTrait`, `cleanTraits`): one stage roll (Diamond 0.05 / Emerald 0.25 / Gold 1 %), Shiny 0.6 %, the active weather's mutation at its
  `ProgressionConfig.Weather` chance first, else the biome's at 3 %, genes `EggGenetics.roll(0, rng, safe)` (never Cracked). LEAD: a
  Gold / Emerald / Diamond dino has no mutation (MutationLook: fused tiers never get a mutation tint; the grouped stage counters hold none).
- Rotation map (LEAD, with `BiomeRotationEnabled`, from the `CurrentBiome` attribute): meadow -> fern row, jungle -> marsh (Dewdrop),
  desert -> badlands (Seismic), tundra -> conifer (Frost), volcano -> volcanic (Ember). The start meadow keeps the meadow row. Meadow is
  mapped to fern so the whole-island meadow does not spawn only Tiny / Small dinos.
- Featured: with `BiomeFeaturedEnabled` (and the biome rules live, `BiomeFeatured.enabled`) the rotation biome's
  `BiomeRotation.Featured` species weigh x2 inside their tier pool. Weather: `WeatherId` not "clear" doubles the Rare-and-up weights of
  `WildRareRules.Weights` (and of slice 1's tier weights); Common and Uncommon shrink in proportion, the total is unchanged (10 -> 20 %).
- Server (`WildCatchService.build`): every spawn path (herd, announced, starter) rolls traits; public read-only model attributes
  `WildStage`, `WildShiny`, `WildMutation`, `WildGenes` (JSON), `WildTrait` (the tag word id). Model attributes only, no player attribute,
  so nothing new for PrivateStateCore. The legacy (non-low-poly) visual gets `DinosaurVisual.render(stage)` + `MutationLook.apply`.
- Client (`WildTagClient`): the trait line under the tag (an uploaded icon: `tier_gold/emerald/diamond`, `mutation_*`, `notify_star` for
  Shiny, + one word, 18 px, Diamond > Emerald > Gold > Shiny > mutation; "Blood Moon" keeps its two-word name); the body through
  `LowPoly.tint` (genes + `LPTier` stage + baked `LPMutation`) and the `CosmeticEffects` shiny sparkle (none under Reduce Motion). A wild
  Gold uses the Gold tier path; BD-1424's `GoldBakedTexturesEnabled` bakes are wired into that tier path, so no branch of its own here.
- Settlement (`ProfileEggs.commitRunSettlement`): traits re-checked from the carried list (`cleanTraits`: known stage / mutation only,
  shiny only when exactly true, genes = the known keys only and `EggGenetics.valid`); a stage catch credits `collection[species].gold /
  emerald / diamond` (emerald nil = 0) instead of base; `DinosaurIdentity.catch` puts the record in that stage bucket and stores
  shiny / mutation / genes in the ADDITIVE field `wildTraits` (never in the record's own shiny / mutationId / genes, which must match the
  grouped bucket). Flag off = slice 1 byte for byte (verifier compares the stored collection and identities). My Dinos lists no size word
  for a caught stage copy (only plain copies equip by word).
- NOT built here: the caught copy's mutation perks in a run ([BD-1476](kanban/rows/BD-1476.md), spec first); its genes on My Dinos cards (a caught copy still
  shows the species' own colours). Shiny / mutation chips and the special toast: [BD-1471](kanban/rows/BD-1471.md) below. The pens economy ([266](266-crystal-pens-economy.md) s5.3 Traits) must read a caught copy's
  Shiny and event mutation from `wildTraits`; its Gold / Emerald / Diamond is the record's own stage.
- Files: `src/shared/WildCatchRules.luau`, `src/shared/WildRareRules.luau` (optional weights), `src/server/WildCatchService.luau`,
  `src/client/WildTagClient.client.luau`, `src/server/ProfileEggs.luau`, `src/server/DinosaurIdentity.luau`, `src/server/ProfileFusion.luau`,
  `src/shared/Config.luau`, `tools/release_profiles.py`, `tools/release_playtest.py`, `tools/verify_wild_traits.py` (+ CI line),
  `tools/verify_wild_catch.py`, `tools/verify_wild_equip.py`, `tests/test_release.py`, `tests/test_rehearsal.py`.

**Built (BD-1471, slice 5a leftovers, same flag `WildCatchTraitsEnabled`; flag off = today exactly; `tools/verify_wild_traits.py`):**
- My Dinos stage look: a caught Gold / Emerald / Diamond copy is the record's own stage, so the hero preview and the card picture already
  draw it through the one tier path (`DinosaurPreview` -> `LowPoly.applyTier` -> `LowPoly.tint`), the same as the in-run body: Gold wears
  the baked gold textures with `GoldBakedTexturesEnabled` (BD-1424), else today's Metal tier look. No code change; the verifier runs the
  real `LowPolyDinos` per stage x baked on / off.
- Chips: `ProfileFusion.listDinosaurs` adds `wildShiny` / `wildMutationId` from `wildTraits` only with the flag (absent otherwise);
  `MyDinos.shinyOf` / `mutationOf` feed the existing SHINY pill and `MutationBadge` chip on the card, the "Special" row and the hero's
  shiny glint / mutation badge. The record's own fields win; equip matching still reads only the record's own fields.
- Toast: the server's catch note gets a 4th field for a Diamond / Emerald / Gold / Shiny catch (highest first, `WildCatchRules.catchTrait`);
  `WildTagClient` then shows ONE toast instead of the plain one, "Caught a Gold Raptor!" / "Caught an Emerald Compy!"
  (`traitCaughtText`, at most 30 characters, else "Caught a Gold dino!", the same fallback when the run HUD's lane is too narrow), with
  the trait's existing icon (`tier_*`, `notify_star`). A mutation or plain catch keeps the plain toast ("Caught a Compy!" in the run HUD).
  `RunHudRules.parseCatch` reads the 4th field too, so the hotbar still fills (Studio QA found it empty).
- Card pills: `MyDinos.pillsThatFit` keeps only the pills that fit the card (Studio QA: SHINY + "Tiny 20" ran past a Toybox card); the
  size word stays in the "Size" facts row.

**Slice 5c: caught-mutation perks, SPEC ([BD-1476](kanban/rows/BD-1476.md), 2026-12-13).** LEAD approved 2026-12-13 (docs/115); built, see
"Built (BD-1476)" below.
- **Today:** a caught copy's event mutation is stored in `wildTraits.mutationId` (5a) and shows as a chip (BD-1471), but gives nothing in a
  run. A HATCHED mutated dino does: `syncAttributes` sets `EquippedEventMutation` from the equipped variant (`EggTraits.selected`) or, for
  the plain copy, from `ProgressionRules.eventMutation(entry)`; `ProgressionService` turns it into `ProgressionRules.multipliers(..., mutation)`
  (growth and speed, each still under `GrowthCap` / `SpeedCap`). A caught copy is equipped as the PLAIN copy + its size word
  (`equipSpecies(species, "plain", _, _, sizeTag)`, slice 3), so the server never knows WHICH caught copy is meant.
- **Rule (one sentence):** the equipped caught copy plays its own event mutation's EXISTING perk, the same numbers a hatched dino of that
  mutation gets (`ProgressionConfig.EventMutations`: e.g. Ember growth 1.18 / speed 1.04, Charged speed 1.10). No new numbers, no stacking:
  one dino, one mutation, the same caps. Gold / Emerald / Diamond catches never carry a mutation (5a), so they gain nothing here.
- **Which copy:** a new ADDITIVE profile field `equippedWildInstance` (the identity instance id, e.g. `<owner>/d:42`). The equip remote gets an
  optional instance id next to the size word. The server accepts it only when that instance exists in `dinosaurIdentity.instances`, is a
  catch (`origin.kind == "catch"`), is a plain `base` stage of that species, and its `sizeTag` equals the sent word (one pure check,
  `WildCatchRules.ownsCaughtInstance`). Any other equip clears the field. Old profiles have no field = today. The id is never trusted alone:
  `syncAttributes` re-checks it every time (a copy fused away or let go takes its perk with it, like the size word in slice 3).
- **Reaching the run:** `syncAttributes`, flag on, equipped plain copy with a valid `equippedWildInstance` whose `wildTraits.mutationId` is a
  known `EventMutations` id: `EquippedEventMutation` = that id (it wins over the species' hatched event-only fallback, which only applies
  when no caught copy is chosen). Everything after that is today's path (ProgressionService multipliers, `EventMutationId` on the
  character, the mutation look). Nothing on the client decides a perk.
- **Shiny:** no perk (it is a look, as for hatched dinos). **Genes:** a caught copy's `wildTraits.genes` stay cosmetic here; the gene boost
  (`GeneBoostEnabled`) keeps reading the record's own genes. A follow-up may let caught genes boost too; out of scope.
- **Flag:** `WildCatchMutationPerksEnabled`, off by default, ON in the playtest profile (needs the shared flag lists: coordinate with the
  lead before editing Config / release_profiles / test_release). Flag off = the instance id is refused on the remote and ignored if stored.
- **Balance note:** catch mutation odds are the weather's own `chance` (2-8 %) plus 3 % biome mutations, per spawn; a mutated catch is only
  playable if it is smaller than you when caught. That is roughly the hatch-side rarity, so the existing perk numbers stay (PROVISIONAL like
  all of `EventMutations`). If playtest shows mutated catches too easy, lower the biome 3 % first, never the perk.
- **UI request (for the UI session, not built here):** the inventory's Ride on a caught copy sends its instance id; the tooltip shows the
  perk line ("Ember: grow faster") when the copy has a mutation. Row added with the build.
- **Checks (with the build):** `verify_wild_traits.py` (or a new `verify_wild_perks.py`): a valid caught mutated copy sets the perk; a
  forged / foreign / fused-away / wrong-word / Gold instance id is refused; flag off = byte-for-byte today; the stored field is additive
  (`verify_rollback`, `verify_profile_golden`); `PrivateStateCore` unchanged (no new player attribute). Mutants for each refusal.
- **Done when:** in Studio a caught Ember Compy, equipped from the inventory, grows at x1.18 and moves at x1.04 (the `GrowthMultiplier` /
  `SpeedMultiplier` attributes), a plain catch of the same species does not, and a rejoin keeps it.

**Built (BD-1476, 2026-12-13), flag `WildCatchMutationPerksEnabled`** (off by default, ON in the playtest profile and the all-on rehearsal;
needs `WildCatchEquipSizeEnabled` + `WildCatchTraitsEnabled`):
- `WildCatchRules.ownsCaughtInstance(instances, speciesId, word, instanceId)`: the id names a record in the identity sidecar with
  `origin.kind == "catch"`, stage nil / `base`, the same species and `sizeTag == word`. `equipInstanceShape`: nil or a 1-80 character string.
- Equip remote (`CollectionService`): one optional argument after the size word. Flag off = any extra argument is dropped as before; flag on =
  shape-checked (string, 1-80, with a size word and the `plain` key) before any profile read, else `LastEquipStatus = "invalid_instance"`.
  A run-time pick keeps the id for the next spawn (BD-613).
- `ProfileRepository.equipSpecies(..., sizeTag, wildInstance)` (`ProfileCollection`): refused with the flag off or without the word
  (`invalid_instance`), refused when the sidecar does not hold that caught copy (`not_owned`), checked again inside the transaction; stored as
  the ADDITIVE field `equippedWildInstance`; every other equip (another word, the word alone, plain, a variant, another species) clears it.
- `syncAttributes`: flag on + a valid caught word + the re-checked `equippedWildInstance` whose `wildTraits.mutationId` is a known
  `EventMutations` id = `EquippedEventMutation` is that id (it wins over the species' hatched event-only fallback); otherwise today exactly.
  Everything after is today's `ProgressionService` path: no new number, same caps, no new player attribute.
- Shiny / Gold / Emerald / Diamond stay **look only**: no perk line and no perk (a Gold+ copy is never accepted); caught genes stay cosmetic.
  Any perk for them waits for the owner.
- Check: `tools/verify_wild_perks.py` (rules, the real profile path, mutants: forged / foreign / stale (fused-away) / wrong-word / Gold /
  no-word ids refused, cleared by any other equip, flag off refused and a stored id ignored, rejoin keeps it, caught perk beats the fallback).
- UI request for the UI session: [BD-1487](kanban/rows/BD-1487.md) (inventory Ride on a caught copy sends its instance id; a kid-words perk line).
- NOT verified: Studio (the QA steps are in the BD-1476 row), phone, the UI sending the id (BD-1487).

**Slice 5b (waits for the owner's fighting decision):** chase and bite by number, Home blocked by a chaser, drop-and-grab (OWNER D1).
**Pounce** (LEAP back as a catch lunge, gap 3): HOLD, parked with 5b (LEAD 2026-12-11: simplify and polish first; a new button breaks
"each UI one job" while catching is plain touch-to-catch; CoreFocus hid LEAP on purpose, BD-1389).

**Slice 6: UI, feel, leaderboards.** SIZE plate with your number and word, run summary "You kept 4 dinos!", tutorial goals ("Catch a dino", "Bring
3 dinos home" in ObjectiveConfig), leaderboards "Best catch today" and "Rare catches" (gap 10: existing `Leaderboards.luau` /
`LeaderboardWrites` + leaderstats), tag plate art drafted as a reviewed art task (no code-drawn final art, docs/72).
**Done when:** owner OKs the tag/plate mock first (small-slice rule 2026-11-18), phone + desktop pictures, text >= 14 px, targets >= 44 px,
leaderboard writes inside the existing write budget ([BD-362](kanban/rows/BD-0362.md)).
**Built ([BD-1477](kanban/rows/BD-1477.md), `Config.CatchLoopSlice6Enabled`, needs `WildCatchEnabled`, off by default, ON in the playtest profile; `tools/verify_catch_slice6.py`):**
- SIZE plate: already done by the run HUD v2 ([BD-1473](kanban/rows/BD-1473.md), `RunHudV3Enabled`), not touched here.
- Run Complete (`ScreensCohesion`, the playtest screen): under the trophy "You kept 4 dinos!" / "You kept 1 dino!" (`WildCatchRules.keptText`,
  nothing at 0), and under it the kept names on a 16 px line (TextScaled, never under the 14 px floor) fitted by `WildCatchRules.fitRunNames`
  with a TextService measure at 14 px: every name if it fits, then fewer names ("+N more" grows), then the first name without its size
  word ("Pachycephalosaur +3 more"), else no names line. Never a cut word (the Studio QA find "Tiny Pachycephalosaur" cut off). The
  summary says the count, so the "Dinos caught" row makes room (one job each); with no room for two lines the row stays and the cheer
  is the summary (`ScreensCohesionLayout.tipTwo`). The old Run Complete (ScreensCohesion off) is unchanged.
- Tutorial goals ([docs/66](66-intake-mini-objectives.md) s5): T13 "Catch a dino" (10 crystals, event `wild_caught` from `WildCatchService` after the server
  catch) and T14 "Bring 3 dinos home" (20 crystals, event `wild_kept` = dinos banked by a settlement, `kept:<runId>`), FIRST in the tutorial
  order, only while both flags are on (`ObjectiveConfig` reads Config; flag off = the 23 rows exactly). PROVISIONAL rewards, crystals only.
- Boards (gap 10, section 8): "BEST CATCH TODAY" (the highest caught number banked today, UTC day, one OrderedDataStore per day) and
  "RARE CATCHES" (Rare-and-up dinos banked ever: the spawn's rarity roll with `WildRareSpawnsEnabled`, else species tier >= 3).
  LEAD: a board counts dinos BANKED at HOME (a defeat loses the bag, so it loses the board credit too; server-authoritative, exactly-once).
  The counts ride the run settlement transaction as the ADDITIVE profile field `catchBoard = {day, best, rare}` (no extra profile write);
  the kept list carries the shown number and rare mark (`settlementList(..., board = true)`, checked again). `Leaderboards` shows them
  in the cave on the three board spots (best, rare, rarest); LEAD: MOST PLAY TIME keeps publishing but its cave board makes room. The
  player list shows `leaderstats` "Best catch" and "Rare". Writes go through the BD-362 `LeaderboardWrites` gate (only when a value
  rose; a new day is a new key) plus one gated publish after a settlement that changed a value; hidden boards no longer read their page.
  Verifier: 12 players x 2 h, 720 settlements, 391 catch-board writes, peak 9 per minute against the 180 per minute budget.
- Tag plate art: NOT built (reviewed art task, owner mock first): [BD-1478](kanban/rows/BD-1478.md).
- Files: `src/shared/WildCatchRules.luau`, `src/server/WildCatchService.luau`, `src/server/ProfileEggs.luau`, `src/server/ProfileRepository.luau`,
  `src/server/Leaderboards.luau`, `src/server/ObjectiveService.luau`, `src/shared/ObjectiveConfig.luau`, `src/shared/PrivateStateCore.luau`,
  `src/client/ScreensCohesion.luau`, `src/shared/ScreensCohesionLayout.luau`, `src/shared/Config.luau`, release profiles + tests,
  `tools/verify_catch_slice6.py` (+ CI line), `tools/verify_objective_hooks.py`, `tools/verify_multiplayer_sim.py`.

**Slice 7: storage, duplicates, balance.** Dino-home cap + "Let go" for crystals, duplicates also go to the existing Fusion Menu (gap 11);
telemetry on run length / catches per run / start-number climb per run; retune the Gigantic/Jurassic multipliers, `WildCatchFoodBoost`,
spawn, bag, flee and zoo numbers, `FoodCatchRate`. **Done when:** a playtest telemetry table shows median run 1-3 min and the start
number climbing about 20 % per 1-2 runs, or the change that gets there.

**HUD v3 + the Dinos inventory ([BD-1479](kanban/rows/BD-1479.md), `HudV3InventoryEnabled`, on top of the run HUD v2).** The hub copies
the two top games' HUD layout (docs/115 BD-1479): Shop / Index left with a Music switch and the gear, a green "+" on the size and crystals
rows (free Shop pages, never Robux), EGG + PAW right, a hotbar of your caught dinos (tap or 1-5 = ride, the caught size word included), the
next biome / weather timers. PAW (or Q) opens the Dinos panel: every caught copy grouped by look, sorted by Rarity / Size / Newest, filtered
by search and size word, each card with its pen income (docs/266); Ride uses the existing equip request. Look: docs/267 through
`Shared/UiKit`. Files: `src/shared/HudV3Rules.luau`, `src/shared/UiTokens.luau`, `src/shared/UiKit.luau`, `src/client/HudV3.luau`,
`src/client/DinosInventory.luau`, `src/client/PhoneHud.client.luau`, `src/client/ShopScreens.luau`, `src/client/DinoIndexPanels.luau`;
checks `tools/verify_hud_v3.py`, `tools/verify_ui_kit.py`.

## 7. Owner decisions (all four answered by the owner on 2026-12-10)

1. **D1 OWNER: drop-and-grab.** On defeat the carried dinos fall out as wild dinos on the spot for 30 s (PROVISIONAL) and anyone can catch
   them by the number rule (you too, after respawn). Built in slice 5; slices 1-4 simply lose them. Run eggs stay kept per BD-422.
2. **D2 OWNER (changed from the draft's "word decides"): size NUMBERS.** Every species has a base number (2.1: 65 .. T-Rex 105), the word
   multiplies it (Tiny x0.5, Small x0.7, Normal x1.0, Big x1.2 from the owner; Gigantic x1.5, Jurassic x2.0 PROVISIONAL), your number also
   grows with food; you catch a dino whose shown number is smaller than yours (OWNER 2026-12-10, replaces the x1.1 margin and the grey rule); the body
   follows the number. A Big Compy (78) may or may not catch a Small T-Rex (74): the numbers say.
3. **D3 OWNER: yes**, a wild Gold/Emerald/Diamond is a real fusion stage, very rare (1 % / 0.25 % / 0.05 % PROVISIONAL).
4. **D4 OWNER: yes**, the home zoo earns crystals: small, capped, online only, never Robux (slice 4 numbers PROVISIONAL).

Lead choices inside D2 (owner may overrule): base = 10 x the tier target height rounded to 5; hatched/old dinos are Normal (BIG trait = Big), so nobody's dino changes size.

## 8. Loop gaps (lead 2026-12-10)

Lead review of this spec; each gap is folded into a slice above.

| # | Gap | Answer | Slice |
|---|---|---|---|
| 1 | Finding dinos is still "walk and hope" | edge arrow to the nearest green (catchable) dino, soft `pickup_lo` cue when one comes within 40 studs; tags readable from far (large word, outline, distance-scaled) | 1 |
| 2 | Who can I catch? | tag colours green (its number < yours) / white (equal) / red (its number > yours), from your own view (owner 2026-12-10); the tag shows word + number | 1 |
| 3 | Catch feel | smaller dinos flee at your speed +10 % for 3 s, then tire for 4 s; catch by bump; the hidden LEAP becomes "Pounce" later | 1 (flee), 5 (pounce) |
| 4 | Bag full | bag 5 PROVISIONAL; "Bag full! Go HOME" toast and the finder arrow turns home | 1 |
| 5 | No risk on the way home | defeat drops the carried dinos as wild dinos at the spot for 30 s, anyone can catch them (OWNER D1 2026-12-10) | 5 |
| 6 | Catches have no use after equipping | home zoo: caught dinos walk at your cave home spot; rarer ones earn a capped crystal trickle while online (OWNER D4 yes) | 4 |
| 7 | Snowball: big players farm tiny dinos | dropped (owner 2026-12-10): any smaller shown number can be caught; no grey tier | - |
| 8 | First 30 seconds | brand-new save spawns as its Normal Compy (65), 2-3 green Small dinos (46) within 25 studs, first catch in 20 s, then the arrow points home (`StarterRunEnabled`) | 2 |
| 9 | Biomes all feel the same | biome featured dinos (`BiomeRotation.Featured`, `BiomeFeaturedEnabled`) are the spawn favourites; weather events double Rare-and-up weights | 5 |
| 10 | Nothing to show off | leaderboards "Best catch today" and "Rare catches" on the existing boards + leaderstats | 6 |
| 11 | Duplicates pile up | "Let go" for crystals, or fuse them in the existing Fusion Menu | 7 |
| 12 | HUD noise (owner complained) | tags only within 60 studs or on catchable dinos; red and white tags fade beyond that | 1 |
| 13 | Phone load | `WildMax` 16 per server, `WildNearCap` 6 within 120 studs of a player, far despawn after 20 s beyond 200 studs, sleep beyond 160 (5.1) | 1 |
| 14 | Eggs | LEAD call kept: eggs stay, unchanged (5.7) | - |
| 15 | Respawn | keep the equipped dino and its number; reuse the existing spawn protection (`SpawnProtectionSeconds = 5`, CODE; the review said 3 s, 5 s already exists) | 3 |

## Mismatches noted (for docs/116)
- "Catches" today = run eggs (AGENTS.md); this loop uses `WildCatch` names and shows "DINOS" to keep them apart.
- BD-422 "eggs caught are always kept" vs defeat dropping carried catches: resolved by OWNER D1 (eggs kept, carried wild catches drop).
- BD-992 T-Rex biggest: kept by OWNER D2 (the T-Rex has the biggest base number, 105, and is the biggest body at every word).
- The HUD growth ladder words (BIGGER/BIG/HUGE/GIANT, GrowthStarRules) differ from the catch words; with the catch loop on the plate shows
  the number (slice 6), so one ladder is visible at a time.
- docs/115 SS9 hides a secret's name in hatch news; the owner's spawn example names it ("Secret Honey T-Rex"); LEAD: spawn news names it.
  There is no "Honey" colour in code; the colour name comes from ProgressionConfig colours.
- AGENTS.md says a fusion stage gives a guaranteed permanent stat improvement; no such stat exists in code (stage = looks, LowPolyTier).
