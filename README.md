# FontDock 源码包

macOS 14+ 菜单栏字体库：会话级激活、字体家族合并、字体渲染，以及给 AI 用的 CLI / MCP 接口。

## 目录

- `app/`：SwiftUI 源码、`build.sh`、CLI / MCP / 渲染器
- `app/README.md`：完整功能、CLI、MCP、PPT 说明
- `docs/`：产品说明、ADR、测试矩阵
- `DETAILS.md`：字体生态与实测台账
- `SKILL.md`：给 DSH / AI 的 FontDock skill
- `fonts/`：仅测试用字体，见 `fonts/README.md`

## 构建

要求：macOS 14+、Xcode Command Line Tools（`xcode-select --install`）。

```sh
cd app
./build.sh
open FontDock.app
```

不需要 npm、Python 或第三方依赖。

## 自测

```sh
cd app
./FontDock.app/Contents/MacOS/FontDock --selftest ../fonts/Bungee-Regular.ttf
./FontDock.app/Contents/MacOS/FontDock --group-test ../fonts/Inter-300.ttf ../fonts/Inter-400.ttf ../fonts/Inter-700.ttf
```

## AI / MCP

```sh
BIN="$PWD/FontDock.app/Contents/MacOS/FontDock"
"$BIN" --cli list --json
"$BIN" --cli render --family "Bungee" --text "FontDock" --out /tmp/title.png --json
"$BIN" --mcp
```

MCP / Claude / DSH 配置见 `app/README.md` 和 `app/mcp.json.example`。

## 说明

- 包里不含 `FontDock.app`、`app/build/`、演示库或临时数据。
- 字体使用会写入 `~/Library/Application Support/FontDock`；测试时可用 `--data-root` 指向独立目录。
- 开源许可证尚未选定，发布前请补 `LICENSE`。
