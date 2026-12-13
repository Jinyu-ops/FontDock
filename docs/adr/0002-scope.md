# ADR 0002：v1 范围冻结

- 状态：已接受
- 日期：2026-12-13
- 关联：ADR 0001、wireframes.md、test-matrix.md

## 背景

“收录市面上所有字体”不可定义、不可维护；先把一个可验证的闭环做扎实，再扩目录。

## 做（v1）

| 能力 | 说明 |
|---|---|
| 目录 | Google Fonts 全量 2,258 family（fontsource 快照） |
| 下载 | 按 family 按需下载全量 ttf/otf，SHA256 校验，落本地 vault |
| 开关 | family 级注册/注销（`.session`），支持集合批量开关 |
| 生命周期 | 启动重放“意图集”；正常退出全量注销；SIGKILL 后下次启动对账 |
| 菜单栏 | 搜索、已激活列表、单行开关、全部关闭、打开主窗口 |
| 主窗口 | 三栏：侧栏 / 字体列表 / 预览与许可 |
| 冲突 | 与已装字体同名时检测并提示，不静默 |
| 单实例 | 文件锁；避免互相注销 |
| 许可 | 展示 license/source；随包附 LICENSES |
| 更新 | Sparkle 2（P4 再做） |

## 不做（v1）

- Windows / Linux。
- Adobe 自动激活插件。
- 字体编辑、子集化、静态实例生成。
- 替换系统 UI 字体。
- 云同步、账号、遥测。
- Fontshare / 独立厂商（v2 再评估；ITF FFL 不打包）。
- 全量预下载（只做按需 + 可选“当前集合预下载”）。

## 架构边界

```
UI（SwiftUI + AppKit）
  └─ AppState（@MainActor，@Observable）
       └─ Core（纯 Swift，无 UI/AppKit）
            ├─ CatalogIndex
            ├─ FontVault
            ├─ Downloader
            ├─ SessionRegistrar（协议，macOS 实现用 CoreText）
            └─ Journal
```

- Core 不 import SwiftUI/AppKit；OS/网络能力通过 protocol 注入。
- 状态机：`idle → registering → active → unregistering → failed`。
- journal 与 active set 只有一个写入口（Store）。

## 验收标准（P4 结束）

1. 冷启动 2 秒内出目录，2,258 行滚动不卡，搜索 <100ms。
2. 开关一个 family 后，PS/Figma/Word/Chrome 至少各一台可见（允许重启应用后生效，需记录）。
3. 退出 App 后字体不可见；SIGKILL 后重启 App 能对账清理。
4. 与已装同名字体冲突时有明确提示，不静默失败。
5. 下载失败/文件损坏/许可缺失都有可操作错误提示。
6. 公证后的包在干净机器上首次启动可用。

## 代价

- 只覆盖 Google Fonts；用户想要的其他开源字体（IBM Plex 以外的独立项目、Fontshare）要等 v2。
- 不做自动激活，Adobe 用户需要手动开关。
