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
gradient and Dn one flat colour for the same reason. NOT verified: the look in Studio, the face orientation in Roblox, phone.
