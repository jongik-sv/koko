# -*- coding: utf-8 -*-
# Merge en_*.json -> scripts/core/loc_en.gd ; validate placeholders; report missing keys.
import json, glob, re, sys
import os
D=os.path.dirname(os.path.abspath(__file__))+'/'
ROOT=os.path.abspath(D+'../..')+'/'
PH=re.compile(r'%[-+ #0]*\d*(?:\.\d+)?[dsfx%]')
en={}
for f in [D+'en.json'] + sorted(glob.glob(D+'en_*.json')):
    en.update(json.load(open(f,encoding='utf-8')))
for f in sorted(glob.glob(D+'extra_*.json')):
    en.update(json.load(open(f,encoding='utf-8')))
keys=[x['k'] for x in json.load(open(D+'keys_now.json',encoding='utf-8'))] if len(sys.argv)>1 else [x['k'] for x in json.load(open(D+'keys.json',encoding='utf-8'))]
bad=[]; miss=[k for k in keys if k not in en]
def esc(v):
    # escape bare double quotes (keep existing escapes)
    out=''; i=0
    while i < len(v):
        c=v[i]
        if c=='\\' and i+1 < len(v): out+=v[i:i+2]; i+=2; continue
        if c=='"': out+='\\"'
        else: out+=c
        i+=1
    return out
lines=[]
for k in sorted(en):
    v=en[k]
    if PH.findall(k)!=PH.findall(v): bad.append((k,v)); continue
    if k.count('\\n')!=v.count('\\n'): bad.append((k,v)); continue
    lines.append('\t"%s": "%s",' % (k, esc(v)))
src='class_name LocEn\nextends RefCounted\n## 영어 표 (열쇠 = 한국어 글). 만들기: scratchpad i18n/gen.py (기획서 「한국어 · 영어」 줄)\n\nconst EN := {\n' + '\n'.join(lines) + '\n}\n'
open(ROOT+'scripts/core/loc_en.gd','w',encoding='utf-8').write(src)
print('entries', len(lines), 'missing', len(miss), 'bad', len(bad))
for k,v in bad[:20]: print('BAD', k, '=>', v)
for k in miss[:30]: print('MISS', k)
