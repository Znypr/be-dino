# BD-1385 calm HUD (HudCalmEnabled)

`layout-before-after-1279x720.png`: the real `Shared/PhoneHudLayout` numbers (pure Luau, run in the pinned runtime) for the owner's 1279x720 Studio
viewport (canvas 1279x684, 36 px top bar, 3 right tiles in a run), flag off above, flag on below. Boxes are the layout rectangles, not a Studio picture.

- Banner (weather or biome news, one slot): before it starts at y -28 (partly under the top bar); after y 14, fully on the screen. The SIZE plate follows it.
- Right column: before it hangs from the top; after it is centred on the right edge (red tick = canvas middle).

Not verified: a Studio picture of the live HUD (only the owner's playtest Studio was connected to the Studio tool, so no own Studio copy was started),
phone landscape in the real app (the layout checks run 5 phone canvases and keep the old banner spot on touch screens).
