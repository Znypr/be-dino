---
name: be-dino-team
description: How the Be Dino! team works autonomously - roles, the wave (pick, brief, build, QA gate, merge, board, refill, learn), helper brief template and quality bar. Use at the start of any Be Dino! session that plans work, delegates to helpers, triages the backlog, or reviews a helper's PR; and inside every helper brief.
---

# Be Dino! team loop

Full page: `docs/254-autonomous-team-loop.md`. Rules that always apply: `CLAUDE.md`, `CLAUDE.local.md`.

## Lead checklist (each wave)
1. `git pull`; open PRs (`gh pr list --author @me`); fix red CI first. Context comes from the Obsidian vault (skill `obsidian`, docs/160 s6): `search:context` the ticket's topic, `backlinks` of its doc, `tasks todo` for open checkboxes; put the doc hits into each brief.
2. Pick up to 3 tickets on non-overlapping files: owner asks > red CI > P1 rows > research/audit findings > polish.
3. Brief each helper with the template below; start them in the background at once.
4. While they run: the lead's own slice (design-heavy or visual work, the Design Board).
5. On each report: read it, spot-check the diff, `gh pr merge <n> --auto --squash --delete-branch`, remove its worktree after merge, refill the slot.
6. Every 3rd wave also: Researcher (genre-benchmark skill), Tech scout, Process auditor.
7. Owner decisions (taste with no reference, money, publish, release/default-line flags): one AskUserQuestion, recommendation first, never re-ask an ignored one.

## Helper brief template
```
Repo: C:\Users\znypr\Documents\be-dino. Read CLAUDE.md, CLAUDE.local.md and docs/254 first.
Rules: one plain command per call, no `cd` prefix, change files ONLY with Edit/Write (no python/sed/heredoc edits),
flags off by default, profiles additive only, never touch Place1.
Role: <role>. Goal: <one paragraph, the why and the done-when>.
Docs to read (from the vault): <hits from obsidian search:context / backlinks>. Find more with the skill `obsidian`
(read-only on the repo vault; edit docs in your worktree). A new doc links into its hub; no new broken links (verify_doc_links).
Files you own: <list>. Do NOT touch: <files other helpers own>.
Worktree: git fetch; git worktree add ../bd-<slug> -b claude/<slug> origin/main.
BD id: python tools/next_bd_id.py; row: python tools/kanban.py --root <worktree> add|set-status ...
Checks: <the exact verifiers + variants> + the fast checks in CLAUDE.md.
Commit (end "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"), push, gh pr create (body ends with the Claude Code line). Do NOT merge.
Report (short): PR url, what changed, checks run, NOT verified, owner questions.
```

## Quality bar
- Match approved references side by side at the size the owner sees (storyboard, kit sheet); never by memory.
- Evidence for every "done"; name what is NOT verified (Studio, phone, sound).
- A change to the default / Build 020 line is a release decision: stop and report.
- A repeated mistake gets a barrier (check, hook, tool), not a louder rule.
