// The app page: renders MD into #doc, edit mode with scroll sync. MD, BASE, RES and NONCE come from the page.
const doc = document.getElementById('doc'), editor = document.getElementById('editor'), mirror = document.getElementById('mirror'), toc = document.getElementById('toc');
function render(md) {
  // One <div> per top-level block in the preview and one <span> per block in the mirror, so the scroll sync can pair them.
  const tokens = marked.lexer(md);
  // marked.parse would run the extensions' walkTokens; parsing block by block has to run it here
  // (the footnote extension uses it to move its list to the end and reset between documents).
  if (marked.defaults.walkTokens) marked.walkTokens(tokens, marked.defaults.walkTokens);
  doc.innerHTML = tokens.map(t => { const one = [t]; one.links = tokens.links; return '<div>' + marked.parser(one) + '</div>'; }).join('');
  // The footnote list is generated, not source text, so it takes no room in the mirror.
  mirror.replaceChildren(...tokens.map(t => { const s = document.createElement('span'); s.textContent = t.type === 'footnotes' ? '' : t.raw; return s; }));
  for (const h of doc.querySelectorAll('h1,h2,h3,h4,h5,h6'))
    h.id = h.textContent.trim().toLowerCase().replace(/[^\p{L}\p{N}\s-]/gu, '').replace(/\s/g, '-');
  for (const el of doc.querySelectorAll('img[src], a[href]')) {
    const attr = el.tagName === 'IMG' ? 'src' : 'href';
    const v = el.getAttribute(attr);
    if (!v.startsWith('#')) el.setAttribute(attr, new URL(v, BASE).href);
  }
  drawDiagrams();
  buildOutline();
  measure();
}

// Outline: one link per h1-h3; the heading the reader is in gets marked.
function buildOutline() {
  toc.replaceChildren(...[...doc.querySelectorAll('h1,h2,h3')].map(h =>
    Object.assign(document.createElement('a'), { href: '#' + h.id, textContent: h.textContent, className: 'toc-' + h.localName })));
  markCurrent();
}
function markCurrent() {
  let current;
  for (const h of doc.querySelectorAll('h1,h2,h3')) { if (h.getBoundingClientRect().top > 80) break; current = h; }
  for (const a of toc.children) a.classList.toggle('current', !!current && a.getAttribute('href') === '#' + current.id);
}
addEventListener('scroll', markCurrent);
doc.addEventListener('scroll', markCurrent);
// Re-reads ~/Library/Application Support/MD Reader/custom.css; the query defeats the cache.
function reloadCustomCSS() { const link = document.getElementById('custom-css'); link.href = link.href.split('?')[0] + '?' + Date.now(); }
function setOutline(on) { document.body.classList.toggle('outline', on); measure(); }

// mermaid is large, so it loads only once a document has a diagram.
let mermaidReady;
function drawDiagrams() {
  const nodes = doc.querySelectorAll('pre.mermaid');
  if (!nodes.length) return;
  mermaidReady ??= new Promise((resolve, reject) => {
    const script = Object.assign(document.createElement('script'), { src: RES + 'mermaid.min.js', nonce: NONCE });
    script.onload = () => {
      const dark = matchMedia('(prefers-color-scheme: dark)').matches;
      mermaid.initialize({ startOnLoad: false, securityLevel: 'strict', theme: dark ? 'dark' : 'default' });
      resolve();
    };
    script.onerror = reject;
    document.head.append(script);
  });
  mermaidReady.then(() => mermaid.run({ nodes, suppressErrors: true })).then(measure);
}
// map[i] = [y in editor, y in preview] where block i starts; scrolling interpolates between neighbours.
let map = [];
function measure() {
  if (!document.body.classList.contains('editing')) return;
  mirror.style.width = editor.clientWidth + 'px';
  const spans = mirror.children, blocks = doc.children;
  map = [[0, 0]];
  // Blank-line tokens can start on the previous block's line; keep only points that move down in both panes.
  for (let i = 0; i < blocks.length; i++) {
    const e = spans[i].offsetTop, p = blocks[i].offsetTop, last = map[map.length - 1];
    if (e > last[0] && p >= last[1]) map.push([e, p]);
  }
  map.push([editor.scrollHeight, doc.scrollHeight]);
}
function sync(from, to, a, b) {
  const y = from.scrollTop;
  let i = 0;
  while (i < map.length - 2 && map[i + 1][a] <= y) i++;
  const [s0, s1, t0, t1] = [map[i][a], map[i + 1][a], map[i][b], map[i + 1][b]];
  to.scrollTop = t0 + (s1 > s0 ? (y - s0) / (s1 - s0) : 0) * (t1 - t0);
}
// The side the user scrolls drives; the other side's own scroll events are ignored until it settles.
let driver = null, settle;
function onScroll(e) {
  if (driver && driver !== e.target) return;
  driver = e.target;
  clearTimeout(settle);
  settle = setTimeout(() => driver = null, 120);
  if (e.target === editor) sync(editor, doc, 0, 1); else sync(doc, editor, 1, 0);
}
editor.addEventListener('scroll', onScroll);
doc.addEventListener('scroll', onScroll);
doc.addEventListener('load', measure, true);
addEventListener('resize', measure);
function toggleEdit() { if (document.body.classList.toggle('editing')) { measure(); editor.focus(); } }
// Keeps the reader's place when the file is reloaded; the page's own scroll survives the re-render.
function load(md) { const top = editor.scrollTop; editor.value = md; editor.scrollTop = top; render(md); }
load(MD);
editor.addEventListener('input', () => { render(editor.value); webkit.messageHandlers.edit.postMessage(editor.value); });
