# 160 Agent brief: read this first (every helper agent)

Written 2026-10-18 ([BD-634](kanban/rows/BD-0634.md)). Owner request: "use more project notes so make sure the helpers are aware of the handbook and such". This is the short version of the rules; it links to the long ones and does not replace them. If this page and a linked document disagree, the linked document wins and this page has a bug: say so in your report. Label every statement you make as **OWNER TARGET** (what the owner wants), **CURRENT BUILD** (what the source does today) or **HISTORICAL** (old spec or test record).

## 1. Read order (do this before you plan or edit)

1. [AGENTS.md](../AGENTS.md): game vision, reward loop, what is owner-approved. The text injected at session start can be days old: read the file in your worktree before quoting a number ([docs/155](155-fusion-ladder-source-vs-docs-audit.md) C-47).
2. [00 Documentation guide](00-documentation-guide.md): which document owns which question.
3. [114 Handbook](114-handbook.md): vision words, design language, palette, lighting, sound, quality bars, economy cheat sheet, section 13 PR checklist. Read only the sections your task touches, but always section 0 (the vibe words) and section 12 (process).
4. [115 Decisions log](115-decisions-log.md): dated owner decisions. The newest owner decision wins.
5. [116 Conflicts](116-handbook-conflicts.md): known mismatches and open owner questions.
6. Your row on the board (one file per task in `docs/kanban/rows/`, entry page [07-kanban.md](07-kanban.md)), then the document it links.

```
git fetch origin && git merge origin/main      # before you read anything: the tree moves all day
python tools/kanban.py show BD-NNN             # your row (the file is docs/kanban/rows/BD-NNNN.md)
```

**Find what the docs already say before you read widely (the docs/ folder is an Obsidian vault, section 6):** `obsidian vault=docs search:context query="<topic>" limit=10` for where a topic is written down, then `obsidian vault=docs backlinks path="<closest doc>.md" counts` for everything that builds on it. Read the hits, not whole folders.

**Mismatches become questions.** If two sources disagree (doc vs code, doc vs doc, handbook vs the task text), do not pick silently. Write the mismatch down in your PR body and your report, add an OWNER QUESTION row to docs/116 if it is new, and continue with the safest reading (usually: the newest owner statement; the flag stays off).

## 2. Decisions: what you may decide, what you may not

- **Delegated (owner, 2026-10-16: "take full autonomy, do decisions for me").** Product and design choices, merges of green reviewed PRs, balance numbers marked PROVISIONAL: pick the option you would recommend and record it in [115](115-decisions-log.md) and the kanban owner log as **"LEAD decision (owner delegated 2026-10-16)"** with the options you did not pick and how to overturn it. The owner may overrule it later.
- **Needs the owner (stop and say so, never do it):** publishing to Roblox, anything with Robux or purchases, account settings, deleting data, and turning a release flag on for real players (`CombatEnabled`, `CaveHub`, low-poly dinos in the default profile and similar). The owner pre-approved uploading essential, high-certainty test assets (textures, meshes, images) to his account; nothing else.
- **Always off, in every profile:** paid lines (`CrystalPacksEnabled`, `PaidRandomItemsEnabled`, developer products) and every debug, test, demo, QA or admin switch.
- **Standing rule (owner 2026-10-18, [docs/157](157-playtest-profile-newest-features.md)):** test and playtest builds always get the newest built features ON (fusion, food models, dino models, vegetation, map and so on), in the `playtest` profile of `tools/release_profiles.py`, never in the default (Build 020 parity) profile. When a feature merges flag-off, add it to the playtest profile in the same or the next change unless you document why not (missing final asset, policy risk, no offline proof). Record each flip as a LEAD decision citing this rule and run the rehearsal ([152](152-switch-on-rehearsal.md)). If docs/157 is not in your tree yet, this paragraph is the rule.

## 3. Git and PR workflow

- Work in your own **worktree** (never the owner's checkout). Do not `cd` out of it.
- **Worktrees ([docs/170](170-worktree-hygiene.md)): one folder only**, `<repo>/.claude/worktrees` (or the session scratchpad); never a sibling folder in Documents. **When your PR is merged, remove your own worktree:** `git -C C:/Users/znypr/Documents/be-dino worktree remove <your-worktree-path>` (no `--force`; if git refuses, something is unsaved). The lead runs `python tools/worktree_hygiene.py clean --go` weekly.
- `git fetch origin`, base on `origin/main`. **Never rebase, never force-push.** To catch up: `git merge origin/main`. If it stops on the usual playtest-flag conflicts (Config.luau, release_playtest.py FLAG_KEYS, release_profiles.py, test_release.py / test_rehearsal.py lists and count line, Bootstrap requires, CI verify lines, ci_shard_times.json), run `python tools/merge_flag_lists.py` (`--dry-run` first if unsure): it resolves those blocks, leaves anything it cannot classify marked (exit 1) and checks that `tools/release_profiles.py` still imports ([BD-1360](kanban/rows/BD-1360.md)). Then run the checks and commit the merge.
- Commit trailer: `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`. PR body footer: `🤖 Generated with [Claude Code](https://claude.com/claude-code)`.
- Paste the handbook checklist ([114](114-handbook.md) section 13, same text as `.github/pull_request_template.md`) into the PR body and tick it honestly.
- Auto-merge: `gh pr merge N --repo Znypr/be-dino --squash --auto` (CI must be green).
- **Many PRs waiting? Use the merge train** instead of merging them one by one (every squash-merge restarts CI for all the others): `python tools/merge_train.py <PR numbers> [--push]` or `--auto-select --hold <active agents' PRs>`, see [172](172-merge-train.md).
- Do not leave `git stash` entries (the stash is shared between worktrees); use a WIP commit.

**Numbers and the kanban** (one board only: one file per task in `docs/kanban/rows/`, entry page [07-kanban.md](07-kanban.md), details [191](191-kanban-rows.md); status lives only there; never mark Done without recorded evidence):

```
python tools/next_bd_id.py              # next free BD id (reserved 48 h); --reserve 3 for several; --peek just looks
python tools/next_bd_id.py --doc        # next free docs/NN number
python tools/board_summary.py           # counts (the kanban stores no counts; nobody commits them)
python tools/kanban.py list --status "Review / test" --priority P1   # look at rows; also: show BD-N, board, render
python tools/kanban.py set-status BD-N "Review / test" --note "outcome sentence"   # edits only that row's file
python tools/kanban.py add --title "..." --priority P1                # new row (takes the next free number)
```

- **Rows are files ([BD-1061](kanban/rows/BD-1061.md), [191](191-kanban-rows.md)).** Never edit a task row inside docs/07-kanban.md (it holds no rows); change `docs/kanban/rows/BD-NNNN.md` or use `tools/kanban.py`. Git merges different rows by itself; if you and main both edited the SAME row, `python tools/merge_main_into_pr.py <PR number or branch>` (dry run; `--push` to push, never forced, see [166](166-merge-helper.md)) merges both edits. Keep row titles unchanged and append outcomes to the end of the row. **A branch made before the cutover** (its row changes are in the old table of 07): run the same command, or `python tools/kanban_migrate_pr.py <PR>`; it moves your row changes into row files.
- Run the board check **only after committing** (it reads commits, not your working copy): `python tools/verify_kanban_merge.py --base origin/main --head HEAD`; `python tools/verify_kanban_rows.py` checks the row files in your working copy.
- Also before pushing: `python tools/verify_doc_ids.py` (unique doc numbers and BD ids) and `python tools/verify_handbook.py` (UI floors, sound cap, palette, PR template).

**Verifiers.** CI (`.github/workflows/build-generated-place.yml`) runs about 150 `python tools/verify_*.py` checks plus the bind checks. Run the ones your change touches (`ls tools | grep verify_`), and always for profile, save or flag work: `verify_rollback.py`, `verify_profile_golden.py`, `verify_switch_on.py`, `verify_robux_line.py --selftest`. Luau checks need the pinned runner on this PC:

```
C:/Users/znypr/.cache/be-dino/luau-0.741/luau.exe          # --runner for verify_*.py
C:/Users/znypr/.cache/be-dino/luau-0.741/luau-compile.exe  # --compiler
C:/Users/znypr/.cache/be-dino/luau-0.741/luau-ast.exe      # --ast
python tools/verify_fusion.py --runner C:/Users/znypr/.cache/be-dino/luau-0.741/luau.exe
python tools/run_rehearsal.py --runner <luau.exe> --compiler <luau-compile.exe> --profile all-on-rehearsal   # about 90 s
```

## 4. Safety (players' saves come first)

- **Never rewrite stored profiles.** Only additive, lazily created fields. Every Build 020 profile must still load: `verify_rollback.py` and `verify_profile_golden.py` prove it ([111](111-rollback-drill.md), [150](150-profile-repository-split.md)).
- **Server-authoritative:** the client asks, the server decides and credits exactly once (idempotent). A remote validates every argument and takes ids, time and rewards from the server ([151](151-remote-audit-2026-10-17.md)).
- Do not flip a feature flag except under the standing rule in section 2. A new built-but-off flag must be added to the rehearsal list or excluded with a reason (`verify_switch_on.py` fails otherwise).
- Randomised or paid items follow [43](43-player-access-and-paid-random-policy.md): disclosed odds, `PolicyService`, paid flags off.
- QA agents never touch `Place1.rbxl`. No Studio or `src/` change belongs in a docs-only task.

## 5. Evidence rules

- **Every visual change is reported with an image path**, and a copy goes into `docs/evidence/review-2026-10-17/` (numbered files; find the next number with `ls docs/evidence/review-2026-10-17 | sort -n | tail`). Worktrees get deleted, the copy is what the owner can open.
- Honest ratings: say what you looked at and what you did not. **Never claim Studio or phone acceptance without evidence** (a screenshot from that device or a measured number). Offline tests prove logic only.
- **UI copy is for children** ([72](72-ui-copy-and-asset-standards.md)): short, obvious words, "5 min" not "5m 0s", "Speed +20%" not "1.2x", text at least 14 px, targets at least 44 px.
- **Art rule:** final art is made in Blender, or by the owner (also with ChatGPT). No Python- or code-drawn final art, generated meshes for 3D. Every new art asset gets a line in [77-asset-registry.md](77-asset-registry.md) when it is added. Check the vibe words in [114](114-handbook.md) section 0 on every picture.
- Flag-off features: one picture or number from the flag-ON state, plus the statement that the default build is unchanged.

## 6. Tools you may have

- **Claude in Chrome** (the owner's logged-in Chrome). Creator Hub: read-only checks only. ChatGPT image workflow that worked on 2026-10-18: `tabs_context_mcp` with `createIfEmpty`, `navigate` to chatgpt.com, `find` the attach button and `file_upload` the reference, type the prompt, click the send arrow, wait about 40 s, click the image, then the download arrow, then "Download image". Downloads are pre-approved only when saved inside the project, at a sensible size, and a handful of files. Never enter passwords or payment details; stop and ask on a login or CAPTCHA.
- **Team catalogue** ([BD-1052](kanban/rows/BD-1052.md), [188](188-game-wiki-from-code.md)): `docs/catalog/Home.md` lists every dinosaur, colour, pattern, mutation, potion, aura, trail, food, weather and biome with picture status, the odds and a **Missing** list with the exact folder and file name to deliver. **Read it first when you create art or content** (Codex included). It is generated from the code: `python tools/build_catalog.py` rewrites it (commit `docs/catalog/` with your change), `python tools/verify_catalog.py --runner <luau.exe>` is the CI check that fails when it is stale; `--public` writes a player-safe copy to `build/catalog-public` (not committed).
- **Obsidian vault (owner 2026-12-10/11: "use the Obsidian vault to its fullest"):** `docs/` of the main checkout is the vault `docs`, with the official CLI on (`obsidian`, or `C:/Users/znypr/AppData/Local/Programs/Obsidian/Obsidian.com` if a terminal does not know it yet; load the skill `obsidian` for the full command list). Use it instead of grepping whole folders:
  - **Before a spec or design doc:** `search:context` the topic, read the `backlinks` of the closest doc, and link the new doc from that hub (and back), so nothing is born an orphan.
  - **"Where did we decide X":** `search:context query="X"`, read the hits in [115](115-decisions-log.md) first.
  - **Open work written as checkboxes:** `obsidian vault=docs tasks todo verbose`.
  - **The note the owner has open** ("this note", "what I'm looking at"): `obsidian vault=docs file`, then `read`.
  - **Link health:** `python tools/verify_doc_links.py` is the CI twin of Obsidian's `unresolved` ([BD-1468](kanban/rows/BD-1468.md)): a PR that adds a broken doc link fails. Renaming a doc: fix every link to it in the same PR (`backlinks` lists them).
  - **Link your mentions:** relations written as plain text ("[BD-226](kanban/rows/BD-0226.md)", "docs/72") are not drawn in the graph. Run `python tools/link_mentions.py` before a PR to turn first mentions into links (`--check` lists what it would change, `--orphans` counts notes with no incoming link).
  - **Read-only on the repo vault.** The CLI sees the MAIN checkout, not your worktree: edit docs with Edit/Write in your worktree, never with the CLI's `create`/`append`/`move`/`rename`/`delete`/`property:set`/`task`. Your edits show in the vault after they merge. No `eval`, `dev:*`, plugin or sync commands.
- **ffmpeg** at `C:/ffmpeg/bin`: cut frames from clips (section 7), audio spectrograms.
- **Blender MCP:** there is one Blender; one agent at a time.
- **Blender to Roblox without the owner** ([169](169-blender-to-roblox-pipeline.md), [BD-659](kanban/rows/BD-0659.md)): `tools/blender_export_roblox.py` (headless Blender, does not use the Blender MCP), `tools/roblox_asset_upload.py` (Open Cloud upload; key only from the environment variable `ROBLOX_OPEN_CLOUD_KEY`, dry run by default, never print or paste the key; works only after the owner has created it), `tools/studio/insert_uploaded_model.luau` (paste into `execute_luau`). Backlog until the owner creates the key.
- **Roblox Studio MCP:** one agent per Studio window. The owner's `Place1.rbxl` window is the owner's: never minimise, move, make topmost or close it, and work done in it is UNSAVED until the owner presses Ctrl+S. A denied window-placement call is never retried or worked around. The owner said to ignore window-placement problems and do other work.
- **Opening a built place in Studio ([BD-663](kanban/rows/BD-0663.md), 2026-10-18):** the MCP tools cannot open a file (`user_keyboard_input` and `user_mouse_input` only reach the running game's Client datamodel). The lead launches Studio with the `.rbxlx` as a command-line argument; it registers as a new studio id in `list_roblox_studios`. Agents use only that id and never open, move or close windows.
- **Clicks and keys stop reaching the game (QA 2026-12-13):** cause found: an `Escape` key press opens Roblox's own in-game menu (`GuiService.MenuIsOpen` = true). `screen_capture` does NOT draw that menu, so the game looks normal, but the menu swallows every later `user_mouse_input` / `user_keyboard_input` (no `UserInputService.InputBegan` at all). It is not focus, not the hidden window, not the device simulator. Rules: never send `Escape` to close a game panel (use the panel's own key such as `Q`, or its close button); before tapping, check `game:GetService("GuiService").MenuIsOpen` from `execute_luau` (Client); if it is true, send `Escape` once more and check it is false. To prove input arrives, hook `UserInputService.InputBegan` into `shared` and read it back (each click shows up twice; that is normal). A Roblox menu that stays open after that: stop and restart play.
- **Context shot packs (QA, owner 2026-12-13: "show me parts of the game ... with the compy dino in the front"):** `python tools/context_shots.py plan` lists the shots (biomes x 2 spots, run, hub, menus over the world, mutations); paste `tools/studio/context_shots_server.luau` (Server) and `context_shots_client.luau` (Client) into `execute_luau` once per play session; `_G.ctx.biome(id)` jumps the biome clock (Studio-only `BiomeTestOffset`), `_G.ctx.hold(x, z, yaw, s)` keeps the dino on a spot (a plain `PivotTo` snaps back), `shared.ctx.cam` / `portrait` frame it, `shared.ctx.device("QA Phone 667")` switches size. Then `context_shots.py save <capture> <out> <id> <size> --note ...` and `context_shots.py sheet <out>` (one contact sheet per area and size). Clicks use GUI coordinates (screen y minus the 58 px top bar); read a button's `AbsolutePosition` instead of guessing. Menus are shot in a run: at home "Teleport to shops" is off and a rail button only starts the moss trail. Output stays outside the repo (QA evidence folder or the ignored `build/context-shots/`). Rerun after every merge wave that changes visuals.
- **Is a tool up?** `python tools/dev_env_check.py` (read-only, 2 s: Blender and its port, Studio windows and minimised state, browsers, PATH tools, power plan; [165](165-dev-env-check.md)). `--launch blender|chrome|edge` can start those three; nothing starts Studio.
- **Picture sheets and tiles ([BD-1034](kanban/rows/BD-1034.md), [190](190-pattern-discovery-part1.md)):** `python tools/label_grid_sheet.py SHEET.png --cols 4 --rows 4` puts a letter-and-number ruler on any grid sheet so the owner can name a tile (always send him the ruler copy, never ask ChatGPT to draw the letters); `tools/cut_pattern_sheet.py` cuts a sheet into tiles; `tools/tile_seam_check.py` proves (or disproves) that a tile repeats without a seam and repairs it; `tools/pattern_similarity.py` says which tiles look alike at small size. A generator saying "seamless" is not proof: run the seam check.
- **LOCAL-ONLY reference pictures of other games ([docs/202](202-ui-standards-from-steal-an-egg-and-ride-a-dino.md), 2026-10-19):** `C:\Users\znypr\Documents\be-dino-reference-shots\` (outside the repo, which is PUBLIC). It holds the owner's own screenshots (`owner-shots-by-category\`, 25 pictures grouped by his 11 categories), frames taken from YouTube videos of Steal An Egg and Ride a Dino, the older Grow a Garden study, and labelled contact sheets (`SHEET-*-RULER.png`). **Look at them, never copy them into the repo, a PR, a doc image link or the game; refer to them by local file name only.** `.gitignore` blocks the folder name and `Screenshot 20*.png`. New third-party pictures go there, not into `docs/reference` or `docs/evidence`. Our own Studio pictures still go to `docs/evidence/review-2026-10-17/`.
- **No OS-level screenshots, never `SetForegroundWindow`.** Use the Studio MCP capture or the Browser pane.

## 7. Judging motion and sound without watching or listening

You cannot see a clip or hear a sound, so measure it, and say plainly what you could not judge.

- **Animation:** extract frames with ffmpeg and read them as a key-frame strip, for example `C:/ffmpeg/bin/ffmpeg.exe -i clip.mp4 -vf "fps=8,scale=240:-1,tile=8x2" strip.png`. Add numbers: joint angles and timings from the animation data, **loop continuity** (first pose equals last pose, speed does not jump at the seam), **foot-slide** (foot world speed near zero during stance, compare with body speed). See `tools/verify_dino_motion.py`, `tools/verify_motion_poses.py` and [74](74-dino-motion.md). Ready-made: `python tools/animation_strip.py FILE.blend --action Walk` (or a video) prints all of this and writes the strip ([171](171-animation-strip-and-model-checker.md)); `python tools/check_model_for_roblox.py FILE.fbx` is the pre-upload model check.
- **Sound:** waveform and spectrogram numbers (peak and RMS level, length, clipping, silence at the ends, loudest frequency band; `ffmpeg ... -lavfi showspectrumpic=s=800x300 spec.png`). Check against [124](124-sound-style-guide.md): soft, quiet, short, at most two cues. `tools/verify_audio.py` and `tools/verify_sound_lab.py` guard the cue table.
- **Report it as "measured, not heard / not watched".** The owner judges taste.

## 8. Reporting to the owner

The owner reads simple words. Keep it short. No jargon, no ids without a plain sentence beside them, no questions buried in the text (an owner decision is a separate, one-line ask). Say three things: **what exists**, **what is unverified** (Studio, phone, hearing), and **where the pictures are** (paths). Link the PR in three lines or fewer. If you found a mismatch, name the two sources.
Owner questions live in the Decisions dashboard (artifact https://claude.ai/artifact/2pgxwiaVoxvcxZkFp9KgSu, [BD-661](kanban/rows/BD-0661.md), source copy in `docs/evidence/2026-10-18-decision-dashboard/`); read the answers with `ArtifactData` (action list, collection `answers`, one document per question) and record each in [115](115-decisions-log.md). Add a new open question as a card there instead of asking in a message. The owner reads simple words. Keep it short. No jargon, no ids without a plain sentence beside them, no questions buried in the text (an owner decision is a separate, one-line ask). Say three things: **what exists**, **what is unverified** (Studio, phone, hearing), and **where the pictures are** (paths). Link the PR in three lines or fewer. If you found a mismatch, name the two sources.
Owner status (verdict, what works, known problems, owner tasks, numbers) lives in the Be Dino Status artifact, https://claude.ai/artifact/75UyKP1ZJFbXL74DeGCc6E ([BD-1006](kanban/rows/BD-1006.md), source in `docs/evidence/2026-10-18-status-page/index.html`). It is a static snapshot: when you change a status it shows, tell the lead rather than republishing it yourself.

## 9. Learned rules (from the work log, [168](168-work-log-and-retrospectives.md))

Each rule exists because it cost time on 2026-10-17/18. The evidence is the log in [168](168-work-log-and-retrospectives.md) (section 4 for the summary, section 5 for every entry). Add a rule here only after the same problem happened twice, and name the log entry that shows it.

1. **Merge `origin/main` early and again before you open the PR.** Long tasks meet a moving main (remote audit [BD-608](kanban/rows/BD-0608.md): 3 merge rounds). [168 section 4, row 3]
2. **Do not stack a PR on an unmerged branch.** Base on `origin/main`; if you need the other change, wait for its merge ([BD-625](kanban/rows/BD-0625.md) and the fusion docs fix both got hurt). [168 section 4, row 4]
3. **Keep existing kanban row titles unchanged; append the outcome to the end of the row.** `verify_kanban_merge` reads a renamed title as an id collision. [168 section 4, row 4]
4. **Commit first, then run `verify_kanban_merge`.** It reads committed state, not your working copy. [168 section 4, "also fixed"]
5. **Get doc and BD numbers from `python tools/next_bd_id.py --doc` (or without `--doc`), never by eye.** Parallel agents took the same number. [168 section 4, "also fixed"]
6. **Read AGENTS.md from your worktree, not from the text injected at session start.** An injected copy said 15/4/2; the repo says 6/3/2 (log entry "Fusion audit"). [168 section 4, row 5]
7. **Probe a tool before saying it is missing** (run it, or `--version`). A browser was called unavailable without a probe. [168 section 4, row 5]
8. **Never wait on a denied window or tool call: park the work and report it.** The first cockatoo run produced nothing while it waited (log entry "Cockatoo special bird"). [168 section 4, row 1]
9. **Check auto-merge with `gh pr view N --repo Znypr/be-dino --json autoMergeRequest,mergeStateStatus`**, not by trusting the words "auto-merge enabled".
10. **Message agents by their exact id, never by guess.** Two messages for another agent went to the wrong one (log entry "Equip-next-run and objective rewards").
11. **A setting that weakens a limit (the movement window) does not ship ON without measured margins**, and nothing is committed with a conflict marker in it: search the tree for lines starting with seven `<` characters before every commit (log entry "Movement window").
12. **Only one session writes to a branch.** Another session pushed merge commits onto the WeatherVisuals branch (log entry "WeatherVisuals split").

After your task the lead logs it with `python tools/retro_log.py add ...` ([168](168-work-log-and-retrospectives.md) section 1). Put in your report what the lead needs: minutes, tool calls, what you checked, what went wrong.

## 10. Where the client screens live (BD-1088, 2026-10-18)

`src/client/Bootstrap.client.luau` sits close to Luau's limit of 200 locals per function (the main chunk), so it is a thin shell: the modal frame, `open` and `render`, the HUD, the hatch and the remote wiring. A screen or a feature goes into its own module under `src/client/` (required once at the top, an `attach` or `build` function that takes Bootstrap's helpers in a table; patterns: `IndexTabs.luau`, `ModalCompact.luau`, `RunComplete.luau`, `ShopScreens.luau`). **Do not add a new screen or a long block to Bootstrap.** Three numbers keep it honest, and they are lowered whenever code moves out (never raised):

| Ceiling | Where | Value after [BD-1088](kanban/rows/BD-1088.md) |
| --- | --- | --- |
| Size of Bootstrap (bytes, LF) | `KNOWN_OVER` in `tools/verify_server_module_size.py` | 70,900 (was 123,680; 79,000 before the small screens moved, 89,450 before the Index screens; this page said 72,300 until 2026-11-11, the code is what counts) |
| Top-level `local` lines in Bootstrap (every verifier that counts them) | `MAX_TOP_LOCALS` in `tools/bootstrap_sources.py` | 165 (was 193 to 195 in nine places; 167 before the small screens moved, 170 before the Index screens) |
| Live locals of the main chunk | `SCOPE_CEILINGS` in `tools/verify_local_budget.py` | 118 (was 142 of 200; 120 before the small screens moved, 124 before the Index screens) |

Verifiers that search Bootstrap's text for a wiring fragment must read `tools/bootstrap_sources.py` (`text()` = Bootstrap plus the modules its screens moved to; add the module to `MODULES` when you move code). Moved so far: the shop screens (Crystal Shops, the odds pages, the purchase confirms, the Potion Shop, the pending-purchase retry) to `ShopScreens.luau`; the toast stack ([BD-067](kanban/rows/BD-0067.md)) to `Toasts.luau` (`Toasts.notify` is Bootstrap's `notify`); the Dino Index and dino detail screens ([BD-1110](kanban/rows/BD-1110.md)) to `DinoIndexScreens.luau` (it also owns the selected species; the Patterns and Colours tabs stay `IndexTabs.luau`, the details panels `DinoIndexPanels.luau`). The small screens (`exit`, `crystalReveal`, `batchSummary`, `settings` with its Help page, `food`, `tutorial`; BD-1110) to `SmallScreens.luau`. Still inline: `home`, `eggs`, `results` (small) and the hatch screen (9 KB, deep shared state: needs Studio).
