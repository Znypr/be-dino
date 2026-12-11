# Flower tree without the turf disc (BD-1390, 2026-12-11)

Owner rule (2026-11-23): "no pots, no stone rings/ground discs at plant bases". The style audit (docs/evidence/2026-12-11-style-audit 02,
docs/evidence/2026-12-11-style-rework 04) found a green turf disc with mushrooms under `veg2_tree_flower` (77092440397911).

What was done (headless Blender 5.1, `tools/blender/build_flower_tree_nodisc.py`, from the published mesh fetched with
`tools/blender/fetch_roblox_mesh.py`):
- deleted 84 loose parts, 348 tris: the turf top, its clay rim, the dark patches on it, the mushroom and grass clusters round the trunk;
- the root foot stretched down to the old bottom (x1.65 below z -3.5), so height and kit-box fit stay the same;
- the foot closed from below with one flat, downward-facing bark plate on the ground plane (8 tris);
- crown, blossoms, UVs and the original baked texture unchanged; no vertex colours.

| | original 77092440397911 | new 98626848596470 |
|---|---|---|
| tris | 1498 | 1158 |
| size (studs, Roblox x y z) | 12.97 x 14.0 x 12.56 | 12.97 x 14.0 x 12.56 |

Upload: `tools/roblox_asset_upload.py --upload --register` (docs/evidence/roblox-uploads.json), moderation **Approved**. Read back from
Roblox with `fetch_roblox_mesh.py`: 1158 tris, height 14.0, the 8 bottom faces all face down (`render_readback_culled.py`); the texture
id is the original's (124064420871132, same bytes).

Pictures:
- 01-before-after-1..5: Blender renders, original left, rework right, same camera, meadow ground, back faces culled like Roblox (views:
  a, b, foot from above, two low side views at the foot; no see-through gaps).
- 02-readback: the uploaded asset downloaded back, single-sided, no ground (above-side and low side view).

NOT verified: the in-game look in Studio (no Studio pass done); how the tree sits on sloped terrain; LOD look at distance.
