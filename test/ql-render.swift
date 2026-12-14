// Renders test/features.md with the Quick Look renderer and checks the HTML. Run by test/ql-test.sh.
import Foundation

@main struct QLRenderTest {
    static func main() throws {
        let args = CommandLine.arguments
        let md = try String(contentsOf: URL(fileURLWithPath: args[1]), encoding: .utf8)
        let html = try PreviewProvider.render(md, resources: URL(fileURLWithPath: args[2]))
        var failed = false
        func check(_ name: String, _ ok: Bool) { print((ok ? "PASS " : "FAIL ") + name); failed = failed || !ok }
        check("inline and display math", html.contains("class=\"katex\"") && html.contains("katex-display"))
        check("KaTeX fonts embedded", html.contains("data:font/woff2;base64,"))
        check("footnote list", html.contains("這是註腳的內容"))
        check("mermaid shown as source", html.contains("<pre class=\"mermaid\">") && html.contains("A[開始]"))
        check("styles included", html.contains("#doc {"))
        let plain = try PreviewProvider.render("# 只有文字", resources: URL(fileURLWithPath: args[2]))
        check("no fonts without math", !plain.contains("data:font/woff2"))
        exit(failed ? 1 : 0)
    }
}
