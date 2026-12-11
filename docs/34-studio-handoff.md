# Build 020: Integrated Main Test Handoff

**Active handoff for GitHub `main`, Build `redesign-020` (2026-10-08).** Use [current integration/remaining gates](44-main-integration-checklist.md), [canonical tasks](07-kanban.md) and `build/BeDino-Latest.rbxlx`. GitHub integration is not a Roblox published release. The similarly named `BeDino-019-DisposableAcceptance` Studio copy was later synced to Build 020; place filenames are not build verification.

The legacy notes below came from `redesign/resources-and-core-fixes` **before the Build 020 main merge**. They are historical handoff evidence, not executable latest setup instructions. Core owner targets, including one caught egg per catch, the new condition odds, redesigned shop/HUD/touch and world visuals, are **planned but not shipped** ([BD-044–056](45-owner-feedback-shop-hud-world-weather-tasks.md)).

## Current Build 020 acceptance workflow

1. Start from current **GitHub main**, using `build/BeDino-Latest.rbxlx` or `build/BeDino-Build020.rbxlx`; do not follow the archived Build 019 branch/download instructions below. Confirm the running version label **BUILD redesign-020**.
2. Prefer an **unpublished disposable Studio copy** (GameId/PlaceId 0) to exercise rewards, eggs, shops and purchase restrictions without touching persistent players. Unpublished profiles are nonpersistent; test wallet behavior may be enabled. **Keep both paid release flags false.** No purchase/economy result from disposable fixtures establishes production drop rates.
3. Check actual **22-creature** catalog, patterns/colors/genes, five-second sequential hatching, rarity/detail disclosure, level-gated ten trails, condition shop, weather/event state and visual fallbacks. Use [Build 020 evidence and current open gates](44-main-integration-checklist.md); do not misread older six-creature checks as today's full acceptance.
4. Exercise sanctuary -> run -> return/death -> rewards -> hatch -> collection, including closing/reopening the queue, with **no persistent debug grants**. Note that the current payout still uses **direct copies + 1/2/3 threshold eggs**. The desired 15 catches = 15 run eggs is **[BD-044](kanban/rows/BD-0044.md), not verified gameplay**.
5. Inspect actual UI/visual layouts on desktop, landscape phone emulator and tablets; separately validate physical phone, non-owner published asset permissions, max-size/BIG slope collisions, multiplayer/load and newest save migration before any release decision. Distinguish source compile, emulator success and published game evidence.
6. Record each acceptance result under [Kanban](07-kanban.md), including commit/build, target place/profile mode, viewport/device, screenshots and limitations. Respect the published-player/release gates and don't mark a whole feature complete from isolated test fixtures.

## Archived Build 019 follow-up and evidence (not current procedure)

2026-10-08 update: connected Build 019 was verified through Studio MCP. All nine PNG
masters were uploaded under the verified experience owner, bound, and successfully
loaded in the owner Studio client. A phone navigation/joystick overlap was corrected
in source. See the canonical Build 019 evidence table in `docs/07-kanban.md` for
passed, partial and pending cases. The connected place is published and uses persistent
profiles, so it did not provide disposable wallets/copies/eggs for full acceptance.

Follow-up: a separate GameId=0 / PlaceId=0 local copy has now passed successful
purchases, aura equip, potion use/replacement, Gold/Diamond fusion, sequential
three-egg hatching and six-species short movement runs with disposable fixtures.
Seven illustrated trophy/navigation/currency originals are uploaded, bound and
verified. Archived screenshots and the canonical checklist distinguish these passes
from the remaining real-device, multiplayer, non-owner and persistent rejoin gates.
The normal build does not contain acceptance copy/catch fixtures.

Icon consistency follow-up: AURAS and POTIONS now select the shared Meadow aura
and speed-potion compositions through `NavigationArtwork.luau`. Separate layers
and native fallbacks are preserved. Desktop and phone-emulator captures are
archived in `docs/evidence/2026-10-08-navigation-compositions/`. Illustrated leap
and Clear/Rain/Thunderstorm/Blizzard now have owner-verified uploads and configurable
`UIIconLayout` insets. Desktop/phone states, leap ready/cooldown and 48/64px inspection
are archived in `docs/evidence/2026-10-08-weather-and-leap/`. Native fallbacks remain.

## Historical Build 019 code, artwork and gameplay notes

Crystal shops/genetics follow-up (2026-10-08): run rewards/reveal, 150-crystal eggs,
ten level-gated trails, six condition upgrades, immutable colors/conditions and
world Shiny are implemented and tested in unpublished VisualUpgrade. BIG is now
1.2x, size-only. 38 owner-uploaded neutral maps use authored cloneable PBR templates;
runtime scripts never write protected ColorMap. Gold/Diamond fusion preview retained.
See [acceptance and limitations](39-crystal-shops-and-genetics-acceptance.md).
Six real Robux product IDs are now bound from `resources/monetization/crystal-products.json`.
Crystal-pack prompts and paid-random release remain disabled pending complete
disclosure/policy acceptance. Actual two-client shop isolation and premium egg
fallback passed; see `docs/evidence/2026-10-08-pending-gates/README.md`. Fixtures removed,
Studio stopped/default viewport restored; published persistent profiles untouched.

Latest gameplay follow-up: [ordered hatching, Shiny/BIG and map leaderboards](37-hatching-traits-and-leaderboards.md).
New eggs no longer incubate offline: they reveal for five seconds each after the
run. Legacy timestamps are retained. The canonical [BD-042](kanban/rows/BD-0042.md) checklist records
desktop/phone passes and the still-unverified paid/persistent/global cases.

- Nine verified PNG masters stay separate and reusable. `Artwork.luau` composes the three aura rings with a shared fossil, clips each ring into rear/front layers, overlays native speed/leaf symbols on bottles, and repeats the single catches footprint. Shops, confirmations, fusion and the catches HUD use the shared assembler. Empty uploaded IDs use native icons.
- `ArtworkAssets.luau` is generated from `resources/ui/v2/layers/upload-bindings.json`. All nine IDs now record actual MCP uploads, with verified owner metadata and owner-Studio loading evidence. GitHub PNGs are source files, not Roblox runtime image URLs.
- `ArtworkLayout.luau` contains thumbnail position, scale, ring seam and repeated-mark layout. `UITheme.luau` remains the source of truth for panel colors, fonts, outlines and motion. `resources/ui/design-system.json` is marked historical. Illustration/vision rules remain in `docs/32-artwork-guide-and-todo.md`; the 8–13 audience is an assumption, not measured player research.
- Desktop leap uses **E**, ordinary jump uses Space. Gamepad Y and the mobile leap button remain supported.
- **500 raw food growth points = 15 catches** before weather bonuses. Fractional catches carry between pickups in the same run. Growth potions/auras do not multiply these raw points into catches. PvP remains a separate catch source. Catches are reward score units, not a count of eggs; existing thresholds decide egg grants. Carry resets on a new run.
- Cosmetic fusion supports **50 Base → 1 Gold** and **50 Gold → 1 Diamond**. The Diamond price is provisional private-test tuning, editable in Config. Transactions persist, preserve balances during additive migration, reject insufficient copies, and protect against duplicate/conflicting tokens. Equipping a species shows its highest owned mutation; individual variant selection is not included in this build.
- Six playable/discoverable species: Compy, Triceratops, T-Rex, Raptor, Stegosaurus and Ankylosaurus. All have native packaged models and previews, catalog names, rarity factors and chest eligibility. One-egg rarity totals are 70% Common / 25% Rare / 5% Legendary; larger run batches boost rare odds. Quantity odds are unchanged. Direct run-reward tiers retain their original three species.
- Unpublished Studio (`IsStudio` and `GameId == 0`) uses unsaved local profiles. With `StudioTestWalletEnabled`, its one-million-crystal test wallet replenishes on each progression transaction. Published Studio/live use ordinary wallets and persistent storage. New eggs are immediately ready in both modes; legacy readyAt timestamps remain intact. There is no public grant remote.
- Hatching automatically reveals one precommitted reward per five seconds, ascending rarity within each run batch. Closing stops the sequence without losing unclaimed eggs. No reward is rolled on the client.
- CI covers main, the redesign branch, pull requests and manual runs. It installs Pillow/numpy and pinned Luau tools, checks bindings, compiles all sources, executes behavior/preview/artwork checks, rebuilds the current version, runs Python tests and uploads the correct place/manifest. CI no longer makes automated build commits.

## Archived Build 019 walkthrough: do not use for current Build 020

**Build 019 period scope update:** Weather mutations, trails and textured
visual overrides now exist. Read [docs/35-event-mutations-and-visual-upgrade.md](35-event-mutations-and-visual-upgrade.md)
and the newest canonical checklist in docs/07-kanban.md before the historical
steps below. The user deferred the three release gates for now. Do not retry
them as routine scope, do not mark them passed, and do not touch saved profiles.
resources/visual-upgrade-bindings.json is the configurable source for model and
material IDs. Run tools/bind_visual_assets.py, then tools/build.py. Materials
are authored place data, not server-created runtime variants; source-only sync
must include resources/world-materials.rbxmx as MaterialService. New weather
icons/trail previews remain native fallbacks pending illustrated artwork.

1. **HISTORICAL ONLY:** Download that branch, extract it and open **`build/BeDino-Build019.rbxlx`** in Studio. Keep it unpublished for the first F5 session. Confirm the badge says **BUILD redesign-019** and the preview notice says progress is not saved. Test currency should show 1,000,000 crystals.
2. Play the native-fallback build first. Explore, gather food, use E, buy/equip an aura, buy/use/replace a potion, return to bank rewards, and hatch eggs with NEXT EGG. Check the scrolling six-species index, phone emulator, reduced motion, terrain collisions and two-client PvP. Unknown/not-owned species should remain locked.
3. Inspect Gold/Diamond previews in the Fusion page. To test actual fusion, earn fixture copies in the disposable local profile or use the existing offline transaction harness; do not enable persistent debug grants. The offline suite covers both fusion costs, migration, retries and rejoin; visual acceptance is still needed.
4. Import the nine PNGs from `resources/ui/v2/layers/` through Studio File → Import / Asset Manager, under the experience owner. Start with fossil, Meadow ring and speed bottle. Confirm transparency, moderation and actual loading in the private experience. Upload all remaining preferred masters; keep historical combined thumbnails as references.
5. Record each copied asset ID and, if needed, its actual image content URI in `upload-bindings.json`; record owner/experience metadata too. Run `python tools/bind_artwork.py`, then `python tools/build.py`. Or sync those changed Luau files with Rojo. Do not expect editing JSON alone to change an already-open place.
6. Check all three aura seams/front occlusion, both bottle emblems, Gold/Diamond badges and catches mark at 32/48/64 px. Tune **ArtworkLayout**, not the PNG master, for positional changes. The initial ring size is .70 to leave room for glow/fringe. If an image fails permissions/moderation, clear its binding until corrected.
7. **HISTORICAL ONLY:** The earlier publication checklist referenced a 60-second egg timer; **Build 020 new eggs are immediately ready and reveal for five seconds each**. For the older private-place checklist, verify real asset permissions, normal currency/old egg timing, save/rejoin, existing-profile migration, both fusion stages and two-client interaction there. Record results before merging into main or treating this as release ready.

## Reference source adjustment map (some models/assets evolved since Build 019)

| Change | Source |
|---|---|
| Theme colors, outlines, font, motion | `src/shared/UITheme.luau` |
| Artwork position, size, seam, symbol placement | `src/shared/ArtworkLayout.luau` |
| Navigation artwork selection | `src/shared/NavigationArtwork.luau` |
| Centered illustrated icon insets | `src/shared/UIIconLayout.luau` |
| Uploaded image IDs | `resources/ui/v2/layers/upload-bindings.json`, then run `tools/bind_artwork.py` |
| Food-catch rate, fusion prices, test wallet/timers, species and chest odds | `src/shared/Config.luau` |
| Aura/potion prices and multipliers, weather/leap settings | `src/shared/ProgressionConfig.luau` |
| Dinosaur shape sources | `tools/generate_resources.py`, then `python tools/bake_models.py` |
| Rebuild place | `python tools/build.py` |

The native wedge models avoid import permissions but are heavier than optimized MeshParts. Validate phone performance in Studio; production mesh optimization remains a measured follow-up, not an offline performance claim.

## Historical local verification commands (check current CI/scripts before use)

Use Python 3.12 with Pillow/numpy, and Luau 0.741 tools:

```sh
python tools/bind_artwork.py --check
python tools/verify_sources.py --compiler /path/to/luau-compile
python tools/verify_luau.py --runner /path/to/luau
python tools/verify_gameplay.py --runner /path/to/luau
python tools/verify_progression.py --runner /path/to/luau
python tools/verify_previews.py --runner /path/to/luau
python tools/verify_artwork.py --runner /path/to/luau
python tools/build.py
python -m unittest discover -s tests -v
```

These execute actual Luau modules with engine stubs and verify deterministic packaging/source round-trip, all generated PNG hashes/full decoding, closed nondegenerate meshes, all six preview frustums, transaction behavior and test-session isolation. They do not replace Roblox engine acceptance.
