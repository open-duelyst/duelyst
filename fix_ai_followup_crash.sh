#!/usr/bin/env bash
# ============================================================================
#  fix_ai_followup_crash.sh
#  Duelyst / OpenDuelyst — fix the random match crash:
#
#      "Cannot read properties of undefined (reading 'setFollowupSourcePosition')"
#      (reported with an extra 's' as setFollowupsSourcePosition — that exact
#       name exists nowhere in the repo; the real method is singular)
#
#  ROOT CAUSE (server-side AI scoring, runs when the AI takes its turn —
#  i.e. right after you end your turn vs a bot/AI):
#
#    server/ai/scoring/intent/intent_followup.js
#    findBestFollowup() does:
#        const followupCard = allFollowupCards[followupIndex];
#        followupCard.setFollowupSourcePosition(...)   // <-- crashes when the
#    index was never generated (followup creation failed, or an intent
#    references a followupIndex beyond the generated list). Whether that
#    happens depends on which cards the AI is evaluating that turn — which
#    is why it looks random and only shows up at turn end.
#
#  A second latent bug in the same file: generateFollowupCards() recursed
#  even when followupCard failed to create (undefined) — a second crash
#  waiting to happen ('getGameSession' of undefined) plus index shifting.
#
#  EDITS (idempotent, revertible):
#    A. intent_followup.js — recurse only when the followup card was created
#    B. intent_followup.js — skip (continue) when allFollowupCards[index]
#       is missing instead of dereferencing undefined
#    C. docker-compose.override.yml — bind-mount intent_followup.js into
#       api/sp/game/worker. THIS IS REQUIRED: the file is baked into the
#       image (only server/ai/decks + matchmaker.coffee are mounted), so
#       without the mount the code fix never reaches the containers.
#       (Alternative to C: docker compose build sp game api worker && up -d)
#
#  Run from the repo root:
#      bash fix_ai_followup_crash.sh --dry-run
#      bash fix_ai_followup_crash.sh
#      bash fix_ai_followup_crash.sh --verify
#      bash fix_ai_followup_crash.sh --revert
#
#  After applying, NEW volume mounts require a container recreate:
#      docker compose up -d
#  (a plain `restart` does NOT pick up new mounts)
# ============================================================================
set -uo pipefail

MODE="${1:-}"
case "$MODE" in --dry-run|--revert|--verify|--help) ;; *) MODE="--apply";; esac

RED=$'\033[31m'; GRN=$'\033[32m'; YEL=$'\033[33m'; DIM=$'\033[2m'; RST=$'\033[0m'

if [ "$MODE" = "--help" ]; then
  sed -n '2,37p' "$0" | sed 's/^#  \{0,1\}//'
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
# A/B. intent_followup.js — two guards
# ---------------------------------------------------------------------------
INTENT = "server/ai/scoring/intent/intent_followup.js"

A_OLD = ("              followupCards.push(followupCard);\n"
         "            }\n"
         "\n"
         "            // recursive find followups for followup\n"
         "            followupCards = followupCards.concat(generateFollowupCards(followupCard));\n")
A_NEW = ("              followupCards.push(followupCard);\n"
         "\n"
         "              // recursive find followups for followup [AI-FOLLOWUP-FIX] only if the card was created\n"
         "              followupCards = followupCards.concat(generateFollowupCards(followupCard));\n"
         "            }\n")
A_MARK = "[AI-FOLLOWUP-FIX] only if the card was created"

B_OLD = ("    const followupIndex = followupIntent.followupIndex != null ? followupIntent.followupIndex : i;\n"
         "    const followupCard = allFollowupCards[followupIndex];\n"
         "\n"
         "    // update followup source position\n"
         "    followupCard.setFollowupSourcePosition(followupSourcePosition);\n")
B_NEW = ("    const followupIndex = followupIntent.followupIndex != null ? followupIntent.followupIndex : i;\n"
         "    const followupCard = allFollowupCards[followupIndex];\n"
         "    // [AI-FOLLOWUP-FIX] skip intents that reference a followup index that was never generated\n"
         "    if (followupCard == null) { continue; }\n"
         "\n"
         "    // update followup source position\n"
         "    followupCard.setFollowupSourcePosition(followupSourcePosition);\n")
B_MARK = "if (followupCard == null) { continue; }"

BLOCK_EDITS = [
  (INTENT, A_MARK, A_OLD, A_NEW),
  (INTENT, B_MARK, B_OLD, B_NEW),
]

# ---------------------------------------------------------------------------
# C. docker-compose.override.yml — bind-mount the file into all AI-capable
#    services (the file is baked into the image; mounts make the fix live)
# ---------------------------------------------------------------------------
COMPOSE = "docker-compose.override.yml"
MOUNT_LINE = "      - ./server/ai/scoring/intent/intent_followup.js:/duelyst/server/ai/scoring/intent/intent_followup.js"
MOUNT_KEY = "server/ai/scoring/intent/intent_followup.js"
TARGET_SERVICES = ["api", "sp", "game", "worker"]

def compose_segments(lines):
    hdr = re.compile(r'^  ([A-Za-z][\w-]*):\s*$')
    segs = []
    for i, l in enumerate(lines):
        m = hdr.match(l)
        if m:
            segs.append([m.group(1), i, None])
    for k, seg in enumerate(segs):
        seg[2] = segs[k + 1][1] if k + 1 < len(segs) else len(lines)
    return segs

def compose_apply(content):
    """Insert MOUNT_LINE as the last volume entry of each target service."""
    lines = content.splitlines(keepends=True)
    segs = compose_segments(lines)
    found = {s[0] for s in segs}
    missing = [s for s in TARGET_SERVICES if s not in found]
    if missing:
        FAILURES.append("%s: services not found: %s" % (COMPOSE, ", ".join(missing)))
        return content, []
    added = []
    for name, s, e in reversed(segs):          # bottom-up keeps indices valid
        if name not in TARGET_SERVICES:
            continue
        block = lines[s:e]
        if any(MOUNT_KEY in l for l in block):
            continue
        last = None
        for j in range(s, e):
            if lines[j].startswith("      - "):
                last = j
        if last is None:
            FAILURES.append("%s: service '%s' has no volume list" % (COMPOSE, name))
            continue
        lines.insert(last + 1, MOUNT_LINE + "\n")
        added.append(name)
    return "".join(lines), added

def compose_remove(content):
    lines = content.splitlines(keepends=True)
    kept = [l for l in lines if not (l.startswith("      - ") and MOUNT_KEY in l)]
    removed = len(lines) - len(kept)
    return "".join(kept), removed

def compose_verify(content):
    lines = content.splitlines(keepends=True)
    segs = compose_segments(lines)
    ok, detail = True, []
    for name in TARGET_SERVICES:
        seg = next((x for x in segs if x[0] == name), None)
        if seg is None:
            ok = False; detail.append("%s: service missing" % name); continue
        has = any(MOUNT_KEY in l for l in lines[seg[1]:seg[2]])
        if not has:
            ok = False; detail.append("%s: mount missing" % name)
    return ok, detail

# ------------------------------ VERIFY -------------------------------------
if VERIFY:
    print("%sVerifying fix_ai_followup_crash.sh edits...%s" % (DIM, RST))
    c = load(INTENT)
    if c is not None:
        ok = A_MARK in c and B_MARK in c
        status(ok, "%s: both guards present%s" % (INTENT, "" if ok else
               " (A: %s, B: %s)" % ("yes" if A_MARK in c else "NO", "yes" if B_MARK in c else "NO")))
        if not ok:
            FAILURES.append("%s: guard(s) missing (run without --dry-run first)" % INTENT)
    j = load(COMPOSE)
    if j is not None:
        ok, detail = compose_verify(j)
        status(ok, "%s: bind-mount present in %s" % (COMPOSE, ", ".join(TARGET_SERVICES)))
        if not ok:
            FAILURES.append("%s: %s" % (COMPOSE, "; ".join(detail)))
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

print("%s%s fix_ai_followup_crash.sh%s" % (DIM, mode, RST))

# block edits (A + B, same file — cache keeps them sequential)
for path, mark, old, new in BLOCK_EDITS:
    c = get(path)
    if c is None: continue
    if mark in c:
        if not REVERT:
            print("  %s %s" % ("already applied", DIM + os.path.basename(path) + RST))
        else:
            if new in c:
                if DRY:
                    print("  %s %s" % ("%swould revert%s" % (YEL, RST), DIM + os.path.basename(path) + RST))
                else:
                    cache[path] = c.replace(new, old, 1)
                    print("  %s %s" % ("%sreverted%s" % (GRN, RST), DIM + os.path.basename(path) + RST))
            else:
                FAILURES.append("%s: marker found but edited block not recognized (hand-edited?)" % path)
        continue
    if old not in c:
        FAILURES.append("%s: expected block not found:\n      %s" % (path, old.strip().splitlines()[0][:110]))
        print("  %s✘%s %s: state not recognized" % (RED, RST, path))
        continue
    if REVERT:
        print("  %s %s" % ("nothing to revert", DIM + os.path.basename(path) + RST))
        continue
    if DRY:
        print("  %s %s" % ("%swould apply%s" % (YEL, RST), DIM + os.path.basename(path) + RST))
    else:
        cache[path] = c.replace(old, new, 1)
        print("  %s %s" % ("%sapplied%s" % (GRN, RST), DIM + os.path.basename(path) + RST))

# compose mount (C)
j = get(COMPOSE)
if j is not None:
    if REVERT:
        if MOUNT_KEY in j:
            if DRY:
                print("  %s %s" % ("%swould remove bind-mount%s" % (YEL, RST), DIM + os.path.basename(COMPOSE) + RST))
            else:
                new_j, removed = compose_remove(j)
                cache[COMPOSE] = new_j
                print("  %s %s" % ("%sremoved %d mount line(s)%s" % (GRN, removed, RST),
                                   DIM + os.path.basename(COMPOSE) + RST))
        else:
            print("  %s %s" % ("nothing to revert", DIM + os.path.basename(COMPOSE) + RST))
    else:
        if MOUNT_KEY in j:
            print("  %s %s" % ("already applied", DIM + os.path.basename(COMPOSE) + RST))
        else:
            new_j, added = compose_apply(j)
            if FAILURES:
                print("  %s✘%s %s" % (RED, RST, os.path.basename(COMPOSE)))
            elif not added:
                print("  %s %s" % ("already applied", DIM + os.path.basename(COMPOSE) + RST))
            elif DRY:
                print("  %s %s" % ("%swould add mount to: %s%s" % (YEL, ", ".join(added), RST),
                                   DIM + os.path.basename(COMPOSE) + RST))
            else:
                cache[COMPOSE] = new_j
                print("  %s %s" % ("%smount added to: %s%s" % (GRN, ", ".join(added), RST),
                                   DIM + os.path.basename(COMPOSE) + RST))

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
    print("  docker compose up -d%s" % RST)
    print("  (new volume mounts need a RECREATE — plain restart won't pick them up)%s" % RST)
PY
