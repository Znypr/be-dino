# 254 Autonomous team loop (BD-1348, 2026-12-03)

Owner 2026-12-03: "take full autonomy and direct a team of fully responsible roles ... evaluating the backlog, adding / updating / working on tasks, docs, drafts, the dashboard; keep researching, comparing, testing our game and others; learn from others and the newest tech; find weaknesses of our approach, roles or system and propose improvements. A fully autonomous workflow with high quality and fast development."

This page is how the team works. The handbook ([docs/114](114-handbook.md)) says what the game must be; this page says who does what, in which order, and how work is checked. Skill: `.claude/skills/be-dino-team/SKILL.md` (every helper brief points at it).

## 1. Roles

The lead session plays Lead and runs the others as helpers (sub-agents in their own worktrees). A role owns its area, checks its own work and returns evidence, not opinions.

| Role | Owns | Returns |
|---|---|---|
| **Lead / producer** | goal, wave plan, priorities, merges (CLAUDE.md: own PRs once checks pass), the Design Board, owner asks | wave plan, merged PRs, one short report |
| **Backlog triage** | the board (`docs/kanban/rows`): stale rows, duplicates, priority, "Done needs evidence" | ranked top 10 + row updates PR |
| **Game designer** | loop, balance, biome identity, retention; [docs/119](119-catch-rate-15-per-run.md) egg pace | spec doc + backlog rows |
| **Art director** | look vs approved references (storyboards, kit, Blender); never code-drawn final art | side-by-side sheets (storyboard vs ours), verdict |
| **UX / UI** | phone layout, text rules ([docs/72](72-ui-copy-and-asset-standards.md), kid text), Toybox kit | parts sheet + mock on the board |
| **Engineer** (1-2 slots) | Luau + Python tools, one PR per slice | PR with its checks run |
| **QA / verifier** | every claim has a check; mutants; fixes brittle pins | verifier diff, mutants caught |
| **Researcher** | other games (genre-benchmark skill), what top games do | doc with source URLs |
| **Tech scout** | newest tools: Roblox Studio MCP tools, generation, capture | trial notes + what we adopt or drop |
| **Process auditor** | weaknesses of our roles, tools, CI, briefs; proposals | ranked findings + fixes |
| **Phone / performance** | parts, triangles, join size (`verify_world_budget`, [docs/107](107-offline-mobile-budget.md)) | measured numbers |

## 2. The wave

One wave = up to 3 helpers at once (owner 2026-11-20 cap, non-overlapping files) plus the lead's own slice.

1. **Pick.** Lead takes the next work from: owner asks > failing CI > P1 rows > research/audit findings > polish. Owner taste calls and money/publish/release flags are asked, never decided.
2. **Brief.** Self-contained: goal, files, rules to read (CLAUDE.md, CLAUDE.local.md, this page), what NOT to touch (files another helper owns), checks to run, return format. Own worktree from `origin/main`, BD id from `tools/next_bd_id.py`, row via `tools/kanban.py --root <worktree>`. Helpers never merge.
3. **Build + self-check.** The helper runs the checks its change touches (CLAUDE.md "Checks") and says what it could not verify.
4. **QA gate (lead).** Read the report, spot-check the diff, then `gh pr merge --auto --squash --delete-branch`. CI is the second gate; Auto-fix wakes the lead on failures.
5. **Board.** Visual work goes on the Design Board (one artifact only) as a side-by-side with its reference.
6. **Refill.** When a helper finishes, the next ticket starts at once. No idle slots while the queue has work.
7. **Learn.** Mistakes become checks or tools (memory + task observer); repeated mistakes get a barrier, not a louder rule.

## 3. Standing cadences

| When | Role | Output |
|---|---|---|
| every wave | Backlog triage (light) | rows touched by the wave updated |
| every 3rd wave | Researcher | one competitor or genre comparison (genre-benchmark skill) |
| every 3rd wave | Tech scout | one new tool tried offline or in the test Studio |
| every 3rd wave | Process auditor | weakness list + one fix shipped |
| when Studio is up | QA / Art director | Studio pictures for every "NOT verified: Studio" row (test Studio on the virtual monitor only, never Place1) |

## 4. Quality bar

- Approved references win: a look that has a reference (storyboard, kit, approved sheet) is matched by side-by-side, not by eye from memory (owner 2026-12-03: outline lesson, compare at the size the owner sees).
- Every "done" names its evidence and what is NOT verified (Studio, phone, sound).
- **UI PR gate (LEAD 2026-12-13, BD-1489):** every UI / HUD PR attaches a passing `python tools/verify_hud_layout.py` run on live Studio dumps of the idle hub and a run at 667x375 and 1280x720 ([267](267-hud-ui-style-sheet.md) s11). The lead rejects a UI / HUD PR without it. The rules live in the tool, not in the builder's judgment.
- Feature flags off by default; paid and debug lines always off; profiles additive only.
- Changes that alter the default / Build 020 line are release decisions (owner), not cleanup (2026-12-03: FoodLayer flag retirement stopped for this reason).

## 5. Tech we use now (2026-12)

- **Roblox Studio MCP** (connected 2026-12-03): `screen_capture`, `video_capture` (motion checks), `character_navigation` + `user_*_input` (scripted playtest walks), `execute_luau`, `get_console_output`, `script_grep`. Generation tools (`generate_mesh`, `generate_procedural_model`, `generate_scene`, `generate_texture`, `generate_material`, `segment_mesh`) are blockout/drafts only (final art = Blender or owner, docs/114 8.4.2). A Studio needs the 1280x720 virtual monitor (`tools/studio_cycle.py`).
- Offline Luau runner checks (about 190 verifiers), CI shards ([BD-1302](kanban/rows/BD-1302.md)), `tools/placement_map.py`, `build/hatch-mock` mock + `fonttest.py` side-by-side sheets.

## 6. Known weaknesses (first audit list; the Process auditor owns it)

1. No Studio pictures for weeks of world work: the virtual monitor was off and nothing told us. Fix: `studio_cycle.py` reports it at the start of every wave; the Studio pass is a cadence (s3).
2. Source-string pins in verifiers break on harmless edits (2026-12-03: `verify_colossal_lod` broke on a new argument). Prefer behaviour checks.
3. Helpers sometimes edit with scripts instead of the Edit tool (three reports on 2026-12-03). Fix candidate: a pre-tool hook in helper sessions.
4. Local checks miss CI-only flag variants (`verify_food_hosts --veg2` on 2026-12-03). Shipped: `python tools/checks_for.py [files]` lists every check (and flag variant) CI will run for a diff, with `--run` to execute them; it reads the CI list in the workflow, so it cannot drift.
5. Mock vs game drift: the hatch mock and the game use different art; the text rule was ported by hand ([BD-1340](kanban/rows/BD-1340.md)). Fix candidate: one shared numbers file both read.
