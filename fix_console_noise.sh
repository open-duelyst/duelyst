
#!/usr/bin/env bash
# ============================================================================
#  fix_console_noise.sh
#  Duelyst / OpenDuelyst — silence the favicon console errors:
#
#    Mixed Content: ... requested an insecure favicon 'http://duelyst.com/favicon.ico'
#    Mixed Content: ... requested an insecure favicon 'http://duelyst.com/favicon.gif'
#    Failed to load resource: the server responded with a status of 502
#
#  ROOT CAUSE:
#   - The served page still carries OLD favicon links pointing at the
#     long-dead duelyst.com domain over plain http (your dist/src/index.html
#     is stale or browser-cached — current app/index.hbs uses
#     {{window.location.origin}}, which renders to a same-origin path).
#   - duelyst.com no longer serves anything useful: http is blocked as
#     mixed content, and the browser's https attempt is what comes back 502.
#   - Even a fresh build is noisy: {{window.location.origin}}/favicon.gif
#     renders to /favicon.gif, but favicon.gif does not EXIST anywhere in
#     the repo (only favicon.ico is copied by gulp rsx:copy:web) -> 404.
#
#  EDITS (all idempotent, revertible):
#    1. app/index.hbs                        -> /favicon.ico (both links)
#    2. app/index.register.hbs               -> /favicon.ico (both links)
#    3. server/templates/replay.hbs          -> /favicon.ico (both links)
#    4. server/templates/partials/header.hbs -> /favicon.ico (kills the only
#       literal http://duelyst.com/favicon.* strings left in the repo)
#    5. docker-compose.override.yml          -> bind-mount ./server/templates
#       into api (server templates are baked into the image; without the
#       mount, edits 3-4 never reach the container)
#
#  Run from the repo root:
#      bash fix_console_noise.sh --dry-run
#      bash fix_console_noise.sh
#      bash fix_console_noise.sh --verify
#      bash fix_console_noise.sh --revert
#
#  After applying:
#      npx gulp html html:register rsx:copy:web   # regenerate the two built
#                                                 # pages + copy favicon.ico
#                                                 # (or just: npm run build)
#      docker compose up -d                       # recreate api (new mount)
#      then hard-refresh the browser (Ctrl+Shift+R)
#
#  Quick check of what your server is actually serving:
#      grep -o 'favicon[^>]*' dist/src/index.html
# ============================================================================
set -uo pipefail

MODE="${1:-}"
case "$MODE" in --dry-run|--revert|--verify|--help) ;; *) MODE="--apply";; esac

RED=$'\033[31m'; GRN=$'\033[32m'; YEL=$'\033[33m'; DIM=$'\033[2m'; RST=$'\033[0m'

if [ "$MODE" = "--help" ]; then
  sed -n '2,42p' "$0" | sed 's/^#  \{0,1\}//'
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

MARK = 'href="/favicon.ico"'
BAD = ('duelyst.com/favicon', 'window.location.origin}}/favicon')

# (path, old, new) — old/new are full two-line blocks, byte-exact
BLOCK_EDITS = [
  ("app/index.hbs",
   '    <link rel="icon" type="image/gif" href="{{window.location.origin}}/favicon.gif">\n'
   '    <link rel="shortcut icon" href="{{window.location.origin}}/favicon.ico">\n',
   '    <link rel="icon" href="/favicon.ico">\n'
   '    <link rel="shortcut icon" href="/favicon.ico">\n'),
  ("app/index.register.hbs",
   '        <link rel="icon" type="image/gif" href="{{window.location.origin}}/favicon.gif">\n'
   '        <link rel="shortcut icon" href="{{window.location.origin}}/favicon.ico">\n',
   '        <link rel="icon" href="/favicon.ico">\n'
   '        <link rel="shortcut icon" href="/favicon.ico">\n'),
  ("server/templates/replay.hbs",
   '\t<link rel="icon" type="image/gif" href="{{window.location.origin}}/favicon.gif">\n'
   '\t<link rel="shortcut icon" href="{{window.location.origin}}/favicon.ico">\n',
   '\t<link rel="icon" href="/favicon.ico">\n'
   '\t<link rel="shortcut icon" href="/favicon.ico">\n'),
  ("server/templates/partials/header.hbs",
   '<link rel="icon" type="image/gif" href="http://duelyst.com/favicon.gif">\n'
   '<link rel="shortcut icon" href="http://duelyst.com/favicon.ico" />\n',
   '<link rel="icon" href="/favicon.ico">\n'
   '<link rel="shortcut icon" href="/favicon.ico">\n'),
]

# bind-mount server templates into api (server-side pages are runtime-rendered)
COMPOSE = "docker-compose.override.yml"
MOUNT_LINE = "      - ./server/templates:/duelyst/server/templates"
MOUNT_KEY = "./server/templates:"
TARGET_SERVICES = ["api"]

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
    lines = content.splitlines(keepends=True)
    segs = compose_segments(lines)
    found = {s[0] for s in segs}
    missing = [s for s in TARGET_SERVICES if s not in found]
    if missing:
        FAILURES.append("%s: services not found: %s" % (COMPOSE, ", ".join(missing)))
        return content, []
    added = []
    for name, s, e in reversed(segs):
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
    return "".join(kept), len(lines) - len(kept)

# ------------------------------ VERIFY -------------------------------------
if VERIFY:
    print("%sVerifying fix_console_noise.sh edits...%s" % (DIM, RST))
    for path, old, new in BLOCK_EDITS:
        c = load(path)
        if c is None: continue
        ok = (MARK in c) and not any(b in c for b in BAD)
        status(ok, "%s: favicon -> /favicon.ico" % path)
        if not ok:
            FAILURES.append("%s: edit not applied (or old links still present)" % path)
    j = load(COMPOSE)
    if j is not None:
        ok = MOUNT_KEY in j
        status(ok, "%s: server/templates mounted into api" % COMPOSE)
        if not ok:
            FAILURES.append("%s: bind-mount missing (run without --dry-run first)" % COMPOSE)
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

print("%s%s fix_console_noise.sh%s" % (DIM, mode, RST))

for path, old, new in BLOCK_EDITS:
    c = get(path)
    if c is None: continue
    if MARK in c and not any(b in c for b in BAD):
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

# compose mount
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
    print("  npx gulp html html:register rsx:copy:web%s" % RST)
    print("  docker compose up -d   # recreate api so the templates mount applies%s" % RST)
    print("  then hard-refresh the browser (Ctrl+Shift+R).%s" % RST)
PY
