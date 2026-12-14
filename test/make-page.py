# Rebuilds the page Reader.html() produces, with its Resources served from http://127.0.0.1:8765/test/res/.
# Usage: make-page.py main.swift doc.md out.html
import json, sys
src = open(sys.argv[1]).read()
tpl = src[src.index('return """', src.index('func html(')) + len('return """'):]
tpl = tpl[:tpl.index('        """')]
md = open(sys.argv[2]).read()
res = 'http://127.0.0.1:8765/test/res/'
js = lambda v: json.dumps(v).replace('/', '\\/')
values = {'nonce': 'n0', 'bodyClass': '', 'theme': '', 'customCSS': res + 'custom.css', 'res': res, 'resOrigin': 'http://127.0.0.1:8765',
          'json(md)': js(md), 'json(base.absoluteString)': js('file:///tmp/'), 'json(res)': js(res)}
out, i = [], 0
while (j := tpl.find('\\(', i)) >= 0:  # Swift interpolation \( ... ) with balanced parentheses
    out.append(tpl[i:j]); depth, k = 1, j + 2
    while depth:
        depth += {'(': 1, ')': -1}.get(tpl[k], 0); k += 1
    out.append(values[tpl[j + 2:k - 1]]); i = k
out.append(tpl[i:])
open(sys.argv[3], 'w').write(''.join(out))
