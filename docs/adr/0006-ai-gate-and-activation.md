# ADR 0006：AI 门禁——激活是意图，不是进程状态

- 状态：已接受
- 日期：2026-12-14
- 关联：`app/src/AIGate.swift`、`SKILL.md`、`app/src/CLI.swift`、`app/src/MCP.swift`

## 背景

用户反馈：入库后把字体的激活开关关掉，AI 仍然能拿它渲染。

排查发现两层原因：

1. UI 用 `CTFontManagerRegisterFontsForURL(_, .session, _)` 注册字体。实测（两个最小 Swift 程序，一个注册一个查询）：另一个进程的 `CTFontManagerCopyAvailableFontURLs` 看不到该字体。`.session` 注册只在本进程有效。
2. CLI / MCP 的 `path` / `render` / `preview` / `coverage` / `export` 直接按文件路径渲染，从不读 `library.json` 里的 `active`。

也就是说，开关只影响 FontDock 自己，对 AI 两条入口都是摆设。

## 决策

- **`active`（library.json）是唯一的授权意图**：UI 写它，CLI 和 MCP 读它。
- 用字体的命令过三道门禁：字体已激活、FontDock 在运行、对应 AI 权限开关打开。
- App 是否运行用单实例锁判断（`instance.lock` 的 `flock`），不用 `NSRunningApplication`——CLI 自己也在 `com.jinyu.fontdock` 下，会把自己当成 App。
- 权限面扩到四个：读取、渲染、写库、激活；CLI 与 MCP 都受约束，不再是「MCP 拦、CLI 放行」。
- 退出码固定：`3` 字体未激活、`4` AI 权限关闭、`5` FontDock 未运行。

## 为什么不改注册作用域

把 `.session` 改成 `.user` 会把字体注册进用户级（退出 App 也不恢复），违背「退出即卸载」，而且仍然绕不过「AI 直接读文件渲染」——门禁必须在读文件之前做，不能依赖系统注册状态。

## 什么时候重新考虑

- 用户要求「App 没开时 AI 也能用已激活字体」：把 App 运行检查变成设置项，默认仍关。
- 需要区分「人手工跑 CLI」和「AI 调 CLI」：现在一刀切，会连手工终端一起挡；真需要再引入调用方标记。
