#!/usr/bin/env bash
# ============================================================================
#  patch_playerlayer_earlyreturn.sh
#  Fixes a bug in remove_signature_slot.sh: bindSignatureCard() was only
#  guarded, without an else-branch, so outside challenge mode the signature
#  node was never setVisible(false). bindAndResetSignatureCard() then still
#  called resetCooldown() on a node the game never configured.
#  This makes the non-challenge path hide the node and return early.
#
#      bash patch_playerlayer_earlyreturn.sh [--dry-run|--verify|--revert]
# ============================================================================
set -uo pipefail
MODE="${1:-}"; case "$MODE" in --dry-run|--revert|--verify) ;; *) MODE="--apply";; esac
RED=$'\033[31m'; GRN=$'\033[32m'; YEL=$'\033[33m'; RST=$'\033[0m'
PL="app/view/layers/game/PlayerLayer.js"
[ -f "$PL" ] || { echo "${RED}Run from the repo root — missing $PL${RST}"; exit 1; }

python3 - "$MODE" "$PL" <<'PY'
import sys, os, shutil, time
mode, PL = sys.argv[1], sys.argv[2]
DRY, REVERT, VERIFY = mode=='--dry-run', mode=='--revert', mode=='--verify'
STAMP = time.strftime('%Y%m%d%H%M%S')
MARK = '[NO-BBS-UI]'

OLD = """    // [NO-BBS] hide the slot node outside challenge mode
    const isChallengeMode = SDK.GameSession.getInstance().isChallenge();
    if (isChallengeMode && this._canShowSignatureCardNode"""
NEW = """    // %s hide the slot node outside challenge mode (and never touch it there)
    if (!SDK.GameSession.getInstance().isChallenge()) {
      this._signatureCardNode.setVisible(false);
      return;
    }
    if (this._canShowSignatureCardNode""" % MARK

OLD2 = """  bindAndResetSignatureCard(duration) {
    this.bindSignatureCard();
    this._signatureCardNode.resetCooldown(duration);
  },"""
NEW2 = """  bindAndResetSignatureCard(duration) {
    this.bindSignatureCard();
    if (this._signatureCardNode.getSdkCard() != null) {
      this._signatureCardNode.resetCooldown(duration);
    }
  },"""

txt = open(PL, encoding='utf-8').read()

if REVERT:
    baks = sorted(b for b in os.listdir(os.path.dirname(PL) or '.') if b.startswith(os.path.basename(PL)+'.bak.'))
    if baks:
        shutil.copyfile(os.path.join(os.path.dirname(PL) or '.', baks[-1]), PL)
        print('  restored %s from %s' % (PL, baks[-1]))
    else:
        print('  no backup found')
    sys.exit(0)

if VERIFY:
    ok1 = NEW in txt
    ok2 = NEW2 in txt
    print('  %-8s early-return guard outside challenges' % ('OK' if ok1 else 'PENDING'))
    print('  %-8s resetCooldown null-guard' % ('OK' if ok2 else 'PENDING'))
    sys.exit(0 if (ok1 and ok2) else 1)

out, applied = txt, 0
if NEW not in out:
    if OLD in out:
        out = out.replace(OLD, NEW, 1); applied += 1
        print('  applied  early-return guard')
    else:
        print('  SKIP     guard anchor not found — patch by hand')
else:
    print('  done     early-return guard already present')

if NEW2 not in out:
    if OLD2 in out:
        out = out.replace(OLD2, NEW2, 1); applied += 1
        print('  applied  resetCooldown null-guard')
    else:
        print('  SKIP     bindAndResetSignatureCard not found verbatim')
else:
    print('  done     resetCooldown null-guard already present')

if not DRY and applied:
    bak = PL + '.bak.' + STAMP
    if not os.path.exists(bak): shutil.copyfile(PL, bak)
    open(PL, 'w', encoding='utf-8').write(out)
print()
print('  DRY RUN — %d edit(s) would be applied.' % applied if DRY else '  %d edit(s) applied.' % applied)
PY
exit 0
