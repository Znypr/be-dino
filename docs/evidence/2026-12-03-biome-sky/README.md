# BD-1355 biome skyboxes (2026-12-03)

Owner 2026-12-03: "each biome gets its own sky colour: volcano dusky purple-red, desert pale gold, tundra icy pale blue, jungle teal,
meadow stays blue; playtest only, one slice".

`contact-sheet.jpg`: one row per biome. Columns: the four side faces in ring order (Lf Ft Rt Bk), Up, Dn, the ring's upper halves
squeezed into one panorama (thumbnail read), then our Studio capture of that biome from `../2026-12-03-volcano-mist/` (jungle, desert,
tundra; none for meadow and volcano there) for the side-by-side.

Made with `blender -b -t 4 -P tools/blender_biome_sky.py -- --out build/sky` (CPU, 512 px, 16 samples) and
`python tools/sky_contact_sheet.py --studio docs/evidence/2026-12-03-volcano-mist --out docs/evidence/2026-12-03-biome-sky/contact-sheet.jpg`.

Self-gate (art director): five clearly different hues at thumbnail size, all calm (no saturated neon, zenith darker than the
horizon, clouds soft with a tinted underside). Draft 1 had clouds as tiny specks on the horizon; draft 2 tall spikes (azimuth scale 5x the
elevation scale); draft 3 (this one) puffy clouds about twice as wide as tall, above the 12-degree fog band (HorizonSkirt).

Known limits: the clouds repeat every 90 degrees (on purpose, so the sky joins whatever Roblox's face orientation is); Up is a pure radial
gradient and Dn one flat colour for the same reason.

## Studio pass (lead, 2026-12-03)
Image ids read from the 30 Decals in the lead's test Studio (InsertService, all 30 resolved, pasted into `BiomeSkies.Images`), playtest
place rebuilt, each biome forced with BiomeTestOffset, camera tilted up a little. `studio-meadow.jpg`, `studio-jungle.jpg`,
`studio-desert.jpg`, `studio-tundra.jpg`, `studio-volcano.jpg`: every biome shows its own sky (client `Lighting.BiomeSky` faces = that
biome's ids, fetch status Success), soft clouds, no visible seam or wrong-way face in the player view. OK.
Notes: the desert sky and sand are close in tone (pale gold on gold); the arch keeps its warm look everywhere (docs/255 proposal 4).
NOT verified: phone, the swap during the storm (logic is pinned by verify_biome_sky), looking straight up.
