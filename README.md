# FontDock

macOS 菜单栏字体库。导入自己的字体，一键激活给所有软件用，也能交给 AI 调用。

![主窗口](docs/screenshots/library.png)

## 为什么做它

Mac 上管理自己收集的字体一直很别扭：装进系统要手动拷文件、用完还得删；
想让自己常用的字体在所有软件里出现，得重启应用；AI 想用本机字体，更是只能靠猜。

FontDock 把这些放进菜单栏——导入、预览、激活、输出给 AI，都在一个地方。

## 功能

- **菜单栏常驻**：点 `ƒ` 图标弹出面板，搜索、预览、开关字体
- **会话级激活**：字体只在当前登录会话注册，不写系统字体目录，退出即失效
- **预览即所见**：输入一段文字，列表所有字体用它渲染，直接看效果
- **可商用标注**：每个字体标出「可商用 / 不可商用 / 未知」，另附质量体检
- **给 AI 用**：一行提示词或 MCP 配置，AI 就能列出、确定、渲染、查许可
- **多语言**：简体/繁体中文、英语、日语、韩语、德语、法语、西班牙语、葡萄牙语、俄语、意大利语

![浮窗](docs/screenshots/popover.png)

## 安装

要求 macOS 14+ 与 Xcode Command Line Tools（`xcode-select --install`），无其它依赖。

```sh
git clone https://github.com/Jinyu-ops/FontDock.git
cd FontDock/app
./build.sh
open FontDock.app
```

把 `FontDock.app` 拖进「应用程序」即可常驻菜单栏。

## 使用

- 菜单栏 `ƒ`：左键弹层，右键菜单
- **字体库**：导入字体（⌘O 或右键菜单）、搜索筛选、右边开关激活
- **接入 AI**：复制提示词粘给 AI，或展开 MCP 配置
- **设置**：字体库位置、界面语言、退出时是否停用

首次启动会引导选择字体存放位置，并可以扫描本机已有字体选择性导入。

## 命令行 / MCP

```sh
BIN="/Applications/FontDock.app/Contents/MacOS/FontDock"

# 列出字体
"$BIN" --cli list --json

# 渲染一段文字
"$BIN" --cli render --family "Bungee" --text "Hello" --out /tmp/hello.png --json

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
SKILL.md      给 DSH / AI 的 FontDock skill
DETAILS.md    字体生态与实测台账
```

## 许可证

代码以 [MIT](LICENSE) 许可发布。

`fonts/` 中的测试字体版权归各自作者，许可见 [fonts/README.md](fonts/README.md)，不随本项目授权。

字体文件里通常只写「All rights reserved」，读不到「免费商用」声明，所以「可商用」标注是启发式判断，不构成法律意见，商用前请自行核对字体官方许可。
