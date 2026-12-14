# FontDock 开发文档

> 状态：已开源（2026-12-13）
> 代码位置：仓库根目录 `app/`

## 文档索引

| 文档 | 内容 |
|---|---|
| [ADR 0001](adr/0001-tech-stack.md) | 技术栈：SwiftUI + AppKit，不做 DSH 插件 |
| [ADR 0002](adr/0002-scope.md) | v1 范围冻结（做/不做/验收） |
| [ADR 0003](adr/0003-distribution.md) | 分发：Developer ID + 公证，不上 MAS |
| [ADR 0004](adr/0004-data-sources.md) | 数据源：fontsource 元数据 + google/fonts 全量字体 |
| [ADR 0005](adr/0005-visual-direction.md) | 视觉：macOS 原生工具风 |
| [ADR 0006](adr/0006-ai-gate-and-activation.md) | AI 门禁：激活是意图，不是进程状态 |
| [ADR 0007](adr/0007-font-management.md) | 详情弹窗、删除、分享、版本号单一来源 |
| [ADR 0008](adr/0008-style-and-cache.md) | 字体风格识别与行缩略图缓存 |
| [wireframes.md](wireframes.md) | 菜单栏 + 主窗口线框与状态 |
| [test-matrix.md](test-matrix.md) | App 可见性/冲突/崩溃测试矩阵 |
| [../DETAILS.md](../DETAILS.md) | 30+ 条细节台账与已验证事实 |

## v1 一句话

macOS 14+ 菜单栏小工具：浏览 2,258 个开源字体，按 family 一键开关，字体只在 App 运行期间对系统可见，退出即卸载；崩溃可对账。

## 冻结决策

1. 原生 SwiftUI + AppKit（不用 Tauri/Electron/DSH 插件）。
2. 只做 macOS；只做 Google Fonts 全量；family 级开关。
3. Developer ID 直发 + 公证；不上 Mac App Store。
4. 目录来自 fontsource 快照，字体文件来自 google/fonts（全量 ttf，非子集）。
5. 视觉走 macOS 原生，不套 Web 设计系统。

## 下一步（P0 收尾）

- [ ] 用空白 SwiftUI 菜单栏壳 + 现有引擎，验证同进程内 `NSStatusItem` 与 session 注册共存。
- [ ] 跑 `test-matrix.md` 的 P1 门槛项（PS / Figma / Word / Chrome）。
- [ ] 确认开发者账号与公证路径；没有则先 ad-hoc 自用。
