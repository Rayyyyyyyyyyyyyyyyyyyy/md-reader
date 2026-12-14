import Cocoa
import WebKit
import UniformTypeIdentifiers

/// A JavaScript string literal. JSONEncoder escapes "/", so "</script>" in the text cannot close a script tag.
func json(_ s: String) -> String { String(data: try! JSONEncoder().encode(s), encoding: .utf8)! }

@MainActor
final class Doc: NSObject, NSWindowDelegate, WKScriptMessageHandler, NSSearchFieldDelegate {
    let url: URL
    var text: String     // always "\n" line endings, like the textarea; save() restores CRLF
    var crlf: Bool
    var modified: Date?  // the file's modification date when we last read or wrote it
    let window: NSWindow
    let web: WKWebView
    let find = NSSearchField()
    var poll: Timer?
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
        window.tabbingMode = .preferred  // documents open as tabs of the front window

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

        // Polls the path rather than watching the file: tools like Claude Code save by replacing the file,
        // which a watch on the old file would never see.
        poll = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.reloadIfChanged() }
        }
    }

    static func modDate(_ url: URL) -> Date? {
        try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
    }

    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let s = message.body as? String else { return }
        text = s
        window.isDocumentEdited = true
    }

    @objc func printDocument(_ sender: Any?) { runPrint(saveTo: nil) }

    @objc func exportPDF(_ sender: Any?) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = url.deletingPathExtension().lastPathComponent + ".pdf"
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let dest = panel.url else { return }
            MainActor.assumeIsolated { self.runPrint(saveTo: dest) }
        }
    }

    /// Prints the page, or with `dest` saves it as a paginated PDF; print CSS hides the editor and outline.
    func runPrint(saveTo dest: URL?) {
        let info = NSPrintInfo.shared.copy() as! NSPrintInfo
        info.horizontalPagination = .fit
        info.isVerticallyCentered = false
        if let dest {
            info.jobDisposition = .save
            info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = dest
        }
        let op = web.printOperation(with: info)
        op.showsPrintPanel = dest == nil
        op.view?.frame = web.bounds  // without a frame WKWebView prints blank pages
        op.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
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
        web.evaluateJavaScript("load(\(json(text)))", completionHandler: nil)
    }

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
        poll?.invalidate()
        web.configuration.userContentController.removeScriptMessageHandler(forName: "edit")
        onClose(self)
    }
}

@MainActor
final class Reader: NSObject, NSApplicationDelegate, WKNavigationDelegate, NSMenuItemValidation {
    var docs: [Doc] = []
    var openedFile = false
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

    /// The outline is an app-wide preference: toggling it updates every window and new ones.
    @objc func toggleOutline(_ sender: Any?) {
        let on = !UserDefaults.standard.bool(forKey: "outline")
        UserDefaults.standard.set(on, forKey: "outline")
        for doc in docs { doc.web.evaluateJavaScript("setOutline(\(on))", completionHandler: nil) }
    }

    /// Themes are CSS in web/style.css keyed by data-theme; "" is the default GitHub look.
    static let themes = [("GitHub", ""), ("書本", "serif"), ("護眼", "sepia")]

    @objc func chooseTheme(_ sender: NSMenuItem) {
        let theme = sender.representedObject as! String
        UserDefaults.standard.set(theme, forKey: "theme")
        for doc in docs { doc.web.evaluateJavaScript("document.body.dataset.theme = \(json(theme))", completionHandler: nil) }
    }

    static let customCSS = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("MD Reader/custom.css")

    /// Creates the user's stylesheet on first use and shows it in Finder, to edit with any editor.
    @objc func editCustomCSS(_ sender: Any?) {
        let file = Reader.customCSS
        if !FileManager.default.fileExists(atPath: file.path) {
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? """
            /* MD Reader 自訂樣式：存檔後切回 MD Reader 即套用到所有視窗。例如：
            #doc { max-width: 960px; }
            h1 { color: #c2410c; }
            */

            """.write(to: file, atomically: true, encoding: .utf8)
        }
        NSWorkspace.shared.activateFileViewerSelecting([file])
    }

    /// Picks up edits to custom.css when the user comes back from their editor.
    func applicationDidBecomeActive(_ n: Notification) {
        for doc in docs { doc.web.evaluateJavaScript("reloadCustomCSS()", completionHandler: nil) }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(toggleOutline(_:)) { item.state = UserDefaults.standard.bool(forKey: "outline") ? .on : .off }
        if item.action == #selector(chooseTheme(_:)) {
            item.state = item.representedObject as? String == (UserDefaults.standard.string(forKey: "theme") ?? "") ? .on : .off
        }
        return true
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
        if docs.isEmpty { doc.window.center() }
        doc.window.makeKeyAndOrderFront(nil)
        docs.append(doc)
        NSApp.activate()
    }

    /// The page only carries this document's data; scripts and styles load from the app's Resources (web/ and vendor/).
    func html(_ md: String, base: URL) -> String {
        let res = Bundle.main.resourceURL!.absoluteString
        let resOrigin = "file:"
        let bodyClass = UserDefaults.standard.bool(forKey: "outline") ? "outline" : ""
        let theme = UserDefaults.standard.string(forKey: "theme") ?? ""
        let customCSS = Reader.customCSS.absoluteString
        let nonce = UUID().uuidString
        // The CSP nonce keeps scripts inside the markdown from running, and so away from the "edit" message handler.
        return """
        <!DOCTYPE html><html><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'nonce-\(nonce)'; style-src 'unsafe-inline' \(resOrigin); font-src \(resOrigin); img-src * file: data:">
        <link rel="stylesheet" href="\(res)hljs-github.min.css" media="print, (prefers-color-scheme: light)">
        <link rel="stylesheet" href="\(res)hljs-github-dark.min.css" media="screen and (prefers-color-scheme: dark)">
        <link rel="stylesheet" href="\(res)katex.min.css">
        <link rel="stylesheet" href="\(res)style.css">
        <link id="custom-css" rel="stylesheet" href="\(customCSS)">
        </head><body class="\(bodyClass)" data-theme="\(theme)"><nav id="toc"></nav><textarea id="editor" spellcheck="false"></textarea><div id="mirror" aria-hidden="true"></div><article id="doc"></article>
        <script nonce="\(nonce)">const MD = \(json(md)), BASE = \(json(base.absoluteString)), RES = \(json(res)), NONCE = "\(nonce)";</script>
        <script nonce="\(nonce)" src="\(res)marked.umd.js"></script>
        <script nonce="\(nonce)" src="\(res)highlight.min.js"></script>
        <script nonce="\(nonce)" src="\(res)katex.min.js"></script>
        <script nonce="\(nonce)" src="\(res)marked-katex.umd.js"></script>
        <script nonce="\(nonce)" src="\(res)marked-footnote.umd.js"></script>
        <script nonce="\(nonce)" src="\(res)render.js"></script>
        <script nonce="\(nonce)" src="\(res)page.js"></script>
        </body></html>
        """
    }

    func webView(_ web: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        guard action.navigationType == .linkActivated, let url = action.request.url else { return decisionHandler(.allow) }
        if url.isFileURL && url.path == web.url?.path { return decisionHandler(.allow) } // #anchor in this page
        decisionHandler(.cancel)
        if url.isFileURL && ["md", "markdown"].contains(url.pathExtension.lowercased()) { show(url) }
        else { NSWorkspace.shared.open(url) }
    }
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
                                        ("Export as PDF…", #selector(Doc.exportPDF(_:)), "E"),
                                        ("Print…", #selector(Doc.printDocument(_:)), "p"),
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
    app.mainMenu!.addItem(menu("View", [("Edit Mode", #selector(Doc.toggleEdit(_:)), "e"),
                                        ("Outline", #selector(Reader.toggleOutline(_:)), "O")]))
    let view = app.mainMenu!.items.last!.submenu!
    let themeItem = view.addItem(withTitle: "Theme", action: nil, keyEquivalent: "")
    themeItem.submenu = NSMenu(title: "Theme")
    for (title, theme) in Reader.themes {
        themeItem.submenu!.addItem(withTitle: title, action: #selector(Reader.chooseTheme(_:)), keyEquivalent: "").representedObject = theme
    }
    view.addItem(withTitle: "Custom CSS…", action: #selector(Reader.editCustomCSS(_:)), keyEquivalent: "")
    let windowMenu = menu("Window", [("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
                                     ("Zoom", #selector(NSWindow.performZoom(_:)), "")])
    app.windowsMenu = windowMenu.submenu  // AppKit adds the tab and window list items here
    app.mainMenu!.addItem(windowMenu)
    app.run()
}
