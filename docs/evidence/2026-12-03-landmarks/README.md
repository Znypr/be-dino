# BD-1358 landmark variants slice 1 (test Studio, playtest profile, 2026-12-03)

Lead's own captures of the generated playtest place (virtual monitor, never Place1). Each biome forced with BiomeTestOffset; the lagoon arch is top left.

- `meadow.jpg`: today's orange stone arch with the grass top, untouched. OK.
- `tundra.jpg`: frozen pale-blue ice arch. OK.
- `desert.jpg`: red sandstone arch, no green. OK.
- `volcano.jpg`: dark basalt arch, reads strongly against the red sky. OK.
- `jungle-tint-before.jpg`: the first jungle row (texture tint 160,205,170) looked the same as the meadow arch. Fixed by the lead: flat teal-moss Slate 84,112,108
  (green-dominant flat colours are blocked by the verifier, so it leans teal, which matches the jungle sky).
- `jungle.jpg`: after the fix, a dark mossy stone arch. OK.

Giant tree tints (tundra, volcano) are subtle at this distance. NOT verified: phone, the blend during the storm (pinned by verify_biome_landmarks).
Also seen (not this PR): the near ground in the volcano reads pale orange, not dark ash.
