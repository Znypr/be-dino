"""BD-1330 (docs/252 #5): a grown dino never goes back down.

Prior Extinction's top complaint was a bug that reverted grown creatures to juvenile. What "grown" means in Be Dino!:

  * PER-RUN size (GrowthScore, the size of the dino on the island) is NOT stored. It starts at 0 in every run
    (RunLifecycle.prepareSanctuary) and is gone when the run ends or the dino dies. That reset is by design, so it is not tested as a
    revert; the static check below only proves no profile writer persists it, so it can never leak into a save.
  * PERMANENT progress is stored in the profile: owned dinos per stage (base < gold < emerald < diamond, in collection[species]),
    the rarest tier caught (metrics.rarest) and the discovery log. This is what must never revert.

This check drives the REAL ProfileRepository (and its parts, IdentityFusion) in pinned Luau against the mocked DataStore of
tools/verify_rollback.py, plus the frozen Build 020 reader, through: grow -> save -> rejoin (also crash and lost acknowledgement),
run end / death / outage, fusion (replay, stale donors, outage), a stale older server after a newer save, unreadable saves, and a
Build 020 rollback session. Then it breaks the guarantee five ways (mutants) and requires each break to be caught.

    python tools/verify_growth_never_reverts.py --runner /path/to/luau

Limits: a mocked DataStore proves transaction logic, not Roblox or a real publish (BD-320 stays the owner's drill).
"""
from pathlib import Path
import argparse
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import verify_rollback  # noqa: E402

SPLIT = '------------------------------------------------------------------ (1) CURRENT-written'
HEADER = verify_rollback.BODY.split(SPLIT)[0]
GROWTH = (ROOT / 'tools' / 'fixtures' / 'growth_body.luau').read_text(encoding='utf-8')

# (name, module path, old text, new text): each breaks one way a grown dino could be reverted.
MUTANTS = [
    ('Gold mutation spends the donors but gives no Gold', 'src/server/ProfileRepository.luau',
     'entry[targetMutation] += 1', 'entry[targetMutation] += 0'),
    ('fusion spends the donors but gives no fused stage', 'src/server/IdentityFusion.luau',
     'entry[quote.targetStage] = (entry[quote.targetStage] or 0) + 1', 'entry[quote.targetStage] = (entry[quote.targetStage] or 0) + 0'),
    ('a hatch resets the grown Gold of its species', 'src/server/ProfileRepository.luau',  # (ProfileEggs is embedded in the repository module)
     'variant.count += outcome.count', 'variant.count += outcome.count species.gold = 0'),
    ('a stale server may write (lease check off)', 'src/server/ProfileRepository.luau',
     'local function ownSession(profile: any): boolean', 'local function ownSession(profile: any): boolean return true end\nlocal function ownSessionReal(profile: any): boolean'),
    ('an unreadable save is replaced by a fresh profile', 'src/server/ProfileRepository.luau',
     'if not isValidProfile(profileValue) then\n                invalidSchema = true\n                return nil\n            end\n            migrateLegacyNests',
     'if not isValidProfile(profileValue) then\n                profileValue = defaultProfile()\n            end\n            migrateLegacyNests'),
]


def static_checks():
    """Per-run size is never persisted; the run start resets it."""
    problems = []
    for path in verify_rollback.profile_sources.files():
        if 'GrowthScore' in (ROOT / path).read_text(encoding='utf-8'):
            problems.append(f'{path} mentions GrowthScore: per-run size must never be stored in the profile')
    lifecycle = (ROOT / 'src/server/RunLifecycle.luau').read_text(encoding='utf-8')
    if not re.search(r'function RunLifecycle\.prepareSanctuary.*?SetAttribute\("GrowthScore", 0\)', lifecycle, re.S):
        problems.append('RunLifecycle.prepareSanctuary no longer resets GrowthScore (the per-run size reset rule changed: update docs and this check)')
    return problems


def run(runner, mutant=None):
    def mutate(path, text):
        if mutant is None or path != mutant[1]:
            return text
        # the harness embeds the file as text; line endings are LF in the module expression
        assert mutant[2] in text, f'mutant text not found in {path}: {mutant[0]}'
        return text.replace(mutant[2], mutant[3])
    program = verify_rollback.script(HEADER + GROWTH, mutate)
    with tempfile.TemporaryDirectory() as directory:
        path = Path(directory) / 'growth.luau'
        path.write_text(program, encoding='utf-8')
        return subprocess.run([runner, str(path)], capture_output=True, text=True, timeout=300)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--runner', required=True)
    args = parser.parse_args()
    problems = static_checks()
    for p in problems:
        print('FAIL static:', p)
    if problems:
        raise SystemExit(1)
    print('static: per-run size is reset at run start and never stored in the profile')
    result = run(args.runner)
    print(result.stdout, end='')
    print(result.stderr, end='')
    if result.returncode != 0:
        raise SystemExit(result.returncode)
    for mutant in MUTANTS:
        broken = run(args.runner, mutant)
        if broken.returncode == 0:
            print(f'FAIL: mutant not caught: {mutant[0]}')
            raise SystemExit(1)
        reason = (broken.stderr or broken.stdout).strip().splitlines()[:1] or ['?']
        print(f'mutant caught: {mutant[0]}  [{reason[0].split("growth.luau:")[-1][:150]}]')
    print(f'Growth never reverts: all paths hold, {len(MUTANTS)} mutants caught.')
