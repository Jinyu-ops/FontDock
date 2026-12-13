# FontDock 细节台账

> 目的：把"做一个开源字体库 + 会话级开关"从概念落到可执行。每条给状态：**已定**（有决定）/ **已验证**（有实测）/ **待验证**（需实验）/ **风险**。
> 最后更新：2026-12-13

---

## 一、开源生态结论

**没有一个项目能直接当产品用；但零件可以拼。**

| 项目 | 许可 / 活跃度 | 能用的部分 | 不能直接用的原因 |
|---|---|---|---|
| [benwiggy/font-manager](https://github.com/benwiggy/font-manager) | MIT，Swift，215 行，2024-07 | 注册/注销/枚举的完整 CLI 思路 | 用的是 `.persistent`（跨登录保留），不是 `.session`；无目录、无 UI |
| [FontSwitch](https://github.com/jptorodev/fontswitch) | MIT，Swift 6，macOS 15+，2 星，2025-09 | 菜单栏 App 架构：NSStatusItem / NSPanel / 快捷键 / Sparkle | 核心是"改选中文本字体 + 隐藏已装字体"，不是会话激活 |
| [fontsource](https://github.com/fontsource/fontsource) | MIT，6.3k 星，活跃 | 2,258 个 family 的元数据、许可、分类、变体、更新检测 | 它的 ttf 是**按 subset 切过的**（实测 latin 版缺西里尔），不能当桌面字体 |
| [google/fonts](https://github.com/google/fonts) | 数据源（OFL/Apache） | 全量可变 ttf（jsDelivr 可取，实测 Inter 876KB 含西里尔） | 需要自建 family → 文件索引；递归 tree 会被 GitHub 截断 |
| [fontlaborg/fontlift](https://github.com/fontlaborg/fontlift) | Apache-2.0，Rust，0 星，活跃 | 校验器、journal、Windows 注册表逻辑 | `FontScope` 只有 System/User，install 是**复制进字体目录**，不满足"不安装" |
| [typium/fonttry](https://pypi.org/project/fonttry/) | **GPL-3.0**，Python | 会话注册 + 编译 .glyphs/.designspace 的现成实现 | GPL 传染，不能嵌进闭源 App；GitHub 仓库已 404 |
| [FontManager/font-manager](https://github.com/FontManager/font-manager) | GPL-3.0，1.1k 星，C | Linux GTK 字体管理器，功能参考 | 仅 Linux |
| [706972745/FontManager](https://github.com/706972745/FontManager) | GPL-3.0，Python，61 星 | Windows 字体管理器，含"一键启停/分组/在线字体/MCP" | 仅 Windows，GPL |
| [samuelmeuli/font-manager](https://github.com/samuelmeuli/font-manager) | MIT，TypeScript，29 星 | Google Fonts 的下载/应用逻辑 | Web/插件场景，不是系统级激活 |

**推荐组合**：自写 200 行 session 引擎（或 fork benwiggy 改 `.session`）+ fontsource 元数据 + google/fonts 全量字体 + 自写 SwiftUI 菜单栏（参考 FontSwitch 结构）。

---

## 二、已实测事实（2026-12-13，macOS 26.5.2 arm64）

| # | 结论 | 证据 |
|---|---|---|
| 1 | `.session` 注册后全应用可见，文件不必在字体目录 | 注册后 `has` 可见；`~/Library/Fonts` 无文件 |
| 2 | 注销后立即不可见 | 同进程/跨进程均验证 |
| 3 | 进程被 SIGTERM 时显式注销，字体消失 | 后台 `run` + `kill -TERM` |
| 4 | SIGKILL 会残留，直到注销登录或对账清理 | `kill -9` 后仍可见；`clear` 可清 |
| 5 | Font Book 之外的枚举 API 能看到会话字体 | `CTFontManagerCopyAvailableFontURLs` |
| 6 | `system_profiler SPFontsDataType` 也能看到会话字体（8 条） | 不能作为"是否安装"判据 |
| 7 | fontsource 的 ttf 是子集 | `latin-400-normal.ttf` 无 U+0416 |
| 8 | Google CSS（老 UA）返回的 ttf 也是子集 | gstatic ttf 无 U+0416 |
| 9 | google/fonts 仓库的可变 ttf 是全量 | Inter 876KB 含 U+0416 |
| 10 | fontsource 目录：2,258 family，许可以 OFL 为主 | 2,211 OFL / 36 Apache / 5 UFL / MIT / CC0 / Unlicense |
| 11 | benwiggy 用的是 `.persistent` 而非 `.session` | 源码第 28/53 行 |

---

## 三、细节台账

### A. 激活语义与可见性

| # | 问题 | 现状 / 决定 | 状态 |
|---|---|---|---|
| A1 | 哪些 App 真的能看到会话字体 | CoreText 系（PS/AI/ID/Word/Figma/Chrome/Electron）预期可见；Java/LibreOffice 待测 | 待验证 |
| A2 | 已打开的 App 是否即时可见 | CoreText 会广播；Adobe/Office 启动时枚举，可能需重启 | 待验证 |
| A3 | 注销后已打开的文档还会显示 | 已加载的字形在内存里，保存关闭后才失效；需在 UI 说明 | 已定 |
| A4 | 与系统已装同名字体冲突 | 注册可能失败或系统优先；检测 family 冲突并提示，不静默 | 待验证 |
| A5 | 激活单位 | 默认按 family，注册该 family 全部 face，避免假粗体/缺字；variable 单文件 | 已定 |
| A6 | TTC/OTC 多 face | 按文件注册，UI 展示 faces | 已定 |
| A7 | 用哪个名字匹配 | family + PostScript 双标识；注意 Inter vs Inter Display 是不同 family | 已定 |
| A8 | 支持格式 | ttf/otf/ttc/otc；woff/woff2 直接拒绝 | 已定 |
| A9 | 系统目录保护 | 不碰 /System、/Library；用户字体目录同名只提示 | 已定 |
| A10 | 多用户 / 快速切换 | session 是 per-user；每个用户各自 journal | 已定 |
| A11 | 重复注册幂等 | 已注册视为成功；失败记原因 | 已定 |
| A12 | 批量注册性能 | 几百个会卡 fontd；按集合懒加载、分批 + 进度 | 待验证 |
| A13 | 崩溃残留 | journal 先写后注册；启动对账；最坏到下次登录 | 已验证 |
| A14 | 多实例 | 单实例锁；否则互相清对方注册 | 待验证 |
| A15 | 登录项 | SMAppService；"关闭 App = 不加载"与"开机自启"是两件事 | 已定 |
| A16 | 与其他管理器冲突 | 只注销 journal 里的 URL，绝不扫全量外部字体 | 已定 |

### B. 目录、下载与许可

| # | 问题 | 现状 / 决定 | 状态 |
|---|---|---|---|
| B1 | 桌面字体从哪来 | fontsource/gstatic 的 ttf 都是子集，**不可用**；全量走 google/fonts 仓库 | 已验证 |
| B2 | family → 文件索引 | google/fonts 递归 tree 被截断；按目录抓 METADATA.pb 或预生成索引 | 待验证 |
| B3 | 版本固定 | pin commit / `@version`；更新检测用 lastModified | 已定 |
| B4 | 体积 | 2,258 family 全量估计 3–8GB；CJK 单族 5–20MB；默认按需 | 待验证 |
| B5 | 校验 | SHA256 + 字体头校验；损坏重下 | 已定 |
| B6 | 下载源 | jsDelivr 可用（已验证）；GitHub raw 不稳；失败回退 | 已验证 |
| B7 | 许可记录 | 每个 family 存 license/source/版权；UI 可查；打包需附许可 | 已定 |
| B8 | Fontshare | ITF FFL 非开源、不可打包；只做"官方源下载"或不做 | 已定 |
| B9 | 索引体积 | 577KB JSON（已验证），可随包发 | 已验证 |
| B10 | 更新策略 | catalog 版本化；字体文件不变则复用缓存 | 已定 |

### C. 交互与产品

| # | 问题 | 现状 / 决定 | 状态 |
|---|---|---|---|
| C1 | 开关单位 | family 默认；支持 style / collection | 已定 |
| C2 | 状态语义 | 只存"意图"（active set），不存"事实"；启动重放 | 已定 |
| C3 | 预览 | `CTFontManagerCreateFontDescriptorsFromURL` 直接渲染，不注册 | 已定 |
| C4 | 大列表 | 2,258 行要懒加载/搜索；缩略图缓存 | 已定 |
| C5 | 状态展示 | 未下载 / 已下载 / 已激活 / 冲突，四种态 | 已定 |
| C6 | 错误可操作 | 下载失败、注册失败、缺文件、冲突 → 给动作 | 已定 |
| C7 | 中文用户 | 字体名英文为主；可加中文别名/拼音搜索（后置） | 待定 |
| C8 | 更新 | Sparkle 2 + 签名（参考 FontSwitch） | 待定 |

### D. 分发与合规

| # | 问题 | 现状 / 决定 | 状态 |
|---|---|---|---|
| D1 | 沙盒 | session 注册在 App Sandbox 下大概率受限；走 Developer ID + 公证，不上 MAS | 待验证 |
| D2 | OFL 义务 | 保留版权声明与许可文本；不改名；不单独售卖字体 | 已定 |
| D3 | UFL/Apache/MIT | 可再分发，保留声明；UI 标注 | 已定 |
| D4 | ITF FFL | 不打包，只允许从官方源下载 | 已定 |
| D5 | 隐私 | 无账号、无遥测；只连 CDN | 已定 |
| D6 | 商标 | 不改字体名、不冒充厂商 | 已定 |

### E. 成本与差异化

| # | 问题 | 现状 / 决定 | 状态 |
|---|---|---|---|
| E1 | 维护成本 | 目录/索引/上游更新是长期工作；个人用可接受，产品化要算人力 | 风险 |
| E2 | 差异化 | "会话隔离 + 全量开源目录 + 关掉即卸载"；现成产品部分覆盖但不透明 | 已定 |
| E3 | 竞品 | FontBase（免费+订阅）、Typeface、RightFont、Suitcase；开源无完整对口 | 已定 |
| E4 | MVP 范围 | 先做 Google Fonts 全量（2,258）+ 会话开关 + 集合；Fontshare/独立项目后置 | 已定 |

---

## 四、下一步实验（按优先级）

1. **可见性矩阵**：PS / AI / ID / Figma / Chrome / Word / LibreOffice / Java，开关后是否即时可见、是否要重启。
2. **同名冲突**：系统已装 Inter 时，再注册 Inter 会发生什么（失败/覆盖/并存）。
3. **索引构建**：从 google/fonts 按目录抓 METADATA.pb，测 2,258 family 的耗时与成功率。
4. **全量体积**：抽样 20 个 family 估算总下载量（含 CJK）。
5. **崩溃/多实例**：两个实例同时跑，验证单实例锁与 journal 对账。
6. **沙盒/公证**：Developer ID 签名 + 公证后，session 注册是否仍可用。
7. **TTC / variable**：TTC 多 face、variable 在 PS/Figma 里的表现。

---

## 五、建议的 MVP 边界

- 只做 macOS；只做 Google Fonts 全量（2,258 family）；只做 family 级开关 + 集合 + 搜索/预览。
- 不做：Windows、Adobe 自动激活插件、字体编辑、系统 UI 字体替换、全量预下载。
- 先把"开关 + 退出卸载 + 崩溃对账 + 同名冲突提示"做扎实，再谈目录扩充。
