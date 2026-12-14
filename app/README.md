# FontDock 使用说明

macOS 14+ 菜单栏字体管理器。点菜单栏 `ƒ` 图标打开弹层，日常搜索/开关/看预览；批量整理时打开「字体库」窗口。

界面方向：**Type Specimen（字体标本册）**——纸感底、墨色、衬线标题、等宽元数据；每一行用该字体自己的字形渲染，不做默认表格/工具栏。

界面支持**深色 / 浅色跟随系统**；中英双语，默认跟随系统语言，可用 `--lang zh` / `--lang en` 覆盖。字体库按 **语言 / 类别 / 状态** 三个维度筛选：

- 语言：中文 / 中西 / 西文 / 其他
- 类别：无衬线 / 衬线 / 等宽 / 手写 / 展示 / 其他
- 状态：已激活 / 未激活 / 缺失

## 构建与运行

```sh
cd fontdock/app
./build.sh
open FontDock.app
```

- `⌘O` 导入字体
- `⌘L` 打开主窗口
- 主窗口顶部导航：**字体库 / 接入 AI / 设置** 三页切换
- 菜单栏图标：左键弹层，右键菜单
- 没有 Dock 图标

无界面自测：

```sh
./FontDock.app/Contents/MacOS/FontDock --selftest ../fonts/Bungee-Regular.ttf
```

## 功能

- **库位置可配置**：设置里选择字体库目录
- **挂载目录**：添加已有字体文件夹，原地索引、不复制；可移除、重扫
- **导入**：文件/文件夹；后台复制、解析、去重（SHA256）；导入时顶部有进度横幅（当前文件 + 百分比 + 取消），窗口关着也会自动打开；设置页有「导入字体…」入口；**体检通过的字体默认激活**，覆盖不足 / 别用的留未激活
- **ZIP 导入**：选择 `.zip` 后后台解压、递归找字体、批量解析；嵌套目录也支持；加密 zip 会明确报错
- **元数据**：family、本地化名、style、weight/width、可变字体、字形数、厂商、设计师、版权、许可、许可 URL
- **字体详情弹窗**：点字体行看大预览、适合什么、标签、显示名、类别、商用结论、许可备注；可改的字段点铅笔就地改，工程字段（路径 / SHA-256 / 体检明细）收进「文件信息」
- **风格识别**：导入时读名字关键词、H 的宽高比、竖笔画厚度，识别几何 / 圆体 / 窄体 / 宽体 / 粗黑 / 粗衬线 / 现代衬线，带置信度；识别不到的留空，详情弹窗可手动加（复古 / 卡通 / 科技 / 优雅只能手动）
- **筛选多选**：语言（中文 / 繁体 / 日文 / 韩文 / 西文 / 中西 / 西里尔 / 希腊 / 阿拉伯 / 泰文 / 越南语）与风格都是多选；状态单独一行（已激活 / 未激活 / 缺失 / 体检异常 / 未标注），商用结论单独一行（可商用 / 不可商用 / 未知）
- **体检理由**：标注「别用 / 注意」的字体，详情弹窗里直接列出具体原因（覆盖不足、缺字、文件结构异常），不藏在折叠区
- **行缩略图缓存**：行预览位图缓存在字体库的 `.fontdock-cache/rows/`，库不可写时回退 `~/Library/Caches/FontDock/rows`；设置页显示占用并可清理
- **删除字体**：行尾「⋯」菜单或详情弹窗底部，单条删除可选「删除文件（移废纸篓）」或「仅移出字体库」；多选后可批量移除
- **分享**：主窗口右上角分享按钮，复制安装指令给朋友（Release 直链，朋友不用装 Xcode）
- **质量体检**：导入时自动检查文件结构、GB2312 常用字/生僻字覆盖、Basic Latin、字形数，结论分「可用 / 注意 / 别用」；结果卡直接写「缺 N 字：盒、鑫、茶…」；字体库行显示徽标，`list --json` 与 MCP `list_fonts` 带 `quality` 字段
- **预览文字**：弹层/字体库输入任意文字，所有字体行即时用该文字渲染；清除恢复默认；文字持久化
- **字体家族**：按字体内部 typographic family（name ID 16）合并同一家族的多个字重/样式；字体库一行内显示字重条，点击切换预览；开关按家族全开/全关；重复字重去重
- **分类**：语言（中文/西文/中西/日/韩/…，按 cmap 覆盖）、类别（无衬线/衬线/等宽/手写/展示）
- **搜索**：family、中文名、style、PostScript 名
- **筛选**：中文 / 西文 / 已激活（弹层）；中文 / 西文 / 中西 / 已激活 / 缺失（字体库）
- **批量**：字体库窗口多选，激活选中 / 停用选中 / 移除选中
- **字体库窗口**：侧栏分类、表格、预览、元数据、许可链接
- **设置**：库路径、导入字体入口、挂载目录、关闭面板是否卸载全部
- **生命周期**：退出卸载；重开恢复 active 集；崩溃 journal 对账；单实例锁

## 数据位置

- 配置/索引：`~/Library/Application Support/FontDock/`
  - `settings.json`（库路径、挂载目录、行为）
  - `library.json`（字体索引、元数据）
  - `journal.json`（本次会话已注册 URL）
- 默认字体库：`~/Library/Application Support/FontDock/Fonts/`

换库路径不会自动搬走已有字体；已导入条目仍按绝对路径工作，新导入进入新库。

## CLI（给 AI / 脚本用）

二进制：

```sh
BIN="$PWD/FontDock.app/Contents/MacOS/FontDock"
```

常用命令：

```sh
# 列出字体库（JSON，适合 AI）
$BIN --cli list --json

# 取某个家族、某个字重的字体文件路径
$BIN --cli path --family "Inter" --weight 700 --json

# 用字体把文字渲染成 PNG / PDF（透明背景、支持可变字重、报告缺字）
$BIN --cli render --family "Inter" --weight 700 \
  --text "中秋礼盒" --size 96 --out /tmp/title.png --format png --json

# 缩略图：先看字形再决定用不用（默认样本 "AaBbCc 0123"）
$BIN --cli preview --family "Inter" --out /tmp/preview.png --json

# 查缺字 / 查许可与嵌入权限
$BIN --cli coverage --family "Inter" --text "中秋礼盒" --json
$BIN --cli license --family "Inter" --json

# 把整个家族导出到目录（给渲染/生成工具用）
$BIN --cli export --family "Inter" --to /tmp/fonts --json

# 语义标签：读取 / 设置 / 按标签筛（标签在 App 字体行「AI」菜单里编辑）
$BIN --cli tag --family "Inter" --json
$BIN --cli tag --family "Inter" --tags "西文,UI,正文" --json
$BIN --cli list --tag "标题" --json

# 使用说明：给 AI 看的一句话（人在 App 里编辑，或 CLI 写）
$BIN --cli hint --family "Inter" --text "适合界面与正文；字重 300 偏细，标题慎用" --json

# 按意图推荐（启发式，基于标签/语言/许可；输出标注 heuristic）
$BIN --cli recommend --intent display --text "中秋礼盒" --limit 5 --json

# 状态 / 能力清单
$BIN --cli status --json
$BIN --cli manifest

# 导入用户给的字体或 zip
$BIN --cli import /path/to/font-or-zip --json

# 在本次登录会话里激活（PowerPoint / 设计软件随后打开就能用）
$BIN --cli activate --family "Inter"

# 取消激活
$BIN --cli deactivate --family "Inter"
```

- `list` 支持 `--search` / `--lang` / `--category` / `--tag` / `--active`。
- `tag` 读写某款字体的语义标签；`hint` 读写面向 AI 的使用说明。
- `list --json` 与 MCP `list_fonts` 返回 `tags`、`usageHint`、`displayName`、`commercialUse`、`licenseNote`、`licenseConfidence`；文件级返回 `sha256`。
- CLI / MCP 的读写都受「接入 AI」页的权限开关与字体激活状态约束，和界面看到的开关一致。
- `render` 返回 `missingGlyphs`（字体缺字形）与 `fallbackGlyphs`（渲染时被系统替代字体接管的字符）——后者才是画面上真实发生的事。
- `coverage` 返回 `missingGlyphs`、`missingByGlyphID`（cmap 有映射但 glyph id 为 0）、`fallbackGlyphs` 三组证据。
- `license` 返回 `confidence`：`high` 来自字体 name 表，`medium` 由 license URL 或版权文本推断，`low` 无证据。
- `path` 支持 `--weight` / `--style`；没有精确字重时取最接近的。
- `render` 支持 `--size` / `--scale` / `--padding` / `--color` / `--background` / `--format png|pdf`；可变字体按 `--weight` 设置 wght 轴；返回 `missingGlyphs`。
- `coverage` 返回缺字和覆盖率；`license` 返回许可、版权、`fsType` 嵌入标记和置信度。
- `export` 支持 `--weight` / `--style`；不传就导出整个家族。
- `import` 支持字体文件/zip；App 运行时需要 `--force`。
- `manifest` 给 AI/工具发现命令与参数。
- `--data-root DIR` / `--library DIR` 可指向另一个库（测试/便携用）。
- CLI 激活是会话级；激活记录在 `cli-activated.json`，可用 `deactivate` 撤回。App 运行时建议在 App 里开关，避免两套状态。

## MCP（让 AI 自动发现工具）

MCP server 走 stdio，不依赖 App 常驻；每次调用读 `library.json`，库变了会自动重载。

```sh
"$BIN" --mcp
```

Claude Desktop 配置示例（[mcp.json.example](mcp.json.example)）：

```json
{
  "mcpServers": {
    "fontdock": {
      "command": "<安装目录>/app/FontDock.app/Contents/MacOS/FontDock",
      "args": ["--mcp"]
    }
  }
}
```

DSH 的 MCP client 配置片段：

```yaml
- insert:
    - id: fontdock-mcp
      name: '@deepseek-ai/dsh-mcp-client'
      config:
        serverName: fontdock
        transport: stdio
        command: <安装目录>/app/FontDock.app/Contents/MacOS/FontDock
        args: ["--mcp"]
        failOnStartupError: true
```

工具：

- `fontdock_list_fonts`
- `fontdock_resolve_font`
- `fontdock_render_text`
- `fontdock_preview_font`（给一个家族渲染小样，先看字形再选）
- `fontdock_check_coverage`
- `fontdock_get_license`
- `fontdock_recommend`（intent / text / license / limit，启发式排序）
- `fontdock_get_status`

AI 的标准流程：`list_fonts` → `resolve_font`（或直接 `render_text`）→ `coverage/license` 检查 → 渲染/生成。

## AI 界面（主窗口「接入 AI」页）

- **接入流程**：01 复制配置（主按钮，配置原文默认折叠）→ 02 粘贴到客户端 → 03 新建会话验证。
- **客户端 tab**：DSH / Claude / Cursor / CLI，各自给出对应配置。
- **Skill**：复制完整 skill 文本，或一键安装到 DSH 技能目录（`~/.agents/skills/fontdock/SKILL.md`）。
- **AI 权限**：读取、渲染、写库、激活四个开关；MCP 与 CLI 每次调用前都读 `settings.json`，关掉就拒绝。
- **使用门禁**：用字体的命令（`path` / `render` / `preview` / `coverage` / `export`）还要求字体已激活且 FontDock 正在运行；未激活退出码 3，权限关闭 4，App 未运行 5。
- **最近调用**：MCP 调用记录写入 `activity.jsonl`，页面显示时间、客户端、工具、结果；失败也记录。
- **字体行 AI 菜单 / 右键**：复制 AI brief（JSON）、MCP 调用、CSS `@font-face`、渲染命令；编辑标签与使用说明；在 Finder 中显示。

导入/激活不通过 MCP 暴露；需要时走 CLI，并明确确认。

## 给 AI 生成 PPT 的说明

CLI 能提供字体文件，但 **python-pptx 不能把字体嵌入 PPTX**。实际只有三条路：

1. **同一台机器显示**：先用 `--cli activate` 激活字体，再打开/生成 PPT；PowerPoint 会用到该字体。文件换机器仍会回退。
2. **保证跨机器外观**：用 `--cli render --format png` 把标题/正文渲染成透明 PNG，再放进 PPT。文字不可编辑，但外观稳定；需要矢量时用 `--format pdf`。
3. **真正嵌入字体**：需要改 PPTX 的 OOXML（`ppt/fonts/*.fntdata` + `p:embeddedFontLst`），PowerPoint 专用、实现复杂，还要看字体授权是否允许嵌入。

所以：**取路径/导出/本机激活可以；“让 PPT 文件到哪都带着这套字体”不是 CLI 一句命令能保证的。** 生成 HTML/PDF/图片时，CLI 给的路径可以直接用。

## 明确不做（v1）

- 标签/集合/智能集合/健康检查（P2）
- Adobe 自动激活、云同步、字体编辑、Windows、MAS
- 拖拽导入

## 已知限制

- 许可/版权识别基于字体 name 表，启发式，不替代法律审查；缺失字段显示 Unknown。
- 语言判断基于字形覆盖，不等于“设计上适合中文排版”；P2 加手动标签。
- 关闭弹层默认不卸载字体（App 仍在菜单栏）；可在设置里改成关闭即卸载。
- 与系统已装同名字体冲突时，注册会失败并提示路径。
- 本机构建为 ad-hoc 签名，未公证。
