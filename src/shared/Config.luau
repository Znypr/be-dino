--!strict
-- Prototype tuning only. Persistent economy values remain private-test values.
return table.freeze({
    Build = "redesign-020",
    WalkSpeed = 22,
    -- Movement feel (PROVISIONAL): default gravity 196.2 felt floaty. 250 + JumpPower 56 keeps a
    -- ~6.3 stud jump but cuts air time ~0.51s -> ~0.45s; leap vertical speed is retuned in ProgressionConfig.
    Gravity = 250,
    -- BD-212: jumps read as a forward bound: 50 -> ~5.0 stud apex, ~0.40 s air (was 56: ~6.3, ~0.45 s),
    -- and the client carries the run direction at JumpForwardCarry x speed while airborne.
    JumpPower = 50,
    JumpForwardCarry = 1.3, -- PROVISIONAL; MovementGuard allows WalkSpeed x MovementGuardSpeedTolerance (3)
    TurnRate = 16, -- PROVISIONAL rad/s facing steer (Humanoid default ~8 gave a 0.38 s 180 turn)
    CameraVerticalSmoothing = .18, -- BD-164: seconds; low-pass on the camera's vertical follow of the root (terrain rattle)
    CameraLiftSharpness = 7, -- PROVISIONAL: per-second exponential follow of growth camera lift
    MaxSlopeAngle = 46,
    -- BD-053 torso collider. Footprint grows with the dinosaur, but its underside is lifted so
    -- it clears any ground slope up to MaxSlopeAngle under every footprint corner. PROVISIONAL.
    DinoColliderWidth = 2.6,
    DinoColliderLength = 3.2,
    DinoColliderTopPerScale = 2.6, -- PROVISIONAL: collider top above floor per unit visual scale
    DinoColliderMinHeight = 1.2, -- PROVISIONAL
    DinoColliderMinClearance = 0.2,
    DinoColliderSlopeMargin = 0.35, -- PROVISIONAL: studs on top of the planar slope clearance
    MovementGuardMaxVerticalSpeed = 120,
    TerrainResolution = 4,
    TerrainTop = 120,
    ArenaHalfWidth = 416, -- 260 (old 520 map) x IslandLayout.Scale 1.6 = 416; the half width of the current island (WorldV3 uses the same island bounds)
    SanctuaryCenterZ = 521, -- hub centre: ArenaHalfWidth + 105 (it sits past the north boundary)
    FastTravelPerk = false, -- BD-391/405 (docs/115 D22): true = fast travel to shops is a Crystal Shop perk (crystals, no Robux); false = unchanged. Needs CaveHub.
    CaveHub = false, -- BD-280 (docs/104): true = big cave Sanctuary at CaveHubLayout.CenterZ; false = the current hub, unchanged
    CameraMinZoom = 12,
    CameraMaxZoom = 110,
    -- BD-054 touch HUD layout (shared/TouchLayout). PROVISIONAL until physical Android review.
    TouchMinTargetPx = 44, -- PROVISIONAL minimum touch target edge in canvas px
    TouchSafeMargin = 8, -- PROVISIONAL gap to safe-area edges, Roblox touch controls and each other
    TouchMinHudScale = 0.62, -- PROVISIONAL keeps HUD text >= ~12 px on 360 px tall phones

    FoodPoints = 1,
    FoodRespawnSeconds = 8,
    -- BD-1081 (docs/115 LEAD decision 2026-10-18, docs/194): true = a food comes back after a time that depends on its value (FoodRespawnByKind) instead of the one time above.
    -- Why: a Studio test bot got 4,100 to 6,600 food in 5 minutes (target 600 to 700) because amber (50) and golden drumstick (60) came back after 8 s and a walker returns to the same spot.
    -- PROVISIONAL numbers, tune with the bot. false = the old behaviour, byte for byte (pinned off in the default profile, ON in the playtest profile, docs/157). A kind that is not listed uses FoodRespawnSeconds.
    FoodRespawnTiersEnabled = false,
    FoodRespawnByKind = {berry = 8, fruit = 12, egg = 40, amber = 120, golden_drumstick = 150},
    FoodPickupRadius = 2.25,
    -- BD-515 (docs/115 MR1): eating happens at the MOUTH (head point + head-size radius, Shared/MouthReach) instead of the dino root. Only applies while
    -- LowPolyDinos is on (the measured sizes are the low-poly models'). false = the root rule of Build 020: 2.25 + 0.75 per growth scale from the root.
    FoodPickupAtMouth = false, -- docs/115 MR6 (LEAD, 2026-10-17): OFF until a real Studio LastRunFood log shows the pace effect; the owner said to keep pacing (BD-527)
    FoodReachCapCompy = 1.1, -- BD-521 (docs/115 MR4, LEAD): the food pickup zone (front edge ahead of the root and radius) is at most this many times the Compy's zone at the same growth scale; keeps every species within about +10% of the Compy's food per minute (tools/simulate_food_reach.py). nil or < 1 = no cap
    -- BD-515 (docs/115 MR3): the same head-point rule for the instant "bigger eats smaller" predation. OFF: shipped behaviour (root to root), verified offline only.
    PredationAtMouth = false,
    -- BD-1427 (OWNER 2026-12-10: "for now lets simplify the game, no fighting or hp"): false = nobody is eaten. The instant "bigger eats
    -- smaller" tick (PredationService) does not start and Home is never blocked by a bigger dino nearby. true = today's behaviour, byte for
    -- byte (the default build keeps it, pinned by the default profile); only the playtest profile sets it false.
    PlayerPredationEnabled = true,
    FoodTickSeconds = 0.08, -- PROVISIONAL: was 0.15; shorter pickup latency
    FoodSectorCount = 20, -- world v2: 400 clusters of 8 over a 2.56x larger island (was 256)
    FoodClusterItems = 9, -- BD-207/BD-167 density v3 (owner 2026-10-16 "more food"): 9 per cluster = 3,600 pickups (was 8 = 3,200, 6 before BD-387); fits the 9,150 join cap, phone culling keeps the visible part budget (docs/107)
    FoodClusterRadius = 7,
    FoodSeed = 1404,
    -- BD-1047 (docs/187 B): true = FoodService places the pickups from the designed food map (FoodLayerData.luau, made by tools/generate_food_layer.py: small clusters of 3 to 5 foods on a blue-noise grid,
    -- a fruit grove, an egg meadow, lone ambers on high ground, gentle density near the run start) instead of the sector/jitter dice. Same total (3,600), points per kind
    -- and respawn rules. PROVISIONAL, offline evidence only (no Studio look yet). false = the old placement, byte for byte. Pinned off in the default profile, ON in the playtest profile (docs/157).
    FoodLayerEnabled = false,
    FoodArtMode = "Legacy", -- "Kit": BD-050 Blender food variants (visual only; points unchanged) PROVISIONAL
    WorldArtMode = "Legacy", -- "BiomeKit": BD-049 Blender props + placement grammar PROVISIONAL
    WorldGeneratedMeshes = true, -- BD-206: Roblox-generated MeshParts for mapped kit props (WorldGeneratedMeshes.luau); a failed load keeps the kit model
    WorldArtSeed = 1404,
    -- BD-460 (docs/138): clear-daylight island light, softer contrast. Sun Brightness 2 -> 1.8 (less blown-out treetops), a higher ambient floor
    -- (Ambient 130,143,148 -> 146,155,158; OutdoorAmbient now set: it was the place default) so shaded ground is not near black. Weather events and the
    -- cave override these temporarily and restore them (ProgressionService, WeatherVisuals, CaveAtmosphere all read the base values).
    IslandLight = {Brightness = 1.8, Ambient = {146, 155, 158}, OutdoorAmbient = {140, 150, 153}},
    WorldArtDensity = 1, -- the playtest profile sets 1.25 (tools/release_profiles.py, docs/68); 1 is the default density
    -- BD-168 client distance culling of decorative props/food (docs/89). PartBudget = max prop parts a client keeps parented;
    -- radius = studs kept (hysteresis = +15%). Collision proxies, crystals, hub and server food logic are never culled.
    CameraOcclusion = {Enabled = true}, -- BD-253: props between camera and dino fade (Shared/CameraOcclusion.luau); false = off
    WorldCulling = {
        Enabled = true,
        Hysteresis = 1.15,
        FoodRadiusFactor = 1.25,
        Phone = {radius = 190, budget = 1400},
        Tablet = {radius = 280, budget = 2400},
        -- BD-1386 (owner playtest 2026-12-10, "trees appearing out of nowhere"): desktop clear fog ends at 1400 studs (WeatherLooks.ClearFog), so
        -- props parented out at 440 popped in plain view. Studio numbers: 3115 props, ~1 part each, well under the 5000 budget, so desktop keeps
        -- them to 900 (the part budget still caps it, nearest first). Phone and tablet unchanged until their frame numbers are measured.
        Desktop = {radius = 900, budget = 5000},
        -- BD-475 (docs/142): colossal ancient trees ONLY (a colossal layer prop whose BD-474 mesh ids are pasted; with empty ids nothing reads this).
        -- radius = studs the colossal trees stay parented: DEFAULT = the normal radius above (today's behaviour), clamped to [normal, ceiling].
        -- docs/139 Q12: raise it (phone ceiling 420) ONLY after the BD-085 phone numbers pass; until then they fade out by distance instead of popping.
        -- lod0 = swap distance (LOD0 nearer, LOD1 farther), lod0Max = trees at LOD0 at once, triBudget = triangles of all colossal trees at once
        -- (about what the stand-ins cost inside the normal radius), Fade = share of the radius over which a tree fades out (0 = pop).
        -- The key order keeps `radius` off the front on purpose: verify_weather and estimate_world_budget read the first `Phone = {radius`.
        Colossal = {
            Fade = .2,
            Phone = {lod0 = 110, lod0Max = 1, triBudget = 12000, ceiling = 420, radius = 190},
            Tablet = {lod0 = 150, lod0Max = 2, triBudget = 24000, ceiling = 560, radius = 280},
            Desktop = {lod0 = 220, lod0Max = 4, triBudget = 48000, ceiling = 1000, radius = 900}, -- BD-1386: follows the desktop radius
        },
    },
    FoodKitVisualCap = 12, -- PROVISIONAL max native egg/amber kit models (about 115 parts each); other pickups keep the light ball
    StudioLocalProfilesEnabled = true, -- unpublished Studio only; never a live fallback
    StudioTestWalletEnabled = true, -- only unpublished, nonpersistent local profiles
    StudioTestCrystals = 1000000,
    FoodCatchRate = 12 / 500, -- PROVISIONAL (owner 2026-10-16, BD-418, docs/119: a normal 5-minute run, about 600-700 food, gives about 15 run eggs; 500 food = 12, 5,000 = 120; HISTORICAL: 4/500 on 2026-10-15, 40/500 on 2026-10-13); raw food points, growth boosts do not multiply catches
    -- BD-207: rare special foods. All PROVISIONAL, off by default (pinned off in the default profile). Points are RAW food points.
    SpecialFoodsEnabled = false,
    -- BD-1038 (docs/186 s6): rarer patterns and colours give the EQUIPPED dino a little faster growth (+1% a point, at most +15%) and walking
    -- (+0.5% a point, at most +7%), computed on the server (GeneBoost.luau, formula version bd1038-geneboost-v1). PROVISIONAL numbers.
    -- false = unchanged (the BD-172 colour bonus stays as it was). Pinned off in the default profile, ON in the playtest profile (docs/157).
    GeneBoostEnabled = false,
    -- BD-1039 (docs/186 s7): the Pattern and Colour Index. Two more tabs (Patterns, Colours) on the Index screen, grey until the first dino with that
    -- pattern or colour is found, "New pattern!" / "New colour!" ribbons on the hatch, a dot on the Dinos button, and the boost pips wording on the hatch
    -- card (with GeneBoostEnabled). The server also records a dino's ACCENT colour in the discovery log. false = the Index and the hatch are exactly as before.
    -- Pinned off in the default profile, ON in the playtest profile (docs/157).
    PatternColourIndexEnabled = false,
    -- BD-1017 (docs/180 option A): true = each cave stall (and the Heart "Show off" spot) shows a friendly message bubble (stall name, one warm line, a big
    -- key button: "E Open" on a keyboard, "Tap to open" on a phone, the controller button on a gamepad) and the stall key is E (gamepad X) instead of G
    -- (gamepad L1). One press opens the existing window; nothing opens by walking near (docs/114 s6.2). Needs CaveHub. false = the round "Open" button with
    -- [G] exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157).
    ShopPromptBubbleEnabled = false,
    -- BD-1400 (owner 2026-12-10): true = every ProximityPrompt (cave stalls, plaza stalls, Heart "Show off") uses Roblox's own default look (Style Default:
    -- dark card, key square, small object line, big action verb), key E (gamepad X), no hold; the custom HubPromptBubble is not shown. Open/close logic is
    -- unchanged. false = exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    NativePromptsEnabled = false,
    -- BD-1394 (owner playtest 2026-12-10: "menus are also overlapping with bars", the Dino Index under the hatch's purple bar): true = one screen at a time
    -- (Shared/MenuManagerRules): nothing opens over the hatch (a tapped menu is refused, a run summary waits until the hatch ends), the hatch stage and its
    -- purple bar only stay while the hatch screen is the screen, the HUD hides while a menu is open, the Settings tile wears the gear, the right tiles are
    -- readable (icon >= 64 px) and the Goals panel stops left of the right tiles. false = exactly as before. Pinned off in the default profile, ON in playtest.
    MenuManagerEnabled = false,
    -- BD-1121 (docs/202 R6): true = the short announcement other players see for a rare hatch (BD-428) is two lines with NO panel: a huge outlined title "RARE FIND!"
    -- and one sentence with the rarity word in its colour ("A Legendary Compy was found!"), no player name, fade in and out (none with Reduce Motion). The server
    -- decides and rate-limits exactly as before (RareHatch.luau); only the look and the words change. false = the dark strip with "Sam hatched a Legendary Compy!"
    -- exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157).
    RareFindBannerEnabled = false,
    -- BD-1116 (docs/202 R1, docs/212): true = the HUD rail has a WORD under or beside the icon on every button, bigger buttons, and at most five of them: at home
    -- Dinos, Eggs, Fusion, Shop, Potions; Settings is a small gear at the end of the rail (not counted); in a run Potions + the gear. Keys C / B / G, the "At home"
    -- rule (the four home buttons hidden in a run), the glow trail and the first-run MENU chip are unchanged. false = the six small buttons exactly as before.
    -- Pinned off in the default profile, ON in the playtest profile (docs/157).
    HudRailWordsEnabled = false,
    -- BD-1118 / BD-1144 (docs/202 R3, docs/213): true = an Aura or Trail shop card is picture, name and ONE wide button with the PRICE written on it ("35 Crystals");
    -- details sit behind an Info word button on a read-only page; sold out and locked are a grey button. The price button still opens the same confirm page
    -- (auraConfirm) and nothing is bought before BUY there. false = the Build 020 card (two chips, price caption, BUY). Pinned off in the default profile, ON in
    -- the playtest profile (docs/157). Free, no Robux.
    ShopCardPriceButtonEnabled = false,
    -- BD-1124 (docs/202 R11 and R12, docs/220): true = short timer words on the HUD ("Next: 4 min", "Rain: 2 min", "Speed: 3 min"), a drain bar under each
    -- active-potion chip, "New in 25 s" in the Potion Shop and a big "Found 1/22" bar in the Index. false = the Build 020 sentences and the small bar.
    -- Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    TimerChipsEnabled = false,
    -- BD-1168 (docs/221 section 3 and 4, docs/223): true = when a player joins and an egg nest finished while they were away, the session opens with one
    -- happy toast card "Your nest is ready!" ("2 nests are ready!"); a tap opens the Nests screen. The server counts (nest timers are server time), nothing
    -- is stored, never in the first session of a new save, once per join. false = no card, no remote data, the join is exactly as before.
    -- Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    WelcomeBackEnabled = false,
    -- BD-1173 (docs/221 row 14, docs/research/2026-11-10; absorbs BD-1197): true = once per UTC day (server clock) a player can claim ONE free egg (the common
    -- Crystal Shop egg, no new item) from a toast card at join or after a run; a daily streak counts days in a row and ONE free streak freeze is used by
    -- itself when a single day is missed (it refills after 7 more claim days, PROVISIONAL; rules in Shared/DailyEggRules). Additive profile field dailyEgg,
    -- created by the first claim. Streak repair is never sold: free, no Robux, no paid line. false = no remote, no card, nothing read or written.
    -- Pinned off in the default profile, ON in the playtest profile (docs/157).
    DailyEggEnabled = false,
    -- BD-1199 (docs/239, docs/235: sessions under 6 min lose Day 1, hits chain runs): true = after the last egg of a hatch a big green "PLAY AGAIN" button starts the next run through the
    -- normal run-start remote (the server still checks everything) with a small grey "HOME" beside it, and runs started within RunStreakWindowSeconds of the last run end count a gentle
    -- run streak 1..5 that pays a small crystal bonus in the existing settlement. Session-only state, nothing saved. false = no button, no streak, no bonus, the run flow is exactly as before.
    -- Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux. All numbers below are PROVISIONAL (docs/239).
    PlayAgainEnabled = false,
    RunStreakWindowSeconds = 120, -- PROVISIONAL: a run that starts within this many seconds of the previous run END continues the streak; later = it starts again at 1, quietly
    RunStreakCrystals = {0, 5, 10, 15, 20}, -- PROVISIONAL: crystals at settlement for streak 1..5 (a longer streak stays at 5); same exactly-once settlement as the run crystals
    RunStreakMinRunSeconds = 60, -- PROVISIONAL: the bonus needs a run of at least this long with one or more eggs caught (a run that ends at once earns no streak bonus)
    -- BD-1164 (owner decision 2026-11-10, docs/115, docs/226): true = in a hatch party the Common and Uncommon eggs take a FAST path (about 1 s each:
    -- short wobble, burst, name and rarity chip, then the next egg by itself), Rare and up keep the full slow show, and the first Rare+ egg after a
    -- fast run gets a short "something special" lead-in. Still one egg at a time; Shiny, BIG, mutation, Rainbow, Astra and secret finds and the first
    -- 3 eggs of a brand-new save always get the full show. Client presentation only: no server, odds or economy change. false = every egg exactly as before.
    -- Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    HatchFastCommonsEnabled = false,
    -- BD-1163 (owner decision 2026-11-10, docs/115, docs/225): true = the FIRST run of a brand-new profile (zero settled runs, read from the save, nothing
    -- new stored) is a short, generous starter run: it starts by itself, a happy card with one button ends it at StarterRunEggs eggs, it settles at least
    -- StarterRunMinEggs eggs (exactly once, only when at least one egg was caught), its first StarterRunSafeEggs eggs are never Cracked, Run Complete shows
    -- OPEN EGGS only. From run 2 the normal economy applies. false = every run is a normal run, nothing sent, nothing changed.
    -- Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux. All three numbers are PROVISIONAL.
    StarterRunEnabled = false,
    -- BD-1170 part A (docs/221 C1 #5 and C3 #2, docs/227): true = a duplicate shows progress toward the next fusion step: the hatch reveal of a dino the
    -- player already has says "3 of 6 for Gold!" ("Ready for Gold!" at 6, counted after this hatch with the Fusion Menu's own rule), and the Index species
    -- page shows a progress bar toward Gold (Emerald / Diamond once Gold / Emerald copies exist); a tap opens the Fusion Menu on that dino. Client words
    -- only: nothing is stored, no reward, odds or recipe changes. false = the reveal and the Index page are exactly as before, no request is sent.
    -- Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    DupProgressEnabled = false,
    -- BD-1182 (docs/228 board 6, docs/229): true = the UI motion presets of Shared/UIMotion are used: a menu window opens in 0.3 s with a soft
    -- overshoot to 103% and closes in 0.15 s; a pressed button sinks 5 px in 80 ms and pops to 103% on release. Reduce Motion gives the end
    -- state at once. Client presentation only: nothing is stored, sent or decided. false = every window and button moves exactly as before
    -- and src/client/MotionFx.luau is never required. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    MotionPresetsEnabled = false,
    -- BD-1524 (owner 2026-12-14 "add the 5 new menus to the game"): the kit menus from the owner-reviewed Studio mock, built by the
    -- swarm BD-1525..1527: Codes + Tell us! panels in the kit window (BD-1525), the Weather forecast window opened from the HUD
    -- weather timers (BD-1526), the My Effects window for owned auras / trails (BD-1527). Client presentation only. Off by default,
    -- ON in the playtest profile (docs/157). Free, no Robux.
    KitMenusV2Enabled = false,
    -- BD-1528: Sell Dinos (owner mock 2026-12-14): pick dinos in a grid, sell them for crystals after a "Sure?" tap. Server-checked;
    -- the price is PROVISIONAL (pen income per minute x 5, owner not asked yet). Off by default, ON in the playtest profile. Free, no Robux.
    SellDinosEnabled = false,
    -- BD-1529 (owner 2026-12-14 "import the brand new menus, and things we changed in shop test v2 to the main game"): the shop test v2
    -- Studio mock (build/studio-shop-test) brought into the game, one flag per part. All off by default, ON in the playtest profile
    -- (docs/157: test builds carry the newest built features). Free, no Robux: paid buttons show the price and say "Soon!".
    ShopV2Enabled = false, -- BD-1531 shop window: featured egg, bundles with part cards, crystal packs, growth packs
    CardsV2Enabled = false, -- BD-1532 dino cards (gradient, CAPS modifier words, round picture + outline), hotbar, inventory, window fit band
    SettingsV2Enabled = false, -- BD-1533 settings with a category rail and a Chat group (rare-spawn minimum, weather, catches)
    QuestsV2Enabled = false, -- BD-1534 Quests button with n/5 bar and a Quests window on the real daily goals
    IndexScrollEnabled = false, -- BD-1534 Dino Index as one scroll through every biome (on top of IndexZonesEnabled)
    PenPanelEnabled = false, -- BD-1535 pen panel: active dinos, Equip / Unequip, Equip Best (server SetPenDino)
    -- BD-1535 amplifiers (owner 2026-12-14 "real bonuses"): owned bundle parts give real server bonuses (Effect +10% growth,
    -- Trail +15% speed, Footsteps +20% food, PROVISIONAL) and the HUD shows amplifier rows. Owning packs in a test is Studio-only.
    AmplifiersEnabled = false,
    -- BD-1177 (docs/228 board 1, docs/230): true = the "Toybox" UI skin of Shared/ToyboxSkin: the menu windows get a stud body in a dark frame,
    -- a glossy striped header in the colour of the place (amber shop, green potions, blue dinos, purple fusion, cream eggs, dark settings) and a
    -- red gloss X; every button becomes a two-tone gloss button; outlined text is 3..4 px thick. The pictures are Blender renders bound in
    -- AssetSlots.Images (toybox_*); a picture group whose ids are not bound keeps today's look. Client presentation only: nothing is stored,
    -- sent or decided. false = every window, button and text is built exactly as before and Shared/ToyboxSkin is never required.
    -- Owner decision 2026-11-13: pinned off in the default profile until the owner has seen it in Studio, ON in the playtest profile. Free, no Robux.
    ToyboxUIEnabled = false,
    -- BD-1208 (docs/241 W6): true = the food pickups use the V3 food meshes generated from the approved food icons (WorldGeneratedMeshes.Food:
    -- blueberry, raspberry, apple, orange, two spotted eggs in twig nests, two amber nuggets with fossils), loaded into GeneratedWorld at start.
    -- Needs FoodArtMode = "Kit". Visual only: the same kinds, points, sizes, placement, respawn and pickup rules; a mesh that fails to load keeps
    -- today's kit mesh. false = nothing is loaded and the food is exactly as before. Pinned off in the default profile, ON in the playtest profile.
    FoodV3Enabled = false,
    -- BD-1209 (BD-1208 step 1, docs/241 W1-W3): true = the island is the redesigned round island (Shared/WorldV3.luau): beach and soft
    -- cliffs with sea around it, a paved spawn plaza, five spoke paths and a ring road, five zones (meadow, broadleaf forest, pine hill, palm
    -- beach with a lagoon, volcano corner). Terrain shape, ground colours and where props may grow change; no save, economy or reward change.
    -- false = the island is exactly as before. Pinned off in the default profile, ON in the playtest profile.
    WorldV3Enabled = false,
    -- BD-1211 (docs/240 R7, style tile v2 boards 2-4): true = the hatch is a full stage over the world (no stud window, a light veil with soft
    -- rays, "Egg 2 of 5" in a cream chip, cream chips with ink text, grey buttons, the green NEXT EGG kept). Client presentation only; every
    -- other screen keeps its window. false = the hatch window exactly as before. Pinned off in the default profile, ON in the playtest profile.
    HatchStageEnabled = false,
    -- BD-1288 slice 1 (owner OK 2026-11-22, docs/evidence/2026-11-22-hatch-storyboard, storyboard 1): true = the hatch on the stage follows the
    -- storyboard: the whole HUD hides and the world blurs, a purple kit bar says "Egg 1 of 3", the egg is big (about 40 % of the screen) and waits
    -- for a big green TAP, the colour and the pattern each get a big name plate with a rarity chip, a short crack build-up in the rarity colour,
    -- the reveal shows colour and pattern chips and NEW!, and a batch ends on a BEST FIND! summary with PLAY AGAIN / HOME (they do what they did).
    -- Needs HatchStageEnabled. Client presentation only (src/client/HatchStoryboard.luau, Shared/HatchStoryboardRules): no server, odds or save
    -- change. false = the hatch exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    HatchStoryboardEnabled = false,
    -- BD-1213 (docs/240 step 2, style tile v2 board 1): true = the in-run HUD and the world labels on the style rules R1-R8
    -- (src/client/HudCohesion.client.luau, Shared/HudCohesionRules): cream plates with an ink outline for the eggs, SIZE, crystals and goal,
    -- no debug lines on the HUD (one small "Test game: not saved" chip in an unsaved Studio preview), LEAP grey (CHOMP the one green button),
    -- key badges on the button edge, "+3 Crystals" above its amber. Client presentation only. false = the HUD exactly as before.
    -- Pinned off in the default profile, ON in the playtest profile (docs/157).
    HudCohesionEnabled = false,
    -- BD-1214 (docs/240 order step 3): true = Run complete, Home (Sanctuary), the Welcome steps and the Loading screen follow the style rules
    -- R1-R8 (style tile v2 board 6, v3 boards 8-10): cream panels with an ink outline (no text on the studs, no dark loading screen), one green
    -- main button, real pictures only, the 28 / 20 / 16 / 14 type scale, short kid copy; src/client/ScreensCohesion.luau. Client presentation
    -- only: nothing is stored, sent or decided, the buttons do what they did. false = the four screens are built exactly as before and
    -- ScreensCohesion is never required. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    ScreensCohesionEnabled = false,
    -- BD-1237 (docs/240 order step 4, style tile v3 boards 11-13, v2 board 7): true = Egg chances, the Food guide, the weather title card, the toast
    -- cards and the Fusion colour bar follow the style rules R1-R8 (src/client/MenusCohesion.luau, Shared/MenusCohesionRules): cream panels with
    -- ink words (no text on the studs, no navy toast), chances in kid words with the exact numbers one tap away ("36.4%", never "36.4000%"), grey
    -- buttons, the real V3 food meshes instead of code-drawn leaves, a white weather word with its icon (no rarity colour), no empty colour bar.
    -- Client presentation only. false = these screens exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157).
    MenusCohesionEnabled = false,
    -- BD-1218 + BD-1219 (docs/242 benchmark gaps 3 and 4): true = calm music beds (island, home, a softer hatch bed) with crossfades, sounds for
    -- the 14 silent Sfx slots (Roblox-licensed Creator Store audio, docs/77), a soft window open/close pop, a soft defeat and nest-open cue
    -- and soft dino footsteps by surface instead of the human ones; src/client/AudioPolish.client.luau + src/shared/AudioPolish.luau.
    -- Client sound only: nothing is stored, sent or decided. Unheard by agents: the owner judges by ear before it ships (docs/87).
    -- false = the game sounds exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    AudioPolishEnabled = false,
    -- BD-1230 (docs/242 benchmark gap 15): true = the Dino Index pays FREE crystals once at 25 / 50 / 75 / 100 % of the species found
    -- (Shared/IndexMilestones, PROVISIONAL amounts 50 / 100 / 200 / 500), granted inside the hatch transaction that reaches the step, stored in the
    -- ADDITIVE profile field indexMilestones; the Index bar says how many more dinos to the next reward and a toast celebrates it
    -- (src/client/IndexMilestoneCue.client.luau). Never Robux, never a paid or random item. The locked "?" silhouettes already exist (BD-1194).
    -- false = nothing is read, written or shown. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    IndexMilestonesEnabled = false,
    -- BD-1226 + BD-1231 + BD-1234 (docs/242 benchmark gaps 11, 15 and 19): true = three small play cues (Shared/PlayCuesRules): a bobbing chip
    -- on the first food, the nest with a ready egg and a stall for a new player (src/client/PointAtCue.client.luau); a "+N" rising at the dino
    -- when it eats and a short word banner at each SIZE quarter (src/client/GrowthPop.client.luau); a toast and a number badge on EGGS when a
    -- nest egg finishes during play (src/client/EggReadyCue.client.luau, in game only). Client presentation only: nothing is stored, sent or
    -- decided. false = the game exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    PlayCuesEnabled = false,
    -- BD-1220 (docs/242 benchmark gap 5, rule W9): true = with WorldV3Enabled the sea is real terrain water out to the fog (Shared/WorldSea):
    -- a deeper floor past the beach, no 6000-stud square ocean plate, and in clear weather on desktop and tablet the classic fog sits past
    -- the sea while the Atmosphere gives the depth (phones keep their tight fog). Terrain and lighting only: no save, economy or reward change.
    -- false = the sea exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    RealSeaEnabled = false,
    -- BD-1223 + BD-1224 (docs/242 benchmark gaps 8 and 9, one art rule per game): true = with WorldV3Enabled the island is in one toy style
    -- (Shared/WorldToon): the terrain shows flat toon colours instead of the photo grass, sand and rock textures (MaterialVariants on one flat
    -- white map, docs/77), and the spiky flat-shaded ferns and horsetail are replaced by the round glossy bushes. Look and placement only: no
    -- save, economy or reward change. false = exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    ToonWorldEnabled = false,
    -- BD-1238 (BD-1208, docs/241 W6 + W7): true = with WorldV3Enabled, ToonWorldEnabled and FoodLayerEnabled the food map is FoodLayerDataV3Hosts
    -- (tools/food_hosts.py): berries at the rim of the round bushes, fruit under the tree crowns, amber against the rocks and the landmark edges,
    -- eggs against a rock or at a tree foot. No new parts (the hosts already stand on the island); the same 3,600 foods, kinds, points, starter
    -- patches and respawn rules, the same count of every kind in every zone. false = the V3 map exactly as before. Pinned off in the default
    -- profile, ON in the playtest profile (docs/157). Free, no Robux.
    FoodHostsEnabled = false,
    -- BD-1239 (owner 2026-11-16 "vegetation looks cheap", approved concept sheet docs/evidence/2026-11-16-vegetation-v2): true = with WorldV3Enabled
    -- and ToonWorldEnabled the island plants show the vegetation v2 family (Shared/VegetationV2: chunky toy trees, pines, palms, berry bushes,
    -- flower clusters, soft grass clumps, ferns and mossy rocks; generate_mesh, docs/77). Same kit ids, placement and colliders (the meshes are
    -- fitted into the kit boxes, so the food hosts stay put); the flat spiky grass tufts are gone and the ground cover is thinned (fewer parts).
    -- false = exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    VegetationV2Enabled = false,
    -- BD-1314 (docs/250 S1, owner 2026-11-23 "Yes, build S1"; decisions docs/250 s7): true = with WorldV3Enabled the whole island is one biome at a
    -- time (Sunny Meadow, Jungle, Desert Canyon, Frozen Tundra, Volcano), 8 minutes each, changed by a short storm after a warning (Shared/BiomeRotation):
    -- light, fog, colour grade and terrain colours per biome, a title card and the biome in the HUD banner. Client look and terrain colours only;
    -- no gameplay, save or economy change. false = exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    BiomeRotationEnabled = false,
    -- BD-1342 (docs/253 base slice, BD-1327 identity cards): true = with BiomeRotationEnabled each biome has its own water and title line
    -- (Shared/BiomeRules): the lagoon rises in the jungle, shrinks to a small oasis in the desert, freezes to ice in the tundra (look only, no
    -- floor yet) and turns into a warm hot spring in the volcano, gliding inside the storm; the arrival card says the biome's line. No food,
    -- save or economy change. false = exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    BiomeIdentityEnabled = false,
    -- BD-1346 part 1 (docs/253 s3, owner 2026-12-03): true = with BiomeIdentityEnabled, while the desert is the biome, a dino that walks into the
    -- oasis (the lagoon) gets "Cool!" and +15 % run speed for 30 s, then a 60 s rest (numbers: Shared/BiomeRules.Oasis). Server-authoritative
    -- (OasisService); stacks on the normal speed path (ProgressionService), no save or economy change, no food. The mirage shimmer is NOT
    -- part of this (BD-1347 art). false = exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    BiomeOasisDrinkEnabled = false,
    -- BD-1317 landmark variants slice 1 (docs/253, docs/255 finding 1): true = with BiomeRotationEnabled the lagoon arch and the giant tree are recoloured
    -- per biome on the client (Shared/BiomeRules.Landmarks, client/BiomeLandmarks): frozen arch in the tundra, red sandstone in the desert, mossy in the
    -- jungle, dark basalt in the volcano; the meadow is untouched. Colours glide inside the storm. Existing meshes only, no new parts, look only.
    -- false = exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    BiomeLandmarksEnabled = false,
    -- BD-1344 (docs/253 Volcano card, rank 2): true = with BiomeRotationEnabled AND BiomeIdentityEnabled the volcano has six steam vents on open ground
    -- (Shared/SteamVentRules, server/SteamVentService, client/SteamVent): each cycles every 40-60 s, glows for 2 s, puffs steam, gives a dino standing on
    -- it a soft hop (never damage; off with Calm motion) and moves 3-5 treats out of the zone food map (no food added, egg pace docs/119). +6 parts and
    -- +6 emitters in the volcano only. false = exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    BiomeSteamVentsEnabled = false,
    -- BD-1345 (docs/253 Jungle, rank 3): true = with the biome identity rules on, in the jungle a dino that bumps a big canopy tree makes 3 fruits drop
    -- around it, then that tree rests about 30 s (server/FruitShakeService, Shared/FruitShakeRules, numbers in BiomeRules.FruitShake). The fruits are MOVED
    -- from the same food zone (FoodService.shakeDown), never added: egg pace (docs/119) is unchanged. A small client tree shake (no shake with Reduce
    -- Motion). No new parts or art. false = exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    BiomeFruitShakeEnabled = false,
    -- BD-1343 (docs/253 rank 1, Frozen Tundra card): true = with BiomeIdentityEnabled the frozen tundra lagoon can be walked on (one invisible collider at
    -- the water surface, only while the lake is ice) and is a little slidy (low friction; Calm motion = normal grip). Nobody is stuck at the ice edge;
    -- swimmers are lifted onto the ice when it appears. Shared/FrozenLakeRules, server/FrozenLakeService. false = the lagoon never collides (as before).
    -- Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    BiomeFrozenLakeEnabled = false,
    -- BD-1316 (docs/250 S3, owner 2026-11-23): true = with BiomeRotationEnabled AND BiomeIdentityEnabled the dinos featured in the current biome
    -- (BiomeRotation.Featured, 3-4 per biome) hatch about twice as often (x2 weight, Shared/BiomeFeatured, rolled on the server in RewardMath while the
    -- workspace attribute CurrentBiome is set) and the hatch card shows a "Featured in <Biome>" ribbon for them. Nobody drops to 0: every dino stays
    -- hatchable in every biome; no profile rewrite, no Robux. false = the species roll is exactly as before. Pinned off in the default profile, ON in the
    -- playtest profile (docs/157).
    BiomeFeaturedEnabled = false,
    -- BD-1355 (docs/255 proposal 1, owner 2026-12-03 sky colours): true = with BiomeRotationEnabled each biome has its own skybox (Shared/BiomeSkies,
    -- Blender renders: meadow blue, jungle teal, desert pale gold, tundra icy pale blue, volcano dusky purple-red), one Sky in Lighting whose six
    -- faces change at the storm's midpoint. Client look only; no gameplay, save or economy change. false = no Sky is created (exactly as before).
    -- Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    BiomeSkyEnabled = false,
    -- BD-1244 (owner 2026-11-16 "game still looks empty"): true = with WorldV3Enabled the island has calm ambient life, client-only
    -- (Shared/IslandLife, client/IslandLife.client.luau): butterfly flocks beside the paths, dragonflies at the water, gulls circling high and
    -- 2-3 small wild baby dinos grazing near the paths in every zone (herbivore V3 low-poly dinos with the BD-1217 clips). Pooled, shown only
    -- within 150 studs of the camera, capped per device, no physics, never catchable or seen by the NPC predators. Look only: no save, economy
    -- or reward change. false = exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    IslandLifeEnabled = false,
    -- BD-1253 / BD-1254 (owner 2026-11-17 "menus looking like [steal an egg, grow a garden]", docs/243): true = menu windows in the top-game look:
    -- a header colour per menu, a dark studded body with white outlined words instead of the cream panels, and a lighter cover so the world
    -- stays visible behind a window. HUD, toasts and world labels keep their cream plates. Client look only: no save, economy or reward change.
    -- false = exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    MenusTopLookEnabled = false,
    -- BD-1287 (owner 2026-11-21 "competitive with current famous roblox experiences", docs/246 slice 1): true = the Crystal Shop landing page
    -- is the owner-approved art-kit shop window (kit frame, studs body, green striped header, "-- FEATURED --" over three ShopKitCard cards,
    -- the tabs as icon + word outside on the right); the world is blurred and the HUD hidden while it is open. Every other menu is unchanged.
    -- Client look only: no save, economy or reward change. false = exactly as before. Pinned off in the default profile, ON in the playtest
    -- profile (docs/157). Free, no Robux.
    MenusSaeFrameEnabled = false,
    -- BD-1286 (docs/245 "Juice to add", slice 1): true = (1) when the dino eats, the SIZE plate pops and a "+N" floats up from it, (2) when crystals
    -- are earned, 3-6 small crystals fly along a curve from the dino's place on the screen to the crystal counter, which pops as they land
    -- (client/JuicePass, Shared/JuiceRules; needs PhoneHudZonesEnabled). Reduce Motion: no flying, no pop, the number only changes with a tiny fade.
    -- Client presentation only: no save, economy or reward change. false = exactly as before. Pinned off in the default profile, ON in the
    -- playtest profile (docs/157). Free, no Robux.
    JuicePassEnabled = false,
    -- BD-1283 slice 1 (docs/245 #2 "growth as the star"): true = the phone HUD's SIZE plate is bigger and bolder (docs/245 green fill), shows the
    -- size word now on the left and the NEXT one on the right (the PlayCuesRules milestone ladder, Shared/GrowthStarRules), the bar fills from
    -- one step to the next, and reaching a step shows ONE call-out under the hint line ("GROWN!" + the milestone word) with a 0.5 s scale pulse
    -- and the existing level_up cue; GrowthPop's word banner stays quiet then (needs PhoneHudZonesEnabled). Reduce Motion: no pulse. Client presentation only: no save, growth, economy or reward change. false = exactly as before. Pinned off in the default
    -- profile, ON in the playtest profile (docs/157). Free, no Robux.
    GrowthStarEnabled = false,
    -- BD-1299 (owner 2026-11-23 "Rebuild both now", docs/evidence/2026-11-23-index-proposal): true = the kit Dino Index (with
    -- MenusSaeFrameEnabled) is split into four ZONES (Meadow, Forest, Beach, Volcano; Shared/IndexZones, PROVISIONAL split) picked with zone
    -- buttons outside the window, and each zone pays FREE crystals once at half and at all of its species (PROVISIONAL 100 / 250), claimed with
    -- the CLAIM button through the server-validated IndexZoneAction remote (server/IndexZoneService), stored in the ADDITIVE profile field
    -- indexZoneRewards. Never Robux, never a paid or random item. false = exactly as before: no remote, nothing read or written. Pinned off in
    -- the default profile, ON in the playtest profile (docs/157).
    IndexZonesEnabled = false,
    -- BD-1247 (owner 2026-11-16 "game still looks empty"): true = on the island in clear weather a warmer, slightly more saturated colour
    -- grade, gentle bloom on highlights, soft sun rays and slow floating pollen / motes per World V3 zone (client/WarmLight.client.luau,
    -- Shared/WarmLight). It fades out in other weather, in the cave and with Reduce Motion (motes only). Look only. false = exactly as before.
    -- Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    WarmLightEnabled = false,
    -- BD-1258 / BD-1259 / BD-1260 / BD-1268 / BD-1269 / BD-1271 (docs/244 s2.14, owner phone test 2026-11-17, "Yes, build it"): the phone HUD zones
    -- (src/client/PhoneHud.client.luau, Shared/PhoneHudLayout): event banner top-centre, SHOP and DINOS left, square tiles right, counters without
    -- plates bottom-left, potion timers bottom-right, LEAP and CHOMP squares bottom-centre, one toast lane above them, the middle box empty.
    -- Client presentation only. Off by default; ON in the playtest profile (tools/release_profiles.py).
    PhoneHudZonesEnabled = false,
    -- BD-1245 (owner 2026-11-16 "game still looks empty"): true = with WorldV3Enabled, ToonWorldEnabled and VegetationV2Enabled the ground gets detail
    -- (Shared/WorldFill): a darker grass lip along the paths and soft grass / earth patches (terrain only), generated edge stones, pebbles and a log
    -- along each spoke, flower-and-grass patches (one mesh each) in the open grass; the single ground cover clumps are thinned to pay for them
    -- (fewer parts near spawn overall). false = exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    GroundDetailEnabled = false,
    -- BD-1246 (owner 2026-11-16 "game still looks empty"): true = with the same three flags something to do in every view (Shared/WorldFill): food
    -- moved inside the food map grid from the far edge of each zone to little clusters along the first stretch of each spoke path (same foods, kinds
    -- and per-zone counts; needs FoodLayerEnabled), and one generated set piece beside each spoke (egg nest, signpost, campfire, log jetty, fossil
    -- dig). false = exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    ThingsToDoEnabled = false,
    -- BD-1221 (docs/242 benchmark gap 4, extends BD-1181): true = with WorldV3Enabled four stalls with big signs stand on the spawn plaza
    -- (nests, potions, shop, dinos; the cave home's own generated meshes, Shared/PlazaHubLayout) and a walk-up prompt opens that screen through
    -- the rail's own path (HubTravelClient.press, then openScreen), so a run keeps its "At home" rule. No save, economy or reward change.
    -- false = the plaza exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    -- PARKED (owner 2026-11-23, BD-1312: "the shops should only be in the cave"): OFF in the playtest profile too. Code stays for a later move into the cave.
    PlazaHubEnabled = false,
    -- BD-1248 (owner 2026-11-16: the plaza stalls are "not what famous roblox experiences do with their 3d shops and texts"; concept approved
    -- "Yes, build them"): true = with WorldV3Enabled and PlazaHubEnabled the four stalls become themed shop buildings (Shared/PlazaShopsLayout):
    -- a giant egg house, a mushroom potion hut, a crystal stall and a fossil-skull hut (one generated mesh each, docs/77), ONE big wooden
    -- signboard per shop with the word and an icon on its face (no floating words), and a small low-poly dino shopkeeper behind each counter.
    -- Same spots, prompts and "At home" rule. false = the BD-1221 stalls exactly as before. Pinned off in the default profile, ON in the
    -- playtest profile (docs/157). Free, no Robux.
    -- PARKED (owner 2026-11-23, BD-1312: shops only in the cave): OFF in the playtest profile too; needs PlazaHubEnabled, which is parked as well.
    PlazaShopsV2Enabled = false,
    -- BD-1261 (docs/244 s2.14; owner 2026-11-17 phone test: "dino shadows are really low quality"; new phone UI standard approved "Yes, build
    -- it", first slice): true = ONE soft blob under each dino, a Decal of Roblox's built-in glow texture on one flat invisible part
    -- (ContactShadowRules.Blob), instead of the three stacked discs that read as a dark disc with hard rings. Same caps, raycast and airborne
    -- fade; 1 part per dino instead of 3. Client presentation only. false = the BD-460 discs exactly as before. Pinned off in the default
    -- profile, ON in the playtest profile (docs/157). Free, no Robux.
    BlobShadowEnabled = false,
    -- BD-1227 (docs/242 gap 17): true = the rare hatch news names the hatcher by Roblox display name ("Mia hatched a Legendary T-Rex!") in the
    -- two-line banner plus one plain chat line, and an Epic species makes news too. Same server rate limits as BD-428; nothing stored.
    -- false = the BD-428 / BD-1121 announcement exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free.
    RareHatchNewsEnabled = false,
    -- BD-1228 (docs/242 gap 17): true = while a Roblox friend is in the same server, run crystals get FriendBonusPercent more (at least 1) at
    -- settlement, and a small HUD chip says "Friend bonus +10%". The server checks IsFriendsWith; session-only, nothing stored. Free, no paid line.
    -- false = no friend check, no chip, crystals as before. Pinned off in the default profile, ON in the playtest profile (docs/157).
    FriendBonusEnabled = false,
    FriendBonusPercent = 10, -- PROVISIONAL: extra run crystals (percent) while a friend is in the server
    -- BD-1229 (docs/242 gap 18): true = BadgeService awards from the badge-id table src/shared/BadgeTable.luau (first hatch, first Rare, first
    -- Legendary, Index milestones ...). Every id is 0 until the OWNER creates the badges on Roblox (an account action): a 0 id is skipped, so with
    -- the flag on and no ids nothing happens. Server only, nothing stored. Pinned off in the default profile, ON in the playtest profile (docs/157).
    BadgesEnabled = false,
    -- BD-1233 (docs/242 gap 18): true = a Gifts button opens a code box (free crystals from the server-side table src/server/CodeTable.luau, one use
    -- per player in the additive profile field `redeemedCodes`) and the group gift chest (free crystals once, only for members of GameGroupId).
    -- false = no button, no remote, no profile read. Pinned off in the default profile, ON in the playtest profile (docs/157). Crystals only, no Robux.
    CodesEnabled = false,
    GameGroupId = 0, -- the game's Roblox group id; 0 = unknown (the owner has not given one yet): the group chest stays hidden
    GroupChestCrystals = 100, -- PROVISIONAL: crystals in the group gift chest (once per player)
    -- BD-1225 (docs/242 gap 14): true = one soft ambient loop per World V3 zone (meadow birds, forest, beach waves, volcano rumble) that crossfades
    -- by where the dino stands, through the Weather (ambience) volume group. Needs WorldV3Enabled (the zones). Roblox-licensed Creator Store
    -- audio (docs/77); unheard by agents, the owner judges by ear. Client sound only. Pinned off in the default profile, ON in the playtest profile.
    ZoneAmbienceEnabled = false,
    -- BD-1232 (docs/242 benchmark gap 17): true = with the warm loading look (ScreensCohesionEnabled) the loading screen shows REAL scene art
    -- behind the logo (the owner-approved Blender render egg_stage_jungle, docs/77), one short kid tip that changes every few seconds and a grey
    -- Skip button once the save has loaded (Shared/LoadingScene, src/loading/Loading.client.luau). Client presentation only. false = the warm
    -- loading screen exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    LoadingSceneEnabled = false,
    -- BD-1364 (docs/257 slice 1): true = scene transitions. Standing in the Island Gate closes a plum iris over the end of the dwell; when
    -- the run starts the iris opens on the island, and on the FIRST run of a session the camera swoops down to the dino under letterbox
    -- bars (any tap skips). BD-1377: a run that ends closes a cream fade just before the respawn and opens it at home.
    -- BD-1367: a brand-new player (no settled run yet) first sees three shots (volcano, giant tree, lagoon arch) before the swoop.
    -- Reduce Motion: a short plain fade, no iris, bars or camera move. Shared/TransitionRules, client/SceneKit,
    -- client/SceneTransitions.client. Client presentation only, plain UI shapes. false = exactly as before. Pinned off in the default
    -- profile, ON in the playtest profile (docs/157). Free, no Robux.
    SceneTransitionsEnabled = false,
    -- BD-1372 (docs/144 s7, docs/256 V2): true = the aura, trail and mutation particles use the property recipe of the Creator Store "Fire
    -- Particle VFX Pack" the owner picked (Shared/FxRecipes.PackLook): no world lighting and a Brightness lift instead of additive glow (they
    -- stop washing out in daylight), flat spinning flame swirls, sprites that pop in from 0, hold full colour and fade only at the end.
    -- Our own textures only; no pack asset is used. Client presentation only. false = exactly as before. Pinned off in the default profile,
    -- ON in the playtest profile (docs/157). Free, no Robux.
    FxPackLookEnabled = false,
    -- BD-1385 (owner playtest 2026-12-10: "too much ui noise at the top middle", "the right 3 buttons should be centered"): true = the top middle
    -- shows ONE thing besides the SIZE plate (the event banner: weather or biome news, one line + a small timer; the big weather title card
    -- flashes for 2 s at most), the banner never sits above the screen edge, the "+N" size pops stay small and rise clear of the plate words, and
    -- the right button column is centred on the right edge (Shared/PhoneHudLayout, Shared/HudCalmRules). Client presentation only. false =
    -- exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    HudCalmEnabled = false,
    -- BD-1389 (owner playtest 2026-12-10: "remove visually only the leaping and chomping, the bare game should be in itself fun"; "remove the
    -- admin button for now"): true = the LEAP and CHOMP buttons and the Admin button are not shown; leap, bite and admin keep working
    -- underneath. Client presentation only. false = unchanged. ON in the playtest profile only.
    CoreFocusEnabled = false,
    -- BD-1395 (docs/261 slice 1, owner 2026-12-10 new core loop): true = a calm herd of wild dinos (at most 12 per server, 6 near a player,
    -- far ones leave) wears a size tag ("Small 74", green = you can catch it, white = same size, red = bigger than you; shown within 60
    -- studs or when catchable); an edge arrow points to the nearest green dino (soft cue within 40 studs); a smaller dino runs for 3 s,
    -- then tires; bump it to catch it (the server decides; toast + sound, DINOS n/5); a full bag says "Bag full! Go HOME" and the arrow
    -- points home; HOME keeps the carried dinos as collection copies (identity origin "catch"), a defeat loses them. Your number =
    -- species base x Normal (Big with the BIG trait) x growth. Shared/WildCatchRules, server/WildCatchService, client/WildTagClient.
    -- false = nothing is created and settlement is exactly as before. Pinned off in the default profile, ON in the playtest profile
    -- (docs/157). Free, no Robux.
    WildCatchEnabled = false,
    -- BD-1430 (docs/266 slice 1, OWNER 2026-12-10 "you dont gain crystals from runs, but you can put your dinos into a pen"): true = each
    -- player gets a home plot in the cave hub with 4 pens; the 4 best dinos fill them by themselves and earn crystals over time by the
    -- PenRules income table (rarity x size word x traits, PROVISIONAL), up to 4 h while nobody collects; an amber crystal heap grows in each
    -- pen and the collect pad sends them all to the counter with a soft chime. The same flag turns OFF run crystals, the run streak and
    -- friend crystal bonuses, the +3 crystals on the map and the full-nest overflow crystals (docs/266 s3); Run Complete shows eggs and
    -- catches only. Additive profile fields pens + penClaimAt. Shared/PenRules, server/ProfilePens, server/PenService,
    -- client/PointAtCue ("Your home!"). false = nothing is created and every settlement is exactly as before. Pinned off in the default profile, OFF in
    -- the playtest profile until the owner OKs the Studio pictures. Free, no Robux.
    CrystalPensEnabled = false,
    -- BD-1421 (docs/261 slice 2, owner 2026-12-10 "rarities like Steal an Egg, rare spawns announced in chat"; needs WildCatchEnabled):
    -- true = every wild spawn rolls a rarity (Common 70 / Uncommon 20 / Rare 7 / Epic 2.3 / Legendary 0.6 / Mythic 0.08 / Secret 0.02 %,
    -- PROVISIONAL) shown as a second tag line in the rarity colour; a Legendary, Mythic or Secret spawn is announced to the server in ONE
    -- chat line through the rare-news path ("Legendary T-Rex has spawned!"), gets a beam and an edge arrow for everyone, appears at
    -- least 90 studs from every player with a number between half and 0.9 x the median player, runs away after 3 minutes, and the first
    -- catch wins (server claimedBy, once); the catcher sees no beam for 5 minutes. A brand-new save's starter run (StarterRunEnabled)
    -- meets 2-3 Small wild dinos within 25 studs and the arrow points home after the first catch. Shared/WildRareRules.
    -- false = exactly slice 1. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    WildRareSpawnsEnabled = false,
    -- BD-1424 (docs/265 s9, gold look fix C): true = a low-poly dino at the Gold tier wears its offline-baked gold texture (shared/GoldTextures,
    -- generated from tools/gold_bake_images.json) with SmoothPlastic + Reflectance 0.12 and no gloss shell. A species or part with no baked id keeps
    -- today's Gold look. Needs LowPolyDinos. false = exactly today. Pinned off in the default profile, ON in the playtest profile (docs/157).
    GoldBakedTexturesEnabled = false,
    -- BD-1448 (docs/261 slice 3, owner 2026-12-10 "use them in the next run to start going for bigger dinos faster"; needs
    -- WildCatchEnabled): true = My Dinos lists caught copies by their size word ("Big 78") and equipping one starts the run at
    -- base x that word: the size number, the tags and the drawn body (word multiplier x growth on the species' own model) follow
    -- it. The word is checked on the server against the identity sidecar (a catch of that species with that word); every other
    -- equip clears it. Additive profile field equippedSizeTag; old saves (no field) keep exactly today's size (Normal, BIG = Big).
    -- false = exactly slice 2. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    WildCatchEquipSizeEnabled = false,
    -- BD-1465 (docs/261 slice 5a; needs WildCatchEnabled): true = every wild dino rolls traits (Shiny 0.6 %, Gold 1 % / Emerald 0.25 % /
    -- Diamond 0.05 %, the weather's mutation at its own chance, the biome's at 3 %, egg genes), shows them (body look + one trait word on
    -- its tag) and a caught one keeps them (a stage catch credits collection gold/emerald/diamond; the identity keeps the additive field
    -- wildTraits); featured species x2 inside their tier (with BiomeFeaturedEnabled); the rotation biome picks the word row (with
    -- BiomeRotationEnabled); a weather event doubles the Rare-and-up spawn weights. Shared/WildCatchRules, tools/verify_wild_traits.py.
    -- false = exactly slice 3. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    WildCatchTraitsEnabled = false,
    -- BD-1476 (docs/261 slice 5c; needs WildCatchEquipSizeEnabled + WildCatchTraitsEnabled): true = an equipped caught copy plays its
    -- own event mutation's EXISTING perk (ProgressionConfig.EventMutations, e.g. Ember growth x1.18 / speed x1.04; same caps, no new
    -- numbers). The equip remote takes an optional instance id next to the size word; the server keeps it only for a caught plain copy
    -- of that species with that word (WildCatchRules.ownsCaughtInstance) in the additive profile field equippedWildInstance, re-checks it
    -- in syncAttributes, and any other equip clears it. Shiny / Gold / Emerald / Diamond stay look-only (no perk); caught genes stay
    -- cosmetic. false = exactly slice 5a (the id is refused on the remote and ignored if stored). Pinned off in the default profile,
    -- ON in the playtest profile (docs/157). Free, no Robux. tools/verify_wild_perks.py.
    WildCatchMutationPerksEnabled = false,
    -- BD-1477 (docs/261 slice 6; needs WildCatchEnabled): true = Run Complete says "You kept 4 dinos!" with the kept names fitted to
    -- the panel (>= 14 px), the tutorial goals start with "Catch a dino" and "Bring 3 dinos home" (ObjectiveConfig, PROVISIONAL 10 / 20
    -- crystals), and the boards "Best catch today" (highest caught number banked today) and "Rare catches" (Rare-and-up dinos banked)
    -- show in the cave + leaderstats; the board counts ride the run settlement (additive profile field catchBoard, no extra write) and
    -- the OrderedDataStore writes go through the BD-362 LeaderboardWrites gate. Shared/WildCatchRules, tools/verify_catch_slice6.py.
    -- false = exactly slice 5a. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    CatchLoopSlice6Enabled = false,
    -- BD-1413 wild tag v2 (docs/264, OWNER 2026-12-13 "similar to what ride a dino does", picture build/rad-mockups wild-tags-v2-mock-d; needs
    -- WildCatchEnabled): true = the tag over a wild dino is a stack like Ride a Dino's: every modifier word in CAPS in its own colour
    -- (stage, SHINY, mutation, size word; WildCatchRules.tagMods), the rarity word big with the two-tone Theme.RarityGradients fill (Secret =
    -- black word, white outline), the species name in white, and "Required: 27" with the number in the catch colour (green / white / red).
    -- Client presentation only (WildTagClient); same show rules as today. false = exactly today's tag. Pinned off in the default profile,
    -- ON in the playtest profile (docs/157). Free, no Robux.
    WildTagsV2Enabled = false,
    -- BD-1523 spawn lesson (OWNER 2026-12-13 "add like some tiny compies, or big ones next to spawn, so the player learns fast the concept of
    -- not big enough, or big enough to eat, 2 options and choosing the better one"; needs WildCatchEnabled + WildRareSpawnsEnabled): true = a
    -- brand-new save's starter herd is Tiny, Small and Big Compy within 25 studs (green, green = the better catch, red = too big;
    -- WildRareRules.starterPlan) instead of 2-3 Small tier-1 dinos. Server spawn choice only, no save change. false = exactly today's herd.
    -- Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    WildSpawnLessonEnabled = false,
    -- BD-1473 run HUD v2 (OWNER 2026-12-11 rejected the BD-1467 card HUD and asked to copy the layout of the top dino/egg games; needs
    -- PhoneHudZonesEnabled): true = in a run a stat stack (size number from WildCatchRules.playerNumber with a "+N" pop, crystals, eggs
    -- only while carried) on dark see-through plates bottom-left (top-left on a phone), a 5-slot catch hotbar bottom centre (portrait,
    -- short name, rarity border; replaces the DINOS n/5 plate), a biome strip top centre, an angled banner for BIG! and rare catches,
    -- tips as plain outlined text, no dino card, no event line, no SIZE plate, hint or HP, and the first-run world cue. Shared/RunHudRules,
    -- Shared/PhoneHudLayout, client/RunHud. Client presentation only: nothing is stored or sent. false = exactly today's HUD. Pinned off
    -- in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    RunHudV3Enabled = false,
    -- BD-1479 HUD v3 + the Dinos inventory (OWNER 2026-12-11 with the Ride a Dino frame: "match closer hud and ui to this reference ... we
    -- also need an inventory ... adding money or other stuff, and directing to shop"; look = docs/267, built through Shared/UiTokens +
    -- Shared/UiKit, docs/268 step 0). Needs RunHudV3Enabled and PhoneHudZonesEnabled. true = hub: Shop and Index buttons left-middle with
    -- the Music switch and the gear, a green "+" on the stat rows (crystals -> the Shop crystals page, size -> potions; never Robux), the
    -- red EGG and orange PAW squares right, a hotbar of your dinos bottom centre (tap = ride), the next biome and weather timers bottom
    -- right; PAW opens the Dinos panel (search, sort, cards with pen income, a tooltip with Ride and Pen, Eggs | Dinos tabs), which is the
    -- one inventory (the Index species page points to it). Shared/HudV3Rules, client/HudV3, client/DinosInventory. Client presentation
    -- only: Ride uses the existing EquipSpecies path, nothing new is stored. false = exactly the HUD v2. Pinned off in the default
    -- profile, ON in the playtest profile (docs/157). Free, no Robux.
    HudV3InventoryEnabled = false,
    -- BD-1512 World Art v1 (OWNER 2026-12-14 "Yes, start with meadow + tundra"): true = with VegetationV2 (WorldV3 + ToonWorld +
    -- VegetationV2Enabled) the meadow look and the tundra kit show the World Art Lab models cleaned in Blender (Shared/WorldArtV1): six
    -- meadow trees, two bushes and a boulder cluster, a tundra spruce and boulder pair, mixed in with a second per-slot roll. Same kit
    -- slots, placement, colliders and food hosts; look only. false = exactly the VegetationV2 look. Pinned off in the default profile,
    -- ON in the playtest profile (docs/157). Free, no Robux.
    WorldArtV1Enabled = false,
    -- BD-1419 (OWNER 2026-12-10: "spawn size should be like 4 studs or so, so the dinos start smaller"): true = a fresh dino is drawn at
    -- SmallSpawnScale of today's spawn size (Compy 6.6 -> about 4 studs, T-Rex 10.6 -> 6.4) and grows to the SAME top as today (growth
    -- scale 4, BIG 4.8): drawn = SmallSpawnScale + (s - 1) x (4 - SmallSpawnScale) / 3 (Shared/HubScaleRules.drawnGrowthScale). Body,
    -- collider, hit radius, mouth reach, camera and the catch-loop size number all follow it; exactly 1 in the cave hub (unchanged).
    -- false = exactly as before. Pinned off in the default profile, ON in the playtest profile (docs/157). Free, no Robux.
    SmallSpawnEnabled = false,
    SmallSpawnScale = 0.6, -- PROVISIONAL (LEAD, from the owner's "like 4 studs"): drawn size of a fresh dino as a share of today's spawn size
    -- BD-1217 (docs/242 benchmark gap 2): true = the low-poly dinos (LowPolyDinos) walk, run, idle and hop with AUTHORED cycle clips
    -- (Shared/LowPolyGait, keys in tools/blender/dino_clips.py) instead of the sine poses, still driven by the real speed and the humanoid
    -- state, plus follow-through (tail and head lag in turns, jumps and landings), and the hidden avatar's default R15 Animate script is
    -- switched off (movement is the Humanoid's, not Animate's). Client presentation only. false = the procedural poses exactly as before.
    -- Pinned off in the default profile, ON in the playtest profile (docs/157). Reduce Motion still freezes every pose.
    DinoRigClipsEnabled = false,
    StarterRunEggs = 3, -- PROVISIONAL: eggs caught in the starter run when the "You found 3 eggs!" card shows
    StarterRunMinEggs = 3, -- PROVISIONAL: the starter run settles at least this many eggs (only when it caught one or more)
    StarterRunSafeEggs = 3, -- PROVISIONAL: never-Cracked eggs of the starter run (the normal rule is ProgressionConfig.SafeEggs = 2)
    SpecialFoodChance = 0.01, -- share of non-starter food slots that become a Golden Drumstick (about 1 in 100)
    SpecialFoodPoints = 60, -- raw food points per special pickup (egg food is 15, amber 50); FoodCatchRate is unchanged
    ProfileLoadWarningSeconds = 20,

    SpawnProtectionSeconds = 5,
    PredationScoreMultiplier = 1.10,
    PredationTickSeconds = 0.1,
    PredationBaseRadius = 5.5,
    PredationMaxRadius = 9,
    PredationVerticalLimit = 7,
    GrowthPerFood = 0.1, -- owner 2026-10-16 (BD-386): 5x slower again (was 0.5 on 2026-10-15, 1.0 before); catches/eggs still use RAW food points, never growth
    PredationGrowthPoints = 2.5, -- BD-386: 5x slower with GrowthPerFood (was 12.5, 25)
    RepeatVictimCatchCooldownSeconds = 60,
    PredationEggPerKill = 0.25, -- BD-439 owner 2026-10-16 (PROVISIONAL): eating a PLAYER earns a quarter run egg (fractional carry); NPC kills give none
    PredationEggMaxPerRun = 3, -- BD-439 (PROVISIONAL): at most 3 bonus run eggs per run from player kills

    -- BD-052: Home is a confirmed, immediate return; the 3-second stay-still channel is removed.
    ExitRequestCooldownSeconds = 0.75,
    HomeThreatRadius = 30, -- PROVISIONAL: Home is refused while a dinosaur that can eat you is this close
    RespawnDelaySeconds = 2,

    MaxCatchScore = 5000,
    SpeciesOrder = {"compy", "triceratops", "tyrannosaurus", "raptor", "stegosaurus", "ankylosaurus", "archaeopteryx", "baryonyx", "brachiosaurus", "dimorphodon", "elasmosaurus", "gallimimus", "ichthyosaurus", "microraptor", "mosasaurus", "pachycephalosaurus", "parasaurolophus", "plesiosaurus", "pteranodon", "quetzalcoatlus", "spinosaurus", "therizinosaurus"},
    SpeciesDisplayNames = {
        compy = "Compy",
        triceratops = "Triceratops",
        tyrannosaurus = "T-Rex",
        raptor = "Raptor",
        stegosaurus = "Stegosaurus",
        ankylosaurus = "Ankylosaurus",
        archaeopteryx = "Archaeopteryx",
        baryonyx = "Baryonyx",
        brachiosaurus = "Brachiosaurus",
        dimorphodon = "Dimorphodon",
        elasmosaurus = "Elasmosaurus",
        gallimimus = "Gallimimus",
        ichthyosaurus = "Ichthyosaurus",
        microraptor = "Microraptor",
        mosasaurus = "Mosasaurus",
        pachycephalosaurus = "Pachycephalosaurus",
        parasaurolophus = "Parasaurolophus",
        plesiosaurus = "Plesiosaurus",
        pteranodon = "Pteranodon",
        quetzalcoatlus = "Quetzalcoatlus",
        spinosaurus = "Spinosaurus",
        therizinosaurus = "Therizinosaurus",
    },
    -- BD-044 five species rarity tiers (index = rank, higher is rarer). PROVISIONAL tier mapping by the
    -- lead (2026-10-14); see docs/82. Saved values written before this scale are migrated on load
    -- (ProfileRepository, profile.rarityScale) and the rarest leaderboard moved to a new "_v2" store.
    SpeciesRarityNames = {"Common", "Uncommon", "Rare", "Epic", "Legendary"},
    SpeciesRarityScale = 5,
    SpeciesRarities = {
        compy = 1, raptor = 1, gallimimus = 1, microraptor = 1, dimorphodon = 1,
        archaeopteryx = 2, stegosaurus = 2, parasaurolophus = 2, pachycephalosaurus = 2, pteranodon = 2,
        triceratops = 3, brachiosaurus = 3, baryonyx = 3, ichthyosaurus = 3, plesiosaurus = 3,
        ankylosaurus = 4, elasmosaurus = 4, therizinosaurus = 4, quetzalcoatlus = 4,
        tyrannosaurus = 5, spinosaurus = 5, mosasaurus = 5,
    },
    -- Pre-BD-044 three-tier scale (1 Common, 2 Rare, 3 Legendary), used only to migrate saved values.
    LegacySpeciesRarities = {compy = 1, raptor = 1, triceratops = 2, stegosaurus = 2, tyrannosaurus = 3, ankylosaurus = 3, archaeopteryx = 1, baryonyx = 2, brachiosaurus = 2, dimorphodon = 1, elasmosaurus = 3, gallimimus = 1, ichthyosaurus = 2, microraptor = 1, mosasaurus = 3, pachycephalosaurus = 2, parasaurolophus = 2, plesiosaurus = 2, pteranodon = 2, quetzalcoatlus = 3, spinosaurus = 3, therizinosaurus = 3},
    -- HISTORICAL (removed by BD-044): ChestThresholds 10/100/500 catches -> 1/2/3 eggs and
    -- AlphaTierThresholds direct N(c)=c copies. See docs/15-economy-simulation.md.

    ProfileDataStoreName = "BeDino_PrivateTest_v1",
    -- Release keys (BD-004/BD-020). `python tools/build.py --profile playtest` rewrites
    -- ReleaseProfile and ProfileDataStoreName in the generated place only; rules live in
    -- tools/release_profiles.py and are enforced by tools/verify_release.py.
    ReleaseProfile = "development",
    PlaytestUniverseId = 10769812255, -- BD-004: private experience "newbuild" (universe), recorded 2026-10-14
    PlaytestPlaceId = 111259822927673, -- BD-004: private experience "newbuild" (start place), recorded 2026-10-14
    PlaytestProfileDataStoreName = "BeDino_Playtest_M1_v1", -- rotate _vN to isolate a corrupted test store
    ProfileSchemaVersion = 1,
    ProfileLeaseSeconds = 90,
    ProfileRenewSeconds = 30,
    ProfileMaxAttempts = 3,
    -- BD-358: one DataStore write budget per player for ROUTINE remote-triggered writes (equip, claims, settings, fusion...).
    -- Settlement, lease renew/release, load and purchases are PRIORITY and never use it. Over budget = a calm "rate_limited"
    -- answer (settings/reveal preferences are coalesced to the latest value instead). WriteBudgetReserve keeps that share of the
    -- server's 60 + 10 x players requests/min free for priority writes.
    WriteBudgetEnabled = true, -- kill switch; offline tests that run hundreds of claims in zero time switch it off
    WriteBurst = 6,
    WriteRefillPerSecond = 1,
    WriteBudgetReserve = 0.4,
    -- BD-614: a player under their fair part (share / players per 60 s) is still admitted when the server-wide share is full, until the
    -- window reaches this fraction of 60 + 10 x players. Kill switch: WriteFairShareEnabled = false restores the old all-or-nothing share.
    WriteFairShareEnabled = true,
    WriteFairCeiling = 0.8,
    -- BD-359: run settlement is retried longer than other writes: up to 6 attempts, exponential back-off with jitter
    -- (0.6, 1.2, 2.4, 4.8, 9.6 s, about 19 s in all plus request time), never past the window. Still failing = SaveFailed + a pending record that
    -- the lease renew tick retries (2 attempts per tick, exactly once by run id) while the player is present.
    SettlementMaxAttempts = 6,
    SettlementBaseDelaySeconds = 0.6,
    SettlementJitter = 0.1,
    SettlementRetryWindowSeconds = 26, -- leave: 26 s + the lease release stay inside BindToClose's 30 s
    -- BD-1096: a run left in RunState "Ending" longer than this is force-settled ONCE (same run id, so the ledger pays it exactly once). A settle call
    -- that is still running (a DataStore retry) is waited for until the hard limit. Must stay above SettlementRetryWindowSeconds' normal case.
    EndingWatchdogSeconds = 20,
    EndingWatchdogMaxSeconds = 60,
    ProfileMaxRecentOperations = 50,

    EquipRequestCooldownSeconds = 0.5,
    CollectionTestGrantEnabled = false,
    CollectionTestGrantSpeciesId = "triceratops",
    CollectionTestGrantVersion = 1,

    ChestTimerSeconds = 0, -- Reveals, rather than offline incubation, pace new eggs.
    -- (BD-1338: the old HatchRevealSeconds key is gone; no game code read it. The hatch runs through HatchStage + HatchStoryboard, tap driven, docs/226.)
    -- PROVISIONAL run-size species boost (BD-044 five tiers). A batch of N run eggs multiplies each tier's
    -- weight by 1 + s * (SpeciesRunBoost[tier] - 1), s = (clamp(N, 1, EggRarityBoostMaxEggs) - 1) / (max - 1).
    -- 2026-10-15 (BD-165, docs/88 exponential rarity): the boost was gentle (Rare+ at most 1.1x).
    -- 2026-10-18 (BD-1032, docs/186 s3, PROVISIONAL): new species are much rarer, so the boost starts only above a normal run:
    -- s = clamp((N - EggRarityBoostFreeEggs) / (EggRarityBoostMaxEggs - EggRarityBoostFreeEggs), 0, 1). A normal 15-egg run (and a
    -- single shop egg) has s = 0 = base odds; a 120-egg run (5,000 food, also a Nest, rarityBoostEggs = 120) has s = 1: Rare, Epic and
    -- Legendary are 2x as likely. Uncommon is not lifted.
    SpeciesRunBoost = {1, 1, 2, 2, 2},
    EggRarityBoostFreeEggs = 15,
    EggRarityBoostMaxEggs = 120,
    BigChance = 0.03, -- BD-184: Rare-tier chance (docs/88)
    ShinyChance = 0.006, -- BD-184: Epic-tier chance, earned eggs in irregular weather only
    BigScaleMultiplier = 1.2,
    IrregularWeather = {volcano = true, aurora = true, quake = true, bloodmoon = true},
    DeveloperProducts = { [3717200374] = 500, [3717200467] = 1500, [3717200523] = 4000, [3717200920] = 10000, [3717200940] = 25000, [3717200979] = 90000 },
    CrystalPacksEnabled = false, -- Enable only after paid-random disclosure/release review.
    RunTelemetryEnabled = false, -- BD-426: anonymous run/session telemetry (docs/122); off in the default build, on only in the playtest profile
    PlaytestFeedbackEnabled = false, -- docs/128: in-game 'Tell us!' feedback button + [BD-FEEDBACK] log line; off in the default build, on only in the playtest profile
    PaidRandomItemsEnabled = false, -- Release gate: complete combined-outcome disclosure/policy acceptance first.
    ChestQueueCapacity = 5,
    ChestOverflowCapacity = 10,
    -- BD-044 reward loop (owner decision 2026-10-13): every earned run catch banks
    -- exactly ONE run egg; no direct N(c)=c copies and no 10/100/500 threshold eggs.
    -- Run eggs beyond the five-slot reveal queue wait in a server-side ordered bank.
    RunRewardConfigVersion = 4, -- 3: five species rarity tiers + run-size boost (BD-044); 4: much rarer new species, boost starts above 15 eggs (BD-1032). Only stamped on new rewards: banked eggs keep the species committed at settlement.
    HatchPageSize = 10, -- PROVISIONAL: queued run eggs committed per claim transaction; a page is claimed per tap-driven hatch, so size 10 keeps claims low (size 5 would double the page claims and could bust the 8/12-player budgets; the 1 s/egg basis was the old timed reveal, not the current hatch)
    RunEggMaxPerRun = 150, -- PROVISIONAL: catches stop counting at 150 eggs per run (6,250 food); a 5,000-food run (120 eggs) is not truncated
    RunEggBankCapacity = 1000, -- PROVISIONAL: banked run eggs behind the queue (~540 B each, ~0.54 MB); a run starts only while banked <= capacity - RunEggMaxPerRun (500)
    SettledRunLedgerSize = 200, -- PROVISIONAL: settled run IDs kept for exactly-once settlement beyond recentOperations
    -- BD-090 Egg Nests v2 (owner 2026-10-14). ALL PROVISIONAL. A nest is a separate loot item
    -- dropped at the end of a qualified run; it incubates on SERVER time (os.time), ONE nest at a
    -- time (queue), and opens into NestMinSize..NestMaxSize eggs rolled with luck. See docs/71.
    -- Auto-open by rarity (owner 2026-10-15). UI preference only; the server still credits every egg.
    -- When true, a player without the pass sees locked rows and the setting is ignored (no Robux code here).
    AutoOpenRequiresPass = false,
    NestStorageCapacity = 5, -- owned nests (waiting + incubating + ready); when full a new nest is not granted
    NestIncubationSeconds = 10800, -- 3 h each; the next waiting nest starts the moment the previous becomes ready
    NestMinSize = 6, -- (owner 2026-10-15: 6-12, was 10-15; a nest should out-produce a 4-5 egg run but not absurdly) eggs per nest, rolled deterministically from the run id at drop
    NestMaxSize = 12,
    -- Hidden drop gate (never shown in the UI; measured on the server, never client-reported).
    NestMinRunSeconds = 120, -- PROVISIONAL: server clock from RunLifecycle.begin to settlement
    NestMinCatches = 1, -- PROVISIONAL: validated server CatchScore (run eggs) needed for a nest
    NestEggsPerExtraNest = 30, -- PROVISIONAL (BD-418: was 10 at 4/500; 30 eggs = 1,250 food, same nest frequency per food): +1 nest per 30 further catches on top of a qualified run
    -- Owner 2026-10-16: nests per run are unlimited (no per-run cap). Only NestStorageCapacity spots exist; each nest beyond
    -- the free spots turns into crystals at once (NestOverflowCrystals, PROVISIONAL, docs/115).
    NestOverflowCrystals = 50,
    -- Luck tiers (index = nest.luck). PROVISIONAL, disclosed in the Nests menu. rarityBoostEggs feeds
    -- the run-batch species boost (EggRarityBoostMaxEggs = maximum), conditionLevels adds to the condition-upgrade level
    -- (clamped to the top tier), shinyChance applies even without irregular weather, bigChance replaces BigChance.
    NestLuckTiers = {
        {rarityBoostEggs = 120, conditionLevels = 2, shinyChance = 0.015, bigChance = 0.06},
    },
    NestClaimRequestCooldownSeconds = 0.5,
    ChestClaimRequestCooldownSeconds = 0.35,
    ChestTestGrantEnabled = false,
    ChestTestGrantCount = 7,
    ChestTestGrantVersion = 1,
    -- PROVISIONAL base species weights (sum 100): Common 91, Uncommon 8.5, Rare 0.42, Epic 0.07, Legendary 0.01 (BD-1032, docs/186 s3;
    -- was 72 / 24 / 3.2 / 0.7 / 0.1, docs/82). Rare or better 0.5% per egg: the first one takes about 46 minutes at 3 eggs a minute.
    -- Compy is 40% of the Common tier. Single shop eggs use these directly; run and nest batches add SpeciesRunBoost.
    ChestSpeciesWeights = {
        {speciesId = "compy", weight = 36.4},
        {speciesId = "raptor", weight = 26},
        {speciesId = "gallimimus", weight = 12},
        {speciesId = "microraptor", weight = 9.6},
        {speciesId = "dimorphodon", weight = 7},
        {speciesId = "archaeopteryx", weight = 2.2},
        {speciesId = "stegosaurus", weight = 2.2},
        {speciesId = "parasaurolophus", weight = 1.7},
        {speciesId = "pachycephalosaurus", weight = 1.3},
        {speciesId = "pteranodon", weight = 1.1},
        {speciesId = "triceratops", weight = 0.13},
        {speciesId = "brachiosaurus", weight = 0.09},
        {speciesId = "baryonyx", weight = 0.07},
        {speciesId = "ichthyosaurus", weight = 0.065},
        {speciesId = "plesiosaurus", weight = 0.065},
        {speciesId = "ankylosaurus", weight = 0.02},
        {speciesId = "elasmosaurus", weight = 0.02},
        {speciesId = "therizinosaurus", weight = 0.015},
        {speciesId = "quetzalcoatlus", weight = 0.015},
        {speciesId = "tyrannosaurus", weight = 0.004},
        {speciesId = "spinosaurus", weight = 0.003},
        {speciesId = "mosasaurus", weight = 0.003},
    },
    -- Owner decision 2026-10-13: exactly one dinosaur per successfully hatched egg.
    -- Historical Build 020 split was 1/2/3 copies at 70/25/5; already-saved eggs keep
    -- their committed count when claimed.
    ChestQuantityWeights = {
        {count = 1, weight = 1},
    },

    GoldMutationCost = 50,
    DiamondMutationCost = 50, -- provisional balance: 50 Gold -> 1 Diamond
    MutationRequestCooldownSeconds = 0.4,
    MutationTestSetupEnabled = false,
    -- BD-057/BD-064 fusion flag. Fusion runs in unpublished memory-only Studio profiles,
    -- or in persistent profiles when IdentityPersistentEnabled is also true, using the
    -- PROVISIONAL FusionOdds roller. Keep false in committed builds.
    IdentityFusionPreviewEnabled = false,
    -- BD-059 phases 1-2 (docs/121): per-dino aura/trail ownership. On: buy/equip via ProgressionAction bind to the equipped dino; off: Build 020 account-wide behaviour.
    PerDinoCosmeticsEnabled = false,
    -- BD-072/073 (docs/66): mini objectives (daily/short/tutorial goals paid in Crystals/XP). false = the profile is never read or written for it,
    -- no remote exists. Pinned OFF in the default release profile and turned ON by the playtest profile (docs/157, tools/release_profiles.py).
    ObjectivesEnabled = false,
    -- BD-604 / BD-228 (docs/149, docs/115 SS1..SS6): secret silly creatures (Chickosaurus, Pigeon, Dodo, Duck, Penguin, Budgiesaurus, Foxosaurus). false = no secret
    -- roll, no extra egg field, no lazy collection entry, no Index secret cards: eggs, profiles and the Index are byte-for-byte as before. Pinned OFF in the
    -- default AND playtest release profiles (tools/release_profiles.py); on, a secret can still only hatch once its model slot in Shared/SecretSpeciesConfig is filled.
    SecretSpeciesEnabled = false,
    -- BD-451 gifting core (docs/134, docs/115 GF1b..GF17). ALL THREE default false and are pinned OFF in the default AND playtest release profiles
    -- (tools/release_profiles.py). false = no Gifts DataStore request, no profile read or write, no remote, no popup. GiftClaimEnabled is the
    -- claim path (inbox -> profile) and is required by both senders; GiftingEnabled = Robux gifts (BD-453, needs the owner's explicit go-ahead);
    -- AdminGiftsEnabled = free admin gifts (BD-452, also needs AdminPanelEnabled). Enabling any of them is an owner decision (docs/134 s12).
    GiftingEnabled = false,
    AdminGiftsEnabled = false,
    GiftClaimEnabled = false,
    -- BD-456 dino skins data model + equip (docs/137 s7, s11, s15). false (pinned OFF in the default AND playtest release profiles,
    -- tools/release_profiles.py) = no SkinAction remote, no profile read or write for skins, nothing created. On: the account
    -- default skin and a per-dino skin can be set from the entitlements in profile.ownedSkins (shared with gifting). No species has a skin model yet
    -- (SkinCatalog.Models are empty), so only the Base look can be equipped until BD-455/BD-458 add models. No Robux, no UI (BD-457/BD-459).
    DinoSkinsEnabled = false,
    -- Milestone 1 private playtest (fresh, empty DataStore): identity sidecar, hatch
    -- credit and reconciliation for persistent profiles. Keep false in committed builds.
    IdentityPersistentEnabled = false,
    -- PROVISIONAL byte budgets (IdentityFusion.encodedSize of the WHOLE profile) under
    -- the 4 MiB (4,194,304 B) DataStore value limit. A fusion that would exceed the
    -- fusion budget is rejected; any persistent write above the hard limit first drops
    -- identity growth (identity suspended) and otherwise aborts.
    IdentityFusionProfileBudgetBytes = 3400000,
    IdentityProfileHardLimitBytes = 3800000,
    -- PROVISIONAL FusionAction remote rate limit: requests per player per window.
    FusionRequestsPerWindow = 20,
    FusionRateWindowSeconds = 10,
    MutationTestSpeciesId = "compy",

    MovementGuardTickSeconds = 0.1,
    MovementGuardSpeedTolerance = 3,
    MovementGuardBurstStuds = 4,
    MovementGuardRejectCooldownSeconds = 0.75,
    -- BD-611 sliding displacement window (shared/MovementWindow.luau; MovementGuard, food pickup and crystal pickup). Over every span S <= WindowSeconds
    -- a character may cover at most  limit x WindowSpeedFactor x (S + WindowJitterSeconds) + WindowSlackStuds  studs (limit = MovementSpeedLimit or
    -- WalkSpeed, the peak over the window plus LimitHoldSeconds). The per-tick tolerance above still catches teleports; this catches SUSTAINED speed.
    -- PROVISIONAL and OFFLINE-derived (docs/151 section 5, tools/verify_movement_speed.py): SpeedFactor 1.4 = the 1.3 JumpForwardCarry (client JumpCarry,
    -- the fastest honest sustained horizontal speed) plus 8% headroom; JitterSeconds 0.3 = how stale a replicated position may be against a fresh one; SlackStuds
    -- = collision push-out and terrain steps; LimitHoldSeconds = a lowered WalkSpeed (potion over) reaches the client late. The jitter and the slack are
    -- NOT measured yet (needs a second Studio client, BD-611 acceptance). A rollback goes to the oldest trusted sample of the window, so a speed cheat gains nothing.
    MovementGuardWindowEnabled = true,
    MovementGuardWindowSeconds = 2,
    MovementGuardWindowSpeedFactor = 1.4,
    MovementGuardWindowJitterSeconds = 0.3,
    MovementGuardWindowSlackStuds = 6,
    MovementGuardLimitHoldSeconds = 0.5,
    -- BD-210 spawn safety: a run only starts once this client reports the island terrain under the spawn as loaded
    -- (or after this many seconds in the hub, so a slow client is never locked out); falls are checked every tick.
    WorldReadyTimeoutSeconds = 20,
    FallRecoveryTickSeconds = 0.2,
    -- BD-225 (docs/77): low-poly generated dinos, no longer a spike: the real dino models. OFF in the default profile, ON in the playtest profile since 2026-10-16
    -- (tools/release_profiles.py; docs/107 part budget), still gated by the published-server and phone checks BD-309/BD-097.
    LowPolyDinos = false,
    -- BD-397 (docs/118): v2 hatch (3D egg viewport, two paint buckets that coat the egg texture, condition, cracks). OFF by
    -- default: the shipped v1 sequence is unchanged. ON = the server loads HatchV2Assets; the client falls back to v1 for any
    -- egg whose meshes or images are unavailable. Playtest profile may turn it on once docs/118 evidence is owner-approved.
    HatchV2 = false,
    -- docs/118 s9: Studio-only preview of the v2 hatch with placeholders. The owner sets this to true LOCALLY in Studio; it only
    -- counts in an unpublished place (RunService:IsStudio() and game.GameId == 0, see HatchV2Assets.enabled). Never commit true.
    HatchV2Preview = false,
    -- BD-243/244/247 (docs/101): HP combat behind ONE flag. OFF = no CombatService, no Bite remote, no health bars, the
    -- instant "bigger eats smaller" predation stays exactly as shipped. ON = PredationService's
    -- instant eat stops and CombatService runs. Source stays false; the default profile pins it false and the playtest profile turns it ON (docs/157); the BD-252 phone test is still open.
    CombatEnabled = false,
    -- BD-423 (docs/101 s2, docs/115): class feel (Fly glide, Water dash, class walk speed) in its OWN flag so it can ship
    -- without combat. OFF = every dino moves as shipped. Pinned off in the default profile, on in the playtest profile.
    ClassMovementEnabled = false,
    -- BD-245 (docs/101 s8): calm wild predators. Only effective while CombatEnabled is true; false here removes just the NPCs.
    NpcPredatorsEnabled = true,
    SecurityTestHarnessEnabled = false,
    ArtTestHarnessEnabled = false,
    -- BD-085/BD-322 (docs/127): owner-only phone QA overlay + [BD-QA] log marks. OFF in every committed build (pinned by
    -- release_profiles.py). To measure on a phone: set true and add your UserId locally, build, publish privately, never commit.
    QaOverlayEnabled = false,
    -- Trailer clip director (docs/133): dev-only camera/title/HUD shot player for demo recordings. Needs Studio (RunService:IsStudio()) AND this flag;
    -- OFF in every committed build (pinned by release_profiles.py). Never publish a place with it on.
    DemoDirectorEnabled = false,
    QaOverlayUserIds = {}, -- Roblox UserIds (numbers) allowed to see the overlay; Studio (unpublished) is always allowed while the flag is on
    ArtPreviewRequestCooldownSeconds = 0.25,

    -- Build 006/007 probes passed and are disabled again.
    DuplicateSettlementProbe = false,

    -- BD-120 owner admin panel (docs/79). Runtime-only overrides, never saved to profiles.
    -- Admins: the experience's user creator, rank 255 of its group creator, unpublished Studio, or AdminUserIds.
    AdminPanelEnabled = true,
    AdminUserIds = {}, -- extra Roblox UserIds (numbers); empty by default
})
