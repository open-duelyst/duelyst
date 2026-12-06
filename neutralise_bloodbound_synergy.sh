#!/usr/bin/env bash
# ============================================================================
#  neutralise_bloodbound_synergy.sh
#  Duelyst 2 / OpenDuelyst — remove EVERY effect that synergises with the
#  Bloodbound (signature) spell, plus the now-dead "non-Bloodbound" riders.
#  The affected cards stay in the game as plain vanilla bodies; new abilities
#  can be added to them later.
#
#  Run from the repo root:
#      bash neutralise_bloodbound_synergy.sh --dry-run
#      bash neutralise_bloodbound_synergy.sh
#      bash neutralise_bloodbound_synergy.sh --verify
#      bash neutralise_bloodbound_synergy.sh --revert
#
#  SURGICAL (the whole effect is Bloodbound, so the card becomes vanilla):
#    1 Neutral    Bloodbound Mentor    draw your Bloodbound Spell
#    2 Songhai    Geomancer            Bloodbound becomes Phoenix Fire
#    3 Vanar      Cloudcaller          Bloodbound refreshes + becomes Waterball
#    4 Neutral    Cryptographer        refresh your Bloodbound Spell
#    5 Vetruvian  Fifth Canopic        enemy General can't cast their Bloodbound
#    6 Lyonar     Sunbreaker           (Forcefield +) Bloodbound becomes Tempest
#    7 Abyssian   Sanguinar            your Bloodbound Spell costs 0
#    8 Abyssian   Grandmaster Variax   Opening Gambit: Bloodbound becomes a token
#
#  PARTIAL (only the Bloodbound part is dropped, the card keeps its real text):
#    9  Songhai    Second Sword Sarugi  "your spells cost 2 less"  (kept)
#   10  Vanar      Ghost Seraphim       "first spell each turn costs 5 less" (kept)
#   11  Neutral    Manaforger           "first non-Bloodbound spell costs 1 less"
#                                       -> now: first spell each turn costs 1 less
#   12  Neutral    Archon Spellbinder   "opponent's non-Bloodbound spells cost 1
#                                       more" -> now: opponent's spells cost 1 more
#
#  Untouched on purpose: the 18 general strings ("Bloodbound Spell: ..."),
#  Meltdown / Riddle / Penny Arcade (identical mechanics, no Bloodbound input)
#  and the boss-only ModifierCannotCastBBS.
# ============================================================================
set -uo pipefail

MODE="${1:-}"
case "$MODE" in --dry-run|--revert|--verify) ;; *) MODE="--apply";; esac

RED=$'\033[31m'; GRN=$'\033[32m'; YEL=$'\033[33m'; DIM=$'\033[2m'; RST=$'\033[0m'
MARK="[NO-BBS-SYNERGY]"
LOCALE="app/localization/locales/en/cards.json"

if [ ! -d app/sdk/cards/factory ]; then
  echo "${RED}Run this from the repo root — app/sdk/cards/factory not found.${RST}"; exit 1
fi

python3 - "$MODE" "$MARK" "$LOCALE" <<'PY'
import os, re, sys, glob, shutil, time

mode, MARK, LOCALE = sys.argv[1], sys.argv[2], sys.argv[3]
DRY, REVERT, VERIFY = (mode == '--dry-run'), (mode == '--revert'), (mode == '--verify')
STAMP = time.strftime('%Y%m%d%H%M%S')
LOCALE_OK = os.path.exists(LOCALE)

# key -> (file, name, locale key of the description, expectation)
SURGICAL = [
    ('Cards.Neutral.FidgetSpinner', 'app/sdk/cards/factory/wartech/neutral.coffee',      'Bloodbound Mentor', 'neutral_bloodbound_mentor_desc'),
    ('Cards.Faction2.Geomancer',    'app/sdk/cards/factory/bloodstorm/faction2.coffee',  'Geomancer',         'faction_2_unit_geomancer_desc'),
    ('Cards.Faction6.Snowballer',   'app/sdk/cards/factory/coreshatter/faction6.coffee', 'Cloudcaller',       None),
    ('Cards.Neutral.Cryptographer', 'app/sdk/cards/factory/bloodstorm/neutral.coffee',   'Cryptographer',     'neutral_cryptographer_desc'),
    ('Cards.Faction3.CoughingGus',  'app/sdk/cards/factory/coreshatter/faction3.coffee', 'Fifth Canopic',     None),
    ('Cards.Neutral.Sanguinar',     'app/sdk/cards/factory/bloodstorm/neutral.coffee',   'Sanguinar',         'neutral_sanguinar_desc'),
    ('Cards.Faction4.GrandmasterVariax', 'app/sdk/cards/factory/bloodstorm/faction4.coffee', 'Grandmaster Variax', 'faction_4_unit_grandmaster_variax_desc'),
]
PARTIAL = [
    ('Cards.Faction1.Sunbreaker',        'app/sdk/cards/factory/bloodstorm/faction1.coffee', 'Sunbreaker',          'tempest'),
    ('Cards.Faction2.SecondSwordSarugi', 'app/sdk/cards/factory/wartech/faction2.coffee',   'Second Sword Sarugi', 'auraIncludeSignatureCards'),
    ('Cards.Faction6.GhostSeraphim',     'app/sdk/cards/factory/unity/faction6.coffee',     'Ghost Seraphim',      'auraIncludeSignatureCards'),
]
RIDERS = [
    ('faction_1_unit_sunbreaker_desc', 'Forcefield. Your Bloodbound Spell is Tempest.', 'Forcefield.'),
    ('neutral_manaforger_desc', 'The first non-Bloodbound spell you cast each turn costs 1 less.',
                                'The first spell you cast each turn costs 1 less.'),
    ('neutral_archon_spellbinder_desc', "Your opponent's non-Bloodbound spells cost 1 more to cast.",
                                        "Your opponent's spells cost 1 more to cast."),
]

ALL_FILES = sorted({f for _, f, _, _ in SURGICAL} | {f for _, f, _, _ in PARTIAL}
                   | ({LOCALE} if LOCALE_OK else set()))
for f in ALL_FILES:
    if not os.path.exists(f):
        print('  !! missing %s' % f); sys.exit(2)

def span_of(text, key):
    m = re.search(r'^    if \(identifier == %s\)\r?\n' % re.escape(key), text, re.M)
    if not m: return None
    nxt = re.search(r'^    if \(identifier == ', text[m.end():], re.M)
    return (m.start(), m.end() + nxt.start() if nxt else len(text))

def is_done(text, key):
    sp = span_of(text, key)
    return bool(sp) and MARK in text[sp[0]:sp[1]]

# ------------------------------------------------------------------ revert --
if REVERT:
    n = 0
    for f in ALL_FILES:
        baks = sorted(glob.glob(f + '.bak.*'))
        if baks:
            shutil.copyfile(baks[-1], f); n += 1
            print('  restored %-54s from %s' % (f, os.path.basename(baks[-1])))
    print(('  reverted %d file(s).' % n) if n else '  No backups found — nothing to revert.')
    sys.exit(0)

# ------------------------------------------------------------------ verify --
if VERIFY:
    bad = 0
    print('  Full removals (card becomes vanilla):')
    for key, f, name, _ in SURGICAL:
        txt = open(f, encoding='utf-8').read()
        done = is_done(txt, key)
        bad += 0 if done else 1
        print('  %-8s %-20s %s' % ('OK' if done else 'PENDING', name, key))
    print('\n  Partial removals (card keeps its real text):')
    for key, f, name, flag in PARTIAL:
        txt = open(f, encoding='utf-8').read()
        sp = span_of(txt, key)
        blk = txt[sp[0]:sp[1]] if sp else ''
        if flag == 'tempest':
            done = bool(sp) and 'Your Bloodbound Spell is Tempest' not in blk and 'ModifierForcefield' in blk
        else:
            done = bool(sp) and (MARK in blk)
        bad += 0 if done else 1
        print('  %-8s %-20s %s' % ('OK' if done else 'PENDING', name, key))
    print('\n  "non-Bloodbound" wordings fixed in locale:')
    if LOCALE_OK:
        loc = open(LOCALE, encoding='utf-8').read()
        for lkey, _, new in RIDERS:
            done = '\"%s\":\"%s\"' % (lkey, new) in loc
            bad += 0 if done else 1
            print('  %-8s %s' % ('OK' if done else 'PENDING', lkey))
    print('\n  %s' % ('All Bloodbound synergy removed.' if not bad else '%d item(s) pending.' % bad))
    sys.exit(0 if not bad else 1)

# ------------------------------------------------------------------- apply --
print('  Removing Bloodbound synergy:')
applied = 0
touched = set()
bb_mods = set()

def write(f, txt):
    if DRY: return
    bak = f + '.bak.' + STAMP
    if not os.path.exists(bak): shutil.copyfile(f, bak)
    open(f, 'w', encoding='utf-8').write(txt)

# 1. surgical cards
for key, f, name, _ in SURGICAL:
    txt = open(f, encoding='utf-8').read()
    if is_done(txt, key):
        print('  %-9s %-20s %s' % ('done', name, f)); continue
    sp = span_of(txt, key)
    if sp is None:
        print('  %-9s %-20s %s  <-- BLOCK NOT FOUND' % ('SKIP', name, f)); continue
    blk = txt[sp[0]:sp[1]]
    for m in re.findall(r'require [\'"]app/sdk/modifiers/(\w+)[\'"]', blk):
        bb_mods.add(m)
    # also catch requires earlier in the file that we are about to orphan
    blk = re.sub(r'^      card\.setInherentModifiersContextObjects\(\[.*?\]\)\r?\n', '', blk, count=1, flags=re.M | re.S)
    blk = re.sub(r'^      card\.setDescription\(.*\)\r?\n', '', blk, count=1, flags=re.M)
    blk = re.sub(r'^      card\.addKeywordClassToInclude\(.*\)\r?\n', '', blk, flags=re.M)
    blk = re.sub(r'^(      card\.maxHP = \d+.*)$',
                 r'\1 # %s no ability (Bloodbound synergy removed)' % MARK, blk, count=1, flags=re.M)
    txt = txt[:sp[0]] + blk + txt[sp[1]:]
    write(f, txt); touched.add(f); applied += 1
    print('  %-9s %-20s %s' % ('applied', name, f))

# 2. partial cards: only stop the modifier from reaching the signature card
for key, f, name, flag in PARTIAL:
    txt = open(f, encoding='utf-8').read()
    sp = span_of(txt, key)
    if sp is None:
        print('  %-9s %-20s %s  <-- BLOCK NOT FOUND' % ('SKIP', name, f)); continue
    blk = txt[sp[0]:sp[1]]
    if flag == 'tempest':
        # keep Forcefield, drop only the "Bloodbound becomes Tempest" player modifier
        blk2, n = re.subn(
            r'^\s*ModifierCardControlledPlayerModifiers\.createContextObjectOnBoardToTargetOwnPlayer\(\[contextObject\].*\r?\n',
            '', blk, count=1, flags=re.M)
        # and the now-unused contextObject = PlayerModifierChangeSignatureCard line
        blk2 = re.sub(r'^\s*contextObject = PlayerModifierChangeSignatureCard\..*\r?\n', '', blk2, count=1, flags=re.M)
        blk2 = re.sub(r'^\s*contextObject\.active(InHand|OnBoard).*\r?\n', '', blk2, flags=re.M)
        blk2 = re.sub(r'^(      card\.maxHP = \d+.*)$',
                      r'\1 # %s Forcefield only (Bloodbound clause removed)' % MARK, blk2, count=1, flags=re.M)
        if n:
            blk2 = re.sub(r',(\s*\]\s*\))', r'\1', blk2)
            txt = txt[:sp[0]] + blk2 + txt[sp[1]:]
            write(f, txt); touched.add(f); applied += 1
            print('  %-9s %-20s %s' % ('applied', name, f))
        else:
            print('  %-9s %-20s %s' % ('done', name, f))
        continue
    if flag in blk:
        blk2 = re.sub(r'^(\s*)(\S[^\n]*\.)%s = true' % flag,
                      r'\1\2%s = false # %s no signature cards' % (flag, MARK),
                      blk, count=1, flags=re.M)
        if blk2 == blk:  # inline form: x = y = true
            blk2 = blk.replace('.%s = true' % flag, '.%s = false # %s' % (flag, MARK), 1)
        txt = txt[:sp[0]] + blk2 + txt[sp[1]:]
        write(f, txt); touched.add(f); applied += 1
        print('  %-9s %-20s %s' % ('applied', name, f))
    else:
        print('  %-9s %-20s %s' % ('done', name, f))

# 3. "non-Bloodbound" wording -> real wording
if LOCALE_OK:
    loc = open(LOCALE, encoding='utf-8').read()
    for lkey, old, new in RIDERS:
        done_line = '\"%s\":\"%s\"' % (lkey, new)
        if done_line in loc:
            print('  %-9s %-20s %s' % ('done', lkey, LOCALE)); continue
        if old in loc:
            loc = loc.replace(old, new, 1); applied += 1
            print('  %-9s %-20s %s' % ('applied', lkey, LOCALE))
        else:
            print('  %-9s %-20s %s  <-- string not found' % ('SKIP', lkey, LOCALE))
    write(LOCALE, loc); touched.add(LOCALE)

# 4. drop require lines that are now orphaned (modifiers/ prefix = SDK modifiers)
dropped = []
for f in sorted(t for t in touched if t.endswith('.coffee')):
    txt = open(f, encoding='utf-8').read()
    for mod in sorted(bb_mods):
        hits = len(re.findall(r'\b%s\b' % mod, txt))
        if hits == 1:
            new_txt, n = re.subn(r'^\s*%s = require [\'"].*[\'"]\r?\n' % mod, '', txt, count=1, flags=re.M)
            if n:
                txt = new_txt; dropped.append((os.path.basename(f), mod))
    if not DRY and dropped:
        open(f, 'w', encoding='utf-8').write(txt)

if dropped:
    print('\n  Orphaned require lines removed:')
    for f, mod in dropped:
        print('    %-24s %s' % (f, mod))

print()
if DRY:
    print('  DRY RUN — %d change(s) would be applied, nothing written.' % applied)
    print('  Partial-removal cards would flip auraIncludeSignatureCards -> false')
    print('  (their real text, e.g. "your spells cost 2 less", unchanged).')
else:
    print('  %d change(s) applied in %d file(s). Backups: *.bak.%s' % (applied, len(touched), STAMP))
    print('  Rebuild:  NODE_OPTIONS=--max-old-space-size=4096 gulp js')
    print('  Give the 8 vanilla cards new abilities whenever you like by adding')
    print('  setInherentModifiersContextObjects([...]) + setDescription(...) back.')
PY

echo
if [ "$MODE" = "--dry-run" ]; then echo "${YEL}Preview only — nothing written.${RST}"; fi
exit 0
