"""Adds the v0.2 strings (tools/i18n/v02_strings.py) to i18n/*.json without touching existing keys.
   python3 tools/i18n/merge_v02.py            (run from the project root; then rebuild CJK fonts:
   python3 tools/fonts/subset_cjk.py <dir with the full Noto fonts>)"""
import json, collections, os, sys
sys.path.insert(0, os.path.dirname(__file__))
from v02_strings import S
LANGS = ['uk', 'en', 'pl', 'de', 'es', 'fr', 'it', 'pt_BR', 'tr', 'ja', 'ko', 'zh_CN']
root = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
missing = []
for key, tr in S.items():
    for l in LANGS:
        if l not in tr:
            missing.append((key, l))
if missing:
    sys.exit('missing translations: %s' % missing[:20])
for l in LANGS:
    p = os.path.join(root, 'i18n', l + '.json')
    d = json.load(open(p, encoding='utf-8'), object_pairs_hook=collections.OrderedDict)
    for key, tr in S.items():
        d[key] = tr[l]          # v0.2 keys are owned by this file: updated on every run
    open(p, 'w', encoding='utf-8').write(json.dumps(d, ensure_ascii=False, indent=0))
print('merged %d keys into %d languages' % (len(S), len(LANGS)))
