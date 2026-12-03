# BD-1351 volcano mist (test Studio, playtest profile, 2026-12-03)

Own Studio captures of the generated playtest place (virtual monitor, never Place1).

- Before (fog 60..370, Atmosphere density .36, haze 1, orange-red horizon): from above (camera 0,260,330) the island was a solid red wall; `before-ground.jpg` shows the heavy red wash at ground height.
- After (fog 90..480, density .3, haze .55, dusty horizon 214,140,104, fog 156,112,96): `after-overhead.jpg` shows paths and plots from above; `after-ground.jpg` shows the volcano cone, arch and giant tree through the haze.
- Barrier: `tools/verify_env_polish.py` now fails any biome with haze > .7 or density > .32.

Seen in the same pass, not fixed here (QA findings): LEAP / CHOMP buttons are dark placeholder boxes; thin diagonal poles stand in the sky over the island; the "Eat me!" sign floats mid-view.
NOT verified: phone, the storm blend into and out of volcano.
