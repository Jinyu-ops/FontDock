# ADR 0007：字体详情弹窗、删除、分享与版本号单一来源

- 状态：已接受
- 日期：2026-12-14
- 关联：`app/src/FontDetailView.swift`、`app/src/ShareView.swift`、`app/src/Core.swift`、`VERSION`、`scripts/bump-version.sh`

## 背景

用户提出四件事：

1. 看不到字体元数据，有些要能改（比如「适合什么」）。
2. 字体入库后没有删除功能。
3. 想把安装指令从软件里复制给朋友。
4. 在公司用指令装，装到的是 0.1.0，不是最新版。

排查版本号：`build.sh` 在没有 `FONTDOCK_VERSION`、没有 `VERSION`、`git describe` 失败时硬回退 `0.1.0`。实测：本地遗留的 `app/FontDock.zip` 是 0.1.0（早于版本自动化的旧包）；GitHub Release v0.1.2 的包是 0.1.2；`git clone --depth 1` 带 tag 也能出 0.1.2。所以 0.1.0 来自「没有 .git 的源码包 / 旧 zip / 旧 App 没覆盖」，不是 CI。

## 决策

- **元数据用弹窗**：点行打开；先预览（用字体本身渲染），再「适合什么」、标签，最后是可改字段。可编辑项落 `library.json` 的覆盖字段（`displayName` / `categoryOverride` / `licenseOverride` / `licenseNote`），不改字体文件。
- **删除**：托管库的文件移到废纸篓（可恢复）；挂载目录只移除索引；批量只移除索引。删除不进 MCP、不进 CLI。
- **分享**：主窗口右上角按钮，复制「AI 安装指令」（最新 Release 直链）与「源码安装指令」。
- **版本号单一来源**：仓库根 `VERSION` 文件。`build.sh` 优先级：环境变量 > VERSION 文件 > git tag > 警告后回退。CI 校验 tag 与 VERSION 一致才发布。

## 为什么

- 字体文件里的元数据不可改，改了会和文件对不上；覆盖值放在索引层，CLI / MCP 输出优先用覆盖值。
- 废纸篓比永久删除安全，误删能恢复。
- 分享走 `releases/latest/download`：朋友不用 Xcode Command Line Tools，也避开「Download ZIP 没有 .git → 0.1.0」。
- 版本号放文件里：clone、源码包、手工构建都能拿到正确版本，不再依赖 git 元数据。

## 什么时候重新考虑

- 用户要改字体文件本身（子集化 / 改名 / 修复）：那是字体编辑，不在 scope。
- 需要「指定版本分享」：把 latest 换成钉 tag，或让分享卡片带上版本选择。
