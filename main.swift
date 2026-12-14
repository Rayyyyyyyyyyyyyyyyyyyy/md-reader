import Cocoa
import WebKit
import UniformTypeIdentifiers

@MainActor
final class Doc: NSObject, NSWindowDelegate, WKScriptMessageHandler, NSSearchFieldDelegate {
    let url: URL
    var text: String     // always "\n" line endings, like the textarea; save() restores CRLF
    var crlf: Bool
    var modified: Date?  // the file's modification date when we last read or wrote it
    let window: NSWindow
    let web: WKWebView
    let find = NSSearchField()
    let onClose: (Doc) -> Void

    init(url: URL, text: String, page: URL, nav: WKNavigationDelegate, onClose: @escaping (Doc) -> Void) {
        self.url = url
        self.crlf = text.contains("\r\n")
        self.text = text.replacingOccurrences(of: "\r\n", with: "\n")
        self.modified = Doc.modDate(url)
        self.onClose = onClose
        let controller = WKUserContentController()
        let config = WKWebViewConfiguration()
        config.userContentController = controller
        web = WKWebView(frame: .zero, configuration: config)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 1000),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        super.init()
        controller.add(self, name: "edit")
        web.navigationDelegate = nav
        // Read access to "/" so relative images next to the .md file load.
        web.loadFileURL(page, allowingReadAccessTo: URL(fileURLWithPath: "/"))
        window.title = url.lastPathComponent
        window.representedURL = url
        window.isReleasedWhenClosed = false
        window.delegate = self

        let content = NSView()
        window.contentView = content
        web.frame = content.bounds
        web.autoresizingMask = [.width, .height]
        content.addSubview(web)
        find.frame = NSRect(x: content.bounds.width - 272, y: content.bounds.height - 40, width: 260, height: 28)
        find.autoresizingMask = [.minXMargin, .minYMargin]
        find.placeholderString = "搜尋"
        find.sendsWholeSearchString = true
        find.target = self
        find.action = #selector(findFieldAction(_:))
        find.delegate = self
        find.isHidden = true
        content.addSubview(find)
    }

    static func modDate(_ url: URL) -> Date? {
        try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
    }

    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let s = message.body as? String else { return }
        text = s
        window.isDocumentEdited = true
    }

    @objc func toggleEdit(_ sender: Any?) { web.evaluateJavaScript("toggleEdit()", completionHandler: nil) }
    @objc func saveDocument(_ sender: Any?) { _ = save() }

    func save() -> Bool {
        if Doc.modDate(url) != modified {
            let alert = NSAlert()
            alert.messageText = "「\(url.lastPathComponent)」已被其他程式修改"
            alert.informativeText = "儲存會覆蓋對方的修改。"
            alert.addButton(withTitle: "取消")
            alert.addButton(withTitle: "覆蓋")
            guard alert.runModal() == .alertSecondButtonReturn else { return false }
        }
        do {
            try (crlf ? text.replacingOccurrences(of: "\n", with: "\r\n") : text).write(to: url, atomically: true, encoding: .utf8)
            modified = Doc.modDate(url)
            window.isDocumentEdited = false
            return true
        } catch {
            NSAlert(error: error).runModal()
            return false
        }
    }

    /// Returns false when the user cancels or the save fails, so unsaved text is never dropped silently.
    func confirmClose() -> Bool {
        guard window.isDocumentEdited else { return true }
        let alert = NSAlert()
        alert.messageText = "「\(url.lastPathComponent)」有未儲存的變更"
        alert.addButton(withTitle: "儲存")
        alert.addButton(withTitle: "取消")
        alert.addButton(withTitle: "不儲存")
        switch alert.runModal() {
        case .alertFirstButtonReturn: return save()
        case .alertThirdButtonReturn: return true
        default: return false
        }
    }

    /// Picks up edits made by other apps, unless the user has unsaved edits here (save() warns about those instead).
    func reloadIfChanged() {
        guard !window.isDocumentEdited, Doc.modDate(url) != modified,
              let raw = try? String(contentsOf: url, encoding: .utf8) else { return }
        modified = Doc.modDate(url)
        crlf = raw.contains("\r\n")
        text = raw.replacingOccurrences(of: "\r\n", with: "\n")
        let json = String(data: try! JSONEncoder().encode(text), encoding: .utf8)!
        web.evaluateJavaScript("load(\(json))", completionHandler: nil)
    }

    func windowDidBecomeKey(_ n: Notification) { reloadIfChanged() }

    @objc func showFind(_ sender: Any?) {
        find.isHidden = false
        window.makeFirstResponder(find)
        find.selectText(nil)
    }

    @objc func findNext(_ sender: Any?) { find.stringValue.isEmpty ? showFind(nil) : search(backwards: false) }
    @objc func findPrevious(_ sender: Any?) { find.stringValue.isEmpty ? showFind(nil) : search(backwards: true) }

    /// Return searches forward, Shift-Return backward.
    @objc func findFieldAction(_ sender: NSSearchField) {
        search(backwards: NSApp.currentEvent?.modifierFlags.contains(.shift) == true)
    }

    func search(backwards: Bool) {
        guard !find.stringValue.isEmpty else { return }
        let config = WKFindConfiguration()
        config.backwards = backwards
        config.wraps = true
        web.find(find.stringValue, configuration: config) { result in
            if !result.matchFound { NSSound.beep() }
        }
    }

    /// Escape hides the search field and returns focus to the page.
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard selector == #selector(NSResponder.cancelOperation(_:)) else { return false }
        find.isHidden = true
        window.makeFirstResponder(web)
        return true
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool { confirmClose() }

    func windowWillClose(_ n: Notification) {
        web.configuration.userContentController.removeScriptMessageHandler(forName: "edit")
        onClose(self)
    }
}

@MainActor
final class Reader: NSObject, NSApplicationDelegate, WKNavigationDelegate {
    var docs: [Doc] = []
    var openedFile = false
    lazy var marked = resource("marked.umd.js")
    lazy var hljs = resource("highlight.min.js")
    lazy var hljsCSS = resource("hljs-github.min.css") + "@media (prefers-color-scheme: dark) {" + resource("hljs-github-dark.min.css") + "}"

    func resource(_ name: String) -> String {
        (try? String(contentsOf: Bundle.main.resourceURL!.appendingPathComponent(name), encoding: .utf8)) ?? ""
    }

    func application(_ app: NSApplication, open urls: [URL]) {
        openedFile = true
        urls.forEach(show)
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        DispatchQueue.main.async {
            guard !self.openedFile else { return }
            self.offerDefault()
            self.openDocument(nil)
        }
    }

    /// On a fresh install there is no build script to set the default app, so ask once from the app itself.
    func offerDefault() {
        let md = UTType("net.daringfireball.markdown")!
        let current = NSWorkspace.shared.urlForApplication(toOpen: md)?.resolvingSymlinksInPath()
        guard current != Bundle.main.bundleURL.resolvingSymlinksInPath(),
              !UserDefaults.standard.bool(forKey: "skipDefaultPrompt") else { return }
        let alert = NSAlert()
        alert.messageText = "要把 MD Reader 設為 .md 檔的預設開啟程式嗎？"
        alert.addButton(withTitle: "設為預設")
        alert.addButton(withTitle: "不要")
        guard alert.runModal() == .alertFirstButtonReturn else {
            UserDefaults.standard.set(true, forKey: "skipDefaultPrompt")
            return
        }
        NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpen: md) { error in
            guard let error else { return }
            let message = error.localizedDescription
            Task { @MainActor in
                let failed = NSAlert()
                failed.messageText = "無法設為預設：\(message)"
                failed.runModal()
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ app: NSApplication) -> NSApplication.TerminateReply {
        docs.allSatisfy { $0.confirmClose() } ? .terminateNow : .terminateCancel
    }

    @objc func openDocument(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.init("net.daringfireball.markdown")!, .plainText]
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { panel.urls.forEach(show) }
    }

    func show(_ url: URL) {
        if let open = docs.first(where: { $0.url.standardizedFileURL == url.standardizedFileURL }) {
            open.window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            open.reloadIfChanged()
            return
        }
        guard let md = try? String(contentsOf: url, encoding: .utf8) else {
            NSAlert(error: CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: url.path])).runModal()
            return
        }
        // shortcut: one temp HTML per window, never deleted; the OS clears the temp dir.
        let page = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".html")
        try? html(md, base: url.deletingLastPathComponent()).write(to: page, atomically: true, encoding: .utf8)

        let doc = Doc(url: url, text: md, page: page, nav: self) { [weak self] d in self?.docs.removeAll { $0 === d } }
        if let last = docs.last?.window {
            doc.window.setFrameTopLeftPoint(last.cascadeTopLeft(from: NSPoint(x: last.frame.minX, y: last.frame.maxY)))
        } else { doc.window.center() }
        doc.window.makeKeyAndOrderFront(nil)
        docs.append(doc)
        NSApp.activate()
    }

    func html(_ md: String, base: URL) -> String {
        // JSONEncoder escapes "/" so "</script>" inside the markdown cannot close our script tag.
        let mdJSON = String(data: try! JSONEncoder().encode(md), encoding: .utf8)!
        let baseJSON = String(data: try! JSONEncoder().encode(base.absoluteString), encoding: .utf8)!
        let nonce = UUID().uuidString
        // The CSP nonce also keeps scripts inside the markdown away from the "edit" message handler.
        return """
        <!DOCTYPE html><html><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'nonce-\(nonce)'; style-src 'unsafe-inline'; img-src * file: data:">
        <style>\(hljsCSS)\(css)</style></head><body><textarea id="editor" spellcheck="false"></textarea><div id="mirror" aria-hidden="true"></div><article id="doc"></article>
        <script nonce="\(nonce)">\(marked)</script>
        <script nonce="\(nonce)">\(hljs)</script>
        <script nonce="\(nonce)">
        const doc = document.getElementById('doc'), editor = document.getElementById('editor'), mirror = document.getElementById('mirror');
        function render(md) {
          // One <div> per top-level block in the preview and one <span> per block in the mirror, so the scroll sync can pair them.
          const tokens = marked.lexer(md);
          doc.innerHTML = tokens.map(t => { const one = [t]; one.links = tokens.links; return '<div>' + marked.parser(one) + '</div>'; }).join('');
          mirror.replaceChildren(...tokens.map(t => { const s = document.createElement('span'); s.textContent = t.raw; return s; }));
          for (const h of doc.querySelectorAll('h1,h2,h3,h4,h5,h6'))
            h.id = h.textContent.trim().toLowerCase().replace(/[^\\p{L}\\p{N}\\s-]/gu, '').replace(/\\s/g, '-');
          for (const el of doc.querySelectorAll('img[src], a[href]')) {
            const attr = el.tagName === 'IMG' ? 'src' : 'href';
            const v = el.getAttribute(attr);
            if (!v.startsWith('#')) el.setAttribute(attr, new URL(v, \(baseJSON)).href);
          }
          // Only blocks that name a language, like GitHub; guessing the language of the rest is often wrong.
          for (const c of doc.querySelectorAll('pre code[class*="language-"]')) hljs.highlightElement(c);
          measure();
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
        function load(md) { editor.value = md; render(md); }
        load(\(mdJSON));
        editor.addEventListener('input', () => { render(editor.value); webkit.messageHandlers.edit.postMessage(editor.value); });
        </script></body></html>
        """
    }

    func webView(_ web: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        guard action.navigationType == .linkActivated, let url = action.request.url else { return decisionHandler(.allow) }
        if url.isFileURL && url.path == web.url?.path { return decisionHandler(.allow) } // #anchor in this page
        decisionHandler(.cancel)
        if url.isFileURL && ["md", "markdown"].contains(url.pathExtension.lowercased()) { show(url) }
        else { NSWorkspace.shared.open(url) }
    }

    let css = """
    :root { color-scheme: light dark; }
    body { margin: 0; font: 16px/1.6 -apple-system, "PingFang TC", sans-serif; }
    #doc { max-width: 820px; margin: 0 auto; padding: 32px 40px 80px; }
    h1, h2 { border-bottom: 1px solid #8884; padding-bottom: .3em; }
    a { color: #0969da; } @media (prefers-color-scheme: dark) { a { color: #4493f8; } }
    :root { --code-fg: #b3261e; --code-bg: #eaeef2; --pre-bg: #f2f4f7; --line: #d0d7de; }
    @media (prefers-color-scheme: dark) { :root { --code-fg: #ffa657; --code-bg: #343a46; --pre-bg: #262a31; --line: #454c58; } }
    code { font: 85% ui-monospace, Menlo, monospace; color: var(--code-fg); background: var(--code-bg);
           border: 1px solid var(--line); padding: .15em .4em; border-radius: 6px; }
    pre { background: var(--pre-bg); border: 1px solid var(--line); padding: 16px; border-radius: 6px; overflow: auto; }
    pre code, pre code.hljs { color: inherit; background: none; border: 0; padding: 0; }
    blockquote { margin: 0; padding: 0 1em; color: #888; border-left: .25em solid #8886; }
    table { border-collapse: collapse; } th, td { border: 1px solid #8886; padding: 6px 13px; }
    img { max-width: 100%; } hr { border: 0; border-top: 1px solid #8886; }
    #doc { position: relative; }
    #editor, #mirror { display: none; box-sizing: border-box; padding: 24px; margin: 0; border: 0;
      font: 14px/1.6 ui-monospace, Menlo, monospace; white-space: pre-wrap; overflow-wrap: break-word; }
    body.editing { display: flex; height: 100vh; overflow: hidden; }
    body.editing #editor { display: block; flex: 1 1 0; min-width: 0; resize: none; outline: none;
      border-right: 1px solid var(--line); background: var(--pre-bg); color: inherit; }
    body.editing #mirror { display: block; position: absolute; top: 0; left: 0; visibility: hidden; }
    body.editing #doc { flex: 1 1 0; min-width: 0; max-width: none; overflow: auto; }
    """
}

func menu(_ title: String, _ items: [(String, Selector, String)]) -> NSMenuItem {
    let item = NSMenuItem()
    item.submenu = NSMenu(title: title)
    for (t, a, k) in items { item.submenu!.addItem(withTitle: t, action: a, keyEquivalent: k) }
    return item
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let reader = Reader()
    app.delegate = reader
    app.mainMenu = NSMenu()
    app.mainMenu!.addItem(menu("MD Reader", [("Quit MD Reader", #selector(NSApplication.terminate(_:)), "q")]))
    app.mainMenu!.addItem(menu("File", [("Open…", #selector(Reader.openDocument(_:)), "o"),
                                        ("Save", #selector(Doc.saveDocument(_:)), "s"),
                                        ("Close", #selector(NSWindow.performClose(_:)), "w")]))
    app.mainMenu!.addItem(menu("Edit", [("Undo", Selector(("undo:")), "z"),
                                        ("Redo", Selector(("redo:")), "Z"),
                                        ("Cut", #selector(NSText.cut(_:)), "x"),
                                        ("Copy", #selector(NSText.copy(_:)), "c"),
                                        ("Paste", #selector(NSText.paste(_:)), "v"),
                                        ("Select All", #selector(NSText.selectAll(_:)), "a"),
                                        ("Find…", #selector(Doc.showFind(_:)), "f"),
                                        ("Find Next", #selector(Doc.findNext(_:)), "g"),
                                        ("Find Previous", #selector(Doc.findPrevious(_:)), "G")]))
    app.mainMenu!.addItem(menu("View", [("Edit Mode", #selector(Doc.toggleEdit(_:)), "e")]))
    app.run()
}
