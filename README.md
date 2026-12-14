# FontDock

**macOS 菜单栏字体库，给 AI 用的字体能力层。**

让 AI 看见、读懂、并直接用上你 Mac 上的字体。

[![](https://img.shields.io/badge/macOS-14%2B-black)](https://github.com/Jinyu-ops/FontDock/releases) [![](https://img.shields.io/github/v/release/Jinyu-ops/FontDock)](https://github.com/Jinyu-ops/FontDock/releases) [![](https://img.shields.io/github/license/Jinyu-ops/FontDock)](LICENSE)

中文 ｜ [English](README.en.md) ｜ [日本語](README.ja.md) ｜ [한국어](README.ko.md) ｜ [繁體中文](README.zh-Hant.md)

![AI 用本机字体渲染](docs/screenshots/ai-render.png)

*这张图是 AI 调用 FontDock、用你库里的「得意黑（Smiley Sans）」渲染出来的——不是截图拼的。*

## 适合谁

- **设计师 / 内容创作者**：本机收藏了几十上百款字体，想让 AI 直接拿来出图
- **用 AI 做图 / 海报 / 封面**：希望生成结果里的字是真实字体，不是系统默认
- **要核对商用授权**：交付前需要确认某款字体能不能商用

不适合：只用系统自带字体的人，或者主要用 Windows 的人（FontDock 只做 macOS）。

## 问题

你在电脑里收藏了几十上百款字体，但 AI 不认识它们：

- 它不知道你有哪些字体，只会用系统默认那几款
- 它不知道哪款能完整显示你的文案，渲染出来才发现缺字
- 它不知道字体能不能商用，交付后才发现有问题

FontDock 把这些变成 AI 能查询、能判断、能直接使用的能力。

## AI 能做什么

对着 AI 说一句「用我库里的字体做个标题」，它就能：

| 能力 | 说明 |
|---|---|
| **列出** | 你有哪些字体、每款有哪些字重、支持什么语言 |
| **判断** | 给定一段文字，哪款字体能完整覆盖，会不会缺字 |
| **商用** | 这款字体能不能商用，许可是什么 |
| **渲染** | 直接输出图片或 PDF，用你真实安装的字体 |

![字体库](docs/screenshots/library.png)

## 接入 AI

**方式一：复制提示词**（不需要改任何配置）

打开「接入 AI」页，点「复制提示词」，粘给任何能执行命令的 AI agent（Claude Code、Cursor、Codex CLI、Gemini CLI 等）。它会知道如何调用 FontDock。

**方式二：MCP**（进阶，配置一次）

点「进阶：用 MCP 接入」，复制标准 `mcpServers` 配置，粘贴到 Claude Desktop / Cursor / Windsurf 等客户端。AI 直接获得结构化的 `fontdock_*` 工具。

![接入 AI](docs/screenshots/ai-page.png)

## 人也能用

![FontDock 浮窗演示](docs/screenshots/demo.gif)


菜单栏常驻 `ƒ` 图标，点开就是字体面板：

- 搜索、预览、一键开关字体
- 激活是**临时的**：只在当前登录期间可用，退出后自动恢复，不会往系统字体文件夹里写文件
- 每款字体标出「可商用 / 不可商用 / 未知」
- 输入一段文字，列表所有字体用它渲染，直接看效果

> **和「字体簿 / Font Book」的区别**：字体簿管**安装**；FontDock 管**临时激活（不往系统字体目录写文件）+ 给 AI 查询 + 商用判断**。两者可以同时用，不冲突。

![浮窗](docs/screenshots/popover.png)

## 下载

从 [Releases](https://github.com/Jinyu-ops/FontDock/releases) 下载最新的 `FontDock.zip`：

1. 解压后把 `FontDock.app` 拖进「应用程序」
2. **首次打开：右键 `FontDock.app` → 打开**（构建未签名，macOS 会提示「无法验证开发者」）
3. 如果仍被拦截，终端运行：`xattr -d com.apple.quarantine /Applications/FontDock.app`

> **为什么需要这一步**：构建没有 Apple Developer ID 签名和公证（需要 $99/年的 Apple Developer Program 才能签名分发）。macOS 的 Gatekeeper 会拦截任何未经签名公证的下载包。不想手动绕过的话，可以跳到下面的「安装」从源码构建。

## 安装

### 让 AI 帮你装

把下面这段复制给你的 AI agent（Claude Code、Cursor、Codex CLI 等），它会自动完成下载、构建、安装：

> 克隆 https://github.com/Jinyu-ops/FontDock 到本地，进入 app 目录执行 ./build.sh 构建，把生成的 FontDock.app 移到 /Applications 并打开。如果缺少 Xcode Command Line Tools，先执行 xcode-select --install 装好。

### 手动安装

要求 macOS 14+ 与 Xcode Command Line Tools（`xcode-select --install`），无其它依赖。

```sh
git clone https://github.com/Jinyu-ops/FontDock.git
cd FontDock/app
./build.sh
open FontDock.app
```

把 `FontDock.app` 拖进「应用程序」即可常驻菜单栏。

## 命令行 / MCP

```sh
BIN="/Applications/FontDock.app/Contents/MacOS/FontDock"

# 列出字体（家族、字重、语言、许可、质量）
"$BIN" --cli list --json

# 查字体文件路径
"$BIN" --cli path --family "MiSans" --weight 400 --json

# 查一段文字有没有缺字
"$BIN" --cli coverage --family "MiSans" --text "中秋快乐" --json

# 查许可
"$BIN" --cli license --family "MiSans" --json

# 渲染图片
"$BIN" --cli render --family "MiSans" --text "中秋快乐" --out /tmp/out.png --json

# 启动 MCP 服务
"$BIN" --mcp
```

完整 CLI、MCP 工具与客户端配置见 [app/README.md](app/README.md)。

## 项目结构

```
app/          SwiftUI 源码、build.sh、CLI / MCP / 渲染器
app/assets/   应用图标
docs/         产品说明、ADR、开发记录、测试矩阵
fonts/        测试用字体（各自许可，见 fonts/README.md）
VERSION       版本号唯一来源（build.sh 优先读它，没有 .git 也能拿到正确版本）
scripts/      版本号 bump 等脚本
SKILL.md      给 DSH / AI 的 FontDock skill
DETAILS.md    字体生态与实测台账
```

## 许可证

代码以 [MIT](LICENSE) 许可发布。

`fonts/` 中的测试字体版权归各自作者，许可见 [fonts/README.md](fonts/README.md)，不随本项目授权。

字体文件里通常只写「All rights reserved」，读不到「免费商用」声明，所以「可商用」标注是启发式判断，不构成法律意见，商用前请自行核对字体官方许可。
