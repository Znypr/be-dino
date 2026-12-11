# 129 Owner Studio smoke checklist before friends session 1 (written 2026-10-16)

Label: **OWNER CHECK LIST**. Everything below passed offline checks only; nobody has looked at or listened to it in Studio. Source: [125 go / no-go](125-friends-playtest-go-no-go.md) (PR #254), [114 handbook](114-handbook.md) (vibe words, section 0), [07 kanban](07-kanban.md). Peaceful is excluded (being removed). Golden Drumstick ([BD-207](kanban/rows/BD-0207.md)) is flag off: skip.

**How to use:** play the playtest build in Studio (desktop) top to bottom; tick each line. **BLOCKS** = fix or switch off before inviting friends (session 1). **NICE** = look when you have time; does not block.
**Vibe check for every line:** does it feel polished, satisfying, calm, bubbly, friendly, vibrant? (Overall feel, not a literal rule: a dim cave can still be colourful.)
**How to report a problem:** one line in chat: `<BD id> <place> <what you saw>` plus a screenshot if you can, for example `BD-292 cave sign: text blurry at the potion station`. Say "heard" or "unheard" for sounds. If the in-game Feedback button exists in your build (see 12), use it instead.

Cave items: the owner put the cave hub in session 1 (2026-10-16), so `CaveHub` is ON in the playtest profile (PR #254, docs/125) and the cave checks below BLOCK session 1. Items marked (open PR) are not on main yet; check them once merged.

**Current readiness doc: [145](145-session1-readiness-2026-10-17.md)** (offline audit of this list on main b616687, 15-step lead Studio pass in its s5). Corrections of 2026-10-17 are applied in s6 and s10 below.

## 1. Sanctuary / hub (first screen)
| BD | Look at | Good looks like | Level |
| --- | --- | --- | --- |
| [BD-377](kanban/rows/BD-0377.md), [BD-365](kanban/rows/BD-0365.md)..368 | Welcome card, run-start hint, first-run copy | Short kid words, no "5m 0s", nothing clipped, first egg arrives in about 60 s | BLOCKS |
| [BD-389](kanban/rows/BD-0389.md) | Sanctuary dino after hatching a new species | Low-poly dino, not the old blocky one | BLOCKS |
| [BD-390](kanban/rows/BD-0390.md) | Any menu text and pickup numbers (+0.6) | Light fill with dark outline, readable on busy backgrounds | BLOCKS |
| [BD-422](kanban/rows/BD-0422.md) | Get eaten on purpose, check the egg count | You keep your eggs; copy says so | BLOCKS |

## 2. Cave (on in the playtest build; owner 2026-10-16)
| BD | Look at | Good looks like | Level |
| --- | --- | --- | --- |
| #251 cave cosy pass ([BD-293](kanban/rows/BD-0293.md) family) | Show-off pedestal height | The dino stands ON the pedestal top, feet touching, not sunk or floating; camera sees the whole dino | BLOCKS |
| #251 | Lamp flicker | A slow, soft warm breathing glow; never strobing, never a hard on/off; Reduce Motion stops it | BLOCKS |
| [BD-292](kanban/rows/BD-0292.md) | Signs (stations, potions, fusion) | Text readable from 10 studs away in the dim light, self-lit, no blur | BLOCKS |
| [BD-399](kanban/rows/BD-0399.md), [BD-383](kanban/rows/BD-0383.md), [BD-398](kanban/rows/BD-0398.md) | Overall light, then wait for weather | Dim, lamp-lit, still colourful (amber crystals, warm props); no rain, snow or storm effects inside | BLOCKS |
| [BD-382](kanban/rows/BD-0382.md) | Open one station, tap another rail button | One tap travels; no two-click dead end | BLOCKS |
| [BD-401](kanban/rows/BD-0401.md), [BD-400](kanban/rows/BD-0400.md) | Crystals in shops and HUD | Amber / yellow, never blue-purple in a shop | NICE |

## 3. Run start
| BD | Look at | Good looks like | Level |
| --- | --- | --- | --- |
| [BD-366](kanban/rows/BD-0366.md) | Press play, start a run | Run begins fast, camera smooth, no panic copy | BLOCKS |
| [BD-396](kanban/rows/BD-0396.md) | "Follow the glow" guide | Soft green sparkle trail you notice in daylight, points to the station | NICE |

## 4. Food field
| BD | Look at | Good looks like | Level |
| --- | --- | --- | --- |
| [BD-386](kanban/rows/BD-0386.md) | Eat 10 food, watch size | Dino grows slowly (about 5x slower than before), size bar moves visibly | BLOCKS |
| [BD-387](kanban/rows/BD-0387.md), [BD-167](kanban/rows/BD-0167.md) | Food density and look | Plenty of food in each biome, readable, no floating food; frame rate steady | BLOCKS |
| [BD-395](kanban/rows/BD-0395.md), [BD-416](kanban/rows/BD-0416.md), [BD-417](kanban/rows/BD-0417.md) | Trees, rocks, bushes on slopes | Bottoms touch the ground; nothing sunk or floating | NICE |
| [BD-388](kanban/rows/BD-0388.md) | Low-poly dino walking | Eyes and nostrils stay fixed on the head; only legs, tail and a small head peck move | BLOCKS |
| [BD-418](kanban/rows/BD-0418.md) | Stopwatch a 5-minute run | About 15 eggs on the EGGS plate (write the number down) | BLOCKS |

## 5. Egg reveal party (after the run)
| BD | Look at | Good looks like | Level |
| --- | --- | --- | --- |
| [BD-044](kanban/rows/BD-0044.md), #260 hatch ladder (open PR) | Reveal ORDER of a 12 to 15 egg batch | One egg at a time, ordinary first and rarer later (rising excitement), 1 s each, Skip all works | BLOCKS |
| [BD-397](kanban/rows/BD-0397.md) hatch v2 | Hatch animation (flag off: skip unless you turn `HatchV2` on) | Paint-bucket coats, crack, burst; calm, no flash | NICE |
| [BD-162](kanban/rows/BD-0162.md) | Mutation hatch | Soft burst and calm loop, nothing harsh | NICE |
| [BD-420](kanban/rows/BD-0420.md) | Earn extra nests (long run) | Nests beyond five spots turn into crystals with a toast "Nests full!" | NICE |
| BD-365 | First two eggs | Never Cracked; Cracked later reads gentle and funny | BLOCKS |

## 6. Rare hatch
| BD | Look at | Good looks like | Level |
| --- | --- | --- | --- |
| [BD-428](kanban/rows/BD-0428.md) (merged #243) | Hatch a Legendary, Shiny or mutation (test grants are forbidden by `verify_release`; use [141](141-board-hygiene-stuck-rows.md) script B: F2, Blood Moon, Food x10, Mutation x10, catch about 15 food, open the mutated egg) | Banner and confetti when the reveal lands, warm `shiny_bang` sound, another player sees one short banner; not spammy | BLOCKS for session 2, NICE for session 1 |
| BD-428 | Reduce Motion / Effects Off | Banner and sound, no confetti | NICE |

## 7. Shops
| BD | Look at | Good looks like | Level |
| --- | --- | --- | --- |
| [BD-430](kanban/rows/BD-0430.md) (PR #259 label) | Egg odds wording in Buy Egg and Conditions shop | Says "Cracked is X%" separately from "hatches Y%"; no jargon; numbers match the config | BLOCKS |
| BD-430 | Crystals tab packs | Each pack button shows its price ("R$ 45") when Roblox knows it, "Price soon" when it does not (packs off: "Coming soon!" above); never "..." or a cut-off label | BLOCKS |
| [BD-393](kanban/rows/BD-0393.md) | Aura and Trail shop headers | "For: <your dino>" shown | NICE |
| [BD-394](kanban/rows/BD-0394.md) | Conditions shop eggs | Large, readable condition eggs | NICE |
| [BD-405](kanban/rows/BD-0405.md), [BD-391](kanban/rows/BD-0391.md) | Fast travel perk in Crystal Shop (flag off) | Skip unless you turn `FastTravelPerk` on | NICE |

## 8. Settings
| BD | Look at | Good looks like | Level |
| --- | --- | --- | --- |
| [BD-081](kanban/rows/BD-0081.md) | Settings > Sound | Sliders work; volume never loud or sharp | BLOCKS |
| Effects / Reduce Motion | Toggle both | Goals and FX switch to calm static versions | NICE |

## 9. Goals panel
| BD | Look at | Good looks like | Level |
| --- | --- | --- | --- |
| [BD-427](kanban/rows/BD-0427.md) (merged #245; #248 species / colours / patterns / mutations) | Hub Goals panel | Three goal lines (collect, favourite to Diamond, play new dinos), progress counts that match what you own, short kid copy, fits on one screen | BLOCKS |

## 10. Class picker and dino page
| BD | Look at | Good looks like | Level |
| --- | --- | --- | --- |
| [BD-423](kanban/rows/BD-0423.md), #250 (open PR) | Dino page class line and picker | One short class line under the species name (Ground / Fly / Water / Armored) plus a feel hint; no overlap with stats or buttons; every owned dino can be equipped | NICE for session 1 (but `ClassMovementEnabled` is ON in the playtest profile, so Fly glide and Water dash are live: walk them in the lead Studio pass, [145](145-session1-readiness-2026-10-17.md) s5 step 2) |
| [BD-246](kanban/rows/BD-0246.md) | Fly glide, Water dash | `ClassMovementEnabled` is ON in the playtest profile (docs/145 s3): smooth, not twitchy; the audit suggests treating this as BLOCKS because friends will feel it | NICE (145 suggests BLOCKS) |

## 11. Sound Lab (Settings > Sound > SOUND LAB)
| BD | Look at | Good looks like | Level |
| --- | --- | --- | --- |
| BD-081, [BD-343](kanban/rows/BD-0343.md) | Press PLAY on each cue, list is grouped by category | Soft, round, short, no harsh highs; hatch rarity sting is not doubled; mark each "keep" or "change" | NICE (sounds are all unheard, but any harsh one BLOCKS) |

## 12. Feedback button (#261, open PR)
| BD | Look at | Good looks like | Level |
| --- | --- | --- | --- |
| #261 / [128](128-playtest-feedback.md) | Small Feedback button in the hub | Easy to find, 44 px or bigger, opens a short friendly form, sends without lag; friends can use it | BLOCKS only if you want friends to report from inside the game |

## Result
Write the date, build, and tick count in the release record ([55](55-playtest-release-runbook.md)). Any BLOCKS line that fails: say so in chat and we switch the feature off or fix before the session. Anything you did not look at stays "not verified" in the kanban.
