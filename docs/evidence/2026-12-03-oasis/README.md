# BD-1346 desert oasis drink (test Studio, playtest profile, 2026-12-03)

Lead's own Studio check (virtual monitor, never Place1). Desert forced with BiomeTestOffset; the dino walked with Humanoid:MoveTo.

- `before-dry-sand-boost.jpg`: first build. The boost fired on DRY SAND: the `Lagoon` disc the rule used sits on sand under the arch
  (terrain voxels at its centre are Sand/Sandstone); the lagoon players see is terrain water west of it (centre about -319, -171).
- Fix (lead): a dino drinks when it is IN terrain water (Humanoid swimming, or water voxels at its feet) within `Oasis.reach` = 130 studs
  of the disc (`BiomeRules.nearOasis`, `OasisService.wetAt`). A first try crashed the loop (the voxel table has a `Size` field; generic for
  walked into it); index loops now, pinned by the verifier.
- Second build (reach 130): the dino wading at the lagoon pond's edge (-222, -109; water voxels, 22 studs from the centre) got the boost:
  WalkSpeed 22 -> 25.3 (x1.15), OasisSpeedX 1.15, "Cool!" toast seen. Dry sand at the disc centre: no boost.
- `oasis-water-boost.jpg` was taken at (-294, -156), which turned out to be the SEA beach (WorldV3.inland -17), not the lagoon. A terrain
  map of the lagoon shows the basin is almost all sand today, with one small pond beside the arch. So reach is now 60 (lagoon rx 48 plus a
  margin): the pond counts, the sea beach (70+ studs) does not. Pinned in verify_oasis_drink.
- Follow-up (lead): restore the lagoon water basin in the terrain (the arch site fills it), BD row filed.
NOT verified: the 60 s rest end-to-end in Studio (pinned by verify_oasis_drink), phone, the toast's look.
Also seen: the desert lagoon is still a big lake, not a small oasis (BD-1342 shrinks the buried disc, not the terrain water).
