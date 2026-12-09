#!/usr/bin/env python3
"""Patch Emptiness placement and HTML card sprite scale. Run from the repo root.
Usage: python3 fix_emptiness_display.py --apply | --verify | --revert
Backups and post-patch hashes are kept in .emptiness-display-fix/.
"""
import sys, pathlib, hashlib, json, shutil
P = pathlib.Path
factory = P('app/sdk/cards/factory/coreshatter/neutral.coffee')
unit = P('app/view/nodes/cards/UnitNode.js')
ui = P('app/common/utils/utils_ui.js')
backup = P('.emptiness-display-fix')
files = [factory, unit, ui]
def digest(data): return hashlib.sha256(data).hexdigest()
old_factory = 'card.setSpriteOptions({scale: 1, offset: {x: 0, y: -81.5}})'
new_factory = 'card.setSpriteOptions({scale: 1, artworkOffsetY: -81.5})'
old_unit = '      centerPositionForSprite.y += contentSize.height - shadowOffset * 2.0;'
new_unit = old_unit + '\n      // Optional artwork-only offset: does not move stats or other support nodes.\n      if (spriteOptions.artworkOffsetY != null) { centerPositionForSprite.y += spriteOptions.artworkOffsetY; }'
old_ui = '  if (scale == null) { scale = CONFIG.SCALE; }'
new_ui = '  if (scale == null) {\n    const cardOptionsForScale = card && card.getCardOptions();\n    const spriteOptionsForScale = card && card.getSpriteOptions();\n    scale = spriteOptionsForScale && spriteOptionsForScale.artworkOffsetY != null && cardOptionsForScale && cardOptionsForScale.scale != null ? cardOptionsForScale.scale : CONFIG.SCALE;\n  }'
pairs = [(old_factory, new_factory), (old_unit, new_unit), (old_ui, new_ui)]
def main():
    if not P('gulpfile.babel.js').is_file(): raise SystemExit('Run from the Duelyst repo root.')
    mode = sys.argv[1] if len(sys.argv)==2 else ''
    if mode == '--apply':
        if backup.exists(): raise SystemExit('Backup directory already exists; refusing to overwrite. Use --verify or --revert.')
        originals = [p.read_bytes() for p in files]
        edits=[]
        for p, data, (old, new) in zip(files, originals, pairs):
            text=data.decode('utf-8')
            if text.count(old)!=1 or new in text: raise SystemExit(f'Unexpected content in {p}; no files changed.')
            if p == factory and 'card.setCardOptions({scale: 1})' not in text: raise SystemExit('Expected card scale override missing; no files changed.')
            edits.append(text.replace(old,new,1).encode('utf-8'))
        backup.mkdir()
        manifest=[]
        for idx,(p, orig, edited) in enumerate(zip(files, originals, edits)):
            b=backup / (str(idx)+'.original'); b.write_bytes(orig)
            manifest.append({'file':str(p),'backup':str(b),'before':digest(orig),'after':digest(edited)})
        (backup/'manifest.json').write_text(json.dumps(manifest,indent=2))
        try:
            for p,data in zip(files,edits): p.write_bytes(data)
        except Exception:
            for p,data in zip(files,originals): p.write_bytes(data)
            raise
        print('Applied. Original files saved in',backup)
        print('Rebuild client, then test board stats and both inspect views.')
    elif mode in ('--verify','--revert'):
        manifest=json.loads((backup/'manifest.json').read_text())
        for x in manifest:
            p=P(x['file']); b=P(x['backup'])
            if digest(b.read_bytes()) != x['before']: raise SystemExit('Backup damaged: '+str(b))
            if digest(p.read_bytes()) != x['after']: raise SystemExit('File changed after patch; refusing automatic '+mode+': '+str(p))
        if mode=='--verify': print('Verified: all 3 patched files match.')
        else:
            for x in manifest: P(x['file']).write_bytes(P(x['backup']).read_bytes())
            shutil.move(str(backup),str(backup)+'.reverted')
            print('Restored original files. Rebuild the client to complete rollback.')
    else: raise SystemExit('Usage: python3 fix_emptiness_display.py --apply | --verify | --revert')
if __name__=='__main__': main()
