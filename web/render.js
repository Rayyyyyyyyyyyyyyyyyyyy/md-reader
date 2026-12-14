// Configures the global `marked`. Shared by the app page and the Quick Look preview, which has no DOM.
const escapeHTML = s => s.replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);

marked.use(markedFootnote());
// nonStandard lets $x$ touch the surrounding text, which Chinese writing needs.
marked.use(markedKatex({ throwOnError: false, nonStandard: true }));
marked.use({
  renderer: {
    code({ text, lang }) {
      const language = (lang || '').split(/\s/)[0];
      // The app page turns these into diagrams; Quick Look shows the source.
      if (language === 'mermaid') return `<pre class="mermaid">${escapeHTML(text)}</pre>\n`;
      // Only blocks that name a language are highlighted, like GitHub; guessing the language of the rest is often wrong.
      if (!language || !hljs.getLanguage(language)) return false;
      return `<pre><code class="hljs language-${language}">${hljs.highlight(text, { language }).value}</code></pre>\n`;
    },
  },
});
