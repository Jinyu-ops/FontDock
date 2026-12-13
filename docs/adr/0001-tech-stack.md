# ADR 0001：技术栈用 SwiftUI + AppKit，不做 DSH 插件

- 状态：已接受
- 日期：2026-12-13
- 关联：DETAILS.md、ADR 0002

## 背景

核心能力是系统级字体注册（CoreText `CTFontManager`）、菜单栏常驻、以及“App 关闭即卸载”的生命周期。DSH 插件的 client 端是 Web 页面里的 React 插槽，host 端是 Node 服务；没有菜单栏、没有登录项，生命周期跟随 DSH 进程。若走插件，仍需原生 helper 完成注册，等于“Web 壳 + Node 宿主 + 原生核”，并不省事。

## 选项

| 方案 | 系统能力 | UI 迭代 | 体积 | 代价 |
|---|---|---|---|---|
| **SwiftUI + AppKit** | 最好，CoreText 直连 | 中 | 小（<20MB） | 需要 SwiftUI/AppKit 经验 |
| Tauri 2 + React/shadcn | 需 Rust↔CoreText 桥或 Swift helper | 快，复用 Web 经验 | 中（WebView + Rust） | 三语言（TS/Rust/Swift），打包复杂 |
| Electron | 需 native 模块 | 快 | 大（100MB+） | 内存、签名、体验都差 |
| DSH 插件 | 无菜单栏/登录项 | 快（Web） | 依赖 DSH | 生命周期耦合，仍需原生 helper |

## 决定

**原生 macOS App：SwiftUI 为主体，菜单栏用 AppKit（`NSStatusItem` + `NSPanel`）。**

- 最低系统：macOS 14（`@Observable`、`SMAppService` 可用）。
- 包管理：Swift Package Manager；模块见 ADR 0002 的架构。
- 不引入 WebView 做 UI；预览用 CoreText 直接绘制。

## 理由

1. CoreText 调用在同一进程，注册/注销/枚举没有 IPC 与权限折损。
2. 菜单栏、登录项、单实例锁、公证都是原生路径，坑最少。
3. 体积和内存小，适合常驻工具。
4. 避免“Web 壳 + 原生 helper”的两套生命周期，崩溃对账只需管一个进程。

## 代价

- UI 迭代比 Web 慢；不能用 shadcn 组件，需要自己维护少量原生组件。
- 未来上 Windows 要重写 UI/注册层（v1 不做）。
- 需要处理 AppKit 与 SwiftUI 的桥接（`NSHostingView`、`NSPanel` 焦点）。

## 验证

用空白 SwiftUI 菜单栏壳 + 现有 `fontdock` 引擎，确认：`NSStatusItem` 常驻、`NSPanel` 可键盘聚焦、同进程 session 注册/注销正常、退出时能触发清理。
