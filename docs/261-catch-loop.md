# 261 Catch loop: hunt wild dinos, catch the smaller ones, bring them home (owner pick 2026-12-10)

Written 2026-12-10. **Status: spec only, nothing built.** No game code, no Studio, no profile change; the default build is unchanged.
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

1. **Spawn as your equipped dino**, at the size word that dino carries (a new player's Compy is **Small**).
2. **Spot wild dinos**: each wears a tag over its head: the size word (green = you can catch it, red = it can catch you) and its rarity and traits.
3. **Catch any dino SMALLER than you by touching it**: soft pop, toast "Caught a Small Raptor!", the DINOS count goes up (carry up to 5).
4. **Bring the run HOME** (the existing Home button / cave gate) to keep what you carry; being defeated loses the carried catches (owner decision D1).
5. **Equip your biggest catch** in My Dinos: the next run starts at its word, so bigger dinos are in reach at once. Eat food on the way to grow one word higher.

Run length target **1 to 3 minutes** (one trip). What closes the loop: the carry limit (5, PROVISIONAL) plus the HOME payoff; telemetry
(`RunTelemetry`, flag already in the playtest profile) measures it in slice 6.

## 2. Size words (tags)

### 2.1 The five words on real numbers

Today (CODE) a dino's size is species height (ScaleLadder.Dino.species, Compy 6.6 studs .. T-Rex 10.63) x the growth scale
`HubScaleRules.growthScale(g) = min(4, sqrt(1 + g / 50))` x BIG 1.2. The HUD already has a size-word ladder for growth inside a run
(PlayCuesRules.Milestones / GrowthStarRules: SMALL, BIGGER, BIG, HUGE, GIANT, MAX). The catch loop needs the owner's five words as a
property of a DINO, so it gets its own ladder, one step = x1.29 in height (PROVISIONAL):

| Rank | Word | Drawn height (studs) | x Compy today | Growth needed to reach the NEXT word from this one |
|---:|---|---:|---:|---|
| 1 | **Tiny** | 5.1 | 0.77 | x1.29 = g 33 = about 330 food |
| 2 | **Small** | 6.6 | 1.00 (today's spawn Compy) | same |
| 3 | **Big** | 8.5 | 1.29 | same |
| 4 | **Gigantic** | 11.0 | 1.67 | same |
| 5 | **Jurassic** | 14.2 | 2.15 | top word (growth past it changes nothing for catching) |

- g for one step: `50 x (1.29^2 - 1) = 33` growth = **about 330 food** at `GrowthPerFood = 0.1` (CODE). A normal 5-minute run is about
  650 food (ScaleLadder stage "run"), so about **2.5 minutes of pure eating = one word up**. That is the owner's "treadmill": a short run
  of eating gives one small step; catching a bigger dino and equipping it gives the big step. Both PROVISIONAL; the single knob is
  `WildCatchStepRatio = 1.29` (slice 6 retunes from telemetry, e.g. a catch-mode food boost if runs drift past 3 minutes).
- Jurassic at 14.2 studs (x2.15) stays far below the existing growth cap (Compy 6.6 x 4 x 1.2 = 31.7 studs), so docs/139 vegetation
  scale and the camera rules already cover it.
- **Species inside a word (keeps BD-992 "T-Rex must be the biggest"):** drawn scale = `wordHeight / speciesHeight x (speciesHeight / 6.6)^0.2`.
  The species spread inside one word is then at most x1.10 (T-Rex) and never reaches the next word (x1.29). A Small T-Rex is still the
  biggest Small dino; a Big Compy is bigger than any Small dino. (Needs owner D2.)

### 2.2 Your live word, and what "bigger than" means

- **Your live word** = start word (from your equipped dino, section 2.4) moved up one rank per x1.29 of growth inside the run:
  `liveRank = min(5, startRank + floor(log(growthScale(g)) / log(1.29)))`. Shown on your own plate the same way as on wild dinos.
- **You can catch a wild dino when your live rank is HIGHER than its rank.** The word decides, nothing else (species, class, traits
  and rarity never change who can catch whom). Same word = nobody catches anybody (a soft bump and "Same size!"). This is one tag-order
  rule a 7-year-old can read off the colours, and the margin is built in: a whole word is x1.29, more than the existing
  `PredationScoreMultiplier = 1.10` margin (CODE).
- **Tag colour** (from your point of view, recomputed on the client whenever your live word changes): green = smaller (catch it),
  white = same, red = bigger (keep away). Colours from handbook s5 (UITheme), text >= 14 px.

### 2.3 How a wild dino's word is rolled

Per spawn, server side, seeded like NpcPredatorRules (deterministic in tests):
1. Rarity (section 3.1), then species from that rarity tier (`Config.SpeciesRarities`), then **word from the biome table**:

| Biome (`BiomeMap.Order`) | Tiny | Small | Big | Gigantic | Jurassic |
|---|---:|---:|---:|---:|---:|
| meadow (start, harmless only) | 70 | 30 | 0 | 0 | 0 |
| fern | 35 | 40 | 20 | 5 | 0 |
| conifer, marsh | 15 | 35 | 35 | 13 | 2 |
| badlands | 0 | 20 | 40 | 30 | 10 |
| volcanic | 0 | 0 | 30 | 45 | 25 |

2. **Rarer = bigger:** the rarity sets a minimum word: Rare and up at least Small, Epic and up at least Big (re-roll inside the biome
   row, else take the minimum). All weights PROVISIONAL.
3. Tiny and Small dinos may spawn inside the start meadow (NpcPredatorRules keeps predators out of it with `SafeRadius = 80`; catchable
   dinos are harmless there because they never bite, section 5.1), so a new player finds a catch within seconds of spawning.

### 2.4 Start word of an equipped dino

- A caught dino stores its word (additive field `sizeTag`, section 5.4) and starts the next run at that word.
- Dinos without a word (every hatched, fused, starter or bought dino; all stored dinos today): **Small**, or **Big** when the copy has
  the existing BIG trait (`BigScaleMultiplier = 1.2`, CODE). Nothing stored is rewritten; the word is derived on read.
- Wild dinos never roll BIG: on caught dinos the word replaces it.

## 3. Rarity and trait tags

### 3.1 Rarity per spawn (owner addition 2026-12-10)

Names and colours are the existing rarity table (`Theme.RarityColors`: Common, Uncommon, Rare, Epic, Legendary, Mythic); Secret reuses
the secret-species look (docs/149). Weights per spawn, PROVISIONAL, flatter than the docs/88 hatch ladder because a spawn is seen, not owned:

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
word (2.3), and for Legendary and up the server announcement, the beam and the race. Rarity never changes the catch rule and gives no stat.

### 3.2 Announced spawns (Legendary, Mythic, Secret)

- **Chat line**, reusing the BD-1227 rare-hatch news path (`RareHatchService` decides on the server, client `HatchNewsChat` posts one
  TextChatService system line; `RareHatch.GlobalMax = 4` per 10 s server cap reused): "**Legendary Red T-Rex has spawned!**" (rarity word,
  colour name, species name). LEAD: unlike hatch news (docs/115 SS9 hides a secret's name), a secret SPAWN names the species, as in
  the owner's own example, because players need to know what to look for. Second line when it is caught: "**Sam caught the Legendary T-Rex!**".
- **World marker**: a soft vertical beam in the rarity colour over the dino, visible from anywhere, plus a small arrow at the screen edge
  (reuse the glow-guide arrow, BD-396). Calm: no flashing, Reduce Motion = static beam.
- **Despawn**: 3 minutes (PROVISIONAL `WildRareLifetime = 180`); the dino fades out like a defeated NPC (`FadeSeconds`, CODE) and one quiet line
  "The Legendary T-Rex ran away!".
- **First to catch wins, ties impossible**: catches are decided only in the server catch step; each spawn record has a `claimedBy` field
  set once inside that single-threaded step; the first player whose touch the step sees gets it, every later touch in the same step is
  refused ("Too slow!"). The client never reports a catch, it only shows what the server says.
- **Fairness (no camping):** an announced dino spawns at a random valid biome point (NpcPredatorRules.spawnPointOk) at least
  `SpawnMinPlayerDistance = 90` studs from every player, never in the start meadow; its word is capped at Gigantic (re-rolled toward
  the middle of the players in the run, so most of them CAN catch it); the size rule still applies, so it must be smaller than you.
  A player who caught an announced dino gets no beam for the next announced one for 5 minutes (PROVISIONAL), so one big player cannot
  take them all.

### 3.3 Trait tags (from existing systems)

Rolled per spawn, independent of rarity, shown as a small second tag line (icon + word):

| Trait | Existing system (CODE) | What it does when you equip the caught dino | Wild chance (PROVISIONAL) |
|---|---|---|---|
| **Shiny** | `Config.ShinyChance = 0.006`, `EggTraits.roll` | looks only | 0.6 % (no weather gate for wild dinos) |
| **Gold / Emerald / Diamond** | fusion stage (`LowPolyTier` looks, collection `gold/emerald/diamond`) | looks only (no stage stat exists in code) | Gold 1 %, Emerald 0.25 %, Diamond 0.05 % (owner D3) |
| **Ember, Frost, Dewdrop, Seismic, Charged, Aurora, Blood Moon** | `ProgressionConfig.EventMutations`, `MutationLook` badge/tint | the existing perks through `ProgressionRules.multipliers`: e.g. Ember growth 1.18, speed 1.04; Frost growth 1.12; Charged speed 1.10 | the active weather's mutation at its own `chance` (2-8 %), plus the biome's: volcanic Ember, conifer Frost, marsh Dewdrop, badlands Seismic at 3 % |
| **Colour and pattern** | `EggGenetics`, `PatternGenes` (8 patterns, colour tiers Common..Mythic) | the existing colour growth bonus (+1 % per colour tier) | rolled exactly like an egg's genes, so every catch is a full identity |

So the owner's "shiny, gold, diamond, ember" all exist; the catch loop only adds a new SOURCE for them. Perks stay small (growth/speed
inside the run), so the word stays the thing that matters.

## 4. Food as the treadmill

- Food stays exactly as it is (FoodService, `GrowthPerFood = 0.1`, CODE). It now has one clear job: **move your live word up inside this run**.
  About 330 food = one word (section 2.1). Growth still resets every run (CODE: GrowthScore is per run).
- Two ways to play, as the owner described: (a) **big runs**: start Small, eat for about 2.5 minutes, become Big, then catch Small dinos
  in the deeper biomes and carry the best one home; (b) **small increments**: catch the best dino one word below you,
  go home, equip it, repeat. Path (b) climbs one word per run without much eating; path (a) can skip ahead.
- The HUD SIZE plate (GrowthStarEnabled, CODE) shows the live WORD and the next one; the bar fills toward the next word (x1.29), so
  "eat 2 more minutes = Big" is readable. One HUD ladder only: with the catch loop on, the plate uses the five catch words instead of
  BIGGER/BIG/HUGE/GIANT (slice 5).
- Eggs from food (owner decision BD-418, `FoodCatchRate = 12/500`) stay in slices 1-5 (section 5.7).

## 5. Rules and risks

### 5.1 Wild dinos, predators and combat
- **Slice 1:** a new calm herd. Catchable wild dinos only wander (NpcPredatorRules patrol: `PatrolSpeed = 5`, idle, leash, sleep beyond
  `SleepRange = 160`), never bite. The existing predator NPCs (`NpcPredatorsEnabled`, 2..6, CombatEnabled on in the playtest profile) are untouched.
- **Slice 4:** one wild world: a wild dino SMALLER than you flees (new `flee` state, 14 studs/s, below `WalkSpeed = 22`, so you always
  catch up); the same word ignores you; a BIGGER one may chase and bite through the existing NpcPredatorRules chase/windup/bite and
  CombatRules (`ChaseSpeed = 11`: you can always run). The four predator species stop being a separate list; any big wild dino can be the threat.
- Home is refused while a bigger wild dino is chasing you (extend `RunLifecycle.predatorNearby`, `HomeThreatRadius = 30`, CODE today checks only players).
- **Budget:** at most 16 wild dinos per server (PROVISIONAL `WildMax`), spawned only near players, sleeping when nobody is near; low-poly
  model + shell tint (NpcLowPoly, no EditableImage). Above the docs/101 s13 NPC budget of 8, so slice 1 needs a phone number from
  `tools/qa/phone_budgets.json` before the flag goes to real players. Water species spawn only beside pools (slice 4).

### 5.2 Catching
- Server catch step every 0.1 s (`PredationTickSeconds`, CODE): planar distance <= your hit radius + its hit radius (`HitRadius`, the one
  hit-size rule, CODE), vertical within 7 studs, you in an active run, your live rank > its rank, carry not full. Exactly once per wild dino.
- Feedback: the dino pops in a puff of soft sparkles (existing fx), toast "Caught a Small Raptor!", the existing `pickup_hi` cue (no new
  sound, max 2 cues, docs/114 s7), DINOS count pops (HudRules pop). Too big: "Too big! Grow first" with the `ui_click` cue, at most once per 3 s.
- **Carry limit 5** (PROVISIONAL `WildCarryMax`): when full, "Full! Go HOME to keep them" and the Home button glows. This is the trip length.

### 5.3 Losing and keeping
- HOME (`ManualExit`) banks every carried catch in the same exactly-once settlement transaction as run eggs (`settledRuns`, CODE).
- **Defeat loses the carried catches** (the brief, and what gives HOME its meaning). This contradicts OWNER BD-422 "eggs caught are ALWAYS kept,
  also when eaten". LEAD reading: BD-422 is about run EGGS and stays true for eggs; only carried wild catches are lost; soft copy
  "Your dinos ran back to the wild!". **Owner decision D1.**
- Disconnect: catches are kept (LEAD; a crash must not punish a child). Abuse (quitting to dodge a chaser) is limited because nothing else
  is gained and only up to 5 dinos are at stake.

### 5.4 Saves (never rewrite stored profiles)
- A catch credits the existing grouped collection exactly like a hatched copy: `collection[speciesId].base += 1` (or gold/emerald/diamond
  for a wild stage, D3) plus a variant in `entry.variants`, and one identity in the DinosaurIdentity sidecar with
  `origin = {kind = "catch", runId, n}` (CODE origin today: `hatch`, fusion parents).
- **Additive fields only:** `variant.sizeTag` / `instance.sizeTag` (rank 1..5) and `instance.wildRarity`; absent = derived (2.4). The variant key
  gets a `:size<N>` suffix ONLY when a word is present, so every stored key stays byte-identical. `EggTraits.valid` learns to accept the optional
  field. Proof: `verify_rollback.py`, `verify_profile_golden.py` (every Build 020 profile still loads).
- **Storage risk:** the identity sidecar fails closed near 1,000 identities (about 938 KB measured, DinosaurIdentity header). Five catches a run
  reach that in about 200 runs. Slice 6 adds a cap with "Let go" (release a dino for a few crystals); until then the catch is refused with
  "Your dino home is full!" before the cap is reached. Caught Base copies are also fusion donors (6 Base = Gold, CODE), which uses them up.
- Server-authoritative: catches live in server memory per runId (like `runStartedAt`), never in a client-writable attribute; the character
  only shows a read-only count attribute `WildCatchCount`.

### 5.5 Flags and money
- `Config.WildCatchEnabled = false` in source and the default profile, **true in the playtest profile** (docs/157 standing rule), added to
  `release_profiles.py`, the rehearsal list and `verify_switch_on.py`. Later slices get their own flags only where they can be judged alone
  (`WildCatchRareNewsEnabled`, `WildCatchEquipSizeEnabled`).
- **No Robux anywhere in this loop**: no paid catch, no paid lure, no paid carry space, no paid size; spawns are not a paid random item
  (docs/43). The Robux line (handbook s11a) already forbids selling size or power.

### 5.6 Words for children (docs/72)
- HUD plate: **DINOS 3/5**. Tags: **Tiny / Small / Big / Gigantic / Jurassic** (capitalised word, no numbers). Toasts as above.
- Never "catch score", "x1.29" or "rank". `python tools/lint_kid_text.py --baseline` on every slice.

### 5.7 Eggs and hatching in the new loop (LEAD decision, owner delegated 2026-10-16)
- **Keep eggs as the secondary source, unchanged in slices 1-5**; retire nothing. Options: (A) keep (picked), (B) retire run eggs and nests,
  (C) eggs only from catches. Why A: hatching is the only source of new colour/pattern combinations for fusion, the hatch party and the
  Index milestones and daily eggs all hang on it, and BD-418 is an owner number; (B)/(C) would rewrite settlement, nests and the profile
  queue in one go. The catch loop sits on top: a run gives both. Slice 6 re-tunes `FoodCatchRate` downward only if telemetry shows the
  hatch party drowning the catches. Overturn: owner says "retire eggs".

### 5.8 Existing systems reused, not rebuilt
NpcPredatorRules (spawn points, walkable, patrol, sleep, chase, deterministic RNG), NpcPredatorService (model, server-owned physics),
NpcLowPoly + LowPolyDinos (looks), HitRadius, CombatRules (bites), ScaleLadder / HubScaleRules (heights, growth curve), GrowthStarRules +
HudRules (plates, pops), EggTraits / EggGenetics / PatternGenes (traits), LowPolyTier + MutationLook (stage and mutation looks),
RunLifecycle + ProfileRepository settlement (exactly once), DinosaurIdentity (origins), ProfileCollection.equipSpecies (equip),
MyDinos / FusionSelection (filters: add a `size` filter), RareHatch + RareHatchService + HatchNewsChat (chat news), ObjectiveConfig
(T4 "Equip a dino" already exists).

## 6. Slices (one PR each; every slice flag-off by default, ON in the playtest profile)

**Slice 1: size tags, catch smaller, keep at HOME.** Calm wild herd (wander only, `WildMax` 12 to start), each with a billboard word tag
coloured from your view; your live word from growth (everyone starts Small; equip comes in slice 3); touch a smaller one = caught (toast,
`pickup_hi`, DINOS n/5 count); HOME settles the catches as collection entries + identities with `origin.kind = "catch"`; defeat loses them (D1 default).
Files: new `src/shared/WildCatchRules.luau` (words, heights, liveRank, canCatch, biome word roll, carry), new `src/server/WildCatchService.luau`
(spawn via NpcPredatorRules helpers, catch step), new `src/client/WildTagClient.client.luau`, `src/client/PhoneHud` count plate,
`src/server/RunLifecycle.luau` (snapshot), `src/server/ProfileRepository.luau` + `DinosaurIdentity.luau` (credit), `src/shared/EggTraits.luau`
(optional sizeTag), `src/shared/Config.luau`, `tools/release_profiles.py`, `tools/verify_wild_catch.py`, `tests/test_wild_catch.py`, CI line.
**Done when:** `verify_wild_catch.py` proves canCatch for all 25 word pairs, carry cap, exactly-once settlement (HOME twice, reconnect),
defeat drops and disconnect keeps; `verify_rollback.py` and `verify_profile_golden.py` pass; a Studio picture shows green/red tags and the
"Caught" toast with the count, and a second picture shows the caught dino in My Dinos after HOME; default build unchanged.

**Slice 2: rarity + announced rare spawn.** Rarity roll per spawn (3.1), tag shows rarity colour; Legendary/Mythic/Secret: chat line,
beam + edge arrow, 3-minute despawn, first-catch-wins with `claimedBy`, the 90-stud random spot and Gigantic cap, caught line.
Files: `WildCatchRules.luau` (rarity, announce rule, fairness), `WildCatchService.luau`, `src/shared/RareHatch.luau` (spawn/caught text),
`src/server/RareHatchService.luau` (shared rate limit), `src/client/HatchNewsChat.luau`, new beam client, verifier + test.
**Done when:** the verifier shows two players touching in the same step = exactly one owner, the lifetime and cooldown, the text for each
rarity; Studio picture of the chat line and the beam; one spawn forced by a QA switch that stays off in every profile.

**Slice 3: equip a catch, start at its word.** Equip a caught copy in My Dinos (existing `equipSpecies(species, variantKey)`); the run
begins at its word; bodies drawn at word height with the species factor (2.1); hatched copies Small / BIG = Big; My Dinos card shows the
word chip; Fusion/My Dinos filter "Size". Files: `ProfileCollection.luau`, `RunLifecycle.begin`, `Dinosaur.luau` / `DinosaurVisual`
scale input, `MyDinos.luau`, `FusionSelection.luau`, `WildCatchRules.luau`. **Done when:** a Big catch equipped starts the next run Big
(verifier + Studio side-by-side picture of Small and Big starts), T-Rex stays biggest inside a word (number check), old profiles load.

**Slice 4: traits, biome spawn tables, flee and chase.** Trait rolls (3.3), biome word table (2.3), smaller wild dinos flee, bigger ones
chase/bite via NpcPredatorRules + CombatRules, the old predator list folds in, Home blocked by a chaser, water species by pools.
Files: `WildCatchRules.luau`, `NpcPredatorRules.luau` (flee state), `WildCatchService.luau`, `NpcPredatorService.luau`, `RunLifecycle.luau`.
**Done when:** verifier covers flee/chase/ignore by word and per-biome odds within 1 % over 100k rolls; `verify_npc_predators.py` still passes;
Studio pictures of an Ember tag and a chase.

**Slice 5: UI and feel.** SIZE plate on the five words, carry-full card and glowing Home, run summary "You kept 4 dinos!", tutorial goals
("Catch a dino", "Bring 3 dinos home" in ObjectiveConfig), tag plate art drafted as a reviewed art task (no code-drawn final art, docs/72).
**Done when:** owner OKs the tag/plate mock first (small-slice rule 2026-11-18), phone + desktop pictures, text >= 14 px, targets >= 44 px.

**Slice 6: storage and balance.** Dino-home cap + "Let go" for crystals, telemetry on run length / catches per run / word climb per run,
retune `WildCatchStepRatio`, spawn and carry numbers, `FoodCatchRate`. **Done when:** a playtest telemetry table shows median run 1-3 min
and about one word climbed per 1-2 runs, or the change that gets there.

## 7. Owner decisions (only the real taste/balance calls)

1. **D1 Defeat loses the dinos you carry?** Recommended **yes** (that is what makes HOME matter; eggs stay kept per BD-422; soft "Your dinos
   ran back to the wild!"). Alternative: keep them always (calmer, but then HOME is just a button).
2. **D2 The word decides, not the species.** Recommended **yes**: a Big Compy catches a Small T-Rex, and bodies are drawn to their word
   (T-Rex still the biggest INSIDE each word, x1.10). Alternative: species height counts too (a Tiny T-Rex would beat a Small Compy), which
   keeps today's sizes but makes the words lie.
3. **D3 A wild Gold/Emerald/Diamond is a real fusion stage?** Recommended **yes, very rare** (1 % / 0.25 % / 0.05 %): a jackpot catch that
   counts on the ladder. Alternative: a "golden look" only, so fusion stays the only way to a real Gold.

## Mismatches noted (for docs/116)
- "Catches" today = run eggs (AGENTS.md); this loop uses `WildCatch` names and shows "DINOS" to keep them apart.
- BD-422 "eggs caught are always kept" vs "losing a run loses its catches": D1.
- BD-992 T-Rex biggest vs owner's size words as a dino attribute: D2 (2.1 keeps the T-Rex biggest inside each word).
- docs/115 SS9 hides a secret's name in hatch news; the owner's spawn example names it ("Secret Honey T-Rex"); LEAD: spawn news names it.
  There is no "Honey" colour in code; the colour name comes from ProgressionConfig colours.
- AGENTS.md says a fusion stage gives a guaranteed permanent stat improvement; no such stat exists in code (stage = looks, LowPolyTier).
