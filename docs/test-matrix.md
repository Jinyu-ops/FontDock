# App 可见性 / 冲突 / 崩溃测试矩阵

> 目的：确认“session 注册”在真实应用里的表现，避免做到一半才发现某类 App 不认。
> 用法：P1 阶段每次构建跑一遍；结果记到本文件或单独表格。

## 环境

| 项 | 值 |
|---|---|
| macOS | 26.5.2 (25F84) |
| 芯片 | arm64 |
| App 构建 | 待填（commit / build） |
| 测试日期 | 待填 |
| 测试人 | 待填 |

## 被测 App

| App | 版本 | 字体枚举方式（预期） |
|---|---|---|
| Photoshop | 待填 | CoreText，启动时抓列表 |
| Illustrator | 待填 | CoreText |
| InDesign | 待填 | CoreText |
| Figma（桌面端） | 待填 | CoreText |
| Chrome | 待填 | CoreText |
| Microsoft Word | 待填 | CoreText |
| Pages / Keynote | 待填 | CoreText |
| LibreOffice | 待填 | CoreText/fontconfig？ |
| VS Code | 待填 | CoreText |
| JetBrains IDE | 待填 | JVM/CoreText |

## 场景

| # | 操作 | 预期 | 结果 |
|---|---|---|---|
| S1 | App 未开 → CLI 注册 Bungee → 打开 PS | 字体列表可见 | 待测 |
| S2 | PS 已开 → 注册 → 看字体列表 | 即时可见，或重启后可见（记录哪种） | 待测 |
| S3 | PS 已开 → 注销 → 看字体列表 | 重启后消失；未重启时记录表现 | 待测 |
| S4 | 注册后 `kill -9` 进程 → 重新打开 App | App 启动时对账，字体被清理；或提示残留 | 待测 |
| S5 | 系统已装 Inter → 再注册 Inter | 注册失败/冲突提示，不静默覆盖 | 待测 |
| S6 | 注册可变字体（Inter var） | PS 里能看到多字重/命名实例 | 待测 |
| S7 | 注册 TTC（如 Noto CJK） | faces 全部可见 | 待测 |
| S8 | 批量注册 100 个 family | 耗时记录；fontd 不崩；可取消 | 待测 |
| S9 | 重复注册同一文件 | 幂等成功，不报错刷屏 | 待测 |
| S10 | 公证后的构建 | session 注册仍可用 | 待测 |

## 操作步骤（CLI 辅助）

```sh
cd fontdock
./fontdock register fonts/Bungee-Regular.ttf
./fontdock has Bungee
./fontdock list
./fontdock unregister fonts/Bungee-Regular.ttf
```

- 测试字体固定用 Bungee（OFL），避免与用户字体冲突。
- 每次测试前 `./fontdock list` 确认没有残留；有则 `./fontdock clear`。
- 测试后必须清理；不要留注册到用户下次登录。

## 记录模板

```
S2 · Photoshop 26.x · 2026-12-13
操作：PS 已开，注册 Bungee
结果：需要重启 PS 才出现；重启后可见
备注：字体菜单刷新无入口
```

## P1 门槛（必须通过）

1. S1 在 PS、Figma、Word、Chrome 至少各 1 个通过。
2. S3 注销后字体确实不可见（允许重启应用）。
3. S4 崩溃对账有效。
4. S5 冲突有提示，不静默。

## 已知风险

- Adobe 系可能缓存字体列表，必须重启；这会影响“即时切换”的产品承诺，UI 要写清楚。
- Java 系（JetBrains）可能走 JVM 自己的字体扫描，待验证。
- LibreOffice 在 macOS 上可能走 fontconfig 兼容层，待验证。
- `system_profiler` 能看到 session 字体，不能作为“是否安装”的判据。

## App 可见性测试（2026-12-13 首次实测）

**环境**：macOS 26.5.1，临时库 `/tmp/font-vis`，CLI 导入 + `--cli activate`（session 注册）。
**字体**：Bungee-Regular（装饰）、Inter-400（无衬线）。

| 通道 | 结果 | 方法 |
|---|---|---|
| CoreText 家族列表 | ✅ 可见 | `CTFontManagerCopyAvailableFontFamilyNames` 含 Bungee / Inter |
| CoreText 字体 URL | ✅ 可见 | `CTFontManagerCopyAvailableFontURLs` 含测试文件路径 |
| CTFont 渲染 | ✅ 正常 | `CTFontCreateWithName` 拿到真实字体，渲染宽度正常 |
| system_profiler 系统字体库 | ✅ 可见 | `SPFontsDataType` 列出 Bungee，路径、字重、样式正确 |
| Safari（WebKit） | ✅ 可渲染（修正） | 2026-12-13 晚复查：测试页缺 `<meta charset="utf-8">` 导致中文乱码，被误判为字体问题。加 charset 后 MiSans 中文、Do Hyeon 韩文均正常渲染 |
| Microsoft Edge（Chromium） | ✅ 可渲染（修正） | 同上，加 charset 后正常；`document.fonts.check` 返回 true |
| 设计软件（PS/AI/Figma/Word） | ⏳ 待人工 | 无法自动化 |

**结论**：
- 系统字体服务层（CoreText / fontd）能看到激活的字体，原生应用（走 CoreText 枚举）预计可用。
- WebKit / Chromium 的渲染进程没有渲染 session 注册的字体（字体名可见、字形不可用）。可能是渲染进程沙盒读不到字体文件，或系统字体缓存未刷新；也测了复制到 `~/Library/Fonts` 的对照，未改善。
- 需要在真实设计软件里人工确认；如果 PS/AI 也看不到，说明 `.session` 注册方式对部分应用无效，需评估改用 `.user` 作用域或复制到用户字体目录的方案。
