<p align="center"><img src="docs/icon.png" width="120" alt="MD Reader icon"></p>

<h1 align="center">MD Reader</h1>

<p align="center">macOS 上的輕量 Markdown 閱讀器。雙擊 <code>.md</code> 就開成排版好的頁面，不再跳出 Xcode、文字編輯或 IDE。</p>

<p align="center"><img src="docs/screenshot.png" width="760" alt="MD Reader 閱讀畫面"></p>

## 功能

- **閱讀**：標題、表格、程式碼區塊、引用、任務清單、圖片都會正確排版，支援 GitHub 風格的 Markdown。
- **深淺色**：跟隨系統外觀自動切換，inline code 有明顯的底色與字色。
- **語法上色**：有標語言的程式碼區塊（例如 ```` ```swift ````）依語法上色，支援常用的約 40 種語言。
- **編輯**：按 `⌘E` 切成左右分割，左邊改原始碼，右邊即時預覽，兩邊依段落同步捲動。
- **不會弄丟變更**：有未存的變更時，視窗關閉鈕會出現圓點。關視窗或結束 app 前會詢問是否儲存。
- **外部修改**：檔案被其他程式改過時，切回視窗會自動載入新內容；若你也有未存的變更，存檔前會先警告，不會默默蓋掉對方。
- **保留換行格式**：Windows 換行（CRLF）的檔案存檔後仍是 CRLF。
- **搜尋**：`⌘F` 開啟搜尋框，Enter 找下一個，Shift-Enter 找上一個，Esc 關閉。
- **連結**：外部連結用預設瀏覽器開，`.md` 連結開新視窗，目錄連結跳到同頁標題。相對路徑的圖片會正常顯示。
- **安全**：檔案裡夾帶的 script 不會執行。
- **離線**：不需要網路，Markdown 由內建的 [marked](https://github.com/markedjs/marked) 轉換，語法上色用內建的 [highlight.js](https://highlightjs.org)。

## 安裝

需要 macOS 14 以上，支援 Apple 晶片與 Intel。

1. 到 [Releases](https://github.com/Rayyyyyyyyyyyyyyyyyyyy/md-reader/releases/latest) 下載 `MD-Reader.dmg`，打開後把 **MD Reader** 拖進 **Applications**。
2. 這個 app 沒有經過 Apple 公證，第一次開啟會被系統擋下。擇一處理：
   - 到「系統設定 → 隱私權與安全性」，在下方按「強制打開」。
   - 或在終端機執行：
     ```sh
     xattr -dr com.apple.quarantine "/Applications/MD Reader.app"
     ```
3. 直接開啟 app 時，它會詢問要不要設為 `.md` 的預設開啟程式，按「設為預設」即可。

事後想手動切換預設程式：在 Finder 對任一 `.md` 檔按「取得資訊」，在「打開檔案的應用程式」選擇 app，再按「全部更改」。

## 快捷鍵

| 按鍵 | 動作 |
|---|---|
| `⌘O` | 開啟檔案 |
| `⌘E` | 切換編輯模式 |
| `⌘F` | 搜尋 |
| `⌘G` / `⇧⌘G` | 下一個 / 上一個符合項目 |
| `⌘S` | 儲存 |
| `⌘W` | 關閉視窗 |
| `⌘Z` / `⇧⌘Z` | 復原 / 重做 |
| `⌘Q` | 結束 |

## 從原始碼建置

需要 Xcode Command Line Tools（`xcode-select --install`），不需要完整的 Xcode。

```sh
./build.sh
```

這個指令會：

1. 編譯 Apple 晶片與 Intel 的 universal app，放在 `build/MD Reader.app`。
2. 產生 `dist/MD-Reader.dmg`。
3. 安裝到 `~/Applications/MD Reader.app`，並設為 `.md` 的預設開啟程式。

## 專案結構

| 檔案 | 用途 |
|---|---|
| `main.swift` | 整個 app：視窗、渲染、編輯、存檔、同步捲動 |
| `Info.plist` | App 資訊與 `.md` 檔案類型註冊 |
| `vendor/` | 第三方函式庫：marked 18.4.1、highlight.js 11.12.0 與它的 GitHub 配色 |
| `icon.swift` | 產生 App 圖示 |
| `set-default.swift` | 建置時把 app 設為 `.md` 預設開啟程式 |
| `build.sh` | 建置、打包 dmg、安裝 |
| `.github/workflows/release.yml` | 推版本 tag 時自動建置並發布 Release |
| `test/` | 同步捲動的無頭瀏覽器測試 |

## 發布新版本

推一個 `v` 開頭的 tag，GitHub Actions 就會在 macOS 上建置 dmg 並建立 Release：

```sh
git tag v1.1
git push origin v1.1
```

版本號取自 tag，不必改 `Info.plist`。Release 說明會依 commit 自動產生。

## 測試

同步捲動與語法上色的測試用 Playwright 在本機跑：

```sh
cd test
npm i playwright
npx playwright install chromium-headless-shell
./run.sh
```

要改用其他 Chromium，設定 `CHROMIUM_PATH` 環境變數即可。

## 已知限制

- App 未經 Apple 公證，第一次開啟要手動放行（見〈安裝〉）。公證需要付費的 Apple Developer 帳號。

## 授權

內建的 marked 採 MIT 授權，highlight.js 採 BSD-3-Clause 授權，版權聲明都保留在 `vendor/` 內各檔案開頭。
