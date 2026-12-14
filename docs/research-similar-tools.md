# 類似工具調查（2026-12-14）

調查 macOS 上的 Markdown 閱讀器與編輯器，找出 MD Reader 還沒有、值得做的功能。資料來自各 App Store 頁面、官方 GitHub 與官網。很多新的 App Store 閱讀器評論很少，所以它們的功能是開發者自己的說法，沒有獨立驗證。

## 工具一覽

| 工具 | 類型 | 價格 | 重點功能 |
|---|---|---|---|
| [Marked 2](https://marked2app.com/) | 閱讀器 | US$13.99 | 搭配任何編輯器即時預覽、自動捲到正在編輯的位置、9 套樣式加自訂 CSS、匯出、字數與重複字檢查 |
| [Minimal.md](https://apps.apple.com/app/id6808280979) | 閱讀器 | 免費 | 給人與 AI agent 產出的文件用、檔案一變就更新且保留閱讀位置、唯讀、Quick Look |
| [Mud](https://apps.apple.com/us/app/mud-mark-up-or-down/id6759427937?mt=12) | 閱讀器 | 免費、開源 | 空白鍵切換渲染與原始碼（含行號）、存檔或 Claude Code 寫入時自動重載、註解存成 footnote、CLI 轉 HTML |
| [QuickMD](https://apps.apple.com/app/quickmd/id6757681819) | 閱讀器 | 免費 | LaTeX 數學、Mermaid 圖、footnote |
| [Telescopo](https://apps.apple.com/app/id6747908871) | 閱讀器 | 免費加內購 | Mermaid、LaTeX，也能看 JSON |
| [Smackdown](https://apps.apple.com/us/app/smackdown-markdown-viewer/id6747908871?mt=12) | 閱讀器 | US$1.99 | 主題、搜尋、Quick Look |
| [Quick Markdown Viewer](https://apps.apple.com/bn/app/quick-markdown-viewer/id6761271951) | 閱讀器 | 免費 | Quick Look、命令列啟動器 |
| [QLMarkdown](https://github.com/sbarex/QLMarkdown) | Quick Look 外掛 | 免費、開源 | Finder 按空白鍵預覽、Mermaid、主題、CLI。沙盒限制讓本機圖片常顯示不出來 |
| [Typora](https://support.typora.io/What's-New-1.13/) | 編輯器（所見即所得） | 付費 | Mermaid 11、MathJax 4、大綱面板、匯出 PDF（含書籤）/HTML/圖片、字數 |
| [MacDown](https://github.com/MacDownApp/macdown) | 編輯器（左右分割） | 免費、開源 | 即時預覽、Mermaid 與 Graphviz、TeX 數學、自訂 CSS、可開關的語法擴充 |
| [MarkEdit](https://github.com/MarkEdit-app/MarkEdit) | 編輯器 | 免費、開源 | 像 TextEdit 一樣輕、百萬行也快、分頁、Shortcuts 與 AppleScript、Quick Look |
| [MarkText](https://github.com/marktext/marktext) | 編輯器 | 免費、開源 | 專注模式、打字機模式、大綱、匯出 HTML/PDF |

## MD Reader 已經有的

GitHub 風格排版、深淺色、語法上色、左右分割編輯與同步捲動、搜尋、外部修改偵測、保留 CRLF、離線、不執行檔案裡的 script。

## 還沒有的功能

依對本專案的價值排序。最常見的用途是閱讀 Claude Code 等 AI 工具寫出的文件。

2026-12-14 更新：除了字數統計與專注／打字機模式，下表功能都已實作。

| 功能 | 誰有 | 價值 | 工作量 | 備註 |
|---|---|---|---|---|
| 即時重新載入，保留閱讀位置 | Marked 2、Minimal.md、Mud、QuickMark | 高 | 小到中 | 目前要切回視窗才重載。有文章指出 Claude Code 以 atomic 方式寫檔，會讓部分閱讀器的即時預覽失效，所以要監看路徑，不能監看檔案本身 |
| Mermaid 圖與 LaTeX 數學 | Typora、MacDown、QuickMD、Telescopo、QLMarkdown | 高 | 中 | AI 寫的文件常有 Mermaid 圖。要內建 mermaid 與 KaTeX，app 會變大幾 MB |
| 大綱／目錄側欄 | Typora、MarkText | 中高 | 中 | 長文件好跳轉，可以從現有的標題 id 產生 |
| Quick Look（Finder 按空白鍵預覽） | QLMarkdown、Minimal.md、MarkEdit 等 | 中高 | 中到大 | 要做 app extension，會受沙盒限制，本機圖片可能顯示不出來 |
| 匯出 PDF、列印 | Typora、Marked 2、MarkText | 中 | 小 | WKWebView 內建產生 PDF 與列印的功能 |
| Footnote | QuickMD | 中 | 小 | marked 有現成的擴充 |
| 視窗分頁 | MarkEdit | 中 | 很小 | macOS 原生視窗分頁幾乎免費 |
| 命令列啟動（`mdr file.md`） | Quick Markdown Viewer、Mud | 低到中 | 很小 | 其實就是 `open -a "MD Reader"` |
| 主題與自訂 CSS | Marked 2、MacDown、Smackdown | 低到中 | 小到中 | |
| 字數統計 | Marked 2、Typora | 低 | 小 | |
| 專注／打字機模式 | MarkText | 低 | 小 | 偏寫作，跟「閱讀為主」的定位較遠 |
