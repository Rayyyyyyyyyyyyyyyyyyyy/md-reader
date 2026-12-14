// Configures the global `marked`. Shared by the app page and the Quick Look preview, which has no DOM.
marked.use({
  renderer: {
    // Only blocks that name a language are highlighted, like GitHub; guessing the language of the rest is often wrong.
    code({ text, lang }) {
      const language = (lang || '').split(/\s/)[0];
      if (!language || !hljs.getLanguage(language)) return false;
      return `<pre><code class="hljs language-${language}">${hljs.highlight(text, { language }).value}</code></pre>\n`;
    },
  },
});
