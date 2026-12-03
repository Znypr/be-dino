---
name: genre-benchmark
description: Compare a part of Be Dino! (UI, menus, 3D assets, maps and biomes, growth, retention loops, shops) with top Roblox games, or scan new AI and creator tools (Roblox Studio MCP, mesh generation, animation capture, image-to-3D). Use when the owner says compare, benchmark, "what do top games do", "is there a new tool for", or before designing a feature that top games already solved.
---

# Genre benchmark and tool scan

Repeatable desk method. Read-only browsing, free tools only. Standing pages: docs/235 (retention, UI), docs/242 (every aspect), docs/252 (genre and tools, 2026-12).

## 1. Pick scope first
One part per run (for example "biomes", "egg hatch", "shop menu", "growth stages", or "tools"). Name 3 to 6 reference games. Dino genre set: Creatures of Sonaria, Prior Extinction, Era of Terror, Ride a Dino, Craft a Creature, plus the same-name game "Be Dino (Jurassic Dinosaur Simulation)". Pet/collect set: docs/235 list.

## 2. Sources that work
- Trackers: rowatcher.com, RoMonitor style pages (concurrent players, like ratio, visits). One sample only, say so.
- Wikis: fandom and bloxodes pages (biomes, creatures, mutations, stages). Fan guides are advice, not fact.
- Roblox side: DevForum (changelogs, WIP threads), create.roblox.com docs, about.roblox.com newsroom (tools, ratings).
- Tool repos: the GitHub README and licence file, not blog summaries.
- Weak: Reddit and YouTube search came back thin; school or blog reviews are weak sources. Mark them.
- Videos: watch as stills in the built-in browser, 2 to 5 seeks each; say what was not judged (sound, motion).

## 3. Capture per game
Fill one block per game, with the URL for every claim:
1. Core loop in one line, session length, offline progress.
2. Biome identity: **landmark + hazard + water/weather rule** (not only colour). Note re-skin variants.
3. Growth stages: names, what changes visibly, abilities unlocked, growth boosters.
4. Collection: rarity tiers, mutations, fusion, index.
5. Monetisation: passes, skins, speed-ups (note only; ours stay off or PROVISIONAL, never Robux without the owner).
6. UI and feel: menus, tutorial prompts, rewards.
7. Complaints: bugs, griefing, price, readability, rating changes.
8. Numbers: concurrent peak, likes, visits, date, source, "sample".

## 4. Score our part
Compare against the newest Be Dino state (main plus open PRs and proposals; do not count a gap a proposal already fixes, mark it **covered**). Per row use: **has it / partial / missing / risk**, each with the file or doc that proves it (not memory). Then rank adoptions by player value x cost: effort S (under a day), M (days), L (week+). Keep a "not recommended" list with the reason (cost, VRAM, licence, kid rating, gore).

## 5. Tools scan extras
- Check: price (must be free), VRAM and OS (this PC is Windows), licence, maturity (beta or current), and whether output fits dinos (quadrupeds, not R15 humanoids).
- Owner rules: no paid tools; final art by Blender or the owner; `generate_mesh` for props and plants only with a triangle cap and a close-up Studio check, never for dinos; new assets get a line in docs/77.
- Prefer one real trial (one clip, one mesh) over reading hype; record the result.

## 6. Where results go
1. A numbered doc (`python tools/next_bd_id.py --doc`) with sections: competitors, top-10 adoptions (effort, why, source), tool routes (use / do not use), owner decisions, limits.
2. One line in docs/235 (or 242) pointing at the new doc.
3. Kanban rows for adoptions not already on the board: `grep -ril keyword docs/kanban/rows` first, ids from `next_bd_id.py --reserve N`, rows via `python tools/kanban.py add`, status Backlog, text points at the doc.
4. Board summary: `python tools/kanban.py board`; report counts and the owner decisions in the PR text.
5. Run the fast checks (verify_doc_ids, verify_kanban_rows, verify_handbook, lint_kid_text --baseline, verify_no_conflict_markers), PR, no merge by a sub-agent.

## 7. Rules
- Free tools, read-only browsing: no sign-ins, no downloads, no posting.
- Cite a URL for every claim; mark anything not seen as **unverified**; never invent numbers.
- Public repo: no personal data, local paths, third-party screenshots or copied text (short paraphrase only).
- Kid-friendly team wording: short, plain, no gore ideas.
- Naming or legal questions (name clash, licences) are owner decisions: flag, recommend, do not decide.
