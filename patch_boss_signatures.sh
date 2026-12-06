#!/usr/bin/env bash
# ============================================================================
#  patch_boss_signatures.sh
#  Fix a regression from remove_signature_slot.sh: boss battles also lose
#  their signature card, because the guard was `isChallenge()` only.
#  This widens the guard to challenges + boss battles (the two places the
#  engine actually casts signature cards). Idempotent and revertible.
#
#      bash patch_boss_signatures.sh --dry-run | (no flag) | --verify | --revert
# ============================================================================
set -uo pipefail
MODE="${1:-}"; case "$MODE" in --dry-run|--revert|--verify) ;; *) MODE="--apply";; esac
GRN=$'\033[32m'; YEL=$'\033[33m'; RED=$'\033[31m'; RST=$'\033[0m'
MARK="[NO-BBS-BOSS]"
GS="app/sdk/gameSession.coffee"; GSETUP="app/sdk/gameSetup.coffee"

for f in "$GS" "$GSETUP"; do
  [ -f "$f" ] || { echo "${RED}Run from the repo root — missing $f${RST}"; exit 1; }
done
# the old guard must exist
grep -q "isChallenge()" "$GSETUP" || { echo "${RED}remove_signature_slot.sh has not run yet.${RST}"; exit 1; }

python3 - "$MODE" "$MARK" "$GS" "$GSETUP" <<'PY'
import sys, os, shutil, time
mode, MARK, GS, GSETUP = sys.argv[1:5]
DRY, REVERT, VERIFY = mode=='--dry-run', mode=='--revert', mode=='--verify'
STAMP = time.strftime('%Y%m%d%H%M%S')

EDITS = [
  (GSETUP,
   "  signatureCardData = null unless gameSession.isChallenge() # [NO-BBS] no slot outside challenges\n",
   "  signatureCardData = null unless gameSession.isChallenge() or gameSession.isBossBattle() # %s slot only in challenges + boss battles\n" % MARK),
  (GS,
   "    return 0 unless @isChallenge() # [NO-BBS] no cooldown outside challenges\n",
   "    return 0 unless @isChallenge() or @isBossBattle() # %s cooldown only relevant here\n" % MARK),
  (GS,
   "              if !@isChallenge() and !currentPlayer.getIsSignatureCardActive() and @_getNumberOfTurnsUntilPlayerActivatesSignatureCard(currentPlayer) <= 0\n",
   "              if (@isChallenge() or @isBossBattle()) and !currentPlayer.getIsSignatureCardActive() and @_getNumberOfTurnsUntilPlayerActivatesSignatureCard(currentPlayer) <= 0\n"),
]

if REVERT:
    for f in sorted({f for f, _, _ in EDITS}):
        baks = sorted(b for b in os.listdir(os.path.dirname(f) or '.') if b.startswith(os.path.basename(f)+'.bak.'))
        if baks:
            shutil.copyfile(os.path.join(os.path.dirname(f) or '.', baks[-1]), f)
            print('  restored %s' % f)
    sys.exit(0)

if VERIFY:
    bad = 0
    for f, old, new in EDITS:
        ok = new in open(f, encoding='utf-8').read()
        bad += 0 if ok else 1
        print('  %-8s %s' % ('OK' if ok else 'PENDING', new.strip()[:88]))
    print('\n  %s' % ('Boss battles keep their signature card again.' if not bad else '%d edit(s) pending.' % bad))
    sys.exit(0 if not bad else 1)

applied = touched = 0
for f, old, new in EDITS:
    txt = open(f, encoding='utf-8').read()
    if new in txt:
        print('  done     %s' % f); continue
    if old not in txt:
        print('  %-8s %s  <-- anchor changed, patch by hand' % ('SKIP', f)); continue
    if not DRY:
        bak = f + '.bak.' + STAMP
        if not os.path.exists(bak): shutil.copyfile(f, bak); touched += 1
        open(f, 'w', encoding='utf-8').write(txt.replace(old, new, 1))
    applied += 1
    print('  applied  %s' % f)

print()
print(('  DRY RUN — %d edit(s) would be applied.' if DRY else '  %d edit(s) applied in %d file(s).') % ((applied,) if DRY else (applied, touched)))
if not DRY: print('  Rebuild the client:  yarn build:app')
PY
exit 0
