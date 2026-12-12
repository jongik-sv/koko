# -*- coding: utf-8 -*-
# Korean string literal extractor: classifies each occurrence by context.
import re, glob, json, sys, collections
import os
ROOT = os.path.abspath(os.path.dirname(os.path.abspath(__file__))+'/../..')+'/'
LIT = re.compile(r'"((?:[^"\\]|\\.)*)"')
HANG = re.compile(r'[가-힣]')
out = []
for f in sorted(glob.glob(ROOT + 'scripts/**/*.gd', recursive=True)):
    rel = f[len(ROOT):]
    lines = open(f, encoding='utf-8').read().split('\n')
    depth = 0; in_const = False
    for i, ln in enumerate(lines, 1):
        st = ln.strip()
        if not in_const and re.match(r'^(static\s+)?const\s+\w+', st) and depth == 0:
            in_const = True
        # strip comment (outside strings)
        code = ''; q = False; k = 0
        while k < len(ln):
            c = ln[k]
            if c == '\\' and q: code += ln[k:k+2]; k += 2; continue
            if c == '"': q = not q
            if c == '#' and not q: break
            code += c; k += 1
        for m in LIT.finditer(code):
            s = m.group(1)
            if not HANG.search(s): continue
            after = code[m.end():m.end()+3].lstrip()
            before = code[:m.start()].rstrip()
            if 'print(' in code or 'push_warning' in code or 'push_error' in code: ctx = 'print'
            elif after.startswith(':') and not before.endswith('?'): ctx = 'key'
            elif re.search(r'(==|!=|contains\(|begins_with\(|ends_with\(|find\(|\bin)\s*$', before) or re.match(r'^\s*(==|!=|in\b)', code[m.end():]): ctx = 'cmp'
            elif in_const: ctx = 'const'
            else: ctx = 'code'
            out.append({'s': s, 'f': rel, 'l': i, 'ctx': ctx})
        # bracket depth for const blocks
        depth += code.count('{') + code.count('[') + code.count('(') - code.count('}') - code.count(']') - code.count(')')
        if in_const and depth <= 0:
            in_const = False; depth = 0
json.dump(out, open(sys.argv[1], 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
c = collections.Counter(o['ctx'] for o in out)
print(len(out), len({o['s'] for o in out}), dict(c))
for o in out:
    if o['ctx'] in ('key', 'cmp'):
        print(o['ctx'], o['f'], o['l'], o['s'][:60])
