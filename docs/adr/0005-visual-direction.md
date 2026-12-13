# ADR 0005：视觉走 macOS 原生工具风

- 状态：已接受
- 日期：2026-12-13
- 关联：wireframes.md、ADR 0001

## 背景

这是每天开合多次的系统工具，不是展示型产品。视觉目标：**安静、密度高、键盘友好、预览可信**。不套 PixiuDesk/Web 设计系统，避免两套组件与两套审美互相拉扯。

## 原则

1. **原生优先**：能用系统控件就用（`NSSearchField`、`List`、`Toggle`、`NavigationSplitView`），不自绘按钮。
2. **密度优先**：列表行 36–40pt；侧栏 220pt；右栏 280–320pt；菜单栏弹层 320×420。
3. **预览即真相**：预览区用 CoreText 直接绘制所选字体，chrome 用系统字体；不拿截图/网页冒充。
4. **层级靠留白和分隔线**，不靠阴影、渐变、发光。
5. **键盘优先**：↑↓ 选择、空格开关、⌘F 搜索、⌘⇧D 全部关闭、Esc 关闭弹层。
6. **一处强调色**：系统 accent color；许可/冲突用系统语义色（红/橙/绿），不自定义品牌色。

## 颜色与字体

| 用途 | 取值 |
|---|---|
| 背景 | `windowBackgroundColor` / `controlBackgroundColor` |
| 文本 | `labelColor` / `secondaryLabelColor` / `tertiaryLabelColor` |
| 分隔 | `separatorColor` |
| 强调 | `controlAccentColor` |
| 警示 | `systemOrange` / `systemRed` |
| UI 字体 | 系统字体（SF Pro），字号 11–13 |
| 预览字体 | 所选字体，字号可调 12–96 |

深色/浅色自动跟随系统；不提供独立主题。

## 组件清单（原生）

- `NSStatusItem` + `NSPanel`（菜单栏弹层）
- `NSSearchField`（搜索，带清除）
- `NavigationSplitView`（三栏）
- `List` / `LazyVStack`（2,258 行虚拟化）
- `Toggle`（`.switch` 样式）
- `PreviewCanvas`（CoreText 绘制）
- `ConflictBanner`（橙色，带“仍要激活”/“跳过”）
- `DownloadProgress`（细进度条 + 取消）
- `EmptyState`（一句话 + 一个动作）
- `LicenseBadge`（OFL/Apache/UFL/MIT/CC0）

## 明确不做

- 紫色渐变、玻璃拟态、发光边框、超大标题。
- 表情符号当图标；用 SF Symbols。
- 首次启动的多页 onboarding；最多一条提示。
- 自定义主题/皮肤系统。
- 网页式 hover 卡片与阴影堆叠。

## 无障碍

- 每行有 `accessibilityLabel`（family + 状态）。
- 全键盘可达；焦点环用系统样式。
- 对比度遵循系统语义色；支持“降低透明度/减少动态效果”。
- 预览区支持 VoiceOver 读出 family 与许可。

## 品牌

- App 图标：单字形标识（可用一个 “F” 或字重对比的 “a”），不做复杂插画。
- 名称：FontDock；菜单栏图标用 SF Symbol `textformat` 或自绘单色字形。
