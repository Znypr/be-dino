# BD-1364 scene transitions: Studio check (2026-12-03)

Agent test Studio (BeDino-cutscene-test.rbxlx, playtest profile, GameId/PlaceId 0), client logs per rendered frame through the Studio MCP.

## Found and fixed (follow-up PR to #716)
1. **Camera snap at the hand-back:** the swoop ended at a fixed 16 back / 9 up; the follow camera sat at 11 / 7 -> 5 stud jump in one frame.
   Now the swoop ends at the follow offset measured in the hub (TransitionRules.swoopEnd, clamped). After: swoop end 12.1 / 4.7, follow
   camera 12.2 / 4.3 (no visible jump).
2. **Island load hitch skipped the glide:** a 0.9 s frame on arrival ate most of the 1.6 s swoop. Now one frame advances at most 0.05 s
   (TransitionRules.swoopStep). After: the glide plays in full (about 2.2 s wall time with the hitch).
3. **Camera taken back mid-swoop:** on the starter run (BD-1163, the server starts a new player's first run at join) Bootstrap's
   characterAdded sets the camera to Custom 0.2 s into the swoop. The swoop now keeps Scriptable for its length, only the newest arrival
   hands the camera back, and each character is watched once. After: one CAMTYPE -> Scriptable at the start, one -> Custom at the end.
4. Gate iris was still 15 px open when the run started: settle 12 -> 20 per second.

## Measured (after the fixes)
- Gate: iris radius 680 -> 15 px over the last ~0.5 s of the dwell, run starts, iris opens in ~0.5 s (2nd run of the session: no swoop, correct).
- First run of the session (here the starter run at join): 1 arrival, loading screen gone 0.15 s into the swoop, bars 53 px, camera
  70 / 55 -> 12 / 5, back to Custom, no overlay left (after-swoop-clean.jpg).
- gate-iris-93pct.jpg and letterbox-bars.jpg: a second copy of the kit frozen at a fixed state (live moments are shorter than an MCP call).

## BD-1365 going home (cream fade)
Run ended through the real RequestEndRun remote. Frame log: Settled at 0.07 s; fade closes 1.80 -> 2.00 s (fully covered); new character
at home 2.05 s; fade open by 2.29 s. No cover left; Run Complete shows normally at home (home-after-fade-run-complete.jpg).

## BD-1367 first-join intro
The Studio test player has no save, so it is a starter (StarterRun = 1) and the server starts its first run at join: the intro plays.
- Frame log: 1 arrival with 3 shots; cuts under the iris blink; volcano (34,109,-44) -> giant tree (10,103,125) -> lagoon arch
  (-133,58,-76) -> swoop to the dino (0,11,42); about 6.5 s from arrival to the hand-back at the agent Studio's 13 fps.
- First try opened on the cave mouth (intro-rejected-cave-mouth.jpg): the cave sits across the sea, the shot was a dark rock seen
  from the water. Replaced by the volcano (intro-1-volcano.jpg: the whole island and the sea).
- maxStep 0.05 stretched the intro to about 9 s at 13 fps -> 0.1.
- Bootstrap's characterAdded set Custom once during the cutscene (one frame of the follow camera). A CameraType guard now takes it
  back in the same frame: a render-step probe (after the camera scripts) counted 0 Custom frames inside the cutscene.
- Shot framing pictures: intro-1-volcano.jpg, intro-2-giant-tree.jpg, intro-3-lagoon-arch.jpg (capture tool camera at each shot's
  mid point, bars on).

## Not verified
Phone; how the swoop feels to a kid (owner judges); the HUD buttons and the biome card stay above / partly under the bars and iris by design.
