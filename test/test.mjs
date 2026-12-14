import { chromium } from 'playwright-core';
const exe = process.env.HOME + '/Library/Caches/ms-playwright/chromium_headless_shell-1259/chrome-headless-shell-mac-arm64/chrome-headless-shell';
const browser = await chromium.launch({ executablePath: exe });
const page = await browser.newPage({ viewport: { width: 1100, height: 700 } });
const errors = [];
page.on('pageerror', e => errors.push(e.message));
await page.goto('http://127.0.0.1:8765/page.html');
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
check('no page errors', errors.length === 0, errors.join('; '));
await browser.close();
process.exit(fail.length ? 1 : 0);
