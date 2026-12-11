# 257 Scene transitions and mini cutscenes (2026-12-03)

Owner ask 2026-12-03: "work on cutscenes and transitions we can use in the game". LEAD plan: one shared kit, small slices, each behind
a flag that is off by default and ON in the playtest profile ([docs/157](157-playtest-profile-newest-features.md)). Slice 1 is built ([BD-1364](kanban/rows/BD-1364.md)); the rest are backlog rows.

## 1. Why
Today every moment fades its own way: hub travel has a cream fade (HubTravelClient), the biome change hides inside the storm
([BD-1314](kanban/rows/BD-1314.md)), the hatch has its own stage (HatchStage / HatchStoryboard). The biggest place change in the game, **cave hub -> island**,
has no transition at all: the screen just cuts when the run starts. Top Roblox games (Pet Simulator 99 zone gates, Grow a Garden
events, Adopt Me house doors) cover a place change with a quick wipe and use short camera moves for big moments.

## 2. Rules for every transition and cutscene
1. **Short.** A transition is at most about 1.2 s; a mini cutscene at most 2 s. Kids want to play. One exception: the first-join
   intro ([BD-1367](kanban/rows/BD-1367.md), owner asked 2026-12-03) is about 6 s, plays once per player and any tap skips it.
2. **Skippable.** Any tap or key ends a cutscene at once (the camera snaps back, bars go).
3. **Reduce Motion wins.** Calm motion (SettingsModel.calm) = a short plain fade only: no iris, no bars, no camera move.
4. **Never blocks input or the server.** Overlays are not Active; the server never waits for a transition.
5. **One kit.** Numbers and curves live in `Shared/TransitionRules` (pure, verified offline); drawing lives in `client/SceneKit`.
6. **Plain shapes in code, art from Blender.** The circle iris and the bars are UI geometry. Any shaped mask (an egg iris, a leaf
   wipe, a footprint wipe) is final art: Blender or the owner (CLAUDE.md), with a line in [docs/77](77-asset-registry.md).
7. **No words** unless a moment already has them (the biome title card stays the only title on arrival).
8. **First time special, later quick.** A camera move plays the first time in a session; repeats get the plain transition.

## 3. Moments
| Moment | Transition | Cutscene | Row | State |
|---|---|---|---|---|
| Island Gate -> run start | plum iris closes over the last 30 % of the 1.5 s gate dwell (scrubbed, stepping out opens it) | - | BD-1364 | built |
| Run start -> island | iris opens on the island | first run of the session: 1.6 s camera swoop from high over the island down behind the dino, letterbox bars | BD-1364 | built |
| Run end -> cave hub | cream fade (matches hub travel): closes just before the 2 s respawn, opens on the new dino at home, 6 s safety timeout | - | [BD-1377](kanban/rows/BD-1377.md) (was [BD-1365](kanban/rows/BD-1365.md); that id went to the map fill, #719) | built |
| Egg-shaped iris | the iris hole becomes an egg silhouette (Blender mask image, 9-slice free) | - | [BD-1370](kanban/rows/BD-1370.md) | backlog, art |
| First join (starter: the save has no settled run) | iris blink between shots | 3 shot fly-over, 1.5 s each (volcano, giant tree, lagoon arch; the cave mouth was tried and dropped: the cave sits across the sea), then the arrival swoop; any tap skips; about 6 s | BD-1367 | built |
| Growth stage up | - | 1.2 s half orbit around the dino under bars while GrowthPop plays | [BD-1368](kanban/rows/BD-1368.md) | backlog |
| Biome change | none: the storm already is the transition (BD-1314) | - | - | no change |
| Hatch | none: HatchStage owns it | - | - | no change |

## 4. Slice 1 numbers (PROVISIONAL, in TransitionRules)
- Iris: close 0.45 s, hold 0.12 s, open 0.55 s, plum (40, 28, 70) like the gate bar. Gate close starts at 70 % of the dwell.
- Fade: 0.18 / 0.05 / 0.22 s cream. Calm: 0.08 / 0 / 0.12 s plain fade.
- Letterbox: 11 % of the screen height per bar, 0.3 s in, 0.35 s out.
- Swoop: 1.6 s, from 70 studs behind and 55 up to 16 behind and 9 up, looking 2 studs above the root, ease in-out.
- Screen: ScreenGui `SceneTransitions`, DisplayOrder 35 (over the HUD, under the biome title card 40 and the loading screen 100).

## 5. Proof
- `python tools/verify_scene_transitions.py --runner <luau.exe>`: every curve, calm, gate scrub, iris size, bars, swoop and the
  run-start rule in the pinned runner, plus 11 mutants and the flag wiring. In CI.
- **Not verified yet:** how it looks and feels in Studio and on a phone, and the hand-back from the swoop to the follow camera
  (a snap there is the main risk). Studio check is part of BD-1364 before it leaves Review / test.

## 6. Open questions for the owner (do not block slice 1)
1. Iris colour: plum (like the gate bar) or a jungle green?
2. Should the egg-shaped iris (BD-1370) replace the circle everywhere once it exists?
