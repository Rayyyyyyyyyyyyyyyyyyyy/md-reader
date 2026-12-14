import Foundation
import JavaScriptCore
import os
import QuickLookUI
import UniformTypeIdentifiers

/// Quick Look preview for .md files: Space in Finder shows the document rendered like the app.
/// Quick Look runs no page scripts, so the markdown becomes HTML here, with the app's render.js in JavaScriptCore.
@objc(PreviewProvider)
final class PreviewProvider: QLPreviewProvider, QLPreviewingController {
    func providePreview(for request: QLFilePreviewRequest) async throws -> QLPreviewReply {
        let html: String
        do {
            let md = try String(contentsOf: request.fileURL, encoding: .utf8)
            html = try Self.render(md, resources: Bundle(for: PreviewProvider.self).resourceURL!)
        } catch {
            Self.log.error("cannot preview \(request.fileURL.lastPathComponent, privacy: .public): \(String(describing: error), privacy: .public)")
            throw error
        }
        Self.log.info("rendered \(html.utf8.count, privacy: .public) bytes")
        return QLPreviewReply(dataOfContentType: .html, contentSize: CGSize(width: 900, height: 1100)) { _ in Data(html.utf8) }
    }

    static let log = Logger(subsystem: "local.mdreader.quicklook", category: "preview")

    struct ScriptError: Error, CustomStringConvertible { let description: String }

    static func render(_ md: String, resources: URL) throws -> String {
        let read = { (name: String) in try String(contentsOf: resources.appendingPathComponent(name), encoding: .utf8) }
        let js = JSContext()!
        var failure: String?
        js.exceptionHandler = { _, exception in failure = exception?.toString() }
        for name in ["marked.umd.js", "highlight.min.js", "katex.min.js", "marked-katex.umd.js", "marked-footnote.umd.js", "render.js"] {
            js.evaluateScript(try read(name), withSourceURL: URL(string: name))
        }
        let body = js.objectForKeyedSubscript("marked").invokeMethod("parse", withArguments: [md])?.toString() ?? ""
        if let failure { throw ScriptError(description: failure) }

        var css = try read("hljs-github.min.css") + "@media (prefers-color-scheme: dark) {" + read("hljs-github-dark.min.css") + "}" + read("style.css")
        // The preview cannot load files beside it, so KaTeX's fonts go in as data URLs, and only when there is math.
        if body.contains("class=\"katex") { css += try inlineFonts(read("katex.min.css"), fonts: resources.appendingPathComponent("fonts")) }
        return "<!DOCTYPE html><html><head><meta charset=\"utf-8\"><style>\(css)</style></head><body><article id=\"doc\">\(body)</article></body></html>"
    }

    static func inlineFonts(_ css: String, fonts: URL) throws -> String {
        var out = css
        for file in try FileManager.default.contentsOfDirectory(atPath: fonts.path) where file.hasSuffix(".woff2") {
            let data = try Data(contentsOf: fonts.appendingPathComponent(file)).base64EncodedString()
            out = out.replacingOccurrences(of: "url(fonts/\(file))", with: "url(data:font/woff2;base64,\(data))")
        }
        return out
    }
}
