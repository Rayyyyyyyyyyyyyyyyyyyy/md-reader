# Rebuilds the exact page Reader.html() produces, so the headless test runs the shipped JS and CSS.
import json, re, sys
src = open(sys.argv[1]).read()
tpl = src[src.index('return """', src.index('func html(')) + len('return """'):]
tpl = tpl[:tpl.index('"""')]
css = src[src.index('let css = """') + len('let css = """'):]
css = css[:css.index('"""')].replace('\\\\', '\\')
marked = open(sys.argv[2]).read()
md = open(sys.argv[3]).read()
subs = {'css': css, 'marked': marked, 'mdJSON': json.dumps(md).replace('/', '\\/'), 'baseJSON': '"file:///tmp/"', 'nonce': 'n0'}
parts = re.split(r'\\\((\w+)\)', tpl)  # odd items are interpolation names
out = ''.join(subs[x] if i % 2 else x.replace('\\\\', '\\') for i, x in enumerate(parts))
open(sys.argv[4], 'w').write(out)
