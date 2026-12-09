#!/usr/bin/env bash
# ============================================================================
#  hide_bbs_ui_leaks.sh
#  Duelyst / OpenDuelyst — hide every remaining Bloodbound (signature) SPELL
#  visual/text OUTSIDE challenge mode + boss battles, after
#  restore_bbs_challenge_boss.sh put the generals' signatureCardData back.
#
#  WHY THIS EXISTS (4 leaks):
#    1. Collection/deck builder top-left BBS icon on generals —
#       app/ui/views/composite/card.js set _signatureSpriteData from the
#       restored reference signature card.
#    2. In-match ring+sprite on every general's mana area (ranked/casual too) —
#       app/view/nodes/cards/CardNode.js rendered it with no game-type gate.
#    3. General descriptions in cards.json are literally BBS text
#       ("Bloodbound Spell: ...") — visible in collection AND match tooltips.
#    4. Stale descriptions on cards your neutralise script already vanilla'd
#       (Geomancer, Grandmaster Variax, Cryptographer, Sanguinar,
#       Bloodbound Mentor) — text promised abilities the cards no longer have.
#
#  EDITS (all idempotent, all revertible):
#    A. app/ui/views/composite/card.js
#         stop assigning _signatureSpriteData (comment-out; braces untouched)
#    B. app/view/nodes/cards/CardNode.js
#         gate the general's signature ring on isChallenge() || isBossBattle()
#    C. app/localization/locales/en/cards.json
#         blank 18 general descriptions +5 stale neutralized-card descriptions
#         (validated with json.loads before writing; en only, by precedent)
#
#  KEPT AS-IS (not leaks):
#    - "Rise of the Bloodbound" CARD SET names (shop/achievements/codex)
#    - boss_battles.json texts (boss battles keep their BBS)
#    - Sarugi / Ghost Seraphim / Manaforger / Archon descriptions (already
#      rewritten by neutralise_bloodbound_synergy.sh, still accurate)
#    - SdkNode resource preload (no visual)
#
#  NOTE: these are CLIENT files + bundled localization -> after running,
#  do:  npm run build && docker compose restart api sp game worker
#  then hard-refresh the browser (Ctrl+Shift+R).
#
#  Run from the repo root:
#      bash hide_bbs_ui_leaks.sh --dry-run
#      bash hide_bbs_ui_leaks.sh
#      bash hide_bbs_ui_leaks.sh --verify
#      bash hide_bbs_ui_leaks.sh --revert
# ============================================================================
set -uo pipefail

MODE="${1:-}"
case "$MODE" in --dry-run|--revert|--verify|--help) ;; *) MODE="--apply";; esac

RED=$'\033[31m'; GRN=$'\033[32m'; YEL=$'\033[33m'; DIM=$'\033[2m'; RST=$'\033[0m'

if [ "$MODE" = "--help" ]; then
  sed -n '2,44p' "$0" | sed 's/^#  \{0,1\}//'
  exit 0
fi

python3 - "$MODE" <<'PY'
import sys, re, os, json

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
# A. composite/card.js — comment out the signature sprite assignment
#    (line-level comment keeps all braces intact; revert = uncomment)
# ---------------------------------------------------------------------------
COMPOSITE = "app/ui/views/composite/card.js"
C_OLD = "            this._signatureSpriteData = UtilsUI.getCocosSpriteData(signatureAnimResource.idle);"
C_NEW = ("            // [NO-BBS-UI] collection/deck views never show the general's Bloodbound slot icon\n"
         "            // [NO-BBS-UI] disabled: this._signatureSpriteData = UtilsUI.getCocosSpriteData(signatureAnimResource.idle);")
C_MARK = "// [NO-BBS-UI] disabled: this._signatureSpriteData"

# ---------------------------------------------------------------------------
# B. CardNode.js — gate the in-match general ring (the if is unique in file)
# ---------------------------------------------------------------------------
CARDNODE = "app/view/nodes/cards/CardNode.js"
N_OLD = "              if (referenceSignatureCard != null) {"
N_NEW = ("              // [NO-BBS-UI] show the Bloodbound ring only in challenges + boss battles\n"
         "              if (referenceSignatureCard != null && (SDK.GameSession.getInstance().isChallenge() || SDK.GameSession.getInstance().isBossBattle())) {")
N_MARK = "referenceSignatureCard != null && (SDK.GameSession.getInstance().isChallenge()"

BLOCK_EDITS = [
  (COMPOSITE, C_MARK, C_OLD, C_NEW),
  (CARDNODE,  N_MARK, N_OLD, N_NEW),
]

# ---------------------------------------------------------------------------
# C. cards.json — blank these keys (18 generals +5 stale neutralized cards)
# ---------------------------------------------------------------------------
CARDS_JSON = "app/localization/locales/en/cards.json"
BLANK_KEYS = [
  # 18 generals: their entire description IS the Bloodbound Spell text
  "faction_1_unit_argeon_desc", "faction_1_unit_ziran_desc", "faction_1_unit_brome_desc",
  "faction_2_unit_kaelos_desc", "faction_2_unit_reva_desc", "faction_2_unit_shidai_desc",
  "faction_3_unit_zirix_desc", "faction_3_unit_sajj_desc", "faction_3_unit_ciphyron_desc",
  "faction_4_unit_cassyva_desc", "faction_4_unit_lilithe_desc", "faction_4_unit_maehv_desc",
  "faction_5_unit_vaath_desc", "faction_5_unit_starhorn_desc", "faction_5_unit_ragnora_desc",
  "faction_6_unit_faie_desc", "faction_6_unit_kara_desc", "faction_6_unit_ilena_desc",
  # stale text: neutralise_bloodbound_synergy.sh removed these abilities
  "faction_2_unit_geomancer_desc", "faction_4_unit_grandmaster_variax_desc",
  "neutral_cryptographer_desc", "neutral_sanguinar_desc", "neutral_bloodbound_mentor_desc",
]

def blank_json_values(content):
    """Replace the value of each key with "". Returns (new_content, changed, missing)."""
    changed, missing = [], []
    for key in BLANK_KEYS:
        pat = re.compile(r'^([ \t]*"%s":")([^"]*)(")' % re.escape(key), re.M)
        m = pat.search(content)
        if not m:
            missing.append(key)
            continue
        if m.group(2) != "":
            content = pat.sub(r'\1\3', content, count=1)
            changed.append(key)
    return content, changed, missing

def json_ok(content):
    try:
        json.loads(content)
        return True
    except Exception as e:
        FAILURES.append("cards.json would be invalid JSON: %s" % e)
        return False

# ------------------------------ VERIFY -------------------------------------
if VERIFY:
    print("%sVerifying hide_bbs_ui_leaks.sh edits...%s" % (DIM, RST))
    c = load(COMPOSITE)
    if c is not None:
        ok = (C_MARK in c) and (C_OLD not in c)
        status(ok, "%s: signature sprite assignment disabled" % COMPOSITE)
        if not ok:
            FAILURES.append("%s: sprite assignment NOT disabled (run without --dry-run first)" % COMPOSITE)
    n = load(CARDNODE)
    if n is not None:
        ok = N_MARK in n
        status(ok, "%s: ring gated to challenges + boss battles" % CARDNODE)
        if not ok:
            FAILURES.append("%s: ring gate missing (run without --dry-run first)" % CARDNODE)
    j = load(CARDS_JSON)
    if j is not None:
        try:
            data = json.loads(j)
            bad = [k for k in BLANK_KEYS if data.get(k, "") != ""]
            ok = not bad
            status(ok, "%s: %d/%d target descriptions blank%s"
                   % (CARDS_JSON, len(BLANK_KEYS) - len(bad), len(BLANK_KEYS),
                      "" if not bad else " (not blank: %s)" % ", ".join(bad[:5])))
            if not ok:
                FAILURES.append("%s: %d description(s) still have text" % (CARDS_JSON, len(bad)))
        except Exception as e:
            status(False, "%s: JSON parse failed (%s)" % (CARDS_JSON, e))
            FAILURES.append("%s: JSON parse failed" % CARDS_JSON)
    if FAILURES:
        print("\n%sFAIL:%s" % (RED, RST))
        for f in FAILURES: print("  - " + f)
        sys.exit(1)
    print("\n%sAll checks passed.%s" % (GRN, RST))
    sys.exit(0)

# --------------------- APPLY / DRY-RUN / REVERT ----------------------------
cache, order = {}, []
def get(path):
    if path not in cache:
        c = load(path)
        if c is None: return None
        cache[path] = c
        order.append(path)
    return cache[path]

print("%s%s hide_bbs_ui_leaks.sh%s" % (DIM, mode, RST))

# block edits
for path, mark, old, new in BLOCK_EDITS:
    c = get(path)
    if c is None: continue
    if mark in c:
        if not REVERT:
            print("  %s %s" % ("already applied", DIM + os.path.basename(path) + RST))
        if REVERT:
            # revert: restore original line(s)
            orig = old if path == CARDNODE else old
            if new in c:
                if DRY:
                    print("  %s %s" % ("%swould revert%s" % (YEL, RST), DIM + os.path.basename(path) + RST))
                else:
                    cache[path] = c.replace(new, orig, 1)
                    print("  %s %s" % ("%sreverted%s" % (GRN, RST), DIM + os.path.basename(path) + RST))
            else:
                # marker present but full new block not found (hand-edited) -> restore via marker line
                lines = c.splitlines(keepends=True)
                out, did = [], False
                for ln in lines:
                    if not did and mark in ln:
                        # drop the marker comment line(s), keep/restore the payload line
                        if ln.strip().startswith("//"):
                            continue  # drop comment line
                        out.append(orig if orig.endswith("\n") else orig + "\n")
                        did = True
                        continue
                    out.append(ln)
                if did and not DRY:
                    cache[path] = "".join(out)
        continue
    if old not in c:
        FAILURES.append("%s: expected line not found:\n      %s" % (path, old.strip()[:110]))
        print("  %s✘%s %s: state not recognized" % (RED, RST, path))
        continue
    if REVERT:
        print("  nothing to revert %s" % (DIM + os.path.basename(path) + RST))
        continue
    if DRY:
        print("  %s %s" % ("%swould apply%s" % (YEL, RST), DIM + os.path.basename(path) + RST))
    else:
        cache[path] = c.replace(old, new, 1)
        print("  %s %s" % ("%sapplied%s" % (GRN, RST), DIM + os.path.basename(path) + RST))

# cards.json
j = get(CARDS_JSON)
if j is not None:
    if REVERT:
        print("  %s %s" % ("nothing to revert (blanked descriptions are final; restore from git if needed)",
                           DIM + os.path.basename(CARDS_JSON) + RST))
    else:
        new_j, changed, missing = blank_json_values(j)
        if missing:
            FAILURES.append("%s: keys not found: %s" % (CARDS_JSON, ", ".join(missing)))
            print("  %s✘%s %s" % (RED, RST, os.path.basename(CARDS_JSON)))
        elif not changed:
            print("  %s %s" % ("already applied", DIM + os.path.basename(CARDS_JSON) + RST))
        else:
            if not json_ok(new_j):
                print("  %s✘%s %s: JSON validation failed" % (RED, RST, os.path.basename(CARDS_JSON)))
            elif DRY:
                print("  %s %s" % ("%swould blank %d description(s)%s" % (YEL, len(changed), RST),
                                   DIM + os.path.basename(CARDS_JSON) + RST))
            else:
                cache[CARDS_JSON] = new_j
                print("  %s %s" % ("%sblanked %d description(s)%s" % (GRN, len(changed), RST),
                                   DIM + os.path.basename(CARDS_JSON) + RST))

# single write phase
if not DRY and not FAILURES:
    for path in order:
        if path in cache:
            save(path, cache[path])

if FAILURES:
    print("\n%sFAIL:%s" % (RED, RST))
    for f in FAILURES: print("  - " + f)
    sys.exit(1)

if DRY:
    print("\n%sDry run only — nothing written. Re-run without --dry-run to apply.%s" % (YEL, RST))
else:
    print("\n%sDone. Run --verify, then:%s" % (GRN, RST))
    print("  npm run build && docker compose restart api sp game worker%s" % RST)
    print("  (client files + bundled localization) then hard-refresh the browser.%s" % RST)
PY
