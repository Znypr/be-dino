# Roadmap and release gates

> **STATUS GUIDE:** Original phase estimates, "Studio testing has not started", Build 017/018 priorities and initial execution order below are **historical**. Reuse the verification/release criteria, but track actual progress in [Build 020 acceptance](44-main-integration-checklist.md), [Kanban](07-kanban.md) and [owner feedback spec](45-owner-feedback-shop-hud-world-weather-tasks.md).

> **DOCUMENT STATUS:** The chronological phase estimates, statements that Studio testing has not started, Build 017/018 priority and original execution order below are **historical planning snapshots**. Use the still-applicable verification/release criteria as requirements, but consult [latest Build 020 acceptance](44-main-integration-checklist.md), [canonical task statuses](07-kanban.md) and [new owner request specification](45-owner-feedback-shop-hud-world-weather-tasks.md) for current progress. This file is not the live task board.

> **2026-10-08 current-goal correction:** The original schedule and Phase 2's "stacked immediate rewards, separate chest loot/queue" record the **historical private-test plan**, not current reward vision or up-to-date Studio status. Before any economy/public release, complete [BD-044](07-kanban.md): catches become separately revealed run eggs (500 raw food -> 15 eggs; 5,000 raw food -> 150 eggs in owner's examples), with crystals and separate five-slot bonus nests. See [canonical owner-intent reward spec](09-reward-economy.md); the implemented Build 020 still follows the old payout.

Estimates are effort ranges for planning, not a delivery promise. Studio is installed on Znypr's account; budget is €0. The source/build bootstrap and movement spike now exist; local Studio validation has not started. Estimates depend on integration and feedback availability.

| Phase | Indicative effort | Outcome | Exit gate |
|---|---|---|---|
| 0: Decisions and setup | 0.5-1 working day | Private test place, reproducible source workflow | One client runs the synced build; ownership/data isolation recorded |
| 1: Core arena | 1-2 days | One dino, food, growth, PvP, run restart | Two real clients finish multiple runs without conflicting outcomes |
| 2: Persistent loop | 1.5-3 days | Three dinos, stacked immediate rewards, separate chest loot/queue, Gold | Reconnect and duplicate-request tests pass |
| 3: Presentation and hardening | 1-2 days | Original art/UI/audio and touch support | Device/performance/security gates pass |
| 4: Invited community test | 0.5-1 day plus fixes | Small observed play session | Findings triaged, severe defects fixed before widening access |

Approximate total: 4.5-9 working days of effort, with material uncertainty around movement, saving and asset import. AI speeds implementation but does not remove live testing and moderation delays.
Do not announce a launch date until Phase 1 passes. If behind, cut polish, leaderboard, audio ambience and extra species detail before cutting persistence/security tests.

## Critical path
Ownership/toolchain -> controller spike -> food/growth/PvP -> run settlement -> persistence/rewards -> collection/eggs/mutation -> live test.
Asset and UI preparation can proceed alongside stable interfaces, but do not block the controller on polished art.

## Verification matrix
| Area | Required scenario | Pass evidence |
|---|---|---|
| Movement | Ground, obstacle edges, min/max size, touch camera | Recorded device/build; no stuck or unusable states |
| Food | Two players claim same pickup; distant/flooded claim | Exactly one grant; invalid requests rejected |
| PvP | Equal score, protected spawn, simultaneous predation | Rule consistent; each victim ends once |
| Run settlement | End-run/death/disconnect race; duplicate requests | One immutable result and grant |
| Saving | Load failure, retry, rejoin, competing session, stale write | No default overwrite; committed inventory preserved |
| Egg queue | Before/after readyAt, offline time, two claims, full queue | Correct readiness and exactly-once reward |
| Mutation | 49/50/51 copies, double click, equipped species | Valid deduction/output; no negative counts |
| Security | Invalid IDs/types/NaN, remote flood, impossible movement | Rejected without state corruption or expensive work |
| UI | Phone landscape, narrow viewport, empty/error/loading states | All core actions reachable and legible |
| Load | Agreed device, 8 players, 300 pickups, 20 minutes | Logged frame/memory behavior meets agreed budget |
| Release | Published private place, asset permissions, rollback | Assets load for non-owner; known-good build recoverable |

Use Studio's client/server and multiplayer testing, then actual clients/devices: [official testing documentation](https://create.roblox.com/docs/studio/testing-modes).
Pure-function checks cover reward math and rules; they cannot prove networking, animation or persistence behavior.

## First test protocol
Invite a proposed 5-8 people after the 2-client gate. Znypr owns invitations; this plan does not send any.
Give one instruction and observe 10-20 minutes. Record where players get stuck, early deaths, whether they notice growth, whether they claim/equip, and whether they choose another run.
Ask: 'What did you think you were trying to do?', 'What felt unfair?', 'What would make you play again?'
Do not infer broad retention from a friendly creator-community sample.
Log defects separately from suggestions. P0 data loss/duplication/security or inability to play blocks the test; P1 core failures block expansion; cosmetic issues may remain.

## Release checklist
- Required tasks accepted; known issues documented.
- Test and production data isolated; no debug grants in public.
- Experience owner, access settings, supported devices and content metadata reviewed in Roblox.
- Published build matches recorded commit; asset permissions verified by a non-owner.
- Save/error telemetry accessible; rollback procedure tested.
- Public launch is a later decision after private results, not automatic upon code completion.

## October 4 current priority

Build 017 Final source/UI corrections and Build 018 progression systems ([BD-028](kanban/rows/BD-0028.md)–033) are prepared. Next: execute the [Build 018 Studio acceptance checklist](31-build018-progression-test.md), starting with floor food, UI and sanctuary return, then fix findings and continue device/load and private-release gates. The [canonical task board](07-kanban.md) holds statuses; [the detailed feature plan](30-build017-and-progression-roadmap.md) defines requirements and tests. Existing release gates still apply. Feature balance and later build numbering remain provisional.

## Original execution order
1. [BD-004](kanban/rows/BD-0004.md): establish source/build workflow and private test place. Codex prepares source and instructions; Znypr performs unavailable Studio/account actions.
2. [BD-005](kanban/rows/BD-0005.md) and [BD-006](kanban/rows/BD-0006.md): review data contracts, then prove one dinosaur moves correctly with two clients. Use placeholder art.
3. [BD-010](kanban/rows/BD-0010.md): simulate catch-score quantity, exponential tier allocation, duplicate stacks and 50-copy mutation pacing before integrating rewards.
4. [BD-008](kanban/rows/BD-0008.md)–014: complete food, PvP, durable immediate rewards, collection, independent chests and mutation.
5. [BD-015](kanban/rows/BD-0015.md)–020: finish usable UI and original assets, test failure cases and devices, then prepare the private release.
6. [BD-021](kanban/rows/BD-0021.md): observe the community test. Expand species and rarity breadth only after this loop works.

## Additional reward gates
Verify increasing total quantities across catch scores, tier-boundary behavior, grouped species quantities, large-reward rendering and independent chest outcomes. Test hundreds/thousands of awarded copies without spawning hundreds/thousands of UI cards.
The 50-copy mutation threshold and high duplicate quantities may accelerate progression sharply; BD-010 must measure this before rewards are accepted.

## Scheduling and ownership
No firm launch date is set. ASAP means the earliest build that passes the stated gates, not skipping saving or multiplayer verification. No paid service is on the critical path.
The next reviewable deliverable is a reproducible placeholder build, not a polished catalog. A native GitHub Projects board is not configured; the linked Markdown Kanban is the current task board.

## Current handoff
BD-004: packaging portion prepared and verified locally; private Studio place remains pending. BD-006: prototype ready for Studio review. Download and testing steps: [Studio quickstart](10-studio-quickstart.md). This does not satisfy Phase 0 or Phase 1 exit gates until actual client evidence is recorded.
