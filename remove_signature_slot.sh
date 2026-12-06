#!/usr/bin/env bash
# ============================================================================
#  remove_signature_slot.sh
#  Duelyst 2 / OpenDuelyst — kill the Bloodbound (signature card) slot
#  EVERYWHERE EXCEPT CHALLENGE MODE.
#
#  Run AFTER convert_bloodbound_spells.sh, from the repo root:
#      bash remove_signature_slot.sh --dry-run
#      bash remove_signature_slot.sh
#      bash remove_signature_slot.sh --verify
#      bash remove_signature_slot.sh --revert
#
#  Edits (all tagged [NO-BBS], all guarded by `isChallenge()`):
#    1. app/sdk/gameSession.coffee
#         never auto-activate a signature card outside challenge mode
#    2. app/sdk/gameSession.coffee
#         signature cooldown is 0 outside challenge mode (no ring/tooltips)
#    3. app/sdk/gameSetup.coffee
#         don't even create the signature card outside challenge mode
#    4. app/view/layers/game/PlayerLayer.js
#         never show the slot node outside challenge mode
#    5. app/ui/views/layouts/game.js
#         skip the new-player Bloodbound tip outside challenge mode
#
#  Challenges keep working because the challenge base class runs
#  setIsSignatureCardActive(true) and ~9 OTK challenges rely on casting it;
#  they also re-inject the signature card data at runtime, so they are
#  unaffected by the generals' signatureCardData being null.
# ============================================================================
set -uo pipefail

MODE="${1:-}"
case "$MODE" in --dry-run|--revert|--verify) ;; *) MODE="--apply";; esac

RED=$'\033[31m'; GRN=$'\033[32m'; YEL=$'\033[33m'; DIM=$'\033[2m'; RST=$'\033[0m'
GAME_SESSION="app/sdk/gameSession.coffee"
GAME_SETUP="app/sdk/gameSetup.coffee"
PLAYER_LAYER="app/view/layers/game/PlayerLayer.js"
GAME_LAYOUT="app/ui/views/layouts/game.js"
MARK="[NO-BBS]"

for f in "$GAME_SESSION" "$GAME_SETUP" "$PLAYER_LAYER" "$GAME_LAYOUT"; do
  [ -f "$f" ] || { echo "${RED}Run this from the repo root — missing: $f${RST}"; exit 1; }
done

python3 - "$MODE" "$MARK" "$GAME_SESSION" "$GAME_SETUP" "$PLAYER_LAYER" "$GAME_LAYOUT" <<'PY'
import sys, os, shutil, time

mode, MARK, GS, GSETUP, PL, GL = sys.argv[1:7]
DRY, REVERT, VERIFY = (mode == '--dry-run'), (mode == '--revert'), (mode == '--verify')
STAMP = time.strftime('%Y%m%d%H%M%S')
FILES = (GS, GSETUP, PL, GL)

def load(f): return open(f, encoding='utf-8').read()

# ------------------------------------------------------------------ revert --
if REVERT:
    n = 0
    for f in FILES:
        d = os.path.dirname(f) or '.'
        baks = sorted(b for b in os.listdir(d) if b.startswith(os.path.basename(f) + '.bak.'))
        if baks:
            shutil.copyfile(os.path.join(d, baks[-1]), f); n += 1
            print('  restored %-48s from %s' % (f, baks[-1]))
    print(('  reverted %d file(s).' % n) if n else '  No backups found — nothing to revert.')
    sys.exit(0)

EDITS = [
    (GS,
     "              if !currentPlayer.getIsSignatureCardActive() and @_getNumberOfTurnsUntilPlayerActivatesSignatureCard(currentPlayer) <= 0\n",
     "              # %s no signature card activation outside challenge mode\n"
     "              if !@isChallenge() and !currentPlayer.getIsSignatureCardActive() and @_getNumberOfTurnsUntilPlayerActivatesSignatureCard(currentPlayer) <= 0\n" % MARK,
     "gameSession: don't auto-activate the slot outside challenges"),

    (GS,
     "  getNumberOfPlayerTurnsUntilPlayerActivatesSignatureCard: (player, ignoreHasSignatureCard=false, fromTurnNumber=@getNumberOfTurns()) ->\n",
     "  getNumberOfPlayerTurnsUntilPlayerActivatesSignatureCard: (player, ignoreHasSignatureCard=false, fromTurnNumber=@getNumberOfTurns()) ->\n"
     "    return 0 unless @isChallenge() # %s no cooldown outside challenges\n" % MARK,
     "gameSession: signature cooldown is 0 outside challenges"),

    (GSETUP,
     "  signatureCardData = player.getSignatureCardData()\n",
     "  signatureCardData = player.getSignatureCardData()\n"
     "  signatureCardData = null unless gameSession.isChallenge() # %s no slot outside challenges\n" % MARK,
     "gameSetup: only create a signature card in challenges"),

    (PL,
     "    if (this._canShowSignatureCardNode && !this._signatureCardNode.getIsDisabled() && (currentCard != null || referenceCard != null)) {",
     "    // %s hide the slot node outside challenge mode\n"
     "    const isChallengeMode = SDK.GameSession.getInstance().isChallenge();\n"
     "    if (isChallengeMode && this._canShowSignatureCardNode && !this._signatureCardNode.getIsDisabled() && (currentCard != null || referenceCard != null)) {" % MARK,
     "PlayerLayer: only show the slot node in challenges"),

    (GL,
     "        if (!mySignatureCardNode.getIsDisabled()) {",
     "        // %s Bloodbound tooltip is challenge-only now\n"
     "        if (!mySignatureCardNode.getIsDisabled() && SDK.GameSession.getInstance().isChallenge()) {" % MARK,
     "game layout: Bloodbound tip only in challenges"),
]

def marker_line(repl, find):
    for ln in repl.split('\n'):
        if MARK in ln and ln.strip():
            return ln.strip()
    for ln in repl.split('\n'):
        if ln.strip() and ln not in find.split('\n'):
            return ln.strip()
    return None

# ------------------------------------------------------------------ verify --
if VERIFY:
    pending = 0
    print('  Status of the %d slot edits:' % len(EDITS))
    for f, find, repl, desc in EDITS:
        needle = marker_line(repl, find)
        done = bool(needle) and needle in load(f)
        if not done: pending += 1
        print('  %-8s %-52s %s' % ('OK' if done else 'MISSING', desc, f))
    print('\n  %s' % ('Slot is challenge-only. All edits applied.'
                      if not pending else '%d edit(s) still pending.' % pending))
    sys.exit(0 if not pending else 1)

# ------------------------------------------------------------------- apply --
print('  Signature slot -> challenge mode only:')
applied = touched = 0
for f, find, repl, desc in EDITS:
    txt = load(f)
    needle = marker_line(repl, find)
    if needle and needle in txt:
        print('  %-9s %s' % ('done', desc)); continue
    if find not in txt:
        print('  %-9s %s   <-- ANCHOR NOT FOUND, edit by hand' % ('SKIP', desc)); continue
    if not DRY:
        bak = f + '.bak.' + STAMP
        if not os.path.exists(bak):
            shutil.copyfile(f, bak); touched += 1
        open(f, 'w', encoding='utf-8').write(txt.replace(find, repl, 1))
    applied += 1
    print('  %-9s %-52s %s' % ('applied', desc, f))

print()
if DRY:
    print('  DRY RUN — %d edit(s) would be applied, nothing written.' % applied)
else:
    print('  %d edit(s) applied in %d file(s). Backups: *.bak.%s' % (applied, touched, STAMP))
    print('  Rebuild:  NODE_OPTIONS=--max-old-space-size=4096 gulp js')
PY

echo
if [ "$MODE" = "--dry-run" ]; then echo "${YEL}Preview only — nothing written.${RST}"; fi
exit 0
