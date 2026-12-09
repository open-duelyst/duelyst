#!/usr/bin/env bash
# ============================================================================
#  restore_bbs_challenge_boss.sh
#  Duelyst / OpenDuelyst — make the Bloodbound (signature) spell work AGAIN in
#  challenge mode + boss battles, while staying fully removed from normal games.
#
#  WHY THIS EXISTS
#    convert_bloodbound_spells.sh part B nulled signatureCardData on all 18
#    core generals. gameSetup reads player.getSignatureCardData() -> null, so
#    the [NO-BBS] isChallenge() guard passed but there was nothing to create:
#    challenges lost their BBS too (the "challenges re-inject at runtime"
#    claim in remove_signature_slot.sh's header is false — no such code exists).
#    Additionally, remove_signature_slot.sh wrote the activation guard BACKWARDS
#    (`if !@isChallenge()` = activate only OUTSIDE challenges), and the two UI
#    gates (PlayerLayer, game.js tooltip) only know about isChallenge().
#
#  EDITS (all idempotent, all revertible):
#    1. app/sdk/cards/factory/core/faction1..6.coffee
#         restore card.signatureCardData = {id: Cards.Spell.X} on 18 generals
#         (source data for challenges/bosses; normal games never read it —
#          gameSetup's guard nulls the slot outside challenge/boss modes)
#    2. app/sdk/gameSetup.coffee
#         slot created only in challenges + boss battles
#    3. app/sdk/gameSession.coffee  (cooldown fn)
#         cooldown only relevant in challenges + boss battles
#    4. app/sdk/gameSession.coffee  (turn-start activation)  <-- FIXES THE
#         INVERSION: now `(@isChallenge() or @isBossBattle()) and ...`
#    5. app/view/layers/game/PlayerLayer.js
#         slot node hidden outside challenges + boss battles
#    6. app/ui/views/layouts/game.js
#         new-player Bloodbound tooltip only in challenges + boss battles
#
#  NET BEHAVIOR AFTER RUNNING:
#    ranked / casual / friendly / gauntlet / rift / sandbox -> NO BBS (kept)
#    solo challenges (incl. tutorial, the 5 OTK puzzles, daily/remote) -> BBS works
#    boss battles -> BBS works (slot + UI + AI; fixes the flag-but-no-card bug)
#
#  NOTES:
#    - Supersedes patch_boss_signatures.sh (safe to run in either order; this
#      script detects its output and skips those edits).
#    - Do NOT re-run convert_bloodbound_spells.sh afterwards — its part B would
#      re-null the generals and break challenges again.
#    - Run AFTER convert_bloodbound_spells.sh + remove_signature_slot.sh.
#
#  Run from the repo root:
#      bash restore_bbs_challenge_boss.sh --dry-run
#      bash restore_bbs_challenge_boss.sh
#      bash restore_bbs_challenge_boss.sh --verify
#      bash restore_bbs_challenge_boss.sh --revert
# ============================================================================
set -uo pipefail

MODE="${1:-}"
case "$MODE" in --dry-run|--revert|--verify|--help) ;; *) MODE="--apply";; esac

RED=$'\033[31m'; GRN=$'\033[32m'; YEL=$'\033[33m'; DIM=$'\033[2m'; RST=$'\033[0m'

if [ "$MODE" = "--help" ]; then
  sed -n '2,45p' "$0" | sed 's/^#  \{0,1\}//'
  exit 0
fi

python3 - "$MODE" <<'PY'
import sys, re, os

mode = sys.argv[1]
DRY, REVERT, VERIFY = mode == '--dry-run', mode == '--revert', mode == '--verify'
RED, GRN, YEL, DIM, RST = '\033[31m', '\033[32m', '\033[33m', '\033[2m', '\033[0m'

FAILURES = []

def load(path):
    if not os.path.isfile(path):
        FAILURES.append("missing file: %s (run from the repo root)" % path)
        return None
    with open(path, encoding='utf-8') as f:
        return f.read()

def save(path, content):
    with open(path, 'w', encoding='utf-8') as f:
        f.write(content)

def status(ok, msg):
    print(("  %s✔%s " % (GRN, RST)) + msg if ok else ("  %s✘%s " % (RED, RST)) + msg)

# ---------------------------------------------------------------------------
# Line/block edits: (file, marker, old_block, new_block, patch_boss_variant)
# marker  = substring proving "already applied" (either variant)
# variant = output of the old patch_boss_signatures.sh, for detect/revert
# ---------------------------------------------------------------------------
EDITS = [
  ("app/sdk/gameSetup.coffee",
   "gameSession.isChallenge() or gameSession.isBossBattle()",
   "  signatureCardData = null unless gameSession.isChallenge() # [NO-BBS] no slot outside challenges\n",
   "  signatureCardData = null unless gameSession.isChallenge() or gameSession.isBossBattle() # [NO-BBS] slot only in challenges + boss battles\n",
   "  signatureCardData = null unless gameSession.isChallenge() or gameSession.isBossBattle() # [NO-BBS-BOSS] slot only in challenges + boss battles\n"),

  ("app/sdk/gameSession.coffee",
   "return 0 unless @isChallenge() or @isBossBattle()",
   "    return 0 unless @isChallenge() # [NO-BBS] no cooldown outside challenges\n",
   "    return 0 unless @isChallenge() or @isBossBattle() # [NO-BBS] cooldown only in challenges + boss battles\n",
   "    return 0 unless @isChallenge() or @isBossBattle() # [NO-BBS-BOSS] cooldown only relevant here\n"),

  ("app/sdk/gameSession.coffee",
   "(@isChallenge() or @isBossBattle()) and !currentPlayer",
   "              # [NO-BBS] no signature card activation outside challenge mode\n"
   "              if !@isChallenge() and !currentPlayer.getIsSignatureCardActive() and @_getNumberOfTurnsUntilPlayerActivatesSignatureCard(currentPlayer) <= 0\n",
   "              # [NO-BBS] auto-activate signature card only in challenges + boss battles\n"
   "              if (@isChallenge() or @isBossBattle()) and !currentPlayer.getIsSignatureCardActive() and @_getNumberOfTurnsUntilPlayerActivatesSignatureCard(currentPlayer) <= 0\n",
   # patch_boss_signatures.sh only rewrote the if-line, not the comment:
   "              # [NO-BBS] no signature card activation outside challenge mode\n"
   "              if (@isChallenge() or @isBossBattle()) and !currentPlayer.getIsSignatureCardActive() and @_getNumberOfTurnsUntilPlayerActivatesSignatureCard(currentPlayer) <= 0\n"),

  ("app/view/layers/game/PlayerLayer.js",
   "isChallenge() && !SDK.GameSession.getInstance().isBossBattle()",
   "    // [NO-BBS-UI] hide the slot node outside challenge mode (and never touch it there)\n"
   "    if (!SDK.GameSession.getInstance().isChallenge()) {\n"
   "      this._signatureCardNode.setVisible(false);\n"
   "      return;\n"
   "    }\n",
   "    // [NO-BBS-UI] hide the slot node outside challenges + boss battles (and never touch it there)\n"
   "    if (!SDK.GameSession.getInstance().isChallenge() && !SDK.GameSession.getInstance().isBossBattle()) {\n"
   "      this._signatureCardNode.setVisible(false);\n"
   "      return;\n"
   "    }\n",
   None),

  ("app/ui/views/layouts/game.js",
   "isChallenge() || SDK.GameSession.getInstance().isBossBattle()",
   "        // [NO-BBS] Bloodbound tooltip is challenge-only now\n"
   "        if (!mySignatureCardNode.getIsDisabled() && SDK.GameSession.getInstance().isChallenge()) {\n",
   "        // [NO-BBS] Bloodbound tooltip is challenge/boss-only now\n"
   "        if (!mySignatureCardNode.getIsDisabled() && (SDK.GameSession.getInstance().isChallenge() || SDK.GameSession.getInstance().isBossBattle())) {\n",
   None),
]

FACTORY_FILES = [
  "app/sdk/cards/factory/core/faction%d.coffee" % i for i in range(1, 7)
]
NULL_RE  = re.compile(r'^(      card\.signatureCardData = )null( # \[BBS-NORMAL\] bloodbound slot removed \(was (\w+)\))$', re.M)
REST_RE  = re.compile(r'^(      card\.signatureCardData = )\{id: Cards\.Spell\.(\w+)\}( # \[BBS-RESTORE\][^\n]*)$', re.M)
def restore_line(m):
    return "%s{id: Cards.Spell.%s} # [BBS-RESTORE] restored for challenges + boss battles (was %s)" % (m.group(1), m.group(3), m.group(3))
def null_line(m):
    return "%snull # [BBS-NORMAL] bloodbound slot removed (was %s)" % (m.group(1), m.group(2))

# --------------------------- dependency checks ----------------------------
gs = load("app/sdk/gameSetup.coffee")
if gs is not None:
    if "[NO-BBS] no slot outside challenges" not in gs and "gameSession.isChallenge() or gameSession.isBossBattle()" not in gs:
        FAILURES.append("remove_signature_slot.sh has not run (gameSetup guard missing)")
core0 = load(FACTORY_FILES[0])
if core0 is not None:
    if "[BBS-NORMAL]" not in core0 and "[BBS-RESTORE]" not in core0 and "card.signatureCardData = {id:" not in core0:
        FAILURES.append("convert_bloodbound_spells.sh has not run (no [BBS-NORMAL] markers in core)")
if FAILURES and not VERIFY:
    print("%sFAIL:%s" % (RED, RST))
    for f in FAILURES: print("  - " + f)
    sys.exit(1)

# -------------------------------- VERIFY ----------------------------------
if VERIFY:
    print("%sVerifying restore_bbs_challenge_boss.sh edits...%s" % (DIM, RST))
    for path, marker, old, new, _ in EDITS:
        c = load(path)
        if c is None: continue
        status(marker in c, "%s: %s" % (path, new.strip().splitlines()[0][:88]))
    total_restored, total_left = 0, 0
    for path in FACTORY_FILES:
        c = load(path)
        if c is None: continue
        total_restored += len(REST_RE.findall(c))
        total_left += len(NULL_RE.findall(c))
    ok = (total_restored == 18 and total_left == 0)
    status(ok, "core generals restored: %d/18, remaining null'd: %d (want 18/0)" % (total_restored, total_left))
    if FAILURES:
        print("\n%sFAIL:%s" % (RED, RST))
        for f in FAILURES: print("  - " + f)
        sys.exit(1)
    print("\n%sAll checks passed.%s" % (GRN, RST))
    sys.exit(0)

# ------------------------- APPLY / DRY-RUN / REVERT ------------------------
def apply_block(content, path, marker, old, new, variant):
    if marker in content:
        return content, "already applied"
    if new in content:
        return content, "already applied"
    if old in content:
        if DRY:
            return content, "%swould apply%s" % (YEL, RST)
        return content.replace(old, new, 1), "%sapplied%s" % (GRN, RST)
    if variant and variant in content:
        # applied by the old patch_boss_signatures.sh — leave as-is
        return content, "already applied (patch_boss form)"
    return content, None  # unexpected state -> caller reports

def revert_block(content, marker, old, new, variant):
    hits = 0
    if new in content:
        if not DRY: content = content.replace(new, old, 1)
        hits += 1
    if variant and variant in content:
        if not DRY: content = content.replace(variant, old, 1)
        hits += 1
    if hits == 0:
        return content, "nothing to revert" if old in content else None
    return content, ("%sreverted%s" % (GRN, RST)) if not DRY else "%swould revert%s" % (YEL, RST)

cache = {}
order = []
for path, marker, old, new, variant in EDITS:
    if path not in cache:
        c = load(path)
        if c is None: continue
        cache[path] = c
        order.append(path)

print("%s%s restore_bbs_challenge_boss.sh%s" % (DIM, mode, RST))
errors = 0
for path, marker, old, new, variant in EDITS:
    if path not in cache: continue
    if REVERT:
        cache[path], res = revert_block(cache[path], marker, old, new, variant)
    else:
        cache[path], res = apply_block(cache[path], path, marker, old, new, variant)
    if res is None:
        errors += 1
        FAILURES.append("%s: expected line not found:\n      %s" % (path, old.strip().splitlines()[0][:100]))
        print("  %s✘%s %s: state not recognized" % (RED, RST, path))
    else:
        print("  %s %s" % (res, DIM + os.path.basename(path) + RST))

# factories (restore / null-out depending on mode) — mutate cache only;
# nothing is written to disk until every edit has succeeded.
for path in FACTORY_FILES:
    c = load(path)
    if c is None: continue
    n_null = len(NULL_RE.findall(c))
    n_rest = len(REST_RE.findall(c))
    if REVERT:
        c2, n = REST_RE.subn(null_line, c)
        res = ("%sreverted %d general(s)%s" % (GRN, n, RST)) if n else "nothing to revert"
        if DRY: res = ("%swould revert %d general(s)%s" % (YEL, n, RST)) if n else "nothing to revert"
        if not DRY: cache[path] = c2
    else:
        if n_null == 0:
            res = "already applied" if n_rest == 3 else ("nothing to do" if n_rest == 0 else "PARTIAL (%d/3)" % n_rest)
            if n_rest not in (0, 3):
                errors += 1
                FAILURES.append("%s: partial state (%d restored, %d null'd)" % (path, n_rest, n_null))
        else:
            c2, n = NULL_RE.subn(restore_line, c)
            res = ("%swould restore %d general(s)%s" % (YEL, n, RST)) if DRY else ("%sapplied %d general(s)%s" % (GRN, n, RST))
            if not DRY: cache[path] = c2
            if n != n_null:
                errors += 1
                FAILURES.append("%s: expected %d replacements, made %d" % (path, n_null, n))
    if path not in order:
        order.append(path)
    print("  %s %s" % (res, DIM + os.path.basename(path) + RST))

# single write phase — only reached when every edit succeeded
if not DRY and not FAILURES:
    for path in order:
        if path in cache:
            save(path, cache[path])

if FAILURES:
    print("\n%sFAIL:%s" % (RED, RST))
    for f in FAILURES: print("  - " + f)
    if not DRY:
        print("%sNo partial writes were kept for failed edits; re-run after fixing.%s" % (DIM, RST))
    sys.exit(1)

if DRY:
    print("\n%sDry run only — nothing written. Re-run without --dry-run to apply.%s" % (YEL, RST))
elif REVERT:
    print("\n%sReverted to the pre-fix state (note: --verify checks the APPLIED%s" % (GRN, RST))
    print("  state, so it will report missing edits now — that is expected).%s" % RST)
else:
    print("\n%sDone. Run --verify, then test: a ranked game (no BBS),%s" % (GRN, RST))
    print("  BeginnerAbyssianChallenge2 (BBS works), any boss battle (BBS works).%s" % RST)
PY
