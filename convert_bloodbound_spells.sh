#!/usr/bin/env bash
# ============================================================================
#  convert_bloodbound_spells.sh
#  Duelyst 2 / OpenDuelyst — turn the 18 Bloodbound (signature) spells into
#  normal, FREE, 2-mana, uncraftable spells you can put in any deck.
#
#  Run from the repo root (the folder containing app/sdk):
#      bash convert_bloodbound_spells.sh --dry-run
#      bash convert_bloodbound_spells.sh
#      bash convert_bloodbound_spells.sh --verify
#      bash convert_bloodbound_spells.sh --revert
#
#  Changes:
#    A. app/sdk/cards/factory/core/faction1..6.coffee, for each BBS:
#         setIsHiddenInCollection(true -> false)   shows in the collection
#         rarityId           -> Rarity.Fixed       free / uncraftable
#         manaCost           -> 2
#         setAvailableAt(0)                        never release-gated
#    B. every core General: signatureCardData = {id: <bbs>} -> null
#         (challenges re-inject a signature card at runtime — see
#          remove_signature_slot.sh)
#    C. app/ui/collections/cards.js: when the environment runs with
#         ALL_CARDS_AVAILABLE=true (the default in config.js), every card
#         counts as owned, so the free spells are actually draggable into
#         decks instead of showing 0 copies.
#
#  "Free" = Rarity.Fixed (cannot be crafted, costs no spirit) + the
#  all-cards-available ownership override. They are NOT added to faction
#  progression reward tables, so if you ever run with
#  ALL_CARDS_AVAILABLE=false you would need to grant them explicitly.
# ============================================================================
set -uo pipefail

MODE="${1:-}"
case "$MODE" in --dry-run|--revert|--verify) ;; *) MODE="--apply";; esac

RED=$'\033[31m'; GRN=$'\033[32m'; YEL=$'\033[33m'; DIM=$'\033[2m'; RST=$'\033[0m'
MARK='[BBS-NORMAL]'
UI_FILE="app/ui/collections/cards.js"

if [ ! -d app/sdk/cards/factory/core ] || [ ! -f "$UI_FILE" ]; then
  echo "${RED}Run this from the repo root — app/sdk or $UI_FILE not found.${RST}"; exit 1
fi

python3 - "$MODE" "$MARK" "$UI_FILE" <<'PY'
import os, re, sys, glob, shutil, time

mode, MARK, UI_FILE = sys.argv[1], sys.argv[2], sys.argv[3]
DRY, REVERT, VERIFY = (mode == '--dry-run'), (mode == '--revert'), (mode == '--verify')
STAMP = time.strftime('%Y%m%d%H%M%S')

FACTIONS = [f'app/sdk/cards/factory/core/faction{i}.coffee' for i in range(1, 7)]
for f in FACTIONS:
    if not os.path.exists(f):
        print('  !! missing factory file: ' + f); sys.exit(2)

def block_span(text, spell):
    m = re.search(r'^    if \(identifier == Cards\.Spell\.%s\)\r?\n' % re.escape(spell), text, re.M)
    if not m: return None
    nxt = re.search(r'^    if \(identifier == ', text[m.end():], re.M)
    return (m.start(), m.end() + nxt.start() if nxt else len(text))

def block_state(text, spell):
    span = block_span(text, spell)
    if not span: return None
    blk = text[span[0]:span[1]]
    def last(pat):
        found = re.findall(pat, blk, re.M)
        return found[-1] if found else None
    return dict(hidden=last(r'card\.setIsHiddenInCollection\((true|false)\)'),
                rarity=last(r'card\.rarityId = Rarity\.(\w+)'),
                mana  =last(r'card\.manaCost = (\d+)'),
                avail =last(r'card\.setAvailableAt\((-?\d+)\)'),
                cid   =last(r'card\.id = Cards\.Spell\.(\w+)'))

def generals_with_bbs(text):
    return re.findall(r'^\s+card\.signatureCardData = \{id: Cards\.Spell\.(\w+)\}', text, re.M)

# ------------------------------------------------------------------ revert --
if REVERT:
    n = 0
    for f in FACTIONS + [UI_FILE]:
        baks = sorted(glob.glob(f + '.bak.*'))
        if baks:
            shutil.copyfile(baks[-1], f); n += 1
            print('  restored %-52s from %s' % (f, os.path.basename(baks[-1])))
    print(('  reverted %d file(s).' % n) if n else '  No backups found — nothing to revert.')
    sys.exit(0)

# --------------------------------------------------------------- discovery --
texts = {f: open(f, encoding='utf-8').read() for f in FACTIONS}
ui    = open(UI_FILE, encoding='utf-8').read()

bbs = {}
for f, t in texts.items():
    for s in generals_with_bbs(t):
        bbs.setdefault(s, set()).add(f)
if not bbs:  # already converted once — recover names from the marker comments
    for f, t in texts.items():
        for s in re.findall(r'^ +card\.signatureCardData = null # %s .*\(was (\w+)\)' % re.escape(MARK), t, re.M):
            bbs.setdefault(s, set()).add(f)
if not bbs:
    print('  No Bloodbound spells found in the core factories — nothing to do.')
    sys.exit(0)

UI_NEEDLE = '// %s free-cards override' % MARK
UI_INSERT = (
    '      // %s free-cards override: with ALL_CARDS_AVAILABLE every card counts as owned,\n'
    '      // so cards that are not in any progression/reward table (e.g. the former\n'
    '      // Bloodbound spells) can still be put in a deck\n'
    '      if (process.env.ALL_CARDS_AVAILABLE) { inventoryCount = CONFIG.MAX_DECK_DUPLICATES; }\n'
) % MARK
UI_ANCHOR = '      var isUnlocked;\n'

def report(label):
    print('  %s' % label)
    print('  %-18s %-8s %-7s %-6s %-9s %s' % ('spell', 'hidden', 'rarity', 'mana', 'available', 'factory id'))
    bad = 0
    for s in sorted(bbs):
        for f in sorted(bbs[s]):
            st = block_state(texts[f], s)
            if st is None:
                print('  %-18s NO FACTORY BLOCK!' % s); bad += 1; continue
            ok = (st['hidden'] == 'false' and st['rarity'] == 'Fixed' and st['mana'] == '2'
                  and st['avail'] == '0' and st['cid'] == s)
            print('  %-18s %-8s %-7s %-6s %-9s %s %s' % (
                s, st['hidden'], st['rarity'], st['mana'], st['avail'], st['cid'],
                '' if ok else '<-- NOT CONVERTED'))
            if not ok: bad += 1
    return bad

if VERIFY:
    print('  Generals still holding a Bloodbound slot: %d' %
          sum(len(generals_with_bbs(t)) for t in texts.values()))
    bad = report('Current state of the 18 Bloodbound spells:')
    ui_ok = UI_NEEDLE in ui
    print('\n  collection UI free-card override: %s' % ('present' if ui_ok else 'MISSING'))
    print('  %s' % ('All good.' if not bad and ui_ok else 'Problem(s) above.'))
    sys.exit(0 if (not bad and ui_ok) else 1)

print('  Bloodbound spells found on core generals: %d' % len(bbs))

# ------------------------------------------------------------------- apply --
changes, id_fixes, newtexts = [], [], {}
for f, t in texts.items():
    orig = t
    for spell in sorted(bbs):
        span = block_span(t, spell)
        if not span: continue
        blk = t[span[0]:span[1]]

        # A1. unhide
        blk = blk.replace('card.setIsHiddenInCollection(true)',
                          'card.setIsHiddenInCollection(false) # %s collectible' % MARK)

        # A2. fix a factory id that does not match the cardsLookup key
        idm = re.search(r'^      card\.id = Cards\.Spell\.(\w+).*$', blk, re.M)
        if idm and idm.group(1) != spell:
            blk = blk.replace(idm.group(0), '      card.id = Cards.Spell.%s' % spell)
            id_fixes.append((os.path.basename(f), spell, idm.group(1)))

        # A3. free rarity (in place, so a later line cannot override it)
        if re.search(r'^      card\.rarityId = Rarity\.\w+.*$', blk, re.M):
            blk = re.sub(r'^      card\.rarityId = Rarity\.\w+.*$',
                         '      card.rarityId = Rarity.Fixed # %s free/uncraftable' % MARK,
                         blk, count=1, flags=re.M)
        else:
            blk = re.sub(r'^(      card\.id = Cards\.Spell\.%s.*$)' % re.escape(spell),
                         r'\1\n      card.rarityId = Rarity.Fixed # %s free/uncraftable' % MARK,
                         blk, count=1, flags=re.M)

        # A4. mana cost 2
        if re.search(r'^      card\.manaCost = \d+.*$', blk, re.M):
            blk = re.sub(r'^      card\.manaCost = \d+.*$',
                         '      card.manaCost = 2 # %s cost' % MARK, blk, count=1, flags=re.M)
        else:
            blk = re.sub(r'^(      card\.id = Cards\.Spell\.%s.*$)' % re.escape(spell),
                         r'\1\n      card.manaCost = 2 # %s cost' % MARK, blk, count=1, flags=re.M)

        # A5. always available
        if re.search(r'^      card\.setAvailableAt\((-?\d+)\).*$', blk, re.M):
            blk = re.sub(r'^      card\.setAvailableAt\((-?\d+)\).*$',
                         '      card.setAvailableAt(0) # %s available' % MARK, blk, count=1, flags=re.M)
        else:
            blk = re.sub(r'^(      card\.id = Cards\.Spell\.%s.*$)' % re.escape(spell),
                         r'\1\n      card.setAvailableAt(0) # %s available' % MARK, blk, count=1, flags=re.M)

        t = t[:span[0]] + blk + t[span[1]:]
        changes.append((os.path.basename(f), spell))

    # B. strip the Bloodbound slot from generals (name kept in the comment)
    t = re.sub(r'^([ \t]+card\.signatureCardData = )\{id: Cards\.Spell\.(\w+)\}[ \t]*$',
               lambda m: '%snull # %s bloodbound slot removed (was %s)' % (m.group(1), MARK, m.group(2)),
               t, flags=re.M)

    if t != orig:
        newtexts[f] = t
        if not DRY:
            shutil.copyfile(f, f + '.bak.' + STAMP)
            open(f, 'w', encoding='utf-8').write(t)
texts.update(newtexts)

# C. collection UI: count unowned cards as owned when ALL_CARDS_AVAILABLE
ui_change = False
if UI_NEEDLE not in ui:
    if UI_ANCHOR not in ui:
        print('  !! could not find the anchor in %s — add the override by hand:' % UI_FILE)
        print('     if (process.env.ALL_CARDS_AVAILABLE) { inventoryCount = CONFIG.MAX_DECK_DUPLICATES; }')
    else:
        ui = ui.replace(UI_ANCHOR, UI_INSERT + UI_ANCHOR, 1)
        ui_change = True
        if not DRY:
            shutil.copyfile(UI_FILE, UI_FILE + '.bak.' + STAMP)
            open(UI_FILE, 'w', encoding='utf-8').write(ui)

print()
print('  Spell conversions (%d): Rare->Fixed / 2 mana / collectible / available@0' % len(changes))
for f, s in changes:
    print('    %-16s %s' % (f, s))
if id_fixes:
    print()
    print('  Bonus bug fix — factory id did not match the cardsLookup key:')
    for f, want, had in id_fixes:
        print('    %-16s Cards.Spell.%-16s (was Cards.Spell.%s)' % (f, want, had))

print()
bad = report('Verification:' if not DRY else 'Preview of resulting values:')
print('  collection UI free-card override: %s' %
      ('added' if ui_change else ('already present' if UI_NEEDLE in ui else 'NOT ADDED')))

print()
if DRY:
    print('  DRY RUN — nothing written. Re-run without --dry-run to apply.')
else:
    print('  Done. Backups: *.bak.%s' % STAMP)
    print('  Rebuild:  NODE_OPTIONS=--max-old-space-size=4096 gulp js')
sys.exit(1 if bad else 0)
PY

echo
if [ "$MODE" = "--dry-run" ]; then
  echo "${YEL}Preview only — nothing was written.${RST}"
elif [ "$MODE" = "--verify" ]; then
  echo "${DIM}--verify checks the 18 spells + the collection UI override.${RST}"
else
  echo "${DIM}Next:${RST} bash remove_signature_slot.sh     (kills the slot outside challenges)"
  echo "      bash neutralise_bloodbound_synergy.sh  (5 cards lose the dead effect)"
fi
exit 0
