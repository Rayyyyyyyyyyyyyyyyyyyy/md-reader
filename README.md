# MD Reader

macOS 上的輕量 Markdown 閱讀器，可以設成 `.md` 的預設開啟程式，取代 Xcode 或文字編輯。

- 雙擊 `.md` 檔即開成渲染好的頁面，跟隨系統深淺色。
- `⌘E` 切換編輯模式：左邊原始碼、右邊即時預覽，兩邊同步捲動。`⌘S` 存檔，關閉前會提醒未存的變更。
- 完全離線，Markdown 由內建的 [marked](https://github.com/markedjs/marked) 轉換。
- 支援 Apple 晶片與 Intel，需要 macOS 14 以上。

## 安裝

1. 打開 `MD-Reader.dmg`，把 MD Reader 拖進 Applications。
2. 這個 app 沒有經過 Apple 公證，第一次開啟會被擋下。到「系統設定 → 隱私權與安全性」按「強制打開」，或在終端機執行：
   ```sh
   xattr -dr com.apple.quarantine "/Applications/MD Reader.app"
   ```
3. 直接開啟 app 時，它會詢問要不要設為 `.md` 的預設開啟程式。

## 從原始碼建置

```sh
./build.sh
```

需要 Xcode Command Line Tools。腳本會建出 universal app 與 `dist/MD-Reader.dmg`，安裝到 `~/Applications`，並設為 `.md` 的預設開啟程式。App 圖示由 `icon.swift` 產生。

同步捲動的測試：在 `test/` 執行 `npm i playwright-core` 後跑 `test/run.sh`。
