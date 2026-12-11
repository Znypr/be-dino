# BD-1424 gold bake (2026-12-11)

Slice 1 (2026-12-11): the five rarity-1 species (Compy, Raptor, Gallimimus, Microraptor, Dimorphodon): 35 part textures downloaded through Open Cloud
asset delivery, recoloured offline with the fix-C ramp (`tools/gold_bake.py`, docs/265 s9), uploaded (all moderation Approved) and
mapped to image ids in `tools/gold_bake_images.json`.

- `01`-`05`: Studio Edit, one stage per species. Left = the approved fix-C reference (Compy, runtime EditableImage recolour,
  docs/evidence/2026-12-10-gold-fix), middle = the normal dino, right = the baked gold textures on the same model
  (SmoothPlastic, reflectance 0.12). The microraptor is shown smaller than its game size.
- `06`: the raptor's 7 textures, originals on top, gold below (stripes and spots stay as darker gold; neutral dark eyes are kept).

Slice 2 (bind): the other 26 species baked with `--soften 0.05`, 219 textures in total (31 species), all uploaded and Approved.
Bound behind `Config.GoldBakedTexturesEnabled` (playtest profile on). Studio Play pictures of a playtest build (`python tools/build.py --profile playtest`),
six dinos (Compy, Raptor, Triceratops, T-Rex, Penguin, Pteranodon) put at the Gold tier with `LowPolyDinos.applyTier(model, "gold")` on a stage, 7 of 7 parts each wore their baked texture:

- `10-play-day-close.jpg`: day light (ClockTime 13), close.
- `11-play-night-close.jpg`: night (ClockTime 0), close; the gold turns a darker orange, still gold.
- `12-play-day-far.jpg`: day, far camera (about 75 studs, FOV 50, phone-like size); still reads gold.

Look notes: the Penguin's black back stays black (the ramp keeps neutral near-black pixels), only its belly and face go gold; the lead may want the penguin special-cased.

Not verified: cave light, a real phone, a gold dino walking in the world (the pictures use a stage; the T-Rex and Pteranodon pose is the game's idle clip), a species with no baked id (none exists now; fallback is the old gloss shell).
