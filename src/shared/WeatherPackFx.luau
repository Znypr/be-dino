--!strict
-- BD-1380 (Config.WeatherPackFxEnabled; owner 2026-12-04: "upgrade our weather system and mutation events with our new animations and
-- assets" from the FX lab, build/BeDino-FxLab): pure data for the pack layer of the weather and the mutation strike. No Roblox types, so
-- tools/verify_weather_pack.py runs it offline (every texture is a real id, every recipe is complete, every budget holds).
--   Tex      the Creator Store "Fire Particle VFX Pack" textures we use (lab storey L19..L24), with their flipbook grid and play mode as the
--            pack sets them. PROVISIONAL art (docs/77): the owner asked to use the lab assets; Blender re-renders replace them before release.
--            Two pack ids that do not load for us (Bubbles sheet 9295449811, SHockWave1 10761968867) are left out (Studio preload 2026-12-04).
--   Layers   per weather: extra emitters that follow the player and run in the same rig loop as the weather's own (Settings Weather Full / Lite
--            / Off, zoom growth, phone density, Reduce Motion = nothing). `fixed` = no zoom growth (sky and far layers).
--   Hits     one-shot bursts at a world point: where a bolt lands, where a quake crack opens, where a lava bomb lands.
--   Strike   per event mutation: the moment a weather egg mutates mid-run, played on the own dino (a short sequence of hits).
-- Colours are {r,g,b} 0..255, or a MutationLook slot name ("spark", "rim", "mist", "tint", "white") that the client resolves per mutation.
-- Sequences are {{time, value}, ...} with time 0..1, the pack's pop-in curves (size 0 -> peak -> 0, full colour, late fade).
local P = {}

export type Tex = {id: number, grid: number, mode: string, fps: number?, lab: string, add: boolean?}
-- grid: cells per side (1 = single image, 2 = Grid2x2, 4 = Grid4x4, 8 = Grid8x8); mode: ParticleFlipbookMode name
-- add: black-background texture the lab draws additively (LightEmission 1); any lower LightEmission shows its black square
P.Tex = {
    strikeBolt   = {id = 10546855182, grid = 8, mode = "OneShot", fps = 60, lab = "L21 Lighting01", add = true},       -- forked bolt that strikes down
    strikeArc    = {id = 10546888337, grid = 8, mode = "OneShot", fps = 60, lab = "L21 Lighting04", add = true},       -- wide crackling arc (far sheet lightning)
    strikeColumn = {id = 10547087675, grid = 8, mode = "OneShot", fps = 60, lab = "L19 Strike01", add = true},        -- column strike from the sky
    strikeBurst  = {id = 10547111179, grid = 8, mode = "OneShot", fps = 60, lab = "L19 Strike03", add = true},        -- strike with a ground splash
    strikeSoft   = {id = 10547122364, grid = 8, mode = "OneShot", fps = 60, lab = "L19 Strike05", add = true},        -- softer strike (blood moon)
    lightHalo    = {id = 10547263850, grid = 8, mode = "OneShot", fps = 60, lab = "L19 Super Lighting01", add = true}, -- round charged halo
    shockRing    = {id = 10547437936, grid = 8, mode = "OneShot", fps = 60, lab = "L19 ShockWave01", add = true},     -- ground shock ring
    shockRingAlt = {id = 10547469190, grid = 8, mode = "OneShot", fps = 60, lab = "L19 ShockWave2", add = true},      -- second ring (lighter)
    magicCircle  = {id = 10547506060, grid = 8, mode = "OneShot", fps = 30, lab = "L21 Magic Circle01", add = true},  -- rune circle that draws itself
    iceBurst     = {id = 10762252968, grid = 8, mode = "OneShot", fps = 60, lab = "L21 Ice"},             -- ice crystals bursting up
    animeDust    = {id = 10762285217, grid = 8, mode = "PingPong", fps = 25, lab = "L21 Anime dust", add = true},     -- cartoon dust cloud
    animeDust2   = {id = 10762320182, grid = 8, mode = "PingPong", fps = 25, lab = "L21 Anime dust2", add = true},
    auroraColumn = {id = 10762235290, grid = 8, mode = "OneShot", fps = 60, lab = "L21 Aura Ele1", add = true},       -- rising energy column
    impact       = {id = 10547195174, grid = 8, mode = "OneShot", fps = 60, lab = "L21 Impact01", add = true},        -- impact flash
    smokeRing    = {id = 13494950328, grid = 4, mode = "OneShot", fps = 16, lab = "L22 CircularSmoke"},   -- spinning smoke ring
    smokePuff    = {id = 13495274478, grid = 4, mode = "Loop", fps = 16, lab = "L24 SmokeFlipbook"},      -- cartoon smoke puff
    shine        = {id = 13495497858, grid = 2, mode = "OneShot", fps = 12, lab = "L24 ShineFlipbook"},   -- four-point shine pop
    flare        = {id = 13504062786, grid = 2, mode = "Loop", fps = 10.8, lab = "L24 FlareFlipbook"},    -- flickering flare
    emberFlare   = {id = 13504388478, grid = 4, mode = "OneShot", fps = 21.6, lab = "L24 FadingFlare"},   -- rising ember flare
    flameBits    = {id = 13857087542, grid = 4, mode = "OneShot", fps = 21.6, lab = "L24 FlamebitsFlipbook"},
    crackle      = {id = 13493209060, grid = 2, mode = "Loop", fps = 12, lab = "L24 LightningThing", add = true},     -- small electric crackle
    sparkLines   = {id = 13525920700, grid = 1, mode = "Loop", lab = "L24 ConcentratedLightning"},
    sparks       = {id = 13496727051, grid = 1, mode = "Loop", lab = "L24 Sparks"},
    splash       = {id = 13494174772, grid = 1, mode = "Loop", lab = "L24 Drop"},                         -- water drop crown
    burstLines   = {id = 13505265290, grid = 1, mode = "Loop", lab = "L24 BurstLines"},
    rainStreak   = {id = 419625073, grid = 1, mode = "Loop", lab = "L19 Rain"},
    snowFlake    = {id = 42427179, grid = 1, mode = "Loop", lab = "L19 Snowflake"},
    fogSoft      = {id = 933102662, grid = 1, mode = "Loop", lab = "L19 Small fog"},
    fogBig       = {id = 528256032, grid = 1, mode = "Loop", lab = "L21 Big fog"},
    fogDense     = {id = 1946917526, grid = 1, mode = "Loop", lab = "L21 Dense fog"},
    fogCluster   = {id = 2122546039, grid = 1, mode = "Loop", lab = "L21 Fog cluster"},
    leaf         = {id = 6602413638, grid = 1, mode = "Loop", lab = "L21 Leaf"},
    starSparkle  = {id = 298984512, grid = 1, mode = "Loop", lab = "L19 Star sparkle"},
    starCluster  = {id = 6479253935, grid = 1, mode = "Loop", lab = "L19 Star cluster"},
    nebula       = {id = 755925534, grid = 1, mode = "Loop", lab = "L21 Nebula"},
    comet        = {id = 6479250779, grid = 1, mode = "Loop", lab = "L21 Comet"},
    fourStar     = {id = 669133414, grid = 1, mode = "Loop", lab = "L19 Small 4 Pointed star"},
    bubble       = {id = 6201773939, grid = 1, mode = "Loop", lab = "L21 Bubble"},
    glow         = {id = 1525327413, grid = 1, mode = "Loop", lab = "L21 Glow"},
}
P.Missing = table.freeze({9295449811, 10761968867}) -- pack ids that failed the preload: never used

-- ---------------------------------------------------------------- shared curves (the pack's pop-in / hold / late fade)
local POP = {{0, 0}, {0.15, 1}, {1, 0.7}}           -- grow fast, settle (FlamebitsFlipbook)
local POP_OUT = {{0, 0}, {0.5, 1}, {1, 0}}           -- grow and shrink (Sparks, twinkles)
local FLAT = {{0, 1}, {1, 1}}                         -- flipbooks that carry their own animation keep one size
local GROW = {{0, 0.3}, {1, 1}}                       -- rings and puffs that spread
local HOLD = {{0, 0}, {0.8, 0}, {1, 1}}               -- full colour, fade in the last fifth (pack hold 0.75..0.85)
local SOFT = {{0, 1}, {0.3, 0.86}, {0.7, 0.88}, {1, 1}} -- fog sheets: never more than a thin veil (Studio 2026-12-04: 0.75 read milky)
local TWINKLE = {{0, 1}, {0.4, 0.1}, {1, 1}}
local SOLID = {{0, 0}, {1, 0}}

export type Layer = {
    name: string, tex: string, at: string, rate: number, life: {number}, speed: {number}, dir: string, spread: {number}?,
    size: {{number}}, scale: number, transparency: {{number}}, color: {any}, light: number, bright: number, orient: string,
    rot: {number}?, rotSpeed: {number}?, accel: {number}?, drag: number?, squash: {{number}}?, fixed: boolean?, startRandom: boolean?,
}
-- at = where the layer's volume sits around the player (P.Volumes): its size (studs) and offset from the root.
P.Volumes = {
    feet  = {size = {60, 0.4, 60}, offset = {0, -2.8, 0}},
    low   = {size = {70, 4, 70}, offset = {0, 2, 0}},
    air   = {size = {70, 18, 70}, offset = {0, 10, 0}},
    sky   = {size = {90, 2, 90}, offset = {0, 38, 0}},
    side  = {size = {2, 30, 100}, offset = {-60, 10, 0}},
    far   = {size = {150, 30, 150}, offset = {0, 70, 0}, ring = 170}, -- far sky ring: four volumes `ring` studs out, the near view stays clear
    dome  = {size = {420, 30, 420}, offset = {0, 140, 0}},
}
local function layer(t: {[string]: any}): Layer
    return {
        name = t.name, tex = t.tex, at = t.at, rate = t.rate, life = t.life, speed = t.speed or {0, 0}, dir = t.dir or "Top", spread = t.spread,
        size = t.size or FLAT, scale = t.scale or 1, transparency = t.transparency or HOLD, color = t.color or {{255, 255, 255}},
        light = t.light or 0.2, bright = t.bright or 1, orient = t.orient or "FacingCamera", rot = t.rot, rotSpeed = t.rotSpeed,
        accel = t.accel, drag = t.drag, squash = t.squash, fixed = t.fixed, startRandom = t.startRandom,
    }
end

P.Layers = {
    rain = {
        layer({name = "rollingMist", tex = "fogSoft", at = "feet", fixed = true, rate = 3, life = {5, 7}, speed = {1, 3}, scale = 30, size = GROW, transparency = SOFT,
            color = {{176, 190, 210}}, light = 0, rot = {0, 360}, rotSpeed = {-6, 6}, accel = {3, 0, 1}}),
        layer({name = "splashCrowns", tex = "splash", at = "feet", rate = 90, life = {0.25, 0.35}, scale = 1.6, size = POP_OUT, transparency = HOLD,
            color = {{220, 238, 255}}, light = 0.3, bright = 1.4, orient = "FacingCameraWorldUp"}),
    },
    thunder = {
        layer({name = "sheetLightning", tex = "strikeArc", at = "far", rate = 0.6, life = {1, 1}, scale = 80, color = {{200, 190, 255}},
            light = 1, bright = 4, fixed = true}),
        layer({name = "blownLeaves", tex = "leaf", at = "side", rate = 10, life = {2.4, 3.2}, speed = {40, 60}, dir = "Right", spread = {25, 25},
            scale = 0.9, size = POP, color = {{120, 170, 80}, {170, 150, 70}}, light = 0, rot = {0, 360}, rotSpeed = {-300, 300}, accel = {0, -4, 0}}),
        layer({name = "rollingMist", tex = "fogSoft", at = "feet", fixed = true, rate = 3, life = {5, 7}, speed = {1, 3}, scale = 32, size = GROW, transparency = SOFT,
            color = {{110, 118, 160}}, light = 0, rot = {0, 360}, rotSpeed = {-6, 6}, accel = {5, 0, 1}}),
        layer({name = "splashCrowns", tex = "splash", at = "feet", rate = 110, life = {0.25, 0.35}, scale = 1.7, size = POP_OUT, transparency = HOLD,
            color = {{215, 225, 255}}, light = 0.3, bright = 1.4, orient = "FacingCameraWorldUp"}),
    },
    blizzard = {
        layer({name = "bigFlakes", tex = "snowFlake", at = "air", rate = 70, life = {2.2, 3}, speed = {6, 12}, dir = "Bottom", spread = {30, 30},
            scale = 0.9, size = POP, transparency = HOLD, color = {{255, 255, 255}, {215, 236, 255}}, light = 0.4, bright = 1.6,
            rot = {0, 360}, rotSpeed = {-120, 120}, accel = {-30, -4, 8}}),
        layer({name = "whiteSheets", tex = "fogDense", at = "side", fixed = true, rate = 4, life = {3, 4}, speed = {28, 40}, dir = "Right", scale = 38, size = GROW,
            transparency = SOFT, color = {{240, 246, 255}}, light = 0.1, rot = {0, 360}}),
    },
    volcano = {
        layer({name = "risingFlares", tex = "emberFlare", at = "low", rate = 14, life = {1.4, 2}, speed = {3, 6}, spread = {30, 30}, scale = 2.2,
            size = POP, color = {{255, 210, 120}, {255, 110, 40}}, light = 0.6, bright = 2.2, accel = {2, 3, 0}}),
        layer({name = "heatSmoke", tex = "smokePuff", at = "feet", fixed = true, rate = 3, life = {3, 4}, speed = {2, 4}, scale = 14, size = GROW,
            transparency = SOFT, color = {{96, 72, 66}}, light = 0, rot = {0, 360}, startRandom = true}),
    },
    aurora = {
        layer({name = "starTwinkles", tex = "starSparkle", at = "air", rate = 24, life = {1.2, 2}, scale = 1.6, size = POP_OUT, transparency = TWINKLE,
            color = {{160, 255, 220}, {200, 170, 255}}, light = 1, bright = 2.5, rot = {0, 360}}),
        layer({name = "nebulaWisps", tex = "nebula", at = "dome", rate = 1.2, life = {8, 10}, speed = {0, 1}, scale = 150, size = GROW,
            transparency = {{0, 1}, {0.4, 0.82}, {0.7, 0.85}, {1, 1}}, color = {{110, 255, 200}, {170, 130, 255}}, light = 1, bright = 1,
            rot = {0, 360}, rotSpeed = {-2, 2}, fixed = true}),
        layer({name = "shootingStars", tex = "comet", at = "dome", rate = 0.5, life = {1.2, 1.6}, speed = {120, 160}, dir = "Right",
            spread = {12, 12}, scale = 14, orient = "VelocityParallel", transparency = HOLD, color = {{200, 255, 240}}, light = 1, bright = 3, fixed = true}),
    },
    quake = {
        layer({name = "dustHaze", tex = "fogCluster", at = "feet", fixed = true, rate = 3, life = {4, 6}, speed = {1, 3}, scale = 26, size = GROW, transparency = SOFT,
            color = {{200, 172, 130}}, light = 0, rot = {0, 360}, rotSpeed = {-8, 8}}),
    },
    bloodmoon = {
        layer({name = "crimsonStars", tex = "starCluster", at = "air", rate = 10, life = {2, 3}, speed = {0.5, 1.5}, scale = 2.4, size = POP_OUT,
            transparency = TWINKLE, color = {{255, 90, 120}}, light = 1, bright = 2, rot = {0, 360}, accel = {0, 0.8, 0}}),
        layer({name = "shootingStars", tex = "comet", at = "dome", rate = 0.4, life = {1.2, 1.6}, speed = {120, 160}, dir = "Right",
            spread = {12, 12}, scale = 14, orient = "VelocityParallel", transparency = HOLD, color = {{255, 120, 140}}, light = 1, bright = 3, fixed = true}),
        layer({name = "crimsonMist", tex = "fogSoft", at = "feet", fixed = true, rate = 3, life = {5, 7}, speed = {1, 2}, scale = 30, size = GROW, transparency = SOFT,
            color = {{150, 30, 56}}, light = 0, rot = {0, 360}, rotSpeed = {-5, 5}}),
    },
}

-- ---------------------------------------------------------------- one-shot hits
export type Hit = {
    tex: string, count: number, life: {number}, scale: number, size: {{number}}?, transparency: {{number}}?, color: {any},
    light: number?, bright: number?, flat: boolean?, lift: number?, speed: {number}?, spread: {number}?, accel: {number}?,
    rot: {number}?, rotSpeed: {number}?, orient: string?, delay: number?,
}
-- flat = lies on the ground (VelocityPerpendicular, emitted straight up at almost no speed); lift = studs above the point
P.Hits = {
    -- where a lightning bolt lands (WeatherStrikes.bolt): the animated strike, a ground shock ring and a spray of sparks
    thunder = {
        {tex = "strikeBolt", count = 1, life = {0.9, 0.9}, scale = 46, lift = 22, color = {{220, 210, 255}}, light = 1, bright = 6},
        {tex = "shockRing", count = 1, life = {0.8, 0.8}, scale = 34, flat = true, lift = 0.4, color = {{200, 190, 255}}, light = 1, bright = 3},
        {tex = "sparks", count = 18, life = {0.4, 0.6}, scale = 2.4, size = POP_OUT, lift = 1, speed = {18, 34}, spread = {70, 70},
            orient = "VelocityParallel", color = {{255, 245, 200}}, light = 1, bright = 3},
    },
    -- a lava bomb landing (WeatherStrikes.burst): cartoon dust, a smoke ring, flame bits
    volcano = {
        {tex = "smokeRing", count = 1, life = {0.7, 0.7}, scale = 22, flat = true, lift = 0.5, color = {{255, 150, 80}}, light = 0.2, bright = 2},
        {tex = "flameBits", count = 6, life = {0.8, 1}, scale = 5, size = POP, lift = 2, speed = {6, 14}, spread = {50, 50},
            color = {{255, 200, 110}, {255, 90, 30}}, light = 0.1, bright = 2.2, orient = "FacingCameraWorldUp"},
        {tex = "animeDust", count = 1, life = {1, 1}, scale = 18, lift = 5, color = {{120, 96, 86}}, light = 1, bright = 1},
    },
    -- a quake crack opening (WeatherQuake.openCrack): dust cloud and a ring
    quake = {
        {tex = "animeDust2", count = 1, life = {1, 1}, scale = 16, lift = 4, color = {{214, 186, 140}}, light = 1, bright = 1},
        {tex = "smokeRing", count = 1, life = {0.7, 0.7}, scale = 18, flat = true, lift = 0.4, color = {{220, 196, 150}}, light = 0, bright = 1.4},
    },
}

-- ---------------------------------------------------------------- mutation strike (a weather egg mutates mid-run, own dino)
-- Each step is a hit (above) with a delay in seconds; light = PointLight flash {brightness, range, seconds}; shake = camera shake peak
-- (0 = none; never with Reduce Motion). Colour names resolve from MutationLook per mutation.
-- Near the dino (lift <= 6) every step stays dim: Studio 2026-12-04, bright spark lines + shine + crackle stacked on the dino into one
-- white bloom blob that hid it. Additive textures (black background) keep LightEmission 1 with Brightness <= 1.5; the rest keep
-- LightEmission <= 0.4 and Brightness <= 3. (An additive texture at LightEmission 0.4 drew its black square on the ground.)
export type Strike = {steps: {Hit}, light: {number}, shake: number, seconds: number}
local function ring(tex: string, delay: number, scale: number, color: any): Hit
    return {tex = tex, count = 1, life = {0.8, 0.8}, scale = scale, flat = true, lift = 0.4, color = {color}, light = 1, bright = 1.2, delay = delay}
end
local function circle(delay: number): Hit
    return {tex = "magicCircle", count = 1, life = {1.4, 1.4}, scale = 16, flat = true, lift = 0.3, color = {"spark"}, light = 1, bright = 1.2, delay = delay}
end
local function shine(delay: number): Hit
    return {tex = "shine", count = 1, life = {0.45, 0.45}, scale = 8, size = POP_OUT, lift = 4, color = {"white", "spark"}, light = 0,
        bright = 2.2, rot = {0, 360}, rotSpeed = {80, 120}, delay = delay}
end
local function motes(tex: string, delay: number, count: number, color: any): Hit
    return {tex = tex, count = count, life = {0.8, 1.2}, scale = 1.8, size = POP_OUT, lift = 3, speed = {8, 16}, spread = {180, 180},
        accel = {0, -6, 0}, color = {color}, light = 0.3, bright = 2.2, rot = {0, 360}, rotSpeed = {-200, 200}, delay = delay}
end
P.Strike = {
    dewdrop = {seconds = 1.8, shake = 0, light = {1.2, 12, 0.8}, steps = {
        circle(0),
        {tex = "rainStreak", count = 26, life = {0.35, 0.45}, scale = 2.2, lift = 26, speed = {60, 80}, spread = {8, 8}, orient = "VelocityParallel",
            color = {"spark"}, light = 0.4, bright = 1.6, delay = 0.25, accel = {0, -60, 0}},
        {tex = "splash", count = 10, life = {0.3, 0.4}, scale = 3, size = POP_OUT, lift = 0.6, orient = "FacingCameraWorldUp", color = {"white"},
            light = 0.3, bright = 1.6, delay = 0.6},
        ring("shockRingAlt", 0.6, 22, "spark"), motes("bubble", 0.65, 12, "rim"), shine(0.7)}},
    charged = {seconds = 1.6, shake = 0.35, light = {2.5, 14, 0.5}, steps = {
        circle(0),
        {tex = "strikeBolt", count = 1, life = {0.8, 0.8}, scale = 30, lift = 14, color = {"white"}, light = 1, bright = 3, delay = 0.35},
        ring("shockRing", 0.4, 26, "spark"),
        {tex = "crackle", count = 3, life = {0.6, 0.9}, scale = 5, lift = 3, spread = {180, 180}, speed = {1, 3}, color = {"spark"}, light = 1,
            bright = 1.4, rot = {0, 360}, delay = 0.45},
        {tex = "sparkLines", count = 3, life = {0.25, 0.4}, scale = 4, lift = 3, color = {"spark"}, light = 0.3, bright = 2, rot = {0, 360}, delay = 0.4},
        shine(0.5)}},
    frost = {seconds = 1.8, shake = 0.15, light = {1.5, 12, 0.8}, steps = {
        circle(0),
        {tex = "iceBurst", count = 1, life = {1, 1}, scale = 20, lift = 8, color = {"white"}, light = 0, bright = 2.5, delay = 0.35},
        ring("shockRingAlt", 0.4, 24, "rim"), motes("snowFlake", 0.45, 16, "white"), shine(0.6)}},
    seismic = {seconds = 1.8, shake = 0.6, light = {1, 12, 0.6}, steps = {
        circle(0),
        {tex = "animeDust", count = 1, life = {1, 1}, scale = 20, lift = 5, color = {"tint"}, light = 1, bright = 1, delay = 0.35},
        {tex = "smokeRing", count = 1, life = {0.7, 0.7}, scale = 26, flat = true, lift = 0.4, color = {"rim"}, light = 0, bright = 1.6, delay = 0.35},
        ring("shockRing", 0.4, 28, "rim"), shine(0.6)}},
    ember = {seconds = 1.8, shake = 0.3, light = {2.2, 14, 0.8}, steps = {
        circle(0),
        {tex = "strikeBurst", count = 1, life = {0.9, 0.9}, scale = 30, lift = 14, color = {{255, 190, 110}}, light = 1, bright = 4, delay = 0.35},
        {tex = "flameBits", count = 10, life = {0.8, 1.1}, scale = 4, size = POP, lift = 1.5, speed = {6, 14}, spread = {60, 60}, accel = {0, 4, 0},
            orient = "FacingCameraWorldUp", color = {{255, 210, 120}, "spark"}, light = 0.1, bright = 2.2, delay = 0.45},
        ring("shockRing", 0.45, 24, "spark"), motes("emberFlare", 0.5, 8, "spark"), shine(0.6)}},
    aurora = {seconds = 2.2, shake = 0, light = {2, 14, 1.2}, steps = {
        circle(0),
        {tex = "auroraColumn", count = 1, life = {1.2, 1.2}, scale = 26, lift = 12, color = {"rim"}, light = 1, bright = 3, delay = 0.3},
        motes("starSparkle", 0.5, 14, "white"), ring("shockRingAlt", 0.5, 24, "spark"), shine(0.7), shine(1.1)}},
    bloodmoon = {seconds = 2, shake = 0.25, light = {2, 14, 1}, steps = {
        circle(0),
        {tex = "strikeSoft", count = 1, life = {0.9, 0.9}, scale = 30, lift = 14, color = {"rim"}, light = 1, bright = 4, delay = 0.35},
        ring("shockRing", 0.45, 26, "rim"), motes("starCluster", 0.5, 12, "spark"), shine(0.6)}},
}

-- ---------------------------------------------------------------- budgets (desktop; phone multiplies every rate and count by its density)
P.Budget = table.freeze({
    layerAlive = 700,     -- concurrent pack layer particles of one weather (rate x mean life, before zoom growth)
    layerBigAlive = 120,  -- of those, sprites 20 studs or larger (overdraw)
    hitParticles = 40,    -- particles one hit set emits
    strikeParticles = 70, -- particles one mutation strike emits over its whole sequence
    strikeSeconds = 2.5,
    strikeCooldown = 3,   -- seconds between two strikes on the same dino (a catch can add several mutated eggs at once)
})

-- Pure: concurrent particles of a layer (rate x mean lifetime).
function P.alive(l: Layer): number return l.rate * (l.life[1] + l.life[2]) / 2 end
-- Pure: the peak size in studs of a layer or hit (scale x the largest size key).
function P.peak(scale: number, size: {{number}}?): number
    local top = 0
    for _, kp in (size or FLAT) do top = math.max(top, kp[2]) end
    return scale * top
end
function P.enabled(config: any): boolean return type(config) == "table" and config.WeatherPackFxEnabled == true end
-- Pure: Roblox grid name for a cell count, nil for a single image.
function P.layout(grid: number): string?
    if grid == 8 then return "Grid8x8" elseif grid == 4 then return "Grid4x4" elseif grid == 2 then return "Grid2x2" end
    return nil
end
P.ColourSlots = table.freeze({spark = true, rim = true, mist = true, tint = true, white = true})

return P
