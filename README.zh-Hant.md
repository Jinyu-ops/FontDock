# FontDock

[中文](README.md) ｜ [English](README.en.md) ｜ [日本語](README.ja.md) ｜ [한국어](README.ko.md) ｜ 繁體中文

**讓你的 AI 看見、讀懂、並直接用上本機字體。**

![AI 用本機字體渲染](docs/screenshots/ai-render-zh-hant.png)

*這張圖是 AI 呼叫 FontDock、用你庫裡的「霞鶩文楷」渲染出來的——不是截圖拼的。*

## 問題

你在電腦裡收藏了幾十上百款字體，但 AI 不認識它們：

- 它不知道你有哪些字體，只會用系統預設那幾款
- 它不知道哪款能完整顯示你的文案，渲染出來才發現缺字
- 它不知道字體能不能商用，交付後才發現有問題

FontDock 把這些變成 AI 能查詢、能判斷、能直接使用的能力。

## AI 能做什麼

對著 AI 說一句「用我庫裡的字體做個標題」，它就能：

| 能力 | 說明 |
|---|---|
| **列出** | 你有哪些字體、每款有哪些字重、支援什麼語言 |
| **判斷** | 給定一段文字，哪款字體能完整覆蓋，會不會缺字 |
| **商用** | 這款字體能不能商用，許可是什麼 |
| **渲染** | 直接輸出圖片或 PDF，用你真實安裝的字體 |

![字體庫](docs/screenshots/library-zh-hant.png)

## 接入 AI

**方式一：複製提示詞**（不需要改任何設定）

打開「接入 AI」頁，點「複製提示詞」，貼給任何能執行指令的 AI agent（Claude Code、Cursor、Codex CLI、Gemini CLI 等）。

**方式二：MCP**（進階，設定一次）

點「進階：用 MCP 接入」，複製標準 `mcpServers` 設定，貼到 Claude Desktop / Cursor / Windsurf 等客戶端。

![接入 AI](docs/screenshots/ai-page-zh-hant.png)

## 人也能用

![FontDock 浮窗示範](docs/screenshots/demo.gif)


選單列常駐 `ƒ` 圖示，點開就是字體面板：

- 搜尋、預覽、一鍵開關字體
- 啟用是**暫時的**：只在登入期間有效，登出後自動恢復，不會寫入系統字體資料夾
- 每款字體標出「可商用 / 不可商用 / 未知」
- 輸入一段文字，列表所有字體用它渲染，直接看效果

![浮窗](docs/screenshots/popover-zh-hant.png)

## 下載

從 [Releases](https://github.com/Jinyu-ops/FontDock/releases) 下載最新的 `FontDock.zip`：

1. 解壓後把 `FontDock.app` 拖進「應用程式」
2. **首次開啟：右鍵 `FontDock.app` → 打開**（建置未簽名，macOS 會提示「無法驗證開發者」）
3. 若仍被攔截，終端執行：`xattr -d com.apple.quarantine /Applications/FontDock.app`

> **為什麼需要這一步**：建置沒有 Apple Developer ID 簽章與公證（需要 $99/年的 Apple Developer Program 才能簽章發佈）。macOS 的 Gatekeeper 會攔截任何未經簽章公證的下載包。不想手動繞過的話，可以跳到下面的「安裝」從原始碼建置。

## 安裝

### 讓 AI 幫你裝

把下面這段複製給你的 AI agent（Claude Code、Cursor、Codex CLI 等），它會自動完成下載、建置、安裝：

> 複製 https://github.com/Jinyu-ops/FontDock 到本機，進入 app 目錄執行 ./build.sh 建置，把產生的 FontDock.app 移到 /Applications 並開啟。如果缺少 Xcode Command Line Tools，先執行 xcode-select --install 裝好。

### 手動安裝

需要 macOS 14+ 與 Xcode Command Line Tools（`xcode-select --install`），無其它依賴。

```sh
git clone https://github.com/Jinyu-ops/FontDock.git
cd FontDock/app
./build.sh
open FontDock.app
```

把 `FontDock.app` 拖進「應用程式」即可常駐選單列。

## 命令列 / MCP

```sh
BIN="/Applications/FontDock.app/Contents/MacOS/FontDock"

# 列出字體
"$BIN" --cli list --json

# 查字體檔案路徑
"$BIN" --cli path --family "MiSans" --weight 400 --json

# 查一段文字有沒有缺字
"$BIN" --cli coverage --family "MiSans" --text "中秋快樂" --json

# 查許可
"$BIN" --cli license --family "MiSans" --json

# 渲染圖片
"$BIN" --cli render --family "MiSans" --text "中秋快樂" --out /tmp/out.png --json

# 啟動 MCP 服務
"$BIN" --mcp
```

完整 CLI、MCP 工具與客戶端設定見 [app/README.md](app/README.md)。

## 專案結構

```
app/          SwiftUI 原始碼、build.sh、CLI / MCP / 渲染器
app/assets/   應用圖示
docs/         產品說明、ADR、開發記錄、測試矩陣
fonts/        測試用字體（各自許可，見 fonts/README.md）
SKILL.md      給 DSH / AI 的 FontDock skill
DETAILS.md    字體生態與實測記錄
```

## 許可證

程式碼以 [MIT](LICENSE) 許可發佈。

`fonts/` 中的測試字體版權歸各自作者，許可見 [fonts/README.md](fonts/README.md)，不隨本專案授權。

字體檔案裡通常只寫「All rights reserved」，讀不到「免費商用」聲明，所以「可商用」標註是啟發式判斷，不構成法律意見，商用前請自行核對字體官方許可。
