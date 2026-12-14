# 264 Name tags and modifier labels: one system for every surface (BD-1398, 2026-12-10)

Written 2026-12-10. **Status: spec only, nothing built.** No game code, no profile change; the default build is unchanged.
Labels: **OWNER** (owner said it), **LEAD** (UX proposal, owner may overrule; owner delegated design 2026-10-16), **CODE** (what the
source does today), **PROVISIONAL** (number not final).

**OWNER 2026-12-10:** work on "the ways we show name tags and modifiers of dinos to the player, things like shiny, tiny, big, gold, etc."
Sister specs written in parallel: dino SIZES ([docs/263](263-dino-sizes.md)) and how modifiers LOOK on the 3D model ([docs/265](265-modifier-looks-on-model.md)). This page owns only the
**text / badge / tag layer**: words, chips, colours, order, distance rules and which surface shows what. If 263 or 265 rename a word or
change a number, they win for their own area and the tables here follow.

Mock pictures (test Studio, edit mode, SurfaceGui stand-in for a BillboardGui; drafts, not final art):
- `docs/evidence/2026-12-10-name-tags/01-tag-mock-five-cases.jpg`: five Compys: Common plain, Rare Small + Shiny, Epic Big + Gold, Legendary Tiny + Gold + Shiny + "+2", an Uncommon dino at HOME with Ember + Frost.
- `docs/evidence/2026-12-10-name-tags/02-tag-mock-close-many-modifiers.jpg`: close-up of the busiest tag.
- `docs/evidence/2026-12-10-name-tags/03-tag-mock-far-45-studs-world-scaled.jpg`: the same tags 45 studs away, drawn world-scaled: the words shrink to about 8 px, which is exactly why the real tag must be a fixed-pixel BillboardGui with the distance steps of section 5.

## 1. What the game really has (audit, CODE)

### 1.1 Every modifier name

| Group | Words the player can see | Where it lives (CODE) | Stored on a dino? |
|---|---|---|---|
| **Size word** | Tiny, Small, Normal, Big, Gigantic, Jurassic | `WildCatchRules.WordNames` ([docs/261](261-catch-loop.md) s2) | yes, `variant.sizeTag` (wild catches, additive) |
| **BIG trait** (hatch) | "BIG" | `EggTraits.roll` (`Config.BigChance` 3 %), `variant.big` | yes, boolean; `WildCatchRules.playerWord` already maps it to the size word Big |
| **Shiny** | "Shiny" / "SHINY" | `EggTraits.roll` (`Config.ShinyChance` 0.6 %, irregular weather), `variant.shiny`; glint `ShinyEffects` | yes, boolean |
| **Stage** (fusion) | Gold, Emerald, Diamond (and Base, never shown as a tag) | `FusionSelection` tiers, `LowPolyTier` looks, icons `tier_gold/emerald/diamond` | yes, collection `gold/emerald/diamond` |
| **Mutation** (weather) | Dewdrop, Charged, Frost, Seismic, Ember, Aurora, Blood Moon | `ProgressionConfig.EventMutations`, `MutationLook` (badge colour, rim), icons `mutation_*` (Blender, [BD-190](kanban/rows/BD-0190.md)) | yes, `variant.mutationId` (one at most) |
| **Egg condition** | Cracked, Dirty, Normal, Rainbow, Astra | `ProgressionConfig.Conditions`, `genes.conditionId` | yes |
| **Colour gene** | Cream, Blue, Stone ... (with a colour tier Common..Mythic) | `ProgressionConfig.EggColors` | yes, `genes` |
| **Pattern gene** | Plain + 8 patterns | `ProgressionConfig.EggPatterns` | yes, `genes.patternId` |
| **Rarity** | Common, Uncommon, Rare, Epic, Legendary, Mythic (+ Secret) | `Config.SpeciesRarityNames`, `Theme.RarityColors`, icons `rarity_*` | species property; wild spawns roll their own (docs/261 s3.1) |
| **Class** | Ground, Fly, Water, Armored | `ClassBadge`, `ClassInfo`, icons `class-*` | species property |

### 1.2 Where names and modifiers are shown today (CODE)

| Surface | File | What it shows | Problems |
|---|---|---|---|
| Overhead tag, **wild dinos** | `WildTagClient.client.luau` (flag `WildCatchEnabled`) | one line "Small 74" in green / white / red, 24 px, no plate | no species name, no rarity, no traits (docs/261 s3 wants them, slices 2 and 5) |
| Overhead tag, **your own / other players' dinos** | none: `Dinosaur.luau` sets `DisplayDistanceType = None` | nothing | other players' size number is not visible, though the catch loop is all about who is bigger |
| HUD | `PhoneHud.client.luau` (size word plate behind `GrowthStarEnabled`) | "BIG" in caps | caps vs Title case elsewhere |
| Hatch reveal ribbons | `HatchSequence.luau` + `HatchTagLayout.luau` | "SHINY" gold ribbon left, "BIG" purple ribbon right, mutation in `MutationReveal` | Shiny = gold here, Gold stage = gold too |
| My dinos cards | `DinoIndexPanels.luau` (pills) + `MutationBadge.luau` | SHINY pill gold, BIG pill purple, stage pill (GOLD, EMERALD ...), mutation chip with icon | three tags in three styles on a 120 px card |
| Dino detail | `DinoIndexPanels.luau` "Special" row | "Shiny • BIG • Ember" as plain text | words differ from the card (Shiny vs SHINY) |
| Fusion | `FusionMenu.luau`, `FusionSelection.luau` | "Shiny!" / "Not shiny", "BIG!" / "Not BIG", purple chips; odds headings "Shiny" / "BIG" / "Event" | Shiny is purple here, gold on cards; "Event" vs "Mutation" for the same thing |
| Previews | `PreviewTraits.luau` | "SHINY + BIG" in one label | a fourth spelling |
| Settings | `SettingsMenu.luau` | "SMALL / NORMAL / BIG" (UI size, not dino size) | same words, other meaning (fine, different screen) |

**Findings (CODE):**
1. **Shiny has four looks:** gold pill (cards, hatch ribbon), purple chip (fusion), plain text (detail), "SHINY + BIG" label (previews). No Shiny icon exists (`AssetSlots` has none; the glint texture `rbxassetid://70885382548001` did not load in the test Studio).
2. **Gold means three things:** the Legendary rarity colour (`Theme.Colors.gold`), the Gold fusion stage (`StageColors.gold = C.gold`) and the Shiny pill. A kid cannot tell "Legendary", "Gold" and "Shiny" apart by colour.
3. **BIG vs Big:** the hatch trait says "BIG" (caps), the catch loop says "Big" (word in a size scale). They are the same thing in the catch maths (`playerWord`).
4. **Word clashes:** "Normal" is both a size word and an egg condition; "Ember" and "Astra" are both modifiers and trail names; "Rainbow" is an egg condition.
5. **Real art already exists** for 7 mutation icons, 3 stage icons and 6 rarity badges; only Shiny and the size words have none. The Gold stage icon reads as a hand or claw at 22 px (picture 02): check it at tag size.
6. **No overhead name tags for player dinos at all** (Roblox names are hidden).

## 2. What top games do (benchmark, skill `genre-benchmark`)

Sources: own local reference captures (`be-dino-reference-shots`, not in the repo: Ride a Dino sheet picture 05 and 01, Steal an Egg sheet pictures 02, 09, 16) and web guides. Fandom wikis refused automated reads (HTTP 402) and several guide sites gave no picture of the label itself: anything marked **unverified** was not seen.

| Game | How the tag looks | Source |
|---|---|---|
| **Ride a Dino** (closest to our catch loop) | stacked outlined text, no plate: size word small on top ("TINY"), rarity word big in rarity colour ("Rare" blue), species name white, then "Required 128" (stamina number in green). Inventory tooltip: modifier + size as a coloured prefix line ("MAGMA COLOSSAL", each word in its own colour), species, rarity word, income. | local capture, Ride a Dino sheet 05 and 01 |
| **Steal an Egg** | three outlined lines, no plate: rarity word in rarity colour ("Mythic" red, "Common" grey), name with the modifier as a prefix ("Golden Chicken", "Rainbow Ostrich", "Silver Scorpion"), income in green ("$86K/s"). | local capture, Steal an Egg sheet 02, 09, 16 |
| **Steal a Brainrot** | Gold, Diamond, Rainbow ... are colour looks on the model plus a name prefix; a sister game (Roller for Brainrots) writes the mutation word above the head. Overhead layout itself **unverified**. | [sportskeeda](https://www.sportskeeda.com/roblox-news/all-mutations-effects-steal-brainrot), [progameguides](https://progameguides.com/roblox/roller-for-brainrots-mutations-traits-guide/) |
| **Pet Simulator 99** | variants stack in the name: Golden, Rainbow, Shiny, Huge, Titanic ("Shiny Rainbow Huge ..." as traded names); Golden and Rainbow are made by combining copies (10 Golden = 1 Rainbow), Shiny comes from hatching. Card badge look **unverified**. | [twinfinite](https://twinfinite.net/guides/rainbow-pets-pet-simulator-99/), [talkandroid](https://www.talkandroid.com/73859-pet-simulator-99-ultimate-values-list/) |
| **Adopt Me** | one-letter coloured badges on the pet icon: green N (Neon), purple M (Mega Neon), F / R (Fly / Ride), in a fixed order (N first, then F, R). | [eldorado](https://www.eldorado.gg/blog/?p=19541), [Uplift help](https://upliftgames.helpshift.com/hc/en/3-adopt-me/faq/41-neon-faq) |
| **Grow a Garden** | mutations are visible as glows / tints on the crop; the list is read by hovering the crop or in the inventory; mutations stack (49+ kinds). Exact label look **unverified**. | [pockettactics](https://www.pockettactics.com/grow-a-garden-mutations), [progameguides](https://progameguides.com/roblox/all-mutations-in-grow-a-garden-roblox/) |
| **Sol's RNG** | the "1 in N" chance sits above the aura name in the inventory; very rare finds notify the whole server. | [allthings.how](https://allthings.how/sols-rng-aura-tier-list-every-rarity-and-drop-rate-ranked/) |

**Patterns worth copying:**
- P1 **Rarity word in its colour above the name** (Ride a Dino, Steal an Egg). We have the colours.
- P2 **Modifiers become part of the name** ("Golden Chicken", "MAGMA COLOSSAL"): the name itself tells the story. Kids read one name.
- P3 **Fixed order** of short badges (Adopt Me N-F-R), so the same dino always reads the same.
- P4 **The number that matters is its own coloured element** (Ride a Dino "Required 128" green; Steal an Egg income green).
- P5 **No plates over the world**: outlined text floats; plates only for small badges.
- P6 **Server-wide news** for the rarest finds (Sol's RNG, Steal an Egg; ours is docs/261 s3.2).

## 3. The tag anatomy (LEAD)

One model, three sizes (world tag, card, reveal). Rows from top to bottom; the dino is under the last row.

```
            Legendary                 <- 1 RARITY word, rarity colour, outlined (hidden for Common on own/HOME dinos)
      Tiny Compy  [33]                <- 2 NAME = size word + species, white outlined; NUMBER chip in catch colour (wild + other players only)
   [Gold] [* Shiny] [+2]              <- 3 MODIFIER chips: icon + word, own colour, max 2 + "+N"
              (dino)
```

1. **Rarity word** (row 1): `Theme.RarityColors`, Title case, 18 px on the world tag. Common is shown on wild dinos (players compare) but hidden over HOME and other players' dinos to save space. Secret: the word "Secret" in its [docs/149](149-secret-species.md) look.
2. **Name** (row 2): `<size word> <species>`. The size word is part of the name (pattern P2), because size is the whole catch loop; **Normal is never written** ("Compy", not "Normal Compy"). The hatch BIG trait shows as the size word Big (finding 3). Species name from `Config.SpeciesDisplayNames`. 24 px, white with a 3 px ink outline ([docs/240](240-cohesion-style-bible.md) R2: white with outline on the world).
3. **Number chip** (row 2, right of the name): the size number (docs/261 D2) on a small chip filled with the catch colour (green = you can catch it, white = about the same, red = bigger than you, grey = under half of yours), ink text 22 px. Shown on wild dinos and other players' dinos only. Colour is never the only signal: red tags also make the number chip shake once when you bump (docs/261 "Too big!").
4. **Modifier chips** (row 3): the existing `ChipStyle.Small` chunky tag (rounded rectangle, 2 px ink outline, flat fill, FredokaOne, ink text 16 px) with the icon at the left. **At most 2 chips, then a dark "+N" chip** (N = how many more). The "+N" chip opens nothing in the world; the full list is on the card.

### 3.1 Order when a dino has many modifiers (LEAD)

Fixed order, rarest and most valuable first (pattern P3). The first two win a chip, the rest go into "+N".

| Priority | Group | Shown as | Notes |
|---|---|---|---|
| 1 | Stage: Diamond > Emerald > Gold | chip with the `tier_*` icon | only one stage at a time; Base never shown |
| 2 | Shiny | chip with a sparkle icon | |
| 3 | Mutation (one) | chip with the `mutation_*` icon | |
| 4 | Egg condition: Astra, Rainbow | chip | Normal never shown; Dirty and Cracked are card-only (a negative word over the head teases) |
| - | Colour and pattern genes | never on the world tag | card and detail only (they are the dino's look, not a modifier) |
| - | Class | never on the tag | card and detail (class row) |

Example: Tiny + Gold + Shiny + Ember + Rainbow = name "Tiny Compy", chips [Gold] [Shiny] [+2].

### 3.2 Words, colours and icons per modifier (LEAD, colours from the existing tables)

| Modifier | Word on the chip | Fill (rgb) | Icon | Status of the icon |
|---|---|---|---|---|
| Gold | Gold | 255, 210, 43 (`Theme.Colors.gold`) | `tier_gold` | exists; reads as a hand at 22 px, check (finding 5) |
| Emerald | Emerald | 46, 196, 120 (`StageColors.emerald`) | `tier_emerald` | exists |
| Diamond | Diamond | 150, 230, 255 (lighter than Rare blue 46, 206, 255) | `tier_diamond` | exists |
| Shiny | Shiny | 255, 250, 220 cream white (the glint colour of `ShinyEffects`) + gold star icon | new **sparkle icon** | **missing: art task** (Blender, [docs/72](72-ui-copy-and-asset-standards.md)) |
| Dewdrop ... Blood Moon | the `MutationLook` name (Blood Moon has a space) | `MutationLook.badge` | `mutation_*` | exist (BD-190) |
| Rainbow (egg) | Rainbow | rainbow gradient (5 stops) on cream | rainbow egg icon | egg picture exists (`resources/ui/v2/stage/eggs`), crop needed |
| Astra (egg) | Astra | 112, 255, 205 to 255, 130, 232 (the Astra trail colours) | astra egg icon | egg picture exists, crop needed |
| "+N" | +2 | 42, 40, 53 (`Theme.Colors.panel`), white text | none | - |

**Colour rules:**
- **Shiny is never gold** any more (finding 2): gold belongs to the Gold stage chip, and to the Legendary word only in row 1 (docs/240 R4: rarity colours only on rarity things). Shiny = cream white + gold star, matching the warm white glint on the model.
- **BIG is never purple** any more: size has no chip; it is a word in the name.
- Every chip has an icon AND a word: never colour only (colour-blind and kid rule).

### 3.3 Kid words (docs/72, `lint_kid_text`)

- **Modifier words are written in CAPS** ("SHINY", "GOLD", "VOLCANO", "BIG"), like Ride a Dino's "MAGMA COLOSSAL" (OWNER 2026-12-13, [docs/115](115-decisions-log.md); this replaces the earlier Title case rule). Species names, rarity words and sentences stay Title case ("Compy", "Legendary", "Caught a Shiny Compy!"). No "!" in tags (the hatch reveal may say "Shiny!" once, as a moment, not a tag).
- One word per chip (Blood Moon is the one two-word name). No "Not shiny", no "yes / no" rows: a dino without a modifier simply has no chip.
- Same word on every surface: "Mutation" everywhere (fusion's "Event" heading becomes "Mutation"); "Big" everywhere.
- Word clashes (finding 4): "Normal" is never written as a size or as a condition. Ember / Astra keep their names on trails (a different screen, a different picture); no change needed.

## 4. Where each surface shows what (LEAD)

| Surface | Rarity | Name (size + species) | Number chip | Modifier chips | Genes (colour, pattern) |
|---|---|---|---|---|---|
| **Wild dino** (catch loop) | yes, all rarities | yes | yes, catch colour | max 2 + "+N" | no |
| **Other players' dinos** | no (their player name in small white instead) | yes | yes, catch colour (who can catch whom) | max 1 + "+N" | no |
| **Your own dino** | no | no tag over your own head (the HUD SIZE plate says it, or with `RunHudV3Enabled` the size number in the run HUD stat stack, [BD-1473](kanban/rows/BD-1473.md); a tag over yourself hides your dino on a phone) | HUD plate / run HUD v3 | no | no |
| **HOME / zoo dinos** (caught, docs/261) | Uncommon and up | yes | no | max 2 + "+N" | no |
| **Hatch reveal** | big rarity word ([BD-1393](kanban/rows/BD-1393.md) owns the reveal words) | yes, big | no | ALL chips, popping in one by one in the priority order (the ribbons of `HatchTagLayout` become these chips) | gene chips (BD-1393) |
| **My dinos card** (120 px) | card fill colour ([docs/243](243-menus-like-top-games.md) G4) | species + size word | no | 1 chip + "+N" in the band under the thumbnail ([BD-507](kanban/rows/BD-0507.md) layout) | pattern line |
| **Dino detail** | yes | yes | yes (white, its own number) | all chips, wrapped | colour + pattern rows |
| **Dino Index** | card fill | species | no | no (variants list shows chips) | - |
| **Fusion** | card fill | yes | no | all chips; odds headings use the same words ("Shiny", "Mutation", "Big") | yes |
| **Shop / potions / eggs odds** | rarity words | - | - | odds lines use the same words and icons ("Shiny 0.6 %" with the sparkle icon) | - |
| **Toasts / chat news** | rarity word | full name with modifiers as prefix words: "Caught a Shiny Tiny Compy!", "Legendary Gold T-Rex has spawned!" | - | words only (chat has no icons) | colour name in news (docs/261 s3.2) |

Text order in a sentence (toasts, news, chat): `<stage> <Shiny> <mutation> <size word> <species>`, e.g. "Gold Shiny Ember Big Raptor". Same priority as the chips, so the name always reads the same (pattern P2).

## 5. Distance and phone readability (LEAD, numbers PROVISIONAL)

- **Fixed pixel size:** the world tag is a `BillboardGui` sized in pixel offsets (as `WildTagClient` does today), never in studs, so text never shrinks under 14 px (picture 03 shows what world-scaled tags do at 45 studs). `AlwaysOnTop` on, `LightInfluence` 0.
- **Text sizes on the world tag:** name 24 px (phone 22), rarity 18 px, number 22 px, chip word 16 px with an 18 px icon (all >= the 14 px floor; [docs/114](114-handbook.md) s4.4).
- **Steps by distance** (studs, from the camera):

| Distance | What is shown |
|---|---|
| 0 to 30 | full tag (3 rows) |
| 30 to 60 | name + number only; chips shrink to icons only (no words), "+N" stays |
| 60 to 300 | wild dinos you can catch (green) only: the number chip alone (it is what the finder arrow leads to) |
| > 300 or behind a wall | hidden |

- **Crowd cap:** at most 6 full tags at once (the 6 nearest); the others use the 30 to 60 step. Phone: at most 4 full tags (docs/261 near cap 6).
- **Width cap:** a tag is at most 220 px wide; a long name ("Gigantic Parasaurolophus") wraps never: it shrinks to 18 px, then drops the size word to a small line above the name.
- **No overlap with the dino's own FX:** the tag sits 1 stud above the head (bounding box top), docs/265 auras and mutation mist stay below it.
- **Motion:** a new tag fades in (0.15 s); no bobbing (calm, [docs/87](87-vision-and-feel-guide.md)). Reduce Motion: no fade.

## 6. Implementation proposal (kanban rows, spec first; nothing built here)

All behind one new flag `DinoTagsEnabled` (off by default; playtest profile under the [docs/157](157-playtest-profile-newest-features.md) rule once built). Additive only: no profile field changes (every modifier is already stored).

The studio mock stays in the shared test place as `workspace.NameTagMocks` (x 130 to 178, z 0), each case with a case title over it.

| Row | Pri | What | Depends |
|---|---|---|---|
| [BD-1398](kanban/rows/BD-1398.md) (this) | P1 | spec + mock (this page) | - |
| [BD-1411](kanban/rows/BD-1411.md) | P1 | **Pure tag model** `src/shared/DinoTagModel.luau`: given a dino (species, sizeTag/big, shiny, stage, mutationId, conditionId, rarity) and a surface, returns {rarity, name, number?, chips[], more}; order, max chips, words and colours from the existing tables; `tools/verify_dino_tags.py` drives every combination and checks words against `lint_kid_text` | spec |
| [BD-1412](kanban/rows/BD-1412.md) | P1 | **One chip widget** for every surface: extend `MutationBadge.chip` into a `ModifierChip` (icon + word, ChipStyle.Small) for stages, Shiny, mutations, conditions; replace the SHINY / BIG pills, fusion chips and `PreviewTraits` label; fix the Shiny / BIG colours and caps | BD-1411 |
| [BD-1413](kanban/rows/BD-1413.md) | P1 | **Wild tag v2** in `WildTagClient`: 3 rows from the model, distance steps and crowd cap (section 5); joins docs/261 slices 2 and 5 | BD-1411, [BD-1395](kanban/rows/BD-1395.md) |
| [BD-1414](kanban/rows/BD-1414.md) | P2 | **Other players' and HOME dino tags** (player name + size number; zoo tags) | BD-1411, BD-1413 |
| [BD-1415](kanban/rows/BD-1415.md) | P2 | **Hatch reveal chips**: ribbons become modifier chips popping in priority order (with BD-1393 for the rarity and gene words) | BD-1412, BD-1393 |
| [BD-1416](kanban/rows/BD-1416.md) | P2 | **Art: Shiny sparkle icon** (Blender, 128 px like `mutation_*`) + Rainbow / Astra condition icons cropped from the egg renders + a check of `tier_gold` at 22 px; asset registry lines ([docs/77](77-asset-registry.md)) | spec |
| [BD-1417](kanban/rows/BD-1417.md) | P2 | **Words pass**: same words in toasts, chat news, fusion odds headings ("Event" -> "Mutation"), detail "Special" row; lint baseline shrinks | BD-1411 |
| [BD-1418](kanban/rows/BD-1418.md) | P2 | **Phone + Studio pass**: real BillboardGui tags in play mode at 828 x 374 and desktop, 0 / 30 / 60 / 120 studs, 6+ dinos on screen | BD-1413, BD-1414 |

## 7. Owner questions (taste calls only)

1. **Name line or chips?** LEAD pick: the size word in the name ("Tiny Compy") plus modifier chips under it (the mock). Option B: everything in the name like Steal an Egg ("Gold Shiny Tiny Compy"), no chips: shorter tag but long names. **ANSWERED (LEAD 2026-12-10, [docs/115](115-decisions-log.md)):** the LEAD pick, size word in the name plus chips. The Ride a Dino research (size is its own word tier, separate from the species and the one mutation) agrees.
2. **Shiny colour:** LEAD pick: cream white chip with a gold star (gold stays for the Gold stage and Legendary). Option B: a rainbow shimmer chip (like PS99 / Steal a Brainrot "Rainbow"), but then it clashes with the Rainbow egg. **ANSWERED (OWNER 2026-12-10, via the lead):** cream with a star sparkle, not rainbow.

## 8. Not verified

- The mock is a SurfaceGui stand-in in edit mode, not a BillboardGui in play mode; no phone, no real distance steps, no motion.
- The Shiny star in the mock is a text glyph stand-in; the real icon is an art task (row 6).
- Grow a Garden, Pet Simulator 99 and Steal a Brainrot label looks were not seen (wiki pages refused automated reads); only the Ride a Dino and Steal an Egg patterns are from captures.
