---
name: fontdock
description: 使用本机 FontDock 字体库。当用户要用本地字体生成标题图/PPT/HTML，或让你选字体、查字重、查缺字、查许可时使用。先 list/recommend，不要猜家族名。
---

# FontDock AI Skill

FontDock 是 macOS 上的本地字体库（菜单栏 App）。它把本机字体变成 AI 能查、能选、能用的结构化数据，并提供 CLI 与 MCP 两种入口。所有数据留在本机，不联网。

## 先找到二进制

按顺序试：

```sh
BIN="$(command -v fontdock || true)"
```

没有安装时，用 App 内的二进制。默认位置（按你的安装改）：

```sh
BIN="/Applications/FontDock.app/Contents/MacOS/FontDock"
```

仍找不到时，问用户 FontDock.app 在哪，不要猜。

## 使用前提（门禁，先看这一节）

AI 不是想用哪个字体就能用。用字体前有三条门禁，缺一条就会被拒：

1. **用户打开该字体开关（激活）**：`list --json` 里 `active: false` 的字体，`path` / `render` / `preview` / `coverage` / `export` 会被拒。
2. **FontDock 正在运行**：字体激活只在 App 运行期间有效；菜单栏没有 FontDock 图标时，用字体的命令会被拒。
3. **「接入 AI」页的权限开关**：读取、渲染、写库、激活四个开关，关掉就拒绝。

被拒时 exit code：`3` 字体未激活、`4` AI 权限关闭、`5` FontDock 未运行（`--json` 返回 `{"ok":false,"code":N,"error":"..."}`）。
**遇到这些错误不要换别的字体硬试**，把错误原文告诉用户，让他在 FontDock 里打开开关 / 开 App / 改权限。

## 两种入口

- **MCP**：客户端支持 MCP 时优先用。工具前缀 `fontdock_`，共 8 个。
- **CLI**：没有 MCP 时用，全部命令都支持 `--json`。

## MCP 工具

| 工具 | 用途 | 关键参数 |
|---|---|---|
| `fontdock_list_fonts` | 列出本机字体家族 | `query` / `language` / `category` / `license` / `tag` / `active` |
| `fontdock_resolve_font` | 取某个家族某个字重的文件路径（需已激活 + App 运行） | `family` / `weight` / `style` |
| `fontdock_render_text` | 用指定字体把文字渲染成 PNG/PDF（需已激活 + App 运行） | `family` / `text` / `weight` / `size` / `color` / `format` / `out` |
| `fontdock_preview_font` | 给一个家族渲染小样（默认 `AaBbCc 0123`），先看字形再选（需已激活 + App 运行） | `family` / `text` / `weight` / `size` / `out` |
| `fontdock_check_coverage` | 查这段文字缺哪些字、哪些字被替换（需已激活 + App 运行） | `family` / `text` / `weight` |
| `fontdock_get_license` | 查许可、版权、嵌入权限、置信度 | `family` |
| `fontdock_recommend` | 按意图和文本语言推荐家族（启发式） | `intent` / `text` / `license` / `limit` |
| `fontdock_get_status` | 库路径、家族数、激活数、App 是否在运行 | 无 |

## CLI 常用命令

```sh
"$BIN" --cli list --json
"$BIN" --cli list --tag "标题" --json
"$BIN" --cli recommend --intent display --text "中秋礼盒" --limit 5 --json
"$BIN" --cli path --family "Inter" --weight 700 --json
"$BIN" --cli render --family "Inter" --weight 700 --text "中秋礼盒" \
  --size 96 --out /tmp/title.png --format png --json
"$BIN" --cli preview --family "Inter" --out /tmp/preview.png --json
"$BIN" --cli coverage --family "Inter" --text "中秋礼盒" --json
"$BIN" --cli license --family "Inter" --json
"$BIN" --cli tag --family "Inter" --json
"$BIN" --cli hint --family "Inter" --json
"$BIN" --cli audit --json      # 重跑全库体检（升级后补数据）
"$BIN" --cli status --json
```

## 拿数据时怎么读

- `list_fonts` 的每一项带 `tags`（用户打的语义标签）、`usageHint`（一句话使用说明）、`displayName`（用户改过的显示名）、`license`、`commercialUse`（allowed / denied / unknown，用户可纠正，优先于启发式）、`licenseNote`（用户写的判断依据）、`licenseConfidence`。
- `styles` 是自动识别的风格（geometric / humanist / condensed / extended / black / rounded / slab / didone），`styleConfidence` 是置信度。**空数组 ≠ 没有风格**，只表示没识别到；`low` 不要当事实。复古 / 卡通 / 科技 / 优雅只能人工打。
- `language` 是主语言；`list_fonts` 支持 `language` 参数筛选（zh / latin / ja / ko / mixed …）。
- **把 `usageHint` 当用户亲口说的偏好**：选字体时先看它，别只看分类。
- **`usageHint` 为空时，主动帮用户补**：导入时不自动写（避免套话），所以大量字体是空的。你写的是给下一次选字体的人（和 AI）看的判断，20 字内说清「适合什么场景」，不要写「适合标题和海报」这种谁都能用的句子。写完用 `hint --family "X" --text "…"` 落库，并告诉用户补了哪几款。
- `tags` 在导入时会自动填风格/语言类（粗黑、窄体、中文、西文、可变）；**「标题」「海报」「文艺」这类用途标签自动猜不出来**，需要时问用户一句再 `tag --family "X" --tags "…"` 写入。
- `quality`：导入时自动体检的结论，`tier` 只有 `ok` / `warn` / `bad` 三档，`summary` 是一句人话，`checks` 是逐项证据（health / coverage / glyphs）。**`bad` 不要拿来做正式物料；`warn` 要告诉用户缺哪部分字；`unknown` 表示这条是升级前导入的，可以提示用户跑一次 `--cli audit`。**
- `licenseConfidence`：`high` 来自字体 name 表；`medium` 由 license URL 或版权文本推断；`low` 无证据。**`low`/`unknown` 不要当"可商用"，也不要当"不可用"，如实告诉用户需要核对。**
- `render_text` 返回 `missingGlyphs`（这个字体本身缺的字）和 `fallbackGlyphs`（画面上实际被系统替代字体接管的字）。**看到 `fallbackGlyphs` 非空，说明画面里那些字不是这个字体画的**，要告诉用户，别当成原生效果。
- `coverage` 返回三组证据：`missingGlyphs`、`missingByGlyphID`（有映射无字形）、`fallbackGlyphs`。
- `recommend` 的结果是启发式排序（`heuristic: true`），只作候选，最终要结合 `usageHint` 和实际渲染让用户确认。

## 标准流程

1. 需要选字体时：先 `recommend` 或 `list --tag`，拿到 2–5 个候选；**只用 `active: true` 的**，未激活的先让用户打开开关。
2. 拿到候选后：`resolve_font` 取文件路径，或直接 `render_text` 渲染对比。
3. 渲染前：`check_coverage` 查文字是否缺字、是否会被替换。
4. 做交付物前：`get_license` 确认许可与嵌入权限。
5. 生成 HTML/CSS/PDF 时直接用 `resolve_font` 给的路径（`@font-face`、Pillow、Playwright 都行）。
6. 做 PPT 时：`render_text --format png` 出透明 PNG 最稳；`python-pptx` 不能嵌入字体，不要承诺"文件带字体"。

## 边界

- 不要猜家族名，先用 `list_fonts` / `list` 确认真实名字。
- 导入、激活、打标签、改使用说明是写操作，MCP 不暴露；CLI 里也受「写库」「激活」两个权限开关约束，默认关，需要时先向用户确认再开。
- 删除字体只有界面能做，AI 入口不提供；用户说「删掉这个字体」时，让他自己在字体库点删除。
- 渲染需要目标字体有对应字形；缺字时如实报告 `missingGlyphs` / `fallbackGlyphs`，不要假装完整。
- 许可识别是启发式，不替代法律审查；商用前提醒用户核对。
- 不联网：所有查询都在本机完成。
