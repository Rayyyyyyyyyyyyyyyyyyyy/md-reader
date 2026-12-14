import { chromium } from 'playwright';
import { writeFileSync } from 'node:fs';
// Playwright finds its own browser; set CHROMIUM_PATH to use another build.
const browser = await chromium.launch({ executablePath: process.env.CHROMIUM_PATH });
const page = await browser.newPage({ viewport: { width: 1100, height: 700 } });
const errors = [];
page.on('pageerror', e => errors.push(e.message));
await page.goto('http://127.0.0.1:8765/test/page.html');
await page.evaluate(() => toggleEdit());
await page.waitForTimeout(200);
const fail = [];
const check = (name, ok, info) => { console.log((ok ? 'PASS ' : 'FAIL ') + name, info ?? ''); if (!ok) fail.push(name); };

const base = await page.evaluate(() => ({
  same: mirror.textContent === editor.value,
  mirrorH: mirror.scrollHeight, editorH: editor.scrollHeight,
  blocks: doc.children.length, spans: mirror.children.length,
}));
check('mirror holds the whole text', base.same);
check('one span per block', base.blocks === base.spans, `${base.blocks}/${base.spans}`);
// The textarea shows one extra empty line for the file's trailing newline; the mirror does not.
check('mirror wraps like the textarea', Math.abs(base.mirrorH - base.editorH) <= 23, `${base.mirrorH} vs ${base.editorH}`);

// For each heading: scroll one side to it, expect the other side to show the same heading at its top.
const headings = await page.evaluate(() => [...doc.children].map((d, i) => d.firstElementChild?.tagName === 'H2' ? i : -1).filter(i => i >= 0));
for (const i of headings) {
  const editorToPreview = await page.evaluate(async i => {
    editor.scrollTop = mirror.children[i].offsetTop;
    await new Promise(r => setTimeout(r, 60));
    return doc.children[i].offsetTop - doc.scrollTop;
  }, i);
  await page.waitForTimeout(200);
  const previewToEditor = await page.evaluate(async i => {
    doc.scrollTop = doc.children[i].offsetTop;
    await new Promise(r => setTimeout(r, 60));
    return mirror.children[i].offsetTop - editor.scrollTop;
  }, i);
  await page.waitForTimeout(200);
  const maxed = await page.evaluate(() => [doc, editor].some(el => el.scrollTop >= el.scrollHeight - el.clientHeight - 1));
  check(`block ${i} editor→preview`, Math.abs(editorToPreview) <= 2 || maxed, `off by ${editorToPreview.toFixed(1)}px`);
  check(`block ${i} preview→editor`, Math.abs(previewToEditor) <= 2 || maxed, `off by ${previewToEditor.toFixed(1)}px`);
}
const code = await page.evaluate(() => {
  const kw = doc.querySelector('pre code.language-js .hljs-keyword');
  const block = doc.querySelector('pre code.language-js');
  return { kw: kw?.textContent, kwColor: kw && getComputedStyle(kw).color, baseColor: getComputedStyle(block).color };
});
check('js keywords are highlighted', code.kw === 'const' && code.kwColor !== code.baseColor, JSON.stringify(code));
// Outline: one link per h1-h3; following a link brings its heading to the top and marks it.
await page.evaluate(() => { toggleEdit(); setOutline(true); window.scrollTo(0, 0); });
const outline = await page.evaluate(async () => {
  const links = [...toc.children], headings = doc.querySelectorAll('h1,h2,h3');
  const target = links[5];
  target.click();
  await new Promise(r => setTimeout(r, 200));
  const h = document.getElementById(target.getAttribute('href').slice(1));
  return { links: links.length, headings: headings.length, top: h.getBoundingClientRect().top, current: toc.querySelector('.current')?.textContent, text: h.textContent,
           sidebar: getComputedStyle(toc).display, docLeft: doc.getBoundingClientRect().left };
});
check('outline lists every h1-h3', outline.links === outline.headings, `${outline.links}/${outline.headings}`);
check('outline link scrolls to its heading', Math.abs(outline.top) < 40, `top ${outline.top}`);
check('outline marks the current heading', outline.current === outline.text, `${outline.current} vs ${outline.text}`);
check('sidebar shown and page shifted right', outline.sidebar === 'block' && outline.docLeft >= 220, `${outline.sidebar}, left ${outline.docLeft}`);

// Themes switch through data-theme; custom.css is re-read on reloadCustomCSS().
const look = await page.evaluate(() => {
  document.body.dataset.theme = 'sepia';
  const sepia = getComputedStyle(document.body).backgroundColor;
  document.body.dataset.theme = 'serif';
  const serif = getComputedStyle(document.body).fontFamily;
  document.body.dataset.theme = '';
  return { sepia, serif };
});
check('sepia theme colours the page', look.sepia === 'rgb(244, 236, 216)', look.sepia);
check('serif theme switches the font', look.serif.includes('Songti TC'), look.serif);
writeFileSync(new URL('./res/custom.css', import.meta.url), 'h1 { color: rgb(1, 2, 3); }');
await page.evaluate(() => reloadCustomCSS());
await page.waitForTimeout(300);
const custom = await page.evaluate(() => getComputedStyle(doc.querySelector('h1')).color);
check('custom.css applies after reload', custom === 'rgb(1, 2, 3)', custom);

// Math, footnotes and diagrams render on their own page.
const features = await browser.newPage({ viewport: { width: 1100, height: 700 } });
features.on('pageerror', e => errors.push(e.message));
await features.goto('http://127.0.0.1:8765/test/features.html');
await features.waitForSelector('pre.mermaid svg', { timeout: 10000 }).catch(() => {});
const f = await features.evaluate(() => ({
  inlineMath: !!doc.querySelector('p .katex'),
  blockMath: !!doc.querySelector('.katex-display'),
  mathFont: getComputedStyle(doc.querySelector('.katex')).fontFamily,
  footnoteRef: !!doc.querySelector('sup a[href^="#footnote"]'),
  footnoteList: doc.querySelector('.footnotes li')?.textContent.trim(),
  diagram: !!doc.querySelector('pre.mermaid svg'),
  diagramText: doc.querySelector('pre.mermaid svg')?.textContent.includes('判斷'),
}));
check('inline math next to Chinese text', f.inlineMath);
check('display math', f.blockMath);
check('KaTeX fonts are used', f.mathFont.includes('KaTeX'), f.mathFont);
check('footnote reference and list', f.footnoteRef && f.footnoteList?.startsWith('這是註腳的內容'), f.footnoteList);
check('mermaid diagram drawn', f.diagram && f.diagramText);
// Editing re-renders the page; the footnote list must survive it.
const afterEdit = await features.evaluate(() => { window.webkit = { messageHandlers: { edit: { postMessage() {} } } }; editor.value += '\n多一行'; editor.dispatchEvent(new Event('input')); return doc.querySelector('.footnotes li')?.textContent.trim(); }).catch(e => 'error: ' + e.message);
check('footnotes survive a re-render', afterEdit?.startsWith('這是註腳的內容'), afterEdit);
const fontsOk = await features.evaluate(() => document.fonts.check('16px KaTeX_Main'));
check('KaTeX font file loaded', fontsOk);
check('no page errors', errors.length === 0, errors.join('; '));
await browser.close();
process.exit(fail.length ? 1 : 0);
