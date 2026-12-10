# BD-1390 volcano style rework (2026-12-11)

Three Blender recolours of the published originals (same mesh, UVs, size and triangles; only the texture is new). Made by
`tools/blender/build_volcano_rework.py` (headless Blender 5.1, CPU) from originals fetched with `tools/blender/fetch_roblox_mesh.py`
(Asset Delivery API; version 7 meshes are Draco-compressed and imported through Blender's own Draco decoder). Owner volcano rule
(2026-11-23): no painted fire, embers, glow or lava, so no emissive anything; the crystals are amber stone with a lighter core.

| Picture | Piece | Original | New Model asset | Tris | Size (studs, X x Y x Z) |
|---------|-------|----------|-----------------|------|------------------------|
| 01 | volcano crystals | 107214976859144 | 119734351958287 | 700 = 700 | 5.71 x 6.00 x 5.50, same |
| 02 | volcano charred tree | 136574200915810 | 104595982603890 | 1500 = 1500 | 11.00 x 11.84 x 8.51, same |
| 03 | lagoon arch, volcano variant | 98605517737411 | 110169860316149 | 4998 = 4998 | 28.26 x 27.06 x 22.00, same |

Each picture: Studio picture of the original in game (BD-1390 audit) | Blender render of the original | Blender render of the new piece
on volcano-coloured ground | the uploaded asset read back from Roblox (mesh + texture as Roblox stores them, neutral light).

04: finding. The green turf disc with mushrooms (audit picture 02) is on `veg2_tree_flower` (77092440397911), not on the charred tree.
The charred tree never had a disc; that fix is still open (the flower tree is a meadow tree that also shows in the volcano).

Not checked: the new pieces in a Studio or in game.
